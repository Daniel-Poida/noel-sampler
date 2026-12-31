//! C ABI façade for Flutter (dart:ffi) and other hosts.

use std::collections::HashMap;
use std::ffi::{c_char, CStr, CString};
use std::path::Path;
use std::sync::atomic::{AtomicI32, Ordering};
use std::sync::{Arc, Mutex};

use crossbeam_queue::ArrayQueue;
use sampler_assets::SampleBank;
use sampler_engine::{command_queue, Command, Engine, SharedState};
use sampler_host::AudioHost;
use sampler_midi::{route_message, MidiAction, MidiService};
use sampler_dsp::SampleBuffer;
use sampler_model::{NoteEvent, PadPatch, Pattern, MIDI_PAD_BASE_NOTE};

pub const FFI_VERSION: u32 = 1;
pub const TELEMETRY_MAGIC: u32 = 0x4550_3133; // "EP13"

#[repr(C)]
#[derive(Clone, Copy, Debug, Default)]
pub struct SamplerTelemetry {
    pub magic: u32,
    pub version: u32,
    pub transport_state: u32,
    pub active_group: u32,
    pub active_voices: u32,
    pub tempo_centi_bpm: u32,
    pub playhead_tick: u32,
    pub bar: u32,
    pub beat: u32,
    pub step: u32,
    pub peak_left: f32,
    pub peak_right: f32,
    pub pad_led_masks: [u32; 4],
    pub dropped_events: u32,
    pub sample_count: u32,
    pub midi_input_connected: u32,
    pub midi_output_connected: u32,
    pub audio_running: u32,
    pub reserved: u32,
}

/// One pattern event passed from the Studio tracker to the engine.
#[repr(C)]
#[derive(Clone, Copy, Debug, Default)]
pub struct SamplerPatternEvent {
    pub tick: u32,
    pub duration_ticks: u32,
    pub pad: u32,
    pub velocity: u32,
}

const MAX_PATTERN_EVENTS: i32 = 4096;

struct Inner {
    commands: Arc<ArrayQueue<Command>>,
    shared: Arc<SharedState>,
    bank: Option<Arc<SampleBank>>,
    demo: bool,
    audio: Option<AudioHost>,
    midi: MidiService,
    channel_filter: Arc<AtomicI32>,
    audio_error: Arc<Mutex<Option<String>>>,
    last_error: Option<String>,
    user_buffers: HashMap<u32, Arc<SampleBuffer>>,
    user_bytes: usize,
}

pub struct SamplerHandle {
    inner: Mutex<Inner>,
}

fn c_string(s: &str) -> *mut c_char {
    let clean = s.replace('\0', " ");
    CString::new(clean)
        .unwrap_or_else(|_| CString::new("").unwrap())
        .into_raw()
}

fn set_error(inner: &mut Inner, message: impl Into<String>) -> i32 {
    inner.last_error = Some(message.into());
    -1
}

/// Starter pad layout for the official Noel pack. Pads A0..A11 are drums,
/// B low/stabs, C playable instruments, D kits + festive foley.
const STARTER_KIT: &[(u8, u8, u32)] = &[
    (0, 0, 1),    // HOLLY KIK
    (0, 1, 2),    // SLEIGH KIK
    (0, 2, 3),    // FROST KIK
    (0, 3, 8),    // BELL KIK
    (0, 4, 11),   // CRACKER SNARE
    (0, 5, 12),   // GIFT SNARE
    (0, 6, 14),   // JINGLE SNARE
    (0, 7, 21),   // SNOW CLAP
    (0, 8, 26),   // SLEIGH BELL
    (0, 9, 39),   // JINGLE HAT
    (0, 10, 27),  // SLEIGH BELL A
    (0, 11, 51),  // BELL TOM A
    (1, 0, 127),  // BASS BELL
    (1, 1, 124),  // ACCORDION
    (1, 2, 126),  // CHOIR PAD
    (1, 3, 53),   // BELL TOM C
    (1, 4, 128),  // BELL HIT
    (1, 5, 129),  // BELL STAB
    (1, 6, 136),  // WISH STAB
    (1, 7, 137),  // FROST STAB
    (1, 8, 154),  // FESTIVE STAB
    (1, 9, 155),  // YULE STAB
    (1, 10, 130), // HO HO HO
    (1, 11, 133), // JINGLE HIT
    (2, 0, 115),  // CELESTA
    (2, 1, 116),  // MUSIC BOX
    (2, 2, 117),  // TUBULAR BELL
    (2, 3, 119),  // GLOCKENSPIEL
    (2, 4, 120),  // HAND BELLS
    (2, 5, 121),  // CAROL CHOIR
    (2, 6, 123),  // TOY PIANO
    (2, 7, 122),  // CHURCH BELL
    (2, 8, 118),  // SLEIGH BELLS
    (2, 9, 112),  // NORTH PHR A
    (2, 10, 125), // HARP
    (2, 11, 87),  // STAR PHR A
    (3, 0, 1001), // NOEL KIT 001
    (3, 1, 1002), // NOEL KIT 002
    (3, 2, 1003), // NOEL KIT 003
    (3, 3, 1004), // NOEL KIT 004
    (3, 4, 1005), // NOEL KIT 005
    (3, 5, 166),  // SLEIGH BELLS RUN
    (3, 6, 178),  // FEAST TABLE
    (3, 7, 180),  // PARTY CROWD
    (3, 8, 196),  // CRACKER A
    (3, 9, 203),  // SANTA LAUGH
    (3, 10, 208), // STAR TWINKLE
    (3, 11, 220), // FINAL BELL
];

pub fn apply_starter_kit(engine: &mut Engine, bank: &SampleBank) {
    for &(group, pad, sample_id) in STARTER_KIT {
        if bank.index_of(sample_id).is_some() {
            engine.register_pad_assignment(group, pad, sample_id, PadPatch::default());
        }
    }
}

/// Original 16-step demo groove (not derived from any hardware demo song).
pub fn apply_demo_patterns(engine: &mut Engine) {
    let step = 24u32; // 1/16 on 96 PPQN
    let mut drums = Pattern {
        name: "Demo Drums".into(),
        ..Pattern::default()
    };
    let mut push = |pad: u8, step_index: u32, velocity: u8| {
        drums.events.push(NoteEvent {
            tick: step_index * step,
            duration_ticks: step,
            pad,
            velocity,
        });
    };
    for s in [0, 4, 8, 12] {
        push(0, s, 120);
    }
    for s in [4, 12] {
        push(4, s, 112);
    }
    for s in [2, 6, 10, 14] {
        push(9, s, 84);
    }
    for s in [7, 15] {
        push(8, s, 72);
    }
    engine.load_pattern(0, drums);

    let mut low = Pattern {
        name: "Demo Low".into(),
        ..Pattern::default()
    };
    for s in [0, 6, 8, 14] {
        low.events.push(NoteEvent {
            tick: s * step,
            duration_ticks: step * 2,
            pad: 0,
            velocity: 104,
        });
    }
    for s in [4, 12] {
        low.events.push(NoteEvent {
            tick: s * step,
            duration_ticks: step,
            pad: 6,
            velocity: 96,
        });
    }
    engine.load_pattern(1, low);
}

/// Apply the full Phase 0 starter setup: pads + demo festive Noel groove.
pub fn apply_starter_setup(engine: &mut Engine, bank: &SampleBank) {
    apply_starter_kit(engine, bank);
    apply_demo_patterns(engine);
}

#[no_mangle]
pub extern "C" fn sampler_ffi_version() -> u32 {
    FFI_VERSION
}

#[no_mangle]
pub extern "C" fn sampler_engine_version() -> *const c_char {
    b"0.1.0\0".as_ptr() as *const c_char
}

#[no_mangle]
pub extern "C" fn sampler_engine_create() -> *mut SamplerHandle {
    let inner = Inner {
        commands: command_queue(),
        shared: Arc::new(SharedState::new()),
        bank: None,
        demo: false,
        audio: None,
        midi: MidiService::new(),
        channel_filter: Arc::new(AtomicI32::new(-1)),
        audio_error: Arc::new(Mutex::new(None)),
        last_error: None,
        user_buffers: HashMap::new(),
        user_bytes: 0,
    };
    Box::into_raw(Box::new(SamplerHandle {
        inner: Mutex::new(inner),
    }))
}

#[no_mangle]
pub unsafe extern "C" fn sampler_engine_destroy(handle: *mut SamplerHandle) {
    if !handle.is_null() {
        drop(Box::from_raw(handle));
    }
}

fn handle_ref<'a>(handle: *mut SamplerHandle) -> Option<&'a SamplerHandle> {
    unsafe { handle.as_ref() }
}

#[no_mangle]
pub unsafe extern "C" fn sampler_engine_free_string(ptr: *mut c_char) {
    if !ptr.is_null() {
        drop(CString::from_raw(ptr));
    }
}

#[no_mangle]
pub unsafe extern "C" fn sampler_engine_last_error(handle: *mut SamplerHandle) -> *mut c_char {
    match handle_ref(handle) {
        Some(h) => match h.inner.lock() {
            Ok(inner) => c_string(inner.last_error.as_deref().unwrap_or("")),
            Err(_) => c_string("engine handle poisoned"),
        },
        None => c_string("null handle"),
    }
}

#[no_mangle]
pub unsafe extern "C" fn sampler_engine_load_pack(
    handle: *mut SamplerHandle,
    pack_dir_utf8: *const c_char,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    if pack_dir_utf8.is_null() {
        return -1;
    }
    let dir = match CStr::from_ptr(pack_dir_utf8).to_str() {
        Ok(s) => s.to_string(),
        Err(_) => return -1,
    };
    let mut inner = match h.inner.lock() {
        Ok(g) => g,
        Err(_) => return -1,
    };
    if inner.audio.is_some() {
        return set_error(&mut inner, "stop audio before loading a different pack");
    }
    match SampleBank::load_dir(Path::new(&dir)) {
        Ok(bank) => {
            let count = bank.len() as i32;
            let bank = Arc::new(bank);
            inner.shared.sample_count.store(count as u32, Ordering::Relaxed);
            inner.bank = Some(bank);
            inner.demo = false;
            inner.last_error = None;
            inner.shared.sample_count.store(count as u32, Ordering::Relaxed);
            count
        }
        Err(e) => set_error(&mut inner, format!("load pack failed: {e:#}")),
    }
}

#[no_mangle]
pub unsafe extern "C" fn sampler_engine_setup_demo(handle: *mut SamplerHandle) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    let mut inner = match h.inner.lock() {
        Ok(g) => g,
        Err(_) => return -1,
    };
    if inner.bank.is_none() {
        return set_error(&mut inner, "no pack loaded");
    }
    inner.demo = true;
    0
}

#[no_mangle]
pub unsafe extern "C" fn sampler_engine_start_audio(handle: *mut SamplerHandle) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    let mut inner = match h.inner.lock() {
        Ok(g) => g,
        Err(_) => return -1,
    };
    if inner.audio.is_some() {
        return 0;
    }
    let Some(bank) = inner.bank.clone() else {
        return set_error(&mut inner, "no pack loaded");
    };
    let commands = inner.commands.clone();
    let shared = inner.shared.clone();
    let demo = inner.demo;
    let audio_error = inner.audio_error.clone();
    let make_engine = move |sample_rate: u32, _channels: usize| {
        let mut engine = Engine::new(sample_rate, bank.clone(), commands, shared);
        if demo {
            apply_starter_kit(&mut engine, &bank);
            apply_demo_patterns(&mut engine);
        }
        engine.set_tempo(120.0);
        engine
    };
    match AudioHost::start(make_engine, move |msg| {
        if let Ok(mut slot) = audio_error.lock() {
            *slot = Some(msg);
        }
    }) {
        Ok(host) => {
            inner.audio = Some(host);
            inner.last_error = None;
            0
        }
        Err(e) => set_error(&mut inner, format!("start audio failed: {e:#}")),
    }
}

#[no_mangle]
pub unsafe extern "C" fn sampler_engine_stop_audio(handle: *mut SamplerHandle) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    let mut inner = match h.inner.lock() {
        Ok(g) => g,
        Err(_) => return -1,
    };
    inner.audio = None;
    0
}

#[no_mangle]
pub unsafe extern "C" fn sampler_engine_trigger_pad(
    handle: *mut SamplerHandle,
    group: i32,
    pad: i32,
    velocity: i32,
    is_down: i32,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    if !(0..4).contains(&group) || !(0..12).contains(&pad) {
        return -1;
    }
    let Ok(mut inner) = h.inner.lock() else { return -1 };
    let vel = velocity.clamp(0, 127) as u8;
    let cmd = if is_down != 0 && vel > 0 {
        Command::PadDown {
            group: group as u8,
            pad: pad as u8,
            velocity: vel,
        }
    } else {
        Command::PadUp {
            group: group as u8,
            pad: pad as u8,
        }
    };
    let ok = inner.commands.push(cmd).is_ok();
    if !ok {
        inner.shared.dropped_events.fetch_add(1, Ordering::Relaxed);
        return -2;
    }
    // Send the same pad press to a connected MIDI output (channel 10 / index 9).
    if inner.midi.output_connected() {
        let note = MIDI_PAD_BASE_NOTE + pad as u8;
        let _ = if is_down != 0 && vel > 0 {
            inner.midi.send_note_on(9, note, vel)
        } else {
            inner.midi.send_note_off(9, note)
        };
    }
    0
}

#[no_mangle]
pub unsafe extern "C" fn sampler_engine_set_active_group(
    handle: *mut SamplerHandle,
    group: i32,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    let Ok(inner) = h.inner.lock() else { return -1 };
    let g = group.clamp(0, 3) as u8;
    inner.shared.active_group.store(g, Ordering::Relaxed);
    let _ = inner.commands.push(Command::SetActiveGroup(g));
    0
}

#[no_mangle]
pub unsafe extern "C" fn sampler_engine_set_tempo(
    handle: *mut SamplerHandle,
    bpm: f32,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    let Ok(inner) = h.inner.lock() else { return -1 };
    let bpm = if bpm.is_finite() { bpm.clamp(40.0, 399.0) } else { 120.0 };
    inner
        .shared
        .tempo_centi_bpm
        .store((bpm * 100.0).round() as u32, Ordering::Relaxed);
    let _ = inner.commands.push(Command::SetTempo(bpm));
    0
}

/// Sets the master output gain (fader on the hardware panel), clamped to 0..1.5.
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_set_master_gain(
    handle: *mut SamplerHandle,
    gain: f32,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    let Ok(inner) = h.inner.lock() else { return -1 };
    let gain = if gain.is_finite() { gain.clamp(0.0, 1.5) } else { 1.0 };
    let _ = inner.commands.push(Command::SetMasterGain(gain));
    0
}

/// Atomically replaces one group's pattern events (used by the Studio tracker
/// to add/remove steps while playing).
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_set_pattern(
    handle: *mut SamplerHandle,
    group: i32,
    events: *const SamplerPatternEvent,
    count: i32,
    len_ticks: u32,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    if !(0..4).contains(&group) || count < 0 || count > MAX_PATTERN_EVENTS {
        return -1;
    }
    if count > 0 && events.is_null() {
        return -1;
    }
    let Ok(mut inner) = h.inner.lock() else { return -1 };
    let mut parsed: Vec<NoteEvent> = Vec::with_capacity(count as usize);
    for i in 0..count as usize {
        let raw = unsafe { *events.add(i) };
        if raw.pad >= 12 {
            return set_error(&mut inner, "pattern event pad out of range");
        }
        parsed.push(NoteEvent {
            tick: raw.tick,
            duration_ticks: raw.duration_ticks,
            pad: raw.pad as u8,
            velocity: raw.velocity.clamp(1, 127) as u8,
        });
    }
    parsed.sort_by_key(|e| e.tick);
    let len_ticks = len_ticks.max(1);
    let cmd = Command::ReplacePattern {
        group: group as u8,
        events: parsed.into(),
        len_ticks,
    };
    if inner.commands.push(cmd).is_err() {
        inner.shared.dropped_events.fetch_add(1, Ordering::Relaxed);
        return -2;
    }
    0
}

/// Assigns a factory/user sample id to a pad while the engine is running.
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_assign_pad(
    handle: *mut SamplerHandle,
    group: i32,
    pad: i32,
    sample_id: i32,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    if !(0..4).contains(&group) || !(0..12).contains(&pad) || sample_id <= 0 {
        return -1;
    }
    let Ok(inner) = h.inner.lock() else { return -1 };
    let cmd = Command::AssignPad {
        group: group as u8,
        pad: pad as u8,
        sample_id: sample_id as u32,
    };
    if inner.commands.push(cmd).is_err() {
        inner.shared.dropped_events.fetch_add(1, Ordering::Relaxed);
        return -2;
    }
    0
}

/// Sets one pad parameter: 0 amp, 1 pitch, 2 pan, 3 play mode, 4 trim start,
/// 5 trim length, 6 attack, 7 release, 8 mute group, 9 midi channel, 10 root note.
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_set_pad_param(
    handle: *mut SamplerHandle,
    group: i32,
    pad: i32,
    param: i32,
    value: f32,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    if !(0..4).contains(&group) || !(0..12).contains(&pad) || !(0..=10).contains(&param) {
        return -1;
    }
    if !value.is_finite() {
        return -1;
    }
    let Ok(inner) = h.inner.lock() else { return -1 };
    let cmd = Command::SetPadParam {
        group: group as u8,
        pad: pad as u8,
        param: param as u8,
        value,
    };
    if inner.commands.push(cmd).is_err() {
        inner.shared.dropped_events.fetch_add(1, Ordering::Relaxed);
        return -2;
    }
    0
}

/// Sets the group level (faedr "level" assignment), 0..1.5.
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_set_group_gain(
    handle: *mut SamplerHandle,
    group: i32,
    gain: f32,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    if !(0..4).contains(&group) {
        return -1;
    }
    let Ok(inner) = h.inner.lock() else { return -1 };
    let gain = if gain.is_finite() { gain.clamp(0.0, 1.5) } else { 1.0 };
    let cmd = Command::SetGroupGain {
        group: group as u8,
        gain,
    };
    if inner.commands.push(cmd).is_err() {
        inner.shared.dropped_events.fetch_add(1, Ordering::Relaxed);
        return -2;
    }
    0
}

/// Enables/disables claves (chromatic keyboard) mode for a selected root pad.
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_set_claves(
    handle: *mut SamplerHandle,
    enabled: i32,
    group: i32,
    pad: i32,
    octave: i32,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    if !(0..4).contains(&group) || !(0..12).contains(&pad) {
        return -1;
    }
    let Ok(inner) = h.inner.lock() else { return -1 };
    let cmd = Command::SetClaves {
        enabled: enabled != 0,
        group: group as u8,
        pad: pad as u8,
        octave: octave.clamp(-4, 4) as i8,
    };
    if inner.commands.push(cmd).is_err() {
        inner.shared.dropped_events.fetch_add(1, Ordering::Relaxed);
        return -2;
    }
    0
}

/// Selects the claves scale: 0 12-TET, 1 major, 2 minor, 3 dorian,
/// 4 phrygian, 5 lydian, 6 mixolydian, 7 locrian, 8 major pentatonic,
/// 9 minor pentatonic.
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_set_claves_scale(
    handle: *mut SamplerHandle,
    scale: i32,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    if !(0..10).contains(&scale) {
        return -1;
    }
    let Ok(inner) = h.inner.lock() else { return -1 };
    if inner
        .commands
        .push(Command::SetClavesScale {
            scale: scale as u8,
        })
        .is_err()
    {
        inner.shared.dropped_events.fetch_add(1, Ordering::Relaxed);
        return -2;
    }
    0
}

/// Sets the 16th-note swing amount (0 = straight, 1 = maximum).
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_set_swing(
    handle: *mut SamplerHandle,
    swing: f32,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    let Ok(inner) = h.inner.lock() else { return -1 };
    let swing = if swing.is_finite() {
        swing.clamp(0.0, 1.0)
    } else {
        0.0
    };
    if inner.commands.push(Command::SetSwing(swing)).is_err() {
        inner.shared.dropped_events.fetch_add(1, Ordering::Relaxed);
        return -2;
    }
    0
}

/// Punch-in pocus: press/update slot (0..11) with pressure depth 0..1.
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_punch_down(
    handle: *mut SamplerHandle,
    slot: i32,
    depth: f32,
) -> i32 {
    punch_depth_cmd(handle, slot, depth, false)
}

/// Punch-in pocus: pressure move while the pad is held.
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_punch_move(
    handle: *mut SamplerHandle,
    slot: i32,
    depth: f32,
) -> i32 {
    punch_depth_cmd(handle, slot, depth, true)
}

unsafe fn punch_depth_cmd(
    handle: *mut SamplerHandle,
    slot: i32,
    depth: f32,
    is_move: bool,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    if !(0..12).contains(&slot) || !depth.is_finite() {
        return -1;
    }
    let depth = depth.clamp(0.0, 1.0);
    let Ok(inner) = h.inner.lock() else { return -1 };
    let cmd = if is_move {
        Command::PunchMove {
            slot: slot as u8,
            depth,
        }
    } else {
        Command::PunchDown {
            slot: slot as u8,
            depth,
        }
    };
    if inner.commands.push(cmd).is_err() {
        inner.shared.dropped_events.fetch_add(1, Ordering::Relaxed);
        return -2;
    }
    0
}

/// Punch-in pocus: release a slot (returns it to dry).
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_punch_up(handle: *mut SamplerHandle, slot: i32) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    if !(0..12).contains(&slot) {
        return -1;
    }
    let Ok(inner) = h.inner.lock() else { return -1 };
    if inner
        .commands
        .push(Command::PunchUp { slot: slot as u8 })
        .is_err()
    {
        inner.shared.dropped_events.fetch_add(1, Ordering::Relaxed);
        return -2;
    }
    0
}

/// Release all punch-in pocus slots.
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_punch_all_up(handle: *mut SamplerHandle) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    let Ok(inner) = h.inner.lock() else { return -1 };
    if inner.commands.push(Command::PunchAllUp).is_err() {
        inner.shared.dropped_events.fetch_add(1, Ordering::Relaxed);
        return -2;
    }
    0
}

/// Sets a group's send level to the chosen master pocus effect (0..1).
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_set_group_send(
    handle: *mut SamplerHandle,
    group: i32,
    send: f32,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    if !(0..4).contains(&group) || !send.is_finite() {
        return -1;
    }
    let Ok(inner) = h.inner.lock() else { return -1 };
    let cmd = Command::SetGroupSend {
        group: group as u8,
        send: send.clamp(0.0, 1.0),
    };
    if inner.commands.push(cmd).is_err() {
        inner.shared.dropped_events.fetch_add(1, Ordering::Relaxed);
        return -2;
    }
    0
}

/// Selects the master pocus effect (0 off, 1 echo, 2 reverb, 3 distortion,
/// 4 ensemble, 5 filter, 6 compressor, 7 dimension expander) and its X/Y.
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_set_master_fx(
    handle: *mut SamplerHandle,
    kind: i32,
    x: f32,
    y: f32,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    if !(0..=7).contains(&kind) || !x.is_finite() || !y.is_finite() {
        return -1;
    }
    let Ok(inner) = h.inner.lock() else { return -1 };
    let cmd = Command::SetMasterFx {
        kind: kind as u8,
        x: x.clamp(0.0, 1.0),
        y: y.clamp(0.0, 1.0),
    };
    if inner.commands.push(cmd).is_err() {
        inner.shared.dropped_events.fetch_add(1, Ordering::Relaxed);
        return -2;
    }
    0
}

/// Summa master compressor drive/speed (0..1).
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_set_master_compressor(
    handle: *mut SamplerHandle,
    drive: f32,
    speed: f32,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    if !drive.is_finite() || !speed.is_finite() {
        return -1;
    }
    let Ok(inner) = h.inner.lock() else { return -1 };
    let cmd = Command::SetMasterCompressor {
        drive: drive.clamp(0.0, 1.0),
        speed: speed.clamp(0.0, 1.0),
    };
    if inner.commands.push(cmd).is_err() {
        inner.shared.dropped_events.fetch_add(1, Ordering::Relaxed);
        return -2;
    }
    0
}

/// Bitmask of soloed groups (bit 0=A..bit 3=D; 0 = no solo).
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_set_solo_mask(
    handle: *mut SamplerHandle,
    mask: i32,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    if !(0..=15).contains(&mask) {
        return -1;
    }
    let Ok(inner) = h.inner.lock() else { return -1 };
    if inner
        .commands
        .push(Command::SetSoloMask(mask as u8))
        .is_err()
    {
        inner.shared.dropped_events.fetch_add(1, Ordering::Relaxed);
        return -2;
    }
    0
}

/// Metronome: mode 0 off, 1 rec-only, 2 always while playing; volume 0..1.
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_set_metronome(
    handle: *mut SamplerHandle,
    mode: i32,
    volume: f32,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    if !(0..=2).contains(&mode) || !volume.is_finite() {
        return -1;
    }
    let Ok(inner) = h.inner.lock() else { return -1 };
    let cmd = Command::SetMetronome {
        mode: mode as u8,
        volume: volume.clamp(0.0, 1.0),
    };
    if inner.commands.push(cmd).is_err() {
        inner.shared.dropped_events.fetch_add(1, Ordering::Relaxed);
        return -2;
    }
    0
}

/// Marks the engine as recording (used by metronome rec-only mode).
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_set_recording(
    handle: *mut SamplerHandle,
    recording: i32,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    let Ok(inner) = h.inner.lock() else { return -1 };
    if inner
        .commands
        .push(Command::SetRecording(recording != 0))
        .is_err()
    {
        inner.shared.dropped_events.fetch_add(1, Ordering::Relaxed);
        return -2;
    }
    0
}

/// Time signature numerator/denominator (e.g. 4/4, 3/4, 6/8, 5/4).
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_set_time_signature(
    handle: *mut SamplerHandle,
    num: i32,
    den: i32,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    if !(1..=12).contains(&num) || ![2, 4, 8, 16].contains(&den) {
        return -1;
    }
    let Ok(inner) = h.inner.lock() else { return -1 };
    let cmd = Command::SetTimeSignature {
        num: num as u8,
        den: den as u8,
    };
    if inner.commands.push(cmd).is_err() {
        inner.shared.dropped_events.fetch_add(1, Ordering::Relaxed);
        return -2;
    }
    0
}

/// Enables/disables the Necto capture-and-loop performance layer.
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_set_necto_loop(
    handle: *mut SamplerHandle,
    enabled: i32,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    let Ok(inner) = h.inner.lock() else { return -1 };
    if inner
        .commands
        .push(Command::SetNectoLoop(enabled != 0))
        .is_err()
    {
        inner.shared.dropped_events.fetch_add(1, Ordering::Relaxed);
        return -2;
    }
    0
}

/// Sets the fader assignment (0..11) and normalized value (0..1) for a group.
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_set_fader(
    handle: *mut SamplerHandle,
    group: i32,
    assign: i32,
    value: f32,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    if !(0..4).contains(&group) || !(0..12).contains(&assign) || !value.is_finite() {
        return -1;
    }
    let Ok(inner) = h.inner.lock() else { return -1 };
    let cmd = Command::SetFader {
        group: group as u8,
        assign: assign as u8,
        value: value.clamp(0.0, 1.0),
    };
    if inner.commands.push(cmd).is_err() {
        inner.shared.dropped_events.fetch_add(1, Ordering::Relaxed);
        return -2;
    }
    0
}

#[no_mangle]
pub unsafe extern "C" fn sampler_engine_clear_fader_automation(
    handle: *mut SamplerHandle,
    group: i32,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    if !(0..4).contains(&group) {
        return -1;
    }
    let Ok(inner) = h.inner.lock() else { return -1 };
    if inner
        .commands
        .push(Command::ClearFaderAutomation(group as u8))
        .is_err()
    {
        inner.shared.dropped_events.fetch_add(1, Ordering::Relaxed);
        return -2;
    }
    0
}

/// Imports a WAV file into a user sample slot (id 221..=720, 500 slots, 32 MB
/// total) and optionally assigns it to a pad. Returns 0 on success.
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_import_wav(
    handle: *mut SamplerHandle,
    path: *const c_char,
    id: i32,
    group: i32,
    pad: i32,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    if path.is_null() || !(221..=720).contains(&id) {
        return -1;
    }
    if !(0..4).contains(&group) || !(0..12).contains(&pad) {
        return -1;
    }
    let Ok(path_str) = CStr::from_ptr(path).to_str() else { return -1 };
    let buffer = match sampler_assets::decode_wav(Path::new(path_str)) {
        Ok(b) => b,
        Err(e) => {
            if let Ok(mut inner) = h.inner.lock() {
                return set_error(&mut inner, format!("decode WAV failed: {e}"));
            }
            return -1;
        }
    };
    let bytes = buffer.data.len() * 4;
    let Ok(mut inner) = h.inner.lock() else { return -1 };
    let id_u = id as u32;
    if !inner.user_buffers.contains_key(&id_u) {
        if inner.user_buffers.len() >= 500 || inner.user_bytes + bytes > 32 * 1024 * 1024 {
            return set_error(&mut inner, "user sample memory full (500 slots / 32 MB)");
        }
        inner.user_bytes += bytes;
    }
    let arc = Arc::new(buffer);
    inner.user_buffers.insert(id_u, arc.clone());
    if inner
        .commands
        .push(Command::RegisterUserSample { id: id_u, buffer: arc })
        .is_err()
    {
        return -2;
    }
    if inner
        .commands
        .push(Command::AssignPad {
            group: group as u8,
            pad: pad as u8,
            sample_id: id_u,
        })
        .is_err()
    {
        return -2;
    }
    0
}

/// Exports a factory or user sample to a 16-bit WAV file.
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_export_wav(
    handle: *mut SamplerHandle,
    id: i32,
    path: *const c_char,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    if path.is_null() || id <= 0 {
        return -1;
    }
    let Ok(path_str) = CStr::from_ptr(path).to_str() else { return -1 };
    let Ok(inner) = h.inner.lock() else { return -1 };
    let buffer = if let Some(b) = inner.user_buffers.get(&(id as u32)) {
        Some(b.as_ref().clone())
    } else if let Some(bank) = &inner.bank {
        bank.index_of(id as u32)
            .map(|i| bank.samples[i].buffer.clone())
    } else {
        None
    };
    let Some(buffer) = buffer else { return -1 };
    match sampler_assets::write_wav_i16(Path::new(path_str), buffer.sample_rate, buffer.channels, &buffer.data) {
        Ok(_) => 0,
        Err(_) => -1,
    }
}

/// Auto-chops a WAV by detected energy transients, registers slices as user
/// samples and assigns them to consecutive pads. Returns number assigned.
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_chop_wav(
    handle: *mut SamplerHandle,
    path: *const c_char,
    group: i32,
    start_pad: i32,
    slices: i32,
    base_id: i32,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    if path.is_null() || !(1..=12).contains(&slices) || !(0..4).contains(&group) || !(0..12).contains(&start_pad) {
        return -1;
    }
    let Ok(path_str) = CStr::from_ptr(path).to_str() else { return -1 };
    let buffer = match sampler_assets::decode_wav(Path::new(path_str)) {
        Ok(b) => b,
        Err(_) => return -1,
    };
    if buffer.frames < slices as usize {
        return -1;
    }
    // Transient detection: energy per 256-frame window, onset = energy jump.
    let ch = buffer.channels.max(1) as usize;
    let win = 256usize;
    let mut energies: Vec<f32> = Vec::new();
    let mut f = 0usize;
    while f < buffer.frames {
        let end = (f + win).min(buffer.frames);
        let mut e = 0.0f32;
        for fr in f..end {
            let idx = fr * ch;
            let mut s = 0.0f32;
            for c in 0..ch {
                let v = buffer.data[idx + c];
                s += v * v;
            }
            e += s;
        }
        energies.push(e / (end - f).max(1) as f32);
        f = end;
    }
    let min_gap = (buffer.frames / (slices as usize * 2)).max(win * 2);
    let mut onsets: Vec<(f32, usize)> = Vec::new();
    for i in 2..energies.len() {
        let e = energies[i];
        let rise = e - energies[i - 1];
        if e > 1e-5 && rise > 0.0 && e >= energies[i - 2] {
            let frame = i * win;
            if frame > win * 2 && frame + win < buffer.frames {
                onsets.push((rise, frame));
            }
        }
    }
    onsets.sort_by(|a, b| b.0.partial_cmp(&a.0).unwrap_or(std::cmp::Ordering::Equal));
    let mut points: Vec<usize> = vec![0];
    for (_, frame) in onsets {
        if points.len() >= slices as usize {
            break;
        }
        if points.iter().all(|p| frame.abs_diff(*p) >= min_gap) {
            points.push(frame);
        }
    }
    for k in 1..slices as usize {
        if points.len() >= slices as usize {
            break;
        }
        let frame = buffer.frames * k / slices as usize;
        if points.iter().all(|p| frame.abs_diff(*p) >= win * 2) {
            points.push(frame);
        }
    }
    points.sort_unstable();
    points.truncate(slices as usize);
    while points.len() < slices as usize {
        let k = points.len();
        points.push(buffer.frames * k / slices as usize);
    }
    points.sort_unstable();
    points.dedup();
    while points.len() < slices as usize + 1 {
        points.push(buffer.frames);
    }
    let Ok(mut inner) = h.inner.lock() else { return -1 };
    let mut assigned = 0;
    for s in 0..slices as usize {
        let id = base_id + s as i32;
        if !(221..=720).contains(&id) || points[s + 1] <= points[s] {
            break;
        }
        let start = points[s];
        let end = points[s + 1].min(buffer.frames);
        let data = buffer.data[start * ch..end * ch].to_vec();
        let part = SampleBuffer::from_interleaved(buffer.sample_rate, buffer.channels, data);
        let bytes = part.data.len() * 4;
        let id_u = id as u32;
        if !inner.user_buffers.contains_key(&id_u) {
            if inner.user_buffers.len() >= 500 || inner.user_bytes + bytes > 32 * 1024 * 1024 {
                break;
            }
            inner.user_bytes += bytes;
        }
        let arc = Arc::new(part);
        inner.user_buffers.insert(id_u, arc.clone());
        let _ = inner.commands.push(Command::RegisterUserSample { id: id_u, buffer: arc });
        let pad = start_pad + s as i32;
        if pad < 12 {
            let _ = inner.commands.push(Command::AssignPad { group: group as u8, pad: pad as u8, sample_id: id_u });
            assigned += 1;
        }
    }
    assigned
}

/// Live-chop: splits a WAV at a chosen position fraction (0..1) into two
/// samples and assigns them to start_pad and start_pad+1.
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_chop_wav_at(
    handle: *mut SamplerHandle,
    path: *const c_char,
    group: i32,
    start_pad: i32,
    base_id: i32,
    fraction: f32,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    if path.is_null() || !(0..4).contains(&group) || !(0..12).contains(&start_pad) || !fraction.is_finite() {
        return -1;
    }
    let Ok(path_str) = CStr::from_ptr(path).to_str() else { return -1 };
    let buffer = match sampler_assets::decode_wav(Path::new(path_str)) {
        Ok(b) => b,
        Err(_) => return -1,
    };
    if buffer.frames < 4 {
        return -1;
    }
    let ch = buffer.channels.max(1) as usize;
    let cut = ((buffer.frames as f32 * fraction.clamp(0.02, 0.98)) as usize).clamp(1, buffer.frames - 1);
    let Ok(mut inner) = h.inner.lock() else { return -1 };
    let mut assigned = 0;
    for (i, (s, e)) in [(0usize, cut), (cut, buffer.frames)].iter().enumerate() {
        let id = base_id + i as i32;
        if !(221..=720).contains(&id) {
            break;
        }
        let data = buffer.data[s * ch..e * ch].to_vec();
        let part = SampleBuffer::from_interleaved(buffer.sample_rate, buffer.channels, data);
        let bytes = part.data.len() * 4;
        let id_u = id as u32;
        if !inner.user_buffers.contains_key(&id_u) {
            if inner.user_buffers.len() >= 500 || inner.user_bytes + bytes > 32 * 1024 * 1024 {
                break;
            }
            inner.user_bytes += bytes;
        }
        let arc = Arc::new(part);
        inner.user_buffers.insert(id_u, arc.clone());
        let _ = inner.commands.push(Command::RegisterUserSample { id: id_u, buffer: arc });
        let pad = start_pad + i as i32;
        if pad < 12 {
            let _ = inner.commands.push(Command::AssignPad { group: group as u8, pad: pad as u8, sample_id: id_u });
            assigned += 1;
        }
    }
    assigned
}

/// Time-stretch (varispeed substitute): mode 0 off, 1 BPM (value = rate
/// 0.25..4), 2 BAR (value = bars 0.25..8 matched to current tempo).
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_set_pad_stretch(
    handle: *mut SamplerHandle,
    group: i32,
    pad: i32,
    mode: i32,
    value: f32,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    if !(0..4).contains(&group) || !(0..12).contains(&pad) || !(0..=2).contains(&mode) || !value.is_finite() {
        return -1;
    }
    let Ok(inner) = h.inner.lock() else { return -1 };
    if inner.commands.push(Command::SetPadStretch {
        group: group as u8,
        pad: pad as u8,
        mode: mode as u8,
        value,
    }).is_err() {
        return -2;
    }
    0
}

/// `action`: 0 = stop, 1 = play, 2 = toggle.
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_transport(
    handle: *mut SamplerHandle,
    action: i32,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    let Ok(inner) = h.inner.lock() else { return -1 };
    let cmd = match action {
        0 => Command::Stop,
        1 => Command::Play,
        _ => Command::TogglePlay,
    };
    let _ = inner.commands.push(cmd);
    0
}

#[no_mangle]
pub unsafe extern "C" fn sampler_engine_read_telemetry(
    handle: *mut SamplerHandle,
    out: *mut SamplerTelemetry,
) -> i32 {
    if out.is_null() {
        return -1;
    }
    let Some(h) = handle_ref(handle) else { return -1 };
    let Ok(inner) = h.inner.lock() else { return -1 };
    let t = inner.shared.read();
    let c = SamplerTelemetry {
        magic: TELEMETRY_MAGIC,
        version: FFI_VERSION,
        transport_state: t.transport_state,
        active_group: t.active_group as u32,
        active_voices: t.active_voices,
        tempo_centi_bpm: t.tempo_centi_bpm,
        playhead_tick: t.playhead_tick,
        bar: t.bar,
        beat: t.beat,
        step: t.step,
        peak_left: t.peak_left,
        peak_right: t.peak_right,
        pad_led_masks: t.pad_led_masks,
        dropped_events: t.dropped_events,
        sample_count: t.sample_count,
        midi_input_connected: inner.midi.input_connected() as u32,
        midi_output_connected: inner.midi.output_connected() as u32,
        audio_running: inner.audio.is_some() as u32,
        reserved: 0,
    };
    unsafe {
        *out = c;
    }
    0
}

#[no_mangle]
pub unsafe extern "C" fn sampler_engine_midi_status_json(
    handle: *mut SamplerHandle,
) -> *mut c_char {
    let Some(h) = handle_ref(handle) else {
        return c_string("{\"inputs\":[],\"outputs\":[],\"connected_input\":null,\"connected_output\":null}");
    };
    let Ok(inner) = h.inner.lock() else {
        return c_string("{}");
    };
    match serde_json::to_string(&inner.midi.status()) {
        Ok(json) => c_string(&json),
        Err(_) => c_string("{}"),
    }
}

#[no_mangle]
pub unsafe extern "C" fn sampler_engine_midi_connect_input(
    handle: *mut SamplerHandle,
    port_index: i32,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    let Ok(mut inner) = h.inner.lock() else { return -1 };
    if port_index < 0 {
        return -1;
    }
    let commands = inner.commands.clone();
    let shared = inner.shared.clone();
    let filter = inner.channel_filter.clone();
    let callback = move |bytes: &[u8]| {
        let f = filter.load(Ordering::Relaxed);
        let channel_filter = if (0..16).contains(&f) { Some(f as u8) } else { None };
        match route_message(bytes, channel_filter) {
            Some(MidiAction::PadDown { pad, velocity, .. }) => {
                let group = shared.active_group.load(Ordering::Relaxed);
                let _ = commands.push(Command::PadDown { group, pad, velocity });
            }
            Some(MidiAction::PadUp { pad, .. }) => {
                let group = shared.active_group.load(Ordering::Relaxed);
                let _ = commands.push(Command::PadUp { group, pad });
            }
            Some(MidiAction::Start) | Some(MidiAction::Continue) => {
                let _ = commands.push(Command::Play);
            }
            Some(MidiAction::Stop) => {
                let _ = commands.push(Command::Stop);
            }
            _ => {}
        }
    };
    match inner.midi.connect_input(port_index as usize, callback) {
        Ok(_) => {
            inner.last_error = None;
            0
        }
        Err(e) => set_error(&mut inner, format!("{e:#}")),
    }
}

#[no_mangle]
pub unsafe extern "C" fn sampler_engine_midi_connect_output(
    handle: *mut SamplerHandle,
    port_index: i32,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    let Ok(mut inner) = h.inner.lock() else { return -1 };
    if port_index < 0 {
        return -1;
    }
    match inner.midi.connect_output(port_index as usize) {
        Ok(_) => {
            inner.last_error = None;
            0
        }
        Err(e) => set_error(&mut inner, format!("{e:#}")),
    }
}

#[no_mangle]
pub unsafe extern "C" fn sampler_engine_midi_disconnect_all(handle: *mut SamplerHandle) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    let Ok(mut inner) = h.inner.lock() else { return -1 };
    inner.midi.disconnect_all();
    0
}

#[no_mangle]
pub unsafe extern "C" fn sampler_engine_midi_disconnect_input(handle: *mut SamplerHandle) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    let Ok(mut inner) = h.inner.lock() else { return -1 };
    inner.midi.disconnect_input();
    0
}

#[no_mangle]
pub unsafe extern "C" fn sampler_engine_midi_disconnect_output(handle: *mut SamplerHandle) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    let Ok(mut inner) = h.inner.lock() else { return -1 };
    inner.midi.disconnect_output();
    0
}

/// `channel`: -1 = all channels, 0..15 = 0-based MIDI channel.
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_midi_set_channel_filter(
    handle: *mut SamplerHandle,
    channel: i32,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    let Ok(inner) = h.inner.lock() else { return -1 };
    let value = if (0..16).contains(&channel) { channel } else { -1 };
    inner.channel_filter.store(value, Ordering::Relaxed);
    0
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::path::Path;
    use sampler_model::midi_note_to_pad;

    #[test]
    fn telemetry_struct_layout_is_stable() {
        assert_eq!(std::mem::size_of::<SamplerTelemetry>(), 88);
    }

    #[test]
    fn kit_ids_are_found_in_raw_manifest_if_present() {
        // This guards against typos in STARTER_KIT; uses the real pack when built.
        let pack_dir = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../../content/factory_pack");
        if !pack_dir.join("manifest.json").is_file() {
            return;
        }
        let bank = SampleBank::load_dir(&pack_dir).unwrap();
        for &(_, _, id) in STARTER_KIT {
            assert!(bank.index_of(id).is_some(), "missing starter sample id {id}");
        }
    }

    #[test]
    fn midi_note_helpers_map_expected_pad() {
        assert_eq!(midi_note_to_pad(MIDI_PAD_BASE_NOTE + 3), 3);
    }

    #[test]
    fn punch_ffi_accepts_valid_slots_and_rejects_invalid() {
        unsafe {
            assert_eq!(sampler_engine_punch_down(std::ptr::null_mut(), 0, 0.5), -1);
            let h = sampler_engine_create();
            assert!(!h.is_null());
            assert_eq!(sampler_engine_punch_down(h, -1, 0.5), -1);
            assert_eq!(sampler_engine_punch_down(h, 12, 0.5), -1);
            assert_eq!(sampler_engine_punch_move(h, 0, f32::NAN), -1);
            assert_eq!(sampler_engine_punch_up(h, 12), -1);
            assert_eq!(sampler_engine_punch_down(h, 0, 0.8), 0);
            assert_eq!(sampler_engine_punch_move(h, 0, 0.5), 0);
            assert_eq!(sampler_engine_punch_up(h, 0), 0);
            assert_eq!(sampler_engine_punch_all_up(h), 0);
            assert_eq!(sampler_engine_set_group_send(h, 0, 0.5), 0);
            assert_eq!(sampler_engine_set_group_send(h, 4, 0.5), -1);
            assert_eq!(sampler_engine_set_master_fx(h, 8, 0.5, 0.5), -1);
            assert_eq!(sampler_engine_set_master_fx(h, 1, f32::NAN, 0.5), -1);
            assert_eq!(sampler_engine_set_master_fx(h, 1, 0.6, 0.4), 0);
            assert_eq!(sampler_engine_set_master_compressor(h, 0.5, 0.5), 0);
            assert_eq!(sampler_engine_set_solo_mask(h, 4), 0);
            assert_eq!(sampler_engine_set_solo_mask(h, 16), -1);
            assert_eq!(sampler_engine_set_metronome(h, 1, 0.5), 0);
            assert_eq!(sampler_engine_set_metronome(h, 3, 0.5), -1);
            assert_eq!(sampler_engine_set_recording(h, 1), 0);
            assert_eq!(sampler_engine_set_time_signature(h, 3, 4), 0);
            assert_eq!(sampler_engine_set_time_signature(h, 0, 4), -1);
            assert_eq!(sampler_engine_set_necto_loop(h, 1), 0);
            assert_eq!(sampler_engine_set_fader(h, 0, 3, 0.5), 0);
            assert_eq!(sampler_engine_set_fader(h, 0, 12, 0.5), -1);
            assert_eq!(sampler_engine_clear_fader_automation(h, 0), 0);
            assert_eq!(sampler_engine_set_pad_stretch(h, 0, 0, 2, 1.0), 0);
            assert_eq!(sampler_engine_set_pad_stretch(h, 0, 0, 3, 1.0), -1);
            sampler_engine_destroy(h);
        }
    }
}
