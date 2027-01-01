//! C ABI façade for Flutter (dart:ffi) and other hosts.

use std::collections::HashMap;
use std::ffi::{c_char, CStr, CString};
use std::path::Path;
#[cfg(target_os = "macos")]
use std::process::Command as ProcessCommand;
use std::sync::atomic::{AtomicI32, Ordering};
use std::sync::{Arc, Mutex};
use std::time::Instant;

use crossbeam_queue::ArrayQueue;
use sampler_assets::SampleBank;
use sampler_engine::{command_queue, Command, Engine, SharedState};
use sampler_host::{AudioHost, InputCapture};
use sampler_midi::{route_message, MidiAction, MidiService};
use sampler_dsp::SampleBuffer;
use sampler_model::{NoteEvent, PadPatch, Pattern};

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
    input_capture: Option<InputCapture>,
    capture_gain: f32,
    midi_clock_mode: Arc<AtomicI32>,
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

/// Decodes WAV directly and converts other common formats through macOS
/// afconvert when available.
fn decode_audio_file(path: &Path) -> Result<SampleBuffer, String> {
    let ext = path
        .extension()
        .and_then(|e| e.to_str())
        .unwrap_or("")
        .to_ascii_lowercase();
    if ext.is_empty() || ext == "wav" {
        return sampler_assets::decode_wav(path)
            .map_err(|e| format!("decode WAV failed: {e}"));
    }
    #[cfg(target_os = "macos")]
    {
        let stamp = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .map(|d| d.as_millis())
            .unwrap_or(0);
        let tmp = std::env::temp_dir().join(format!(
            "medieval_convert_{}_{}.wav",
            std::process::id(),
            stamp
        ));
        let output = ProcessCommand::new("/usr/bin/afconvert")
            .args(["-f", "WAVE", "-d", "LEI16"])
            .arg(path)
            .arg(&tmp)
            .output()
            .map_err(|e| format!("convert {ext} failed: {e}"))?;
        if !output.status.success() {
            let _ = std::fs::remove_file(&tmp);
            return Err(format!("convert {ext} failed: unsupported or unreadable file"));
        }
        let res = sampler_assets::decode_wav(&tmp)
            .map_err(|e| format!("decode converted audio failed: {e}"));
        let _ = std::fs::remove_file(&tmp);
        res
    }
    #[cfg(not(target_os = "macos"))]
    {
        Err(format!("unsupported audio format: .{ext}"))
    }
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
        input_capture: None,
        capture_gain: 1.0,
        midi_clock_mode: Arc::new(AtomicI32::new(0)),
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

/// Pauses audio rendering while keeping the engine alive (all runtime state
/// such as pads, patterns, tempo and effects is preserved).
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_pause_audio(handle: *mut SamplerHandle) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    let mut inner = match h.inner.lock() {
        Ok(g) => g,
        Err(_) => return -1,
    };
    let result = inner.audio.as_mut().map(|host| host.pause());
    match result {
        None => 0,
        Some(Ok(())) => {
            inner.last_error = None;
            0
        }
        Some(Err(e)) => set_error(&mut inner, format!("pause audio failed: {e:#}")),
    }
}

/// Resumes audio rendering on the existing stream after a pause, backgrounding
/// or iOS AVAudioSession interruption. Returns 0 on success.
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_resume_audio(handle: *mut SamplerHandle) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    let mut inner = match h.inner.lock() {
        Ok(g) => g,
        Err(_) => return -1,
    };
    let result = inner.audio.as_mut().map(|host| host.resume());
    match result {
        None => set_error(&mut inner, "audio host is not running"),
        Some(Ok(())) => {
            inner.last_error = None;
            0
        }
        Some(Err(e)) => set_error(&mut inner, format!("resume audio failed: {e:#}")),
    }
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
    let Ok(inner) = h.inner.lock() else { return -1 };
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
    // Outgoing MIDI notes are emitted by the engine (channel/root per pad)
    // and pumped to the MIDI output by sampler_engine_midi_pump.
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
    let buffer = match decode_audio_file(Path::new(path_str)) {
        Ok(b) => b,
        Err(e) => {
            if let Ok(mut inner) = h.inner.lock() {
                return set_error(&mut inner, e);
            }
            return -1;
        }
    };
    let bytes = buffer.data.len() * 4;
    let Ok(mut inner) = h.inner.lock() else { return -1 };
    let id_u = id as u32;
    let old_bytes = inner
        .user_buffers
        .get(&id_u)
        .map(|b| b.data.len() * 4)
        .unwrap_or(0);
    let new_count = inner.user_buffers.len() + if old_bytes == 0 { 1 } else { 0 };
    if new_count > 500 || inner.user_bytes - old_bytes + bytes > 32 * 1024 * 1024 {
        return set_error(&mut inner, "user sample memory full (500 slots / 32 MB)");
    }
    inner.user_bytes = inner.user_bytes - old_bytes + bytes;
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
    let buffer = match decode_audio_file(Path::new(path_str)) {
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
    let buffer = match decode_audio_file(Path::new(path_str)) {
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
    let clock_mode = inner.midi_clock_mode.clone();
    let clock_state: Arc<Mutex<(Option<Instant>, f64, u32)>> =
        Arc::new(Mutex::new((None, 0.0, 0)));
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
            Some(MidiAction::ControlChange { controller, value, .. }) => match controller {
                7 => {
                    let gain = value as f32 / 127.0 * 1.5;
                    let _ = commands.push(Command::SetMasterGain(gain));
                }
                74 => {
                    let _ = commands.push(Command::SetMasterFxX(value as f32 / 127.0));
                }
                71 => {
                    let _ = commands.push(Command::SetMasterFxY(value as f32 / 127.0));
                }
                120 | 123 => {
                    let _ = commands.push(Command::AllNotesOff);
                }
                _ => {}
            },
            Some(MidiAction::PitchBend { value, .. }) => {
                let semis = (value as f32 - 8192.0) / 8192.0 * 2.0;
                let _ = commands.push(Command::SetPitchBend(semis));
            }
            Some(MidiAction::ProgramChange { program, .. }) => {
                let _ = commands.push(Command::SetMasterFxKind(program % 8));
            }
            Some(MidiAction::Clock) => {
                if clock_mode.load(Ordering::Relaxed) == 1 {
                    let mut st = clock_state.lock().unwrap_or_else(|e| e.into_inner());
                    let now = Instant::now();
                    if let Some(last) = st.0 {
                        let dt = now.duration_since(last).as_secs_f64();
                        if (0.002..0.5).contains(&dt) {
                            st.1 += dt;
                            st.2 += 1;
                        }
                        if st.2 >= 24 {
                            let avg = st.1 / st.2 as f64;
                            if avg > 0.0 {
                                let bpm = (60.0 / (avg * 24.0)).clamp(40.0, 399.0) as f32;
                                let _ = commands.push(Command::SetTempo(bpm));
                            }
                            st.1 = 0.0;
                            st.2 = 0;
                        }
                    }
                    st.0 = Some(now);
                }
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
            inner.shared.midi_out_enabled.store(true, Ordering::Relaxed);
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
    inner.shared.midi_out_enabled.store(false, Ordering::Relaxed);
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
    inner.shared.midi_out_enabled.store(false, Ordering::Relaxed);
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


/// Starts capturing the master mix (and optional 4 group stems).
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_start_bounce(
    handle: *mut SamplerHandle,
    stems: i32,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    let Ok(inner) = h.inner.lock() else { return -1 };
    let Ok(mut b) = inner.shared.bounce.lock() else { return -1 };
    b.clear(stems != 0);
    inner.shared.bounce_enabled.store(true, Ordering::Relaxed);
    0
}

/// Stops bounce capture; captured data stays available for saving.
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_stop_bounce(handle: *mut SamplerHandle) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    let Ok(inner) = h.inner.lock() else { return -1 };
    inner.shared.bounce_enabled.store(false, Ordering::Relaxed);
    0
}

/// Saves the captured bounce mix to a 16-bit WAV and, when stems were
/// captured and stem_dir is provided, four group stems.
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_save_bounce(
    handle: *mut SamplerHandle,
    mix_path: *const c_char,
    stem_dir: *const c_char,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    if mix_path.is_null() {
        return -1;
    }
    let Ok(mix_str) = CStr::from_ptr(mix_path).to_str() else { return -1 };
    let stem_str = if stem_dir.is_null() {
        String::new()
    } else {
        CStr::from_ptr(stem_dir).to_str().unwrap_or("").to_string()
    };
    let Ok(inner) = h.inner.lock() else { return -1 };
    inner.shared.bounce_enabled.store(false, Ordering::Relaxed);
    let Ok(b) = inner.shared.bounce.lock() else { return -1 };
    let sr = if b.sample_rate > 0 { b.sample_rate } else { 48_000 };
    let mix = b.mix.clone();
    let stems_enabled = b.stems_enabled;
    let stems: Vec<Vec<f32>> = if stems_enabled {
        b.stems.iter().cloned().collect()
    } else {
        Vec::new()
    };
    drop(b);
    drop(inner);
    if mix.is_empty() {
        return -1;
    }
    if sampler_assets::write_wav_i16(Path::new(mix_str), sr, 2, &mix).is_err() {
        return -1;
    }
    if stems_enabled && !stem_str.is_empty() {
        let dir = Path::new(&stem_str);
        let _ = std::fs::create_dir_all(dir);
        for (i, stem) in stems.iter().enumerate() {
            if stem.is_empty() {
                continue;
            }
            let name = format!("stem_{}.wav", ["A", "B", "C", "D"][i.min(3)]);
            let _ = sampler_assets::write_wav_i16(&dir.join(name), sr, 2, stem);
        }
    }
    0
}

/// Starts capturing audio input (0 = LR, 1 = L, 2 = R, 3 = C) with gain.
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_capture_start(
    handle: *mut SamplerHandle,
    source: i32,
    gain: f32,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    if !(0..=3).contains(&source) || !gain.is_finite() || !(0.0..=4.0).contains(&gain) {
        return -1;
    }
    let Ok(mut inner) = h.inner.lock() else { return -1 };
    inner.input_capture = None;
    let error_slot = inner.audio_error.clone();
    match InputCapture::start(source as u8, move |msg| {
        if let Ok(mut slot) = error_slot.lock() {
            *slot = Some(msg);
        }
    }) {
        Ok(cap) => {
            inner.input_capture = Some(cap);
            inner.capture_gain = gain;
            inner.last_error = None;
            0
        }
        Err(e) => set_error(&mut inner, format!("input capture failed: {e}")),
    }
}

/// Stops capture and stores the recorded audio as a user sample assigned to
/// the given pad. Pass sample_id 0 to use the next free slot (221..=720).
/// Returns the assigned slot id, or a negative value on failure.
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_capture_stop(
    handle: *mut SamplerHandle,
    group: i32,
    pad: i32,
    sample_id: i32,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    if !(0..4).contains(&group) || !(0..12).contains(&pad) {
        return -1;
    }
    let cap = {
        let Ok(mut inner) = h.inner.lock() else { return -1 };
        match inner.input_capture.take() {
            Some(c) => c,
            None => return -1,
        }
    };
    let gain = {
        let Ok(inner) = h.inner.lock() else { return -1 };
        inner.capture_gain
    };
    let (mut data, sr, ch) = cap.sink.take();
    drop(cap);
    if data.is_empty() {
        return -1;
    }
    for v in &mut data {
        *v = (*v * gain).clamp(-1.0, 1.0);
    }
    let Ok(mut inner) = h.inner.lock() else { return -1 };
    let id = if (221..=720).contains(&sample_id) {
        sample_id as u32
    } else {
        let mut found = None;
        for candidate in 221..=720u32 {
            if !inner.user_buffers.contains_key(&candidate) {
                found = Some(candidate);
                break;
            }
        }
        match found {
            Some(v) => v,
            None => return set_error(&mut inner, "user sample slots full (500)"),
        }
    };
    let buffer = SampleBuffer::from_interleaved(sr, ch.max(1) as u16, data);
    let bytes = buffer.data.len() * 4;
    let old_bytes = inner
        .user_buffers
        .get(&id)
        .map(|b| b.data.len() * 4)
        .unwrap_or(0);
    let new_count = inner.user_buffers.len() + if old_bytes == 0 { 1 } else { 0 };
    if new_count > 500 || inner.user_bytes - old_bytes + bytes > 32 * 1024 * 1024 {
        return set_error(&mut inner, "user sample memory full (500 slots / 32 MB)");
    }
    inner.user_bytes = inner.user_bytes - old_bytes + bytes;
    let arc = Arc::new(buffer);
    inner.user_buffers.insert(id, arc.clone());
    let _ = inner.commands.push(Command::RegisterUserSample { id, buffer: arc });
    let _ = inner.commands.push(Command::AssignPad {
        group: group as u8,
        pad: pad as u8,
        sample_id: id,
    });
    inner.last_error = None;
    id as i32
}

/// MIDI clock mode: 0 off, 1 follow incoming clock, 2 send clock/transport out.
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_set_midi_clock_mode(
    handle: *mut SamplerHandle,
    mode: i32,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    if !(0..=2).contains(&mode) {
        return -1;
    }
    let Ok(inner) = h.inner.lock() else { return -1 };
    inner.midi_clock_mode.store(mode, Ordering::Relaxed);
    0
}

#[no_mangle]
pub unsafe extern "C" fn sampler_engine_midi_send_clock(handle: *mut SamplerHandle) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    let Ok(mut inner) = h.inner.lock() else { return -1 };
    if inner.midi.send_raw(&[0xF8]).is_ok() { 0 } else { -1 }
}

/// 0 = start (0xFA), 1 = stop (0xFC), 2 = continue (0xFB).
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_midi_send_transport(
    handle: *mut SamplerHandle,
    kind: i32,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    let bytes: [u8; 1] = match kind {
        0 => [0xFA],
        1 => [0xFC],
        2 => [0xFB],
        _ => return -1,
    };
    let Ok(mut inner) = h.inner.lock() else { return -1 };
    if inner.midi.send_raw(&bytes).is_ok() { 0 } else { -1 }
}

/// Sets the Necto loop capture length in seconds (0.5..8.0, default 2 s).
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_set_necto_length(
    handle: *mut SamplerHandle,
    seconds: f32,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    if !seconds.is_finite() || !(0.5..=8.0).contains(&seconds) {
        return -1;
    }
    let Ok(inner) = h.inner.lock() else { return -1 };
    if inner
        .commands
        .push(Command::SetNectoLength(seconds))
        .is_err()
    {
        return -2;
    }
    0
}

/// Writes all imported/recorded user samples to a directory as WAV files.
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_save_user_bank(
    handle: *mut SamplerHandle,
    dir_path: *const c_char,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    if dir_path.is_null() { return -1; }
    let Ok(dir_str) = CStr::from_ptr(dir_path).to_str() else { return -1 };
    let dir = Path::new(dir_str);
    if std::fs::create_dir_all(dir).is_err() { return -1; }
    let Ok(inner) = h.inner.lock() else { return -1 };
    let mut count = 0;
    for (id, buf) in inner.user_buffers.iter() {
        let path = dir.join(format!("user_{id}.wav"));
        if sampler_assets::write_wav_i16(&path, buf.sample_rate, buf.channels, &buf.data).is_ok() {
            count += 1;
        }
    }
    count
}

/// Loads user_<id>.wav files from a directory back into the user bank.
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_load_user_bank(
    handle: *mut SamplerHandle,
    dir_path: *const c_char,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    if dir_path.is_null() { return -1; }
    let Ok(dir_str) = CStr::from_ptr(dir_path).to_str() else { return -1 };
    let dir = Path::new(dir_str);
    let Ok(entries) = std::fs::read_dir(dir) else { return 0 };
    let mut paths: Vec<_> = entries
        .filter_map(|e| e.ok().map(|e| e.path()))
        .filter(|p| {
            p.file_name()
                .and_then(|n| n.to_str())
                .map(|n| n.starts_with("user_") && n.ends_with(".wav"))
                .unwrap_or(false)
        })
        .collect();
    paths.sort();
    let Ok(mut inner) = h.inner.lock() else { return -1 };
    let mut loaded = 0;
    for path in paths {
        let Some(name) = path.file_name().and_then(|n| n.to_str()) else { continue };
        let Some(id) = name
            .trim_start_matches("user_")
            .trim_end_matches(".wav")
            .parse::<u32>()
            .ok()
        else { continue };
        if !(221..=720).contains(&id) { continue; }
        let Ok(buffer) = decode_audio_file(&path) else { continue };
        let bytes = buffer.data.len() * 4;
        let old_bytes = inner.user_buffers.get(&id).map(|b| b.data.len() * 4).unwrap_or(0);
        let new_count = inner.user_buffers.len() + if old_bytes == 0 { 1 } else { 0 };
        if new_count > 500 || inner.user_bytes - old_bytes + bytes > 32 * 1024 * 1024 {
            continue;
        }
        inner.user_bytes = inner.user_bytes - old_bytes + bytes;
        let arc = Arc::new(buffer);
        inner.user_buffers.insert(id, arc.clone());
        let _ = inner.commands.push(Command::RegisterUserSample { id, buffer: arc });
        loaded += 1;
    }
    loaded
}

/// Drains engine-generated MIDI OUT events to the connected output.
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_midi_pump(handle: *mut SamplerHandle) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    let Ok(mut inner) = h.inner.lock() else { return -1 };
    let messages: Vec<[u8; 3]> = match inner.shared.midi_out.lock() {
        Ok(mut q) => std::mem::take(&mut *q),
        Err(_) => return -1,
    };
    if messages.is_empty() {
        return 0;
    }
    if !inner.midi.output_connected() {
        return 0;
    }
    let mut sent = 0;
    for m in messages {
        if inner.midi.send_raw(&m).is_ok() {
            sent += 1;
        }
    }
    sent
}

/// Sends a MIDI Control Change (channel 0..15, controller/value 0..127).
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_midi_send_cc(
    handle: *mut SamplerHandle,
    channel: i32,
    controller: i32,
    value: i32,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    if !(0..16).contains(&channel) || !(0..128).contains(&controller) || !(0..128).contains(&value) {
        return -1;
    }
    let Ok(mut inner) = h.inner.lock() else { return -1 };
    let bytes = [0xB0 | (channel as u8 & 0x0F), controller as u8, value as u8];
    if inner.midi.send_raw(&bytes).is_ok() { 0 } else { -1 }
}

/// Sends a MIDI Pitch Bend (channel 0..15, value 0..16383, center 8192).
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_midi_send_pitch_bend(
    handle: *mut SamplerHandle,
    channel: i32,
    value: i32,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    if !(0..16).contains(&channel) || !(0..16384).contains(&value) {
        return -1;
    }
    let Ok(mut inner) = h.inner.lock() else { return -1 };
    let v = value as u16;
    let bytes = [
        0xE0 | (channel as u8 & 0x0F),
        (v & 0x7F) as u8,
        ((v >> 7) & 0x7F) as u8,
    ];
    if inner.midi.send_raw(&bytes).is_ok() { 0 } else { -1 }
}

/// Sends a MIDI Program Change (channel 0..15, program 0..127).
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_midi_send_program(
    handle: *mut SamplerHandle,
    channel: i32,
    program: i32,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    if !(0..16).contains(&channel) || !(0..128).contains(&program) {
        return -1;
    }
    let Ok(mut inner) = h.inner.lock() else { return -1 };
    let bytes = [0xC0 | (channel as u8 & 0x0F), program as u8];
    if inner.midi.send_raw(&bytes).is_ok() { 0 } else { -1 }
}

/// Returns waveform peak envelope (min,max pairs normalized to -1..1) for a
/// factory or user sample. Returns the number of buckets written.
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_sample_peaks(
    handle: *mut SamplerHandle,
    id: i32,
    points: i32,
    out: *mut f32,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    if out.is_null() || !(1..=1024).contains(&points) || id <= 0 {
        return -1;
    }
    let Ok(inner) = h.inner.lock() else { return -1 };
    let buffer = if let Some(b) = inner.user_buffers.get(&(id as u32)) {
        b.clone()
    } else if let Some(bank) = &inner.bank {
        match bank.index_of(id as u32) {
            Some(i) => Arc::new(bank.samples[i].buffer.clone()),
            None => return -1,
        }
    } else {
        return -1;
    };
    let frames = buffer.frames;
    if frames == 0 {
        return -1;
    }
    let ch = buffer.channels.max(1) as usize;
    let buckets = points as usize;
    let out_slice = std::slice::from_raw_parts_mut(out, buckets * 2);
    for b in 0..buckets {
        let start = frames * b / buckets;
        let end = (frames * (b + 1) / buckets).max(start + 1).min(frames);
        let mut lo = 0.0_f32;
        let mut hi = 0.0_f32;
        let mut first = true;
        for f in start..end {
            let base = f * ch;
            let mut v = 0.0_f32;
            for c in 0..ch {
                v = v.max(buffer.data.get(base + c).copied().unwrap_or(0.0));
            }
            let sample = if ch == 1 {
                buffer.data.get(base).copied().unwrap_or(0.0)
            } else {
                // mixed down value for envelope
                (0..ch)
                    .map(|c| buffer.data.get(base + c).copied().unwrap_or(0.0))
                    .sum::<f32>()
                    / ch as f32
            };
            let _ = v;
            if first {
                lo = sample;
                hi = sample;
                first = false;
            } else {
                lo = lo.min(sample);
                hi = hi.max(sample);
            }
        }
        out_slice[b * 2] = lo;
        out_slice[b * 2 + 1] = hi;
    }
    buckets as i32
}

/// Returns the frame count of a factory or user sample.
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_sample_frames(handle: *mut SamplerHandle, id: i32) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    if id <= 0 {
        return -1;
    }
    let Ok(inner) = h.inner.lock() else { return -1 };
    if let Some(b) = inner.user_buffers.get(&(id as u32)) {
        return b.frames.min(i32::MAX as usize) as i32;
    }
    if let Some(bank) = &inner.bank {
        if let Some(i) = bank.index_of(id as u32) {
            return bank.samples[i].buffer.frames.min(i32::MAX as usize) as i32;
        }
    }
    -1
}

/// Transforms a user sample in place: 0 = normalize, 1 = reverse.
/// Factory ROM samples are read-only and return -1.
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_sample_transform(
    handle: *mut SamplerHandle,
    id: i32,
    op: i32,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    if !(221..=720).contains(&id) || !(0..=1).contains(&op) {
        return -1;
    }
    let Ok(mut inner) = h.inner.lock() else { return -1 };
    let id_u = id as u32;
    let Some(old) = inner.user_buffers.get(&id_u).cloned() else {
        return -1;
    };
    let ch = old.channels.max(1) as usize;
    let frames = old.frames;
    let mut data = old.data.clone();
    if op == 0 {
        let peak = data.iter().fold(0.0_f32, |a, &v| a.max(v.abs()));
        if peak > 1e-6 {
            let gain = 0.98 / peak;
            for v in &mut data {
                *v *= gain;
            }
        }
    } else {
        for f in 0..frames / 2 {
            let a = f * ch;
            let b = (frames - 1 - f) * ch;
            for c in 0..ch {
                data.swap(a + c, b + c);
            }
        }
    }
    let buffer = SampleBuffer::from_interleaved(old.sample_rate, old.channels, data);
    let old_bytes = inner
        .user_buffers
        .get(&id_u)
        .map(|b| b.data.len() * 4)
        .unwrap_or(0);
    let new_bytes = buffer.data.len() * 4;
    inner.user_bytes = inner.user_bytes.saturating_sub(old_bytes) + new_bytes;
    let arc = Arc::new(buffer);
    inner.user_buffers.insert(id_u, arc.clone());
    let _ = inner
        .commands
        .push(Command::RegisterUserSample { id: id_u, buffer: arc });
    0
}

/// Live-chop an existing user sample at fraction (0..1), keeping the first
/// part in the same slot and allocating the next free slot for the second
/// part. Assigns both parts to group/start_pad and start_pad+1.
/// Returns the new second slot id, or -1 on failure.
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_chop_sample_live(
    handle: *mut SamplerHandle,
    id: i32,
    group: i32,
    start_pad: i32,
    fraction: f32,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    if !(221..=720).contains(&id)
        || !(0..4).contains(&group)
        || !(0..12).contains(&start_pad)
        || !fraction.is_finite()
    {
        return -1;
    }
    let Ok(mut inner) = h.inner.lock() else { return -1 };
    let id_u = id as u32;
    let Some(old) = inner.user_buffers.get(&id_u).cloned() else {
        return -1;
    };
    if old.frames < 4 {
        return -1;
    }
    let ch = old.channels.max(1) as usize;
    let cut = ((old.frames as f32 * fraction.clamp(0.02, 0.98)) as usize)
        .clamp(1, old.frames - 1);
    let mut second_id = None;
    for candidate in 221..=720u32 {
        if candidate != id_u && !inner.user_buffers.contains_key(&candidate) {
            second_id = Some(candidate);
            break;
        }
    }
    let Some(second_id) = second_id else {
        return set_error(&mut inner, "user sample slots full (500)");
    };
    let first = SampleBuffer::from_interleaved(
        old.sample_rate,
        old.channels,
        old.data[..cut * ch].to_vec(),
    );
    let second = SampleBuffer::from_interleaved(
        old.sample_rate,
        old.channels,
        old.data[cut * ch..].to_vec(),
    );
    let old_bytes = old.data.len() * 4;
    let new_bytes = first.data.len() * 4 + second.data.len() * 4;
    inner.user_bytes = inner.user_bytes.saturating_sub(old_bytes) + new_bytes;
    let first_arc = Arc::new(first);
    let second_arc = Arc::new(second);
    inner.user_buffers.insert(id_u, first_arc.clone());
    inner.user_buffers.insert(second_id, second_arc.clone());
    let _ = inner.commands.push(Command::RegisterUserSample {
        id: id_u,
        buffer: first_arc,
    });
    let _ = inner.commands.push(Command::RegisterUserSample {
        id: second_id,
        buffer: second_arc,
    });
    let _ = inner.commands.push(Command::AssignPad {
        group: group as u8,
        pad: start_pad as u8,
        sample_id: id_u,
    });
    if start_pad + 1 < 12 {
        let _ = inner.commands.push(Command::AssignPad {
            group: group as u8,
            pad: (start_pad + 1) as u8,
            sample_id: second_id,
        });
    }
    second_id as i32
}

/// Beat-grid auto-chop: cuts a file at musical beat/subdivision positions
/// (bpm 0 = auto-detect from onset spacing, fallback 120) snapped to nearby
/// transients. Returns the number of slices assigned.
#[no_mangle]
pub unsafe extern "C" fn sampler_engine_chop_wav_beat(
    handle: *mut SamplerHandle,
    path: *const c_char,
    group: i32,
    start_pad: i32,
    slices: i32,
    base_id: i32,
    bpm: f32,
) -> i32 {
    let Some(h) = handle_ref(handle) else { return -1 };
    if path.is_null()
        || !(1..=12).contains(&slices)
        || !(0..4).contains(&group)
        || !(0..12).contains(&start_pad)
        || !bpm.is_finite()
        || bpm < 0.0
        || bpm > 400.0
    {
        return -1;
    }
    let Ok(path_str) = CStr::from_ptr(path).to_str() else { return -1 };
    let buffer = match decode_audio_file(Path::new(path_str)) {
        Ok(b) => b,
        Err(_) => return -1,
    };
    if buffer.frames < slices as usize {
        return -1;
    }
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
    let mut onsets: Vec<usize> = Vec::new();
    for i in 2..energies.len() {
        let e = energies[i];
        let rise = e - energies[i - 1];
        if e > 1e-5 && rise > 0.0 && e >= energies[i - 2] {
            let frame = i * win;
            if frame > win * 2 && frame + win < buffer.frames {
                onsets.push(frame);
            }
        }
    }
    let detected_bpm = if bpm > 0.0 {
        bpm
    } else if onsets.len() >= 2 {
        // Estimate the tempo from the median inter-onset interval.
        let mut io_is: Vec<f32> = onsets
            .windows(2)
            .map(|w| (w[1] - w[0]) as f32 / win as f32)
            .filter(|&x| x > 0.0)
            .collect();
        if io_is.is_empty() {
            120.0
        } else {
            io_is.sort_by(|a, b| a.partial_cmp(b).unwrap_or(std::cmp::Ordering::Equal));
            let med = io_is[io_is.len() / 2] * win as f32 / buffer.sample_rate as f32;
            if med > 0.0 {
                (60.0 / med).clamp(60.0, 200.0)
            } else {
                120.0
            }
        }
    } else {
        120.0
    };
    let sr = buffer.sample_rate.max(1) as f32;
    let beat_frames = sr * 60.0 / detected_bpm.max(1.0);
    let total_beats = buffer.frames as f32 / beat_frames;
    let beats_per_slice = total_beats / slices as f32;
    let step_beats = if beats_per_slice >= 1.0 {
        beats_per_slice.round().max(1.0)
    } else {
        beats_per_slice
    };
    let mut cuts: Vec<usize> = Vec::with_capacity(slices as usize + 1);
    cuts.push(0);
    for k in 1..slices as usize {
        let ideal = (k as f32 * step_beats * beat_frames).round() as usize;
        let mut cut = ideal.clamp(1, buffer.frames - 1);
        let tolerance = (beat_frames * 0.18).max(win as f32 * 2.0) as usize;
        if let Some(&nearest) = onsets
            .iter()
            .filter(|&&o| o.abs_diff(ideal) <= tolerance)
            .min_by_key(|&&o| o.abs_diff(ideal))
        {
            cut = nearest.clamp(1, buffer.frames - 1);
        }
        if cut <= *cuts.last().unwrap_or(&0) {
            cut = ((*cuts.last().unwrap_or(&0)) + 1).min(buffer.frames - 1);
        }
        cuts.push(cut);
    }
    cuts.push(buffer.frames);
    let Ok(mut inner) = h.inner.lock() else { return -1 };
    let mut assigned = 0;
    for s in 0..slices as usize {
        let sample_id = base_id + s as i32;
        if !(221..=720).contains(&sample_id) || cuts[s + 1] <= cuts[s] {
            break;
        }
        let data = buffer.data[cuts[s] * ch..cuts[s + 1] * ch].to_vec();
        let part = SampleBuffer::from_interleaved(buffer.sample_rate, buffer.channels, data);
        let bytes = part.data.len() * 4;
        let id_u = sample_id as u32;
        let old_bytes = inner
            .user_buffers
            .get(&id_u)
            .map(|b| b.data.len() * 4)
            .unwrap_or(0);
        let new_count = inner.user_buffers.len() + if old_bytes == 0 { 1 } else { 0 };
        if new_count > 500 || inner.user_bytes - old_bytes + bytes > 32 * 1024 * 1024 {
            break;
        }
        inner.user_bytes = inner.user_bytes - old_bytes + bytes;
        let arc = Arc::new(part);
        inner.user_buffers.insert(id_u, arc.clone());
        let _ = inner
            .commands
            .push(Command::RegisterUserSample { id: id_u, buffer: arc });
        let pad = start_pad + s as i32;
        if pad < 12 {
            let _ = inner.commands.push(Command::AssignPad {
                group: group as u8,
                pad: pad as u8,
                sample_id: id_u,
            });
            assigned += 1;
        }
    }
    assigned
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
        assert_eq!(midi_note_to_pad(sampler_model::MIDI_PAD_BASE_NOTE + 3), 3);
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
