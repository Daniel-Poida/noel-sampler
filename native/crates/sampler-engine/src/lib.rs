//! Phase 0 real-time audio engine: 48 pads, 12 mono / 6 stereo voices,
//! a 16-step (96 PPQN) sequencer and lock-free control from UI/MIDI threads.

use std::sync::atomic::{AtomicBool, AtomicU32, AtomicU64, AtomicU8, Ordering};
use std::sync::{Arc, Mutex};

use crossbeam_queue::ArrayQueue;
use sampler_assets::SampleBank;
use sampler_dsp::master_fx::{MasterCompressor, MasterFx, MasterFxKind};
use sampler_dsp::punch::PunchBank;
use sampler_dsp::{exp_map, SvfMode, TptSvf};
use sampler_dsp::{pan_gains, semitone_ratio, soft_limit, Envelope, SampleBuffer};
use sampler_model::{
    midi_note_to_pad, pad_global_index, NoteEvent, PadConfig, PadPatch, Pattern, PlayMode, GROUPS,
    MAX_MONO_VOICES, MIDI_PAD_BASE_NOTE, PADS_PER_GROUP, PPQN, PUNCH_FX_SLOTS, TOTAL_PADS,
};

pub const MAX_BLOCK_FRAMES: usize = 512;
pub const COMMAND_QUEUE_CAPACITY: usize = 1024;
pub const AUDIO_CHANNELS: usize = 2;

#[derive(Clone, Debug)]
pub enum Command {
    PadDown { group: u8, pad: u8, velocity: u8 },
    PadUp { group: u8, pad: u8 },
    Play,
    Stop,
    TogglePlay,
    SetTempo(f32),
    SetMasterGain(f32),
    SetActiveGroup(u8),
    AllNotesOff,
    /// Atomically swap a group's pattern events (built off the audio thread).
    ReplacePattern { group: u8, events: Arc<[NoteEvent]>, len_ticks: u32 },
    /// Assign a sample to a pad while the engine is running (sonus mode).
    AssignPad { group: u8, pad: u8, sample_id: u32 },
    /// 0 amp, 1 pitch, 2 pan, 3 play mode, 4 trim start, 5 trim length,
    /// 6 attack, 7 release, 8 mute group, 9 midi channel, 10 root note.
    SetPadParam { group: u8, pad: u8, param: u8, value: f32 },
    SetGroupGain { group: u8, gain: f32 },
    SetClaves { enabled: bool, group: u8, pad: u8, octave: i8 },
    SetClavesScale { scale: u8 },
    SetSwing(f32),
    /// Punch-in pocus performance events (slot 0..11, depth 0..1).
    PunchDown { slot: u8, depth: f32 },
    PunchMove { slot: u8, depth: f32 },
    PunchUp { slot: u8 },
    PunchAllUp,
    /// Master pocus routing / parameters.
    SetGroupSend { group: u8, send: f32 },
    SetMasterFx { kind: u8, x: f32, y: f32 },
    SetMasterCompressor { drive: f32, speed: f32 },
    SetSoloMask(u8),
    SetMetronome { mode: u8, volume: f32 },
    SetRecording(bool),
    SetTimeSignature { num: u8, den: u8 },
    SetNectoLoop(bool),
    SetNectoLength(f32),
    SetFader { group: u8, assign: u8, value: f32 },
    ClearFaderAutomation(u8),
    RegisterUserSample { id: u32, buffer: Arc<SampleBuffer> },
    SetPadStretch { group: u8, pad: u8, mode: u8, value: f32 },
    SetPitchBend(f32),
    SetMasterFxKind(u8),
    SetMasterFxX(f32),
    SetMasterFxY(f32),
}

#[derive(Clone, Copy, Debug)]
struct ClavesState {
    enabled: bool,
    group: u8,
    pad: u8,
    octave: i8,
    scale: u8,
}

impl Default for ClavesState {
    fn default() -> Self {
        Self {
            enabled: false,
            group: 0,
            pad: 0,
            octave: 0,
            scale: 0,
        }
    }
}

/// Scale tables for claves: semitone offsets for the 12 pads (bottom-left =
/// degree 0) for 12-TET, modes and pentatonics (guide: 14.2).
const CLAVES_SCALES: [&[i16]; 10] = [
    &[0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11],
    &[0, 2, 4, 5, 7, 9, 11, 12, 14, 16, 17, 19],
    &[0, 2, 3, 5, 7, 8, 10, 12, 14, 15, 17, 19],
    &[0, 2, 3, 5, 7, 9, 10, 12, 14, 15, 17, 19],
    &[0, 1, 3, 5, 7, 8, 10, 12, 13, 15, 17, 19],
    &[0, 2, 4, 6, 7, 9, 11, 12, 14, 16, 18, 19],
    &[0, 2, 4, 5, 7, 9, 10, 12, 14, 16, 17, 19],
    &[0, 1, 3, 5, 6, 8, 10, 12, 13, 15, 17, 18],
    &[0, 2, 4, 7, 9, 12, 14, 16, 19, 21, 24, 26],
    &[0, 3, 5, 7, 10, 12, 15, 17, 19, 22, 24, 27],
];

pub fn command_queue() -> Arc<ArrayQueue<Command>> {
    Arc::new(ArrayQueue::new(COMMAND_QUEUE_CAPACITY))
}

pub fn midi_note_command(note: u8, velocity: u8, active_group: u8) -> Command {
    let group = active_group.min((GROUPS - 1) as u8);
    let pad = midi_note_to_pad(note) as u8;
    if velocity == 0 {
        Command::PadUp { group, pad }
    } else {
        Command::PadDown { group, pad, velocity }
    }
}

/// Stereo bounce capture filled by the audio thread while bounce is enabled.
pub struct BounceBuffer {
    pub mix: Vec<f32>,
    pub stems: [Vec<f32>; GROUPS],
    pub stems_enabled: bool,
    pub sample_rate: u32,
}

impl Default for BounceBuffer {
    fn default() -> Self {
        Self {
            mix: Vec::new(),
            stems: [Vec::new(), Vec::new(), Vec::new(), Vec::new()],
            stems_enabled: false,
            sample_rate: 0,
        }
    }
}

impl std::fmt::Debug for BounceBuffer {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.debug_struct("BounceBuffer")
            .field("mix_len", &self.mix.len())
            .field("stems_enabled", &self.stems_enabled)
            .field("sample_rate", &self.sample_rate)
            .finish()
    }
}

impl BounceBuffer {
    pub fn clear(&mut self, stems: bool) {
        self.mix.clear();
        for s in &mut self.stems {
            s.clear();
        }
        self.stems_enabled = stems;
        self.sample_rate = 0;
    }
}

fn emit_midi_msg(shared: &Arc<SharedState>, msg: [u8; 3]) {
    if !shared.midi_out_enabled.load(Ordering::Relaxed) {
        return;
    }
    if let Ok(mut q) = shared.midi_out.lock() {
        if q.len() < 1024 {
            q.push(msg);
        }
    }
}

/// Lock-free telemetry shared between the audio thread and UI/MIDI threads.
#[derive(Debug)]
pub struct SharedState {
    pub transport_state: AtomicU32, // 0 = stopped, 1 = playing
    pub active_group: AtomicU8,
    pub active_voices: AtomicU32,
    pub tempo_centi_bpm: AtomicU32,
    pub playhead_tick: AtomicU32,
    pub bar: AtomicU32,
    pub beat: AtomicU32,
    pub step: AtomicU32,
    pub peak_left_bits: AtomicU32,
    pub peak_right_bits: AtomicU32,
    pub pad_led_masks: [AtomicU32; GROUPS],
    pub dropped_events: AtomicU32,
    pub sample_count: AtomicU32,
    pub sequence: AtomicU32,
    pub notes_triggered: AtomicU64,
    pub bounce_enabled: AtomicBool,
    pub bounce: Mutex<BounceBuffer>,
    pub midi_out_enabled: AtomicBool,
    pub midi_out: Mutex<Vec<[u8; 3]>>,
}

impl Default for SharedState {
    fn default() -> Self {
        Self::new()
    }
}

impl SharedState {
    pub fn new() -> Self {
        Self {
            transport_state: AtomicU32::new(0),
            active_group: AtomicU8::new(0),
            active_voices: AtomicU32::new(0),
            tempo_centi_bpm: AtomicU32::new(12_000),
            playhead_tick: AtomicU32::new(0),
            bar: AtomicU32::new(1),
            beat: AtomicU32::new(1),
            step: AtomicU32::new(0),
            peak_left_bits: AtomicU32::new(0),
            peak_right_bits: AtomicU32::new(0),
            pad_led_masks: [
                AtomicU32::new(0),
                AtomicU32::new(0),
                AtomicU32::new(0),
                AtomicU32::new(0),
            ],
            dropped_events: AtomicU32::new(0),
            sample_count: AtomicU32::new(0),
            sequence: AtomicU32::new(0),
            notes_triggered: AtomicU64::new(0),
            bounce_enabled: AtomicBool::new(false),
            bounce: Mutex::new(BounceBuffer::default()),
            midi_out_enabled: AtomicBool::new(false),
            midi_out: Mutex::new(Vec::new()),
        }
    }

    pub fn read(&self) -> Telemetry {
        Telemetry {
            transport_state: self.transport_state.load(Ordering::Relaxed),
            active_group: self.active_group.load(Ordering::Relaxed),
            active_voices: self.active_voices.load(Ordering::Relaxed),
            tempo_centi_bpm: self.tempo_centi_bpm.load(Ordering::Relaxed),
            playhead_tick: self.playhead_tick.load(Ordering::Relaxed),
            bar: self.bar.load(Ordering::Relaxed),
            beat: self.beat.load(Ordering::Relaxed),
            step: self.step.load(Ordering::Relaxed),
            peak_left: f32::from_bits(self.peak_left_bits.load(Ordering::Relaxed)),
            peak_right: f32::from_bits(self.peak_right_bits.load(Ordering::Relaxed)),
            pad_led_masks: [
                self.pad_led_masks[0].load(Ordering::Relaxed),
                self.pad_led_masks[1].load(Ordering::Relaxed),
                self.pad_led_masks[2].load(Ordering::Relaxed),
                self.pad_led_masks[3].load(Ordering::Relaxed),
            ],
            dropped_events: self.dropped_events.load(Ordering::Relaxed),
            sample_count: self.sample_count.load(Ordering::Relaxed),
            notes_triggered: self.notes_triggered.load(Ordering::Relaxed),
        }
    }
}

#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Telemetry {
    pub transport_state: u32,
    pub active_group: u8,
    pub active_voices: u32,
    pub tempo_centi_bpm: u32,
    pub playhead_tick: u32,
    pub bar: u32,
    pub beat: u32,
    pub step: u32,
    pub peak_left: f32,
    pub peak_right: f32,
    pub pad_led_masks: [u32; GROUPS],
    pub dropped_events: u32,
    pub sample_count: u32,
    pub notes_triggered: u64,
}

#[derive(Clone)]
struct CompiledPattern {
    len_ticks: u32,
    events: Arc<[NoteEvent]>,
    next_index: usize,
    cycle: u64,
}

impl CompiledPattern {
    fn from_pattern(pattern: &Pattern) -> Self {
        let len = pattern.length_ticks().max(1);
        let mut events: Vec<_> = pattern
            .events
            .iter()
            .filter(|e| e.pad < PADS_PER_GROUP as u8)
            .filter(|e| e.tick < len || len == 0)
            .cloned()
            .collect();
        events.sort_by_key(|e| e.tick);
        Self {
            len_ticks: len,
            events: events.into(),
            next_index: 0,
            cycle: 0,
        }
    }

    /// Swap events while playing: keep the transport clock and continue from
    /// the first event at/after the current tick (no allocation in this call).
    fn replace_events(&mut self, events: Arc<[NoteEvent]>, len_ticks: u32, seq_tick: f64) {
        self.len_ticks = len_ticks.max(1);
        self.events = events;
        self.cycle = (seq_tick.max(0.0) / self.len_ticks as f64).floor() as u64;
        let cycle_start = self.cycle as f64 * self.len_ticks as f64;
        let mut idx = 0usize;
        while idx < self.events.len()
            && cycle_start + (self.events[idx].tick as f64) < seq_tick - 1e-6
        {
            idx += 1;
        }
        if idx >= self.events.len() {
            idx = 0;
            self.cycle += 1;
        }
        self.next_index = idx;
    }

    fn reset(&mut self) {
        self.next_index = 0;
        self.cycle = 0;
    }

    fn swung_tick(tick: u32, swing: f32) -> f64 {
        let s = swing.clamp(0.0, 1.0);
        let on_step = tick % 24 == 0;
        let odd_step = (tick / 24) % 2 == 1;
        if s > 0.0 && on_step && odd_step {
            tick as f64 + s as f64 * 8.0
        } else {
            tick as f64
        }
    }

    fn next_abs_tick(&self, swing: f32) -> Option<f64> {
        if self.events.is_empty() {
            return None;
        }
        let e = self.events.get(self.next_index)?;
        Some(self.cycle as f64 * self.len_ticks as f64 + Self::swung_tick(e.tick, swing))
    }

    fn pop_event(&mut self) -> Option<sampler_model::NoteEvent> {
        if self.events.is_empty() {
            return None;
        }
        let e = self.events.get(self.next_index)?.clone();
        self.next_index += 1;
        if self.next_index >= self.events.len() {
            self.next_index = 0;
            self.cycle += 1;
        }
        Some(e)
    }
}

struct Voice {
    pad_global: u8,
    group: u8,
    mute_group: Option<u8>,
    sample_idx: usize,
    user_sample: Option<usize>,
    stretch: f32,
    stretch_grain: usize,
    stretch_p_a: usize,
    stretch_p_b: usize,
    stretch_src_a: f64,
    stretch_src_b: f64,
    pos: f64,
    rate: f64,
    trim_end: f64,
    amp: f32,
    pan_l: f32,
    pan_r: f32,
    velocity: f32,
    env: Envelope,
    note_off_frames: Option<u64>,
    age: u64,
    /// Partner slot reserved by this stereo voice (None for mono).
    reserved: Option<usize>,
}

enum Slot {
    Free,
    Reserved,
    Active(Voice),
}

pub struct Engine {
    sample_rate: f32,
    bank: Arc<SampleBank>,
    commands: Arc<ArrayQueue<Command>>,
    shared: Arc<SharedState>,
    pads: Vec<PadConfig>,
    patterns: [CompiledPattern; GROUPS],
    slots: Vec<Slot>,
    playing: bool,
    seq_tick: f64,
    tempo_bpm: f32,
    active_group: u8,
    bar_ticks: u32,
    frame_counter: u64,
    age_counter: u64,
    led_until_frame: [u64; TOTAL_PADS],
    peak_l: f32,
    peak_r: f32,
    triggered_notes: u64,
    master_gain: f32,
    group_gain: [f32; GROUPS],
    swing: f32,
    claves: ClavesState,
    punch: PunchBank,
    group_bus: [[f32; MAX_BLOCK_FRAMES * 2]; GROUPS],
    group_send: [f32; GROUPS],
    master_fx: MasterFx,
    master_comp: MasterCompressor,
    solo_mask: u8,
    metronome_mode: u8,
    metronome_volume: f32,
    recording: bool,
    click_countdown: usize,
    click_env: f32,
    click_phase: f32,
    beat_ticks: u32,
    loop_enabled: bool,
    loop_capturing: bool,
    loop_l: Vec<f32>,
    loop_r: Vec<f32>,
    loop_w: usize,
    fader_assign: [u8; GROUPS],
    fader_value: [f32; GROUPS],
    fader_auto: [Vec<(u32, f32)>; GROUPS],
    group_mod_depth: [f32; GROUPS],
    group_mod_rate: [f32; GROUPS],
    group_lfo_phase: [f32; GROUPS],
    group_filters: [[TptSvf; 2]; GROUPS],
    user_samples: Vec<(u32, Arc<SampleBuffer>)>,
    pad_stretch_mode: [u8; TOTAL_PADS],
    pad_stretch_value: [f32; TOTAL_PADS],
    pitch_bend: f32,
    master_fx_kind: u8,
    master_fx_x: f32,
    master_fx_y: f32,
    live_midi: [Option<(u8, u8)>; TOTAL_PADS],
    pending_midi_offs: Vec<(u64, [u8; 3])>,
    command_budget_per_block: usize,
}

impl Engine {
    pub fn new(
        sample_rate: u32,
        bank: Arc<SampleBank>,
        commands: Arc<ArrayQueue<Command>>,
        shared: Arc<SharedState>,
    ) -> Self {
        let sr = sample_rate.max(8_000) as f32;
        shared
            .sample_count
            .store(bank.len() as u32, Ordering::Relaxed);
        Self {
            sample_rate: sr,
            bank,
            commands,
            shared,
            pads: vec![PadConfig::default(); TOTAL_PADS],
            patterns: std::array::from_fn(|_| CompiledPattern::from_pattern(&Pattern::default())),
            slots: (0..MAX_MONO_VOICES).map(|_| Slot::Free).collect(),
            playing: false,
            seq_tick: 0.0,
            tempo_bpm: 120.0,
            active_group: 0,
            bar_ticks: 384,
            frame_counter: 0,
            age_counter: 0,
            led_until_frame: [0; TOTAL_PADS],
            peak_l: 0.0,
            peak_r: 0.0,
            triggered_notes: 0,
            master_gain: 1.0,
            group_gain: [1.0; GROUPS],
            swing: 0.0,
            claves: ClavesState::default(),
            punch: PunchBank::new(sr),
            group_bus: [[0.0; MAX_BLOCK_FRAMES * 2]; GROUPS],
            group_send: [0.0; GROUPS],
            master_fx: MasterFx::new(sr),
            master_comp: MasterCompressor::new(sr),
            solo_mask: 0,
            metronome_mode: 0,
            metronome_volume: 0.5,
            recording: false,
            click_countdown: 0,
            click_env: 0.0,
            click_phase: 0.0,
            beat_ticks: PPQN,
            loop_enabled: false,
            loop_capturing: false,
            loop_l: vec![0.0; (sr * 2.0).round() as usize],
            loop_r: vec![0.0; (sr * 2.0).round() as usize],
            loop_w: 0,
            fader_assign: [0; GROUPS],
            fader_value: [0.77; GROUPS],
            fader_auto: std::array::from_fn(|_| Vec::new()),
            group_mod_depth: [0.0; GROUPS],
            group_mod_rate: [4.0; GROUPS],
            group_lfo_phase: [0.0; GROUPS],
            group_filters: std::array::from_fn(|_| [TptSvf::new(sr), TptSvf::new(sr)]),
            user_samples: Vec::with_capacity(512),
            pad_stretch_mode: [0; TOTAL_PADS],
            pad_stretch_value: [1.0; TOTAL_PADS],
            pitch_bend: 0.0,
            master_fx_kind: 0,
            master_fx_x: 0.5,
            master_fx_y: 0.5,
            live_midi: [None; TOTAL_PADS],
            pending_midi_offs: Vec::new(),
            command_budget_per_block: 128,
        }
    }

    pub fn sample_rate(&self) -> f32 {
        self.sample_rate
    }

    pub fn bank(&self) -> &Arc<SampleBank> {
        &self.bank
    }

    pub fn shared(&self) -> &Arc<SharedState> {
        &self.shared
    }

    fn sample_location(&self, sample_id: u32) -> Option<(usize, Option<usize>)> {
        if let Some(i) = self.bank.index_of(sample_id) {
            Some((i, None))
        } else {
            self.user_samples
                .iter()
                .position(|(id, _)| *id == sample_id)
                .map(|i| (0, Some(i)))
        }
    }

    pub fn register_pad_assignment(&mut self, group: u8, pad: u8, sample_id: u32, patch: PadPatch) {
        if let Some(idx) = pad_global_index(group, pad) {
            if self.sample_location(sample_id).is_some() {
                self.pads[idx] = PadConfig {
                    sample_id: Some(sample_id),
                    patch,
                };
            }
        }
    }

    pub fn clear_pad(&mut self, group: u8, pad: u8) {
        if let Some(idx) = pad_global_index(group, pad) {
            self.pads[idx] = PadConfig::default();
        }
    }

    fn sample_frames_for(&self, sample_id: Option<u32>) -> u64 {
        sample_id
            .and_then(|id| self.sample_location(id))
            .map(|(b, u)| {
                let frames = match u {
                    Some(i) => self.user_samples[i].1.frames,
                    None => self.bank.samples[b].buffer.frames,
                };
                frames.max(1) as u64
            })
            .unwrap_or(1)
    }

    fn assign_pad_sample(&mut self, group: u8, pad: u8, sample_id: u32) {
        let Some(idx) = pad_global_index(group, pad) else {
            return;
        };
        if self.sample_location(sample_id).is_some() {
            self.pads[idx].sample_id = Some(sample_id);
            self.pads[idx].patch = PadPatch::default();
        }
    }

    fn set_pad_param(&mut self, group: u8, pad: u8, param: u8, value: f32) {
        let Some(idx) = pad_global_index(group, pad) else {
            return;
        };
        let frames = self.sample_frames_for(self.pads[idx].sample_id);
        let cfg = &mut self.pads[idx];
        match param {
            0 => cfg.patch.amp = value.clamp(0.0, 2.0),
            1 => cfg.patch.pitch_semitones = value.clamp(-48.0, 48.0),
            2 => cfg.patch.pan = value.clamp(-1.0, 1.0),
            3 => {
                cfg.patch.play_mode = match value.round() as i32 {
                    0 => PlayMode::Oneshot,
                    1 => PlayMode::Key,
                    _ => PlayMode::Legato,
                }
            }
            4 => {
                let frac = value.clamp(0.0, 0.99);
                cfg.patch.trim_start_frames = (frac * frames as f32) as u64;
            }
            5 => {
                let frac = value.clamp(0.01, 1.0);
                let len = ((frac * frames as f32) as u64).max(1);
                cfg.patch.trim_len_frames = Some(len);
            }
            6 => cfg.patch.attack_sec = value.clamp(0.0, 2.0),
            7 => cfg.patch.release_sec = value.clamp(0.001, 2.0),
            8 => {
                cfg.patch.mute_group = if value < -0.5 {
                    None
                } else {
                    Some((value.round() as i32).clamp(0, 3) as u8)
                }
            }
            9 => cfg.patch.midi_channel = (value.round() as i32).clamp(1, 16) as u8,
            10 => cfg.patch.root_note = (value.round() as i32).clamp(0, 127) as u8,
            _ => {}
        }
    }

    pub fn load_pattern(&mut self, group: u8, pattern: Pattern) {
        let g = group as usize;
        if g >= GROUPS {
            return;
        }
        if g == 0 {
            self.bar_ticks = pattern.bar_ticks().max(1);
        }
        self.patterns[g] = CompiledPattern::from_pattern(&pattern);
    }

    pub fn set_tempo(&mut self, bpm: f32) {
        self.tempo_bpm = bpm.clamp(40.0, 399.0);
        self.publish_telemetry(0);
    }

    pub fn play(&mut self) {
        if !self.playing {
            self.playing = true;
            self.seq_tick = 0.0;
            self.click_countdown = 0;
            self.click_env = 0.0;
            self.click_phase = 0.0;
            for p in &mut self.patterns {
                p.reset();
            }
        }
    }

    pub fn stop(&mut self) {
        self.playing = false;
        for gidx in 0..TOTAL_PADS {
            if let Some((note, ch)) = self.live_midi[gidx].take() {
                emit_midi_msg(&self.shared, [0x80 | (ch & 0x0F), note, 0]);
            }
        }
        self.pending_midi_offs.clear();
        self.seq_tick = 0.0;
        self.click_countdown = 0;
        self.click_env = 0.0;
        self.click_phase = 0.0;
        self.recording = false;
        for p in &mut self.patterns {
            p.reset();
        }
        for slot in &mut self.slots {
            if let Slot::Active(v) = slot {
                v.env.fast_release(self.sample_rate, 0.004);
                v.note_off_frames = None;
            }
        }
        self.punch.reset();
    }

    pub fn is_playing(&self) -> bool {
        self.playing
    }

    pub fn active_voice_units(&self) -> usize {
        self.slots
            .iter()
            .filter(|s| matches!(s, Slot::Active(_) | Slot::Reserved))
            .count()
    }

    pub fn active_voice_count(&self) -> usize {
        self.slots
            .iter()
            .filter(|s| matches!(s, Slot::Active(_)))
            .count()
    }

    pub fn notes_triggered(&self) -> u64 {
        self.triggered_notes
    }

    /// Push a command from an external thread. Returns false if the queue is full.
    pub fn post_command(&self, command: Command) -> bool {
        if self.commands.push(command).is_ok() {
            true
        } else {
            self.shared.dropped_events.fetch_add(1, Ordering::Relaxed);
            false
        }
    }

    pub fn process_interleaved(&mut self, out: &mut [f32], channels: usize) {
        if channels == 0 {
            return;
        }
        let total_frames = out.len() / channels;
        let mut done = 0usize;
        let mut stereo = [0.0_f32; MAX_BLOCK_FRAMES * 2];
        while done < total_frames {
            let frames = (total_frames - done).min(MAX_BLOCK_FRAMES);
            self.apply_commands();
            self.render_block(&mut stereo[..frames * 2], frames);
            for f in 0..frames {
                let l = stereo[f * 2];
                let r = stereo[f * 2 + 1];
                let base = (done + f) * channels;
                if channels == 1 {
                    out[base] = 0.5 * (l + r);
                } else {
                    out[base] = l;
                    out[base + 1] = r;
                    for ch in 2..channels {
                        out[base + ch] = 0.0;
                    }
                }
            }
            done += frames;
        }
        self.publish_telemetry(total_frames as u32);
    }

    fn apply_commands(&mut self) {
        for _ in 0..self.command_budget_per_block {
            match self.commands.pop() {
                Some(Command::PadDown {
                    group,
                    pad,
                    velocity,
                }) => self.handle_pad_down(group, pad, velocity),
                Some(Command::PadUp { group, pad }) => self.handle_pad_up(group, pad),
                Some(Command::Play) => self.play(),
                Some(Command::Stop) => self.stop(),
                Some(Command::TogglePlay) => {
                    if self.playing {
                        self.stop();
                    } else {
                        self.play();
                    }
                }
                Some(Command::SetTempo(bpm)) => self.set_tempo(bpm),
                Some(Command::SetMasterGain(gain)) => {
                    self.master_gain = if gain.is_finite() { gain.clamp(0.0, 1.5) } else { 1.0 };
                }
                Some(Command::SetActiveGroup(group)) => {
                    self.active_group = group.min((GROUPS - 1) as u8);
                    self.shared
                        .active_group
                        .store(self.active_group, Ordering::Relaxed);
                }
                Some(Command::ReplacePattern { group, events, len_ticks }) => {
                    if let Some(pattern) = self.patterns.get_mut(group as usize) {
                        pattern.replace_events(events, len_ticks, self.seq_tick);
                    }
                }
                Some(Command::AssignPad {
                    group,
                    pad,
                    sample_id,
                }) => self.assign_pad_sample(group, pad, sample_id),
                Some(Command::SetPadParam {
                    group,
                    pad,
                    param,
                    value,
                }) => self.set_pad_param(group, pad, param, value),
                Some(Command::SetGroupGain { group, gain }) => {
                    if (group as usize) < GROUPS {
                        self.group_gain[group as usize] = if gain.is_finite() {
                            gain.clamp(0.0, 1.5)
                        } else {
                            1.0
                        };
                    }
                }
                Some(Command::SetClaves {
                    enabled,
                    group,
                    pad,
                    octave,
                }) => {
                    self.claves = ClavesState {
                        enabled,
                        group: group.min((GROUPS - 1) as u8),
                        pad: pad.min((PADS_PER_GROUP - 1) as u8),
                        octave: octave.clamp(-4, 4),
                        scale: self.claves.scale,
                    };
                }
                Some(Command::SetClavesScale { scale }) => {
                    self.claves.scale = scale.min((CLAVES_SCALES.len() - 1) as u8);
                }
                Some(Command::SetSwing(swing)) => {
                    self.swing = if swing.is_finite() {
                        swing.clamp(0.0, 1.0)
                    } else {
                        0.0
                    };
                }
                Some(Command::PunchDown { slot, depth })
                | Some(Command::PunchMove { slot, depth }) => {
                    if (slot as usize) < PUNCH_FX_SLOTS {
                        self.punch.set_depth(slot as usize, depth);
                    }
                }
                Some(Command::PunchUp { slot }) => {
                    if (slot as usize) < PUNCH_FX_SLOTS {
                        self.punch.set_depth(slot as usize, 0.0);
                    }
                }
                Some(Command::PunchAllUp) => {
                    for slot in 0..PUNCH_FX_SLOTS {
                        self.punch.set_depth(slot, 0.0);
                    }
                }
                Some(Command::SetGroupSend { group, send }) => {
                    if (group as usize) < GROUPS {
                        self.group_send[group as usize] = if send.is_finite() {
                            send.clamp(0.0, 1.0)
                        } else {
                            0.0
                        };
                    }
                }
                Some(Command::SetMasterFx { kind, x, y }) => {
                    self.master_fx_kind = kind;
                    self.master_fx_x = x;
                    self.master_fx_y = y;
                    self.master_fx.set(MasterFxKind::from_u8(kind), x, y);
                }
                Some(Command::SetMasterFxKind(kind)) => {
                    self.master_fx_kind = kind;
                    self.master_fx.set(
                        MasterFxKind::from_u8(kind),
                        self.master_fx_x,
                        self.master_fx_y,
                    );
                }
                Some(Command::SetMasterFxX(x)) => {
                    self.master_fx_x = if x.is_finite() { x.clamp(0.0, 1.0) } else { 0.5 };
                    self.master_fx.set(
                        MasterFxKind::from_u8(self.master_fx_kind),
                        self.master_fx_x,
                        self.master_fx_y,
                    );
                }
                Some(Command::SetMasterFxY(y)) => {
                    self.master_fx_y = if y.is_finite() { y.clamp(0.0, 1.0) } else { 0.5 };
                    self.master_fx.set(
                        MasterFxKind::from_u8(self.master_fx_kind),
                        self.master_fx_x,
                        self.master_fx_y,
                    );
                }
                Some(Command::SetMasterCompressor { drive, speed }) => {
                    self.master_comp.set(drive, speed);
                }
                Some(Command::SetSoloMask(mask)) => {
                    self.solo_mask = mask & 0x0f;
                }
                Some(Command::SetMetronome { mode, volume }) => {
                    self.metronome_mode = mode.min(2);
                    self.metronome_volume = if volume.is_finite() {
                        volume.clamp(0.0, 1.0)
                    } else {
                        0.5
                    };
                }
                Some(Command::SetRecording(value)) => {
                    self.recording = value;
                }
                Some(Command::SetTimeSignature { num, den }) => {
                    let n = num.clamp(1, 12) as u32;
                    let d = match den {
                        2 | 4 | 8 | 16 => den as u32,
                        _ => 4,
                    };
                    self.beat_ticks = (PPQN * 4 / d).max(1);
                    self.bar_ticks = (n * self.beat_ticks).max(1);
                }
                Some(Command::SetNectoLoop(enabled)) => {
                    self.loop_enabled = enabled;
                    self.loop_capturing = enabled;
                    self.loop_w = 0;
                }
                Some(Command::SetNectoLength(seconds)) => {
                    let secs = if seconds.is_finite() {
                        seconds.clamp(0.5, 8.0)
                    } else {
                        2.0
                    };
                    let len = ((self.sample_rate * secs).round() as usize).max(1);
                    self.loop_l.clear();
                    self.loop_r.clear();
                    self.loop_l.resize(len, 0.0);
                    self.loop_r.resize(len, 0.0);
                    self.loop_w = 0;
                    self.loop_capturing = self.loop_enabled;
                }
                Some(Command::SetPitchBend(bend)) => {
                    self.pitch_bend = if bend.is_finite() {
                        bend.clamp(-12.0, 12.0)
                    } else {
                        0.0
                    };
                }
                Some(Command::SetFader { group, assign, value }) => {
                    let g = group as usize;
                    if g < GROUPS {
                        let a = assign.min(11);
                        let v = if value.is_finite() {
                            value.clamp(0.0, 1.0)
                        } else {
                            0.0
                        };
                        self.fader_assign[g] = a;
                        self.fader_value[g] = v;
                        if a == 1 {
                            self.group_mod_depth[g] = v;
                        } else if a != 11 {
                            self.group_mod_depth[g] = 0.0;
                        }
                        if a == 11 {
                            self.group_mod_rate[g] = 0.5 + v * 11.5;
                        }
                        if self.recording && self.fader_auto[g].len() < 4096 {
                            let tick = self.seq_tick.max(0.0) as u32;
                            self.fader_auto[g].push((tick, v));
                        }
                    }
                }
                Some(Command::ClearFaderAutomation(group)) => {
                    let g = group as usize;
                    if g < GROUPS {
                        self.fader_auto[g].clear();
                    }
                }
                Some(Command::RegisterUserSample { id, buffer }) => {
                    if let Some(existing) = self.user_samples.iter_mut().find(|(sid, _)| *sid == id) {
                        existing.1 = buffer;
                    } else if self.user_samples.len() < 512 {
                        self.user_samples.push((id, buffer));
                    }
                }
                Some(Command::SetPadStretch { group, pad, mode, value }) => {
                    if let Some(idx) = pad_global_index(group, pad) {
                        self.pad_stretch_mode[idx] = mode.min(2);
                        self.pad_stretch_value[idx] = if value.is_finite() {
                            value.clamp(0.25, 8.0)
                        } else {
                            1.0
                        };
                    }
                }
                Some(Command::AllNotesOff) => {
                    for gidx in 0..TOTAL_PADS {
                        if let Some((note, ch)) = self.live_midi[gidx].take() {
                            emit_midi_msg(&self.shared, [0x80 | (ch & 0x0F), note, 0]);
                        }
                    }
                    for slot in &mut self.slots {
                        if let Slot::Active(v) = slot {
                            v.env.fast_release(self.sample_rate, 0.003);
                            v.note_off_frames = None;
                        }
                    }
                }
                None => break,
            }
        }
    }

    fn midi_pad_message(&self, group: u8, pad: u8, velocity: u8) -> Option<[u8; 3]> {
        let gidx = pad_global_index(group, pad)?;
        let cfg = self.pads.get(gidx as usize)?;
        if cfg.sample_id.is_none() {
            return None;
        }
        let patch = &cfg.patch;
        let ch = (patch.midi_channel.clamp(1, 16) - 1) & 0x0F;
        let base = if patch.root_note == PadPatch::default().root_note {
            MIDI_PAD_BASE_NOTE as f32 + pad as f32
        } else {
            patch.root_note as f32
        };
        let note = (base + patch.pitch_semitones + self.pitch_bend)
            .round()
            .clamp(0.0, 127.0) as u8;
        let vel = velocity.clamp(1, 127);
        Some([0x90 | ch, note, vel])
    }

    fn handle_pad_down(&mut self, group: u8, pad: u8, velocity: u8) {
        if velocity == 0 {
            self.handle_pad_up(group, pad);
            return;
        }
        if let Some(gidx) = pad_global_index(group, pad) {
            if self.live_midi[gidx as usize].is_none() {
                if let Some(msg) = self.midi_pad_message(group, pad, velocity) {
                    emit_midi_msg(&self.shared, msg);
                    self.live_midi[gidx as usize] = Some((msg[1], msg[0] & 0x0F));
                }
            }
        }
        self.trigger_pad_sound(group, pad, velocity);
    }

    fn trigger_pad_sound(&mut self, group: u8, pad: u8, velocity: u8) {
        if velocity == 0 {
            return;
        }
        let Some(gidx) = pad_global_index(group, pad) else {
            return;
        };
        // Claves mode plays the selected root sample chromatically across the
        // 12 pads of its group (lower-left pad = C, ascending to B).
        let claves_cfg = if self.claves.enabled && group == self.claves.group {
            pad_global_index(self.claves.group, self.claves.pad).and_then(|root_idx| {
                let mut root = self.pads[root_idx].clone();
                if root.sample_id.is_none() {
                    return None;
                }
                let row = (pad / 3) as usize;
                let col = (pad % 3) as usize;
                let degree = (3usize.saturating_sub(row) * 3 + col).min(11);
                let table = CLAVES_SCALES
                    [(self.claves.scale as usize).min(CLAVES_SCALES.len() - 1)];
                let semis = table[degree] as f32 + self.claves.octave as f32 * 12.0;
                root.patch.pitch_semitones += semis;
                Some(root)
            })
        } else {
            None
        };
        let cfg = claves_cfg.unwrap_or_else(|| self.pads[gidx].clone());
        let Some(sample_id) = cfg.sample_id else {
            return;
        };
        let Some((sample_idx, user_idx)) = self.sample_location(sample_id) else {
            return;
        };
        let (sample_frames, sample_rate_hz, is_stereo) = {
            let buffer = match user_idx {
                Some(u) => &self.user_samples[u].1,
                None => &self.bank.samples[sample_idx].buffer,
            };
            (buffer.frames, buffer.sample_rate, buffer.is_stereo())
        };
        if sample_frames == 0 {
            return;
        }
        let mut patch = cfg.patch;
        patch.pitch_semitones += self.pitch_bend;

        // Choke voices sharing a mute group in the same group.
        if let Some(mg) = patch.mute_group {
            for slot in &mut self.slots {
                if let Slot::Active(v) = slot {
                    if v.group == group && v.mute_group == Some(mg) {
                        v.env.fast_release(self.sample_rate, 0.002);
                        v.note_off_frames = None;
                    }
                }
            }
        }
        // Oneshot is monophonic per pad; retrigger releases the previous one.
        if patch.play_mode == PlayMode::Oneshot {
            for slot in &mut self.slots {
                if let Slot::Active(v) = slot {
                    if v.pad_global == gidx as u8 {
                        v.env.fast_release(self.sample_rate, 0.002);
                        v.note_off_frames = None;
                    }
                }
            }
        }
        if patch.play_mode == PlayMode::Legato {
            let mut continued = false;
            for slot in &mut self.slots {
                if let Slot::Active(v) = slot {
                    if v.pad_global == gidx as u8 && !v.env.is_releasing() {
                        v.velocity = (velocity as f32 / 127.0).clamp(0.0, 1.0);
                        continued = true;
                        break;
                    }
                }
            }
            if continued {
                self.triggered_notes += 1;
                self.led_until_frame[gidx] = self.frame_counter + (self.sample_rate * 0.22) as u64;
                self.shared.notes_triggered.fetch_add(1, Ordering::Relaxed);
                return;
            }
        }

        let units = if is_stereo { 2 } else { 1 };
        let Some((primary, partner)) = self.allocate_slots(units) else {
            return;
        };

        let frames = sample_frames as u64;
        let trim_start = patch.trim_start_frames.min(frames.saturating_sub(1));
        let trim_len = patch
            .trim_len_frames
            .unwrap_or_else(|| frames.saturating_sub(trim_start))
            .max(1);
        let trim_end = (trim_start + trim_len).min(frames);
        let stretch = match self.pad_stretch_mode[gidx] {
            1 => 1.0 / self.pad_stretch_value[gidx].clamp(0.25, 4.0),
            2 => {
                let bars = self.pad_stretch_value[gidx].clamp(0.25, 8.0) as f64;
                let desired = bars
                    * self.bar_ticks as f64
                    / PPQN as f64
                    * (60.0 / self.tempo_bpm.max(1.0) as f64)
                    * self.sample_rate as f64;
                (desired / sample_frames.max(1) as f64) as f32
            }
            _ => 1.0,
        }
        .clamp(0.25, 8.0);
        let rate = semitone_ratio(patch.pitch_semitones)
            * (sample_rate_hz as f32 / self.sample_rate);
        let (pan_l, pan_r) = pan_gains(patch.pan);
        let gi = group as usize;
        let attack = if gi < GROUPS && self.fader_assign[gi] == 6 {
            self.fader_value[gi] * 0.30
        } else {
            patch.attack_sec
        };
        let release = if gi < GROUPS && self.fader_assign[gi] == 7 {
            0.005 + self.fader_value[gi] * 0.8
        } else {
            patch.release_sec
        };
        let mut env = Envelope::new(self.sample_rate, attack, release);
        env.trigger();
        let stretch_grain = ((self.sample_rate * 0.045) as usize).max(64);
        let hop_src = (stretch_grain / 2) as f64 * rate as f64 / stretch as f64;
        let stretch_src_a = trim_start as f64;
        let stretch_src_b = if stretch != 1.0 {
            (trim_start as f64 - hop_src).max(0.0)
        } else {
            trim_start as f64
        };
        self.age_counter += 1;
        let voice = Voice {
            pad_global: gidx as u8,
            group,
            mute_group: patch.mute_group,
            sample_idx,
            user_sample: user_idx,
            stretch,
            stretch_grain,
            stretch_p_a: 0,
            stretch_p_b: if stretch != 1.0 { stretch_grain / 2 } else { 0 },
            stretch_src_a,
            stretch_src_b,
            pos: trim_start as f64,
            rate: rate as f64,
            trim_end: trim_end as f64,
            amp: patch.amp.clamp(0.0, 2.0),
            pan_l,
            pan_r,
            velocity: (velocity as f32 / 127.0).clamp(0.0, 1.0),
            env,
            note_off_frames: None,
            age: self.age_counter,
            reserved: partner,
        };
        self.slots[primary] = Slot::Active(voice);
        if let Some(partner_slot) = partner {
            self.slots[partner_slot] = Slot::Reserved;
        }
        self.triggered_notes += 1;
        self.led_until_frame[gidx] = self.frame_counter + (self.sample_rate * 0.22) as u64;
        self.shared.notes_triggered.fetch_add(1, Ordering::Relaxed);
    }

    fn handle_pad_up(&mut self, group: u8, pad: u8) {
        let Some(gidx) = pad_global_index(group, pad) else {
            return;
        };
        if let Some((note, ch)) = self.live_midi[gidx as usize].take() {
            emit_midi_msg(&self.shared, [0x80 | (ch & 0x0F), note, 0]);
        }
        for slot in &mut self.slots {
            if let Slot::Active(v) = slot {
                if v.pad_global == gidx as u8 && v.note_off_frames.is_some() {
                    // Sequenced duration is already scheduled.
                    continue;
                }
                if v.pad_global == gidx as u8 {
                    // Oneshot pads keep playing after release.
                    if let Some(cfg) = self.pads.get(gidx as usize) {
                        if cfg.patch.play_mode == PlayMode::Oneshot {
                            continue;
                        }
                    }
                    v.env.note_off();
                }
            }
        }
    }

    fn allocate_slots(&mut self, units: usize) -> Option<(usize, Option<usize>)> {
        for _ in 0..MAX_MONO_VOICES + 2 {
            let mut free = [0usize; MAX_MONO_VOICES];
            let mut free_count = 0usize;
            for (i, slot) in self.slots.iter().enumerate() {
                if matches!(slot, Slot::Free) {
                    free[free_count] = i;
                    free_count += 1;
                }
            }
            if free_count >= units {
                if units == 1 {
                    return Some((free[0], None));
                }
                return Some((free[0], Some(free[1])));
            }
            if !self.steal_one_voice() {
                return None;
            }
        }
        None
    }

    fn steal_one_voice(&mut self) -> bool {
        let mut best: Option<(u8, u64, f32, usize)> = None;
        for (i, slot) in self.slots.iter().enumerate() {
            if let Slot::Active(v) = slot {
                let releasing_rank = if v.env.is_releasing() { 0 } else { 1 };
                let score = (releasing_rank, v.age, v.env.level() * v.velocity, i);
                let better = match best {
                    None => true,
                    Some((br, ba, bl, _)) => {
                        score.0 < br
                            || (score.0 == br && score.2 < bl)
                            || (score.0 == br && score.2 == bl && score.1 < ba)
                    }
                };
                if better {
                    best = Some(score);
                }
            }
        }
        let Some((_, _, _, idx)) = best else {
            return false;
        };
        let partner = match &self.slots[idx] {
            Slot::Active(v) => v.reserved,
            _ => None,
        };
        self.slots[idx] = Slot::Free;
        if let Some(p) = partner {
            self.slots[p] = Slot::Free;
        }
        true
    }

    fn render_block(&mut self, stereo: &mut [f32], frames: usize) {
        if !self.pending_midi_offs.is_empty() {
            let end = self.frame_counter + frames as u64;
            let mut i = 0;
            while i < self.pending_midi_offs.len() {
                if self.pending_midi_offs[i].0 <= end {
                    let (_, msg) = self.pending_midi_offs.swap_remove(i);
                    emit_midi_msg(&self.shared, msg);
                } else {
                    i += 1;
                }
            }
        }
        stereo.fill(0.0);
        for bus in &mut self.group_bus {
            bus[..frames * 2].fill(0.0);
        }
        if !self.playing {
            self.render_voices(0, frames);
            self.frame_counter += frames as u64;
            self.finish_block(stereo, frames);
            return;
        }
        let ticks_per_frame = self.tempo_bpm as f64 * PPQN as f64 / (60.0 * self.sample_rate as f64);
        let mut rendered = 0usize;
        let mut guard = 0usize;
        while rendered < frames && guard < 512 {
            guard += 1;
            let remaining = frames - rendered;
            let block_end_tick = self.seq_tick + remaining as f64 * ticks_per_frame;
            let mut best: Option<(f64, usize)> = None;
            for g in 0..GROUPS {
                if let Some(abs) = self.patterns[g].next_abs_tick(self.swing) {
                    if best.map(|(t, _)| abs < t).unwrap_or(true) {
                        best = Some((abs, g));
                    }
                }
            }
            match best {
                Some((abs_tick, _)) if abs_tick < block_end_tick - 1e-9 => {
                    let offset = ((abs_tick - self.seq_tick) / ticks_per_frame).round();
                    let offset = offset.clamp(0.0, remaining as f64) as usize;
                    if offset > 0 {
                        self.render_voices(rendered, offset);
                        rendered += offset;
                        self.seq_tick += offset as f64 * ticks_per_frame;
                    }
                    // Trigger all events due at (or due before) the current tick.
                    let tolerance = self.seq_tick + ticks_per_frame * 0.5 + 1e-9;
                    let mut fired = false;
                    for g in 0..GROUPS {
                        while let Some(abs) = self.patterns[g].next_abs_tick(self.swing) {
                            if abs <= tolerance {
                                if let Some(event) = self.patterns[g].pop_event() {
                                    let duration_frames = if event.duration_ticks > 0 {
                                        Some(
                                            (event.duration_ticks as f64 / ticks_per_frame).round()
                                                as u64,
                                        )
                                    } else {
                                        None
                                    };
                                    self.handle_sequencer_event(
                                        g as u8,
                                        event.pad,
                                        event.velocity,
                                        duration_frames,
                                    );
                                    fired = true;
                                }
                            } else {
                                break;
                            }
                        }
                    }
                    if !fired && offset == 0 {
                        // Defensive: skip one whole frame to avoid a stuck loop on rounding.
                        let step = 1.min(remaining);
                        self.render_voices(rendered, step);
                        rendered += step;
                        self.seq_tick += step as f64 * ticks_per_frame;
                    }
                }
                _ => {
                    self.render_voices(rendered, remaining);
                    rendered = frames;
                    self.seq_tick += remaining as f64 * ticks_per_frame;
                }
            }
        }
        if rendered < frames {
            self.render_voices(rendered, frames - rendered);
            self.seq_tick += (frames - rendered) as f64 * ticks_per_frame;
        }
        // Keep the playhead bounded (avoid f64 precision loss over very long sessions).
        if self.seq_tick > 1.0e12 {
            self.seq_tick = 0.0;
            for p in &mut self.patterns {
                p.reset();
            }
        }
        self.frame_counter += frames as u64;
        self.finish_block(stereo, frames);
    }

    fn handle_sequencer_event(
        &mut self,
        group: u8,
        pad: u8,
        velocity: u8,
        duration_frames: Option<u64>,
    ) {
        if let Some(msg) = self.midi_pad_message(group, pad, velocity.max(1)) {
            emit_midi_msg(&self.shared, msg);
            if let Some(frames) = duration_frames {
                if self.pending_midi_offs.len() < 1024 {
                    let due = self.frame_counter + frames.max(1);
                    self.pending_midi_offs
                        .push((due, [0x80 | (msg[0] & 0x0F), msg[1], 0]));
                }
            }
        }
        // Sequencer events always restart the pad even for legato/key modes.
        self.trigger_pad_sound(group, pad, velocity.max(1));
        // Oneshot pads always play the whole sample; the recorded step length
        // only gates key/legato voices. Otherwise long samples would be cut
        // off at the first step/bar.
        let play_mode = pad_global_index(group, pad)
            .and_then(|g| self.pads.get(g as usize))
            .map(|cfg| cfg.patch.play_mode)
            .unwrap_or(PlayMode::Oneshot);
        if play_mode == PlayMode::Oneshot {
            return;
        }
        if let Some(frames) = duration_frames {
            if let Some(gidx) = pad_global_index(group, pad) {
                // Apply the scheduled note-off to the newest voice of this pad.
                if let Some(slot) = self
                    .slots
                    .iter_mut()
                    .rev()
                    .find_map(|s| match s {
                        Slot::Active(v) if v.pad_global == gidx as u8 => Some(v),
                        _ => None,
                    })
                {
                    slot.note_off_frames = Some(frames.max(1));
                }
            }
        }
    }

    fn render_voices(&mut self, start_frame: usize, frames: usize) {
        if frames == 0 {
            return;
        }
        let mut finished = [false; MAX_MONO_VOICES];
        let Self {
            slots,
            bank,
            user_samples,
            group_bus,
            group_gain,
            ..
        } = self;
        let group_gain = *group_gain;
        let fader_assign = self.fader_assign;
        let fader_value = self.fader_value;
        for si in 0..slots.len() {
            let (done, partner) = match &mut slots[si] {
                Slot::Active(v) => {
                    let sample: &SampleBuffer = match v.user_sample {
                        Some(u) => &user_samples[u].1,
                        None => &bank.samples[v.sample_idx].buffer,
                    };
                    let fg = v.group as usize;
                    let fa = fader_assign[fg];
                    let fv = fader_value[fg];
                    let rate_mul: f64 = match fa {
                        2 => (0.5 + fv * 1.5) as f64,
                        9 => (2.0_f32.powf(fv * 2.0 - 1.0)) as f64,
                        _ => 1.0,
                    };
                    let amp_mul: f32 = match fa {
                        0 => fv * 1.3,
                        10 => 0.2 + 1.4 * fv,
                        _ => 1.0,
                    };
                    let (pan_l, pan_r) = if fa == 8 {
                        sampler_dsp::pan_gains(fv * 2.0 - 1.0)
                    } else {
                        (1.0, 1.0)
                    };
                    let mut finished_voice = false;
                    for f in 0..frames {
                        let env = v.env.next();
                        let eff_rate = v.rate * rate_mul;
                        let (sl, sr) = if v.stretch != 1.0 {
                            let g = v.stretch_grain.max(2);
                            let wa = 0.5
                                - 0.5
                                    * (std::f32::consts::TAU * v.stretch_p_a as f32
                                        / g as f32)
                                        .cos();
                            let wb = 0.5
                                - 0.5
                                    * (std::f32::consts::TAU * v.stretch_p_b as f32
                                        / g as f32)
                                        .cos();
                            let pa = v.stretch_src_a + v.stretch_p_a as f64 * eff_rate;
                            let pb = v.stretch_src_b + v.stretch_p_b as f64 * eff_rate;
                            let (al, ar) = sample.sample_stereo(pa);
                            let (bl, br) = sample.sample_stereo(pb);
                            (al * wa + bl * wb, ar * wa + br * wb)
                        } else {
                            sample.sample_stereo(v.pos)
                        };
                        let gain = v.amp * v.velocity * env * group_gain[v.group as usize] * amp_mul;
                        let out_idx = (start_frame + f) * 2;
                        let bus = &mut group_bus[v.group as usize];
                        bus[out_idx] += sl * gain * v.pan_l * pan_l;
                        bus[out_idx + 1] += sr * gain * v.pan_r * pan_r;
                        if v.stretch != 1.0 {
                            let g = v.stretch_grain.max(2);
                            let advance = (g / 2) as f64 * eff_rate / v.stretch as f64;
                            v.stretch_p_a += 1;
                            if v.stretch_p_a >= g {
                                v.stretch_p_a = 0;
                                v.stretch_src_a += advance;
                            }
                            v.stretch_p_b += 1;
                            if v.stretch_p_b >= g {
                                v.stretch_p_b = 0;
                                v.stretch_src_b += advance;
                            }
                        } else {
                            v.pos += eff_rate;
                        }
                        if let Some(countdown) = v.note_off_frames.as_mut() {
                            if *countdown <= 1 {
                                v.note_off_frames = None;
                                v.env.note_off();
                            } else {
                                *countdown -= 1;
                            }
                        }
                        let at_end = if v.stretch != 1.0 {
                            v.stretch_src_a + v.stretch_p_a as f64 * eff_rate >= v.trim_end
                                && v.stretch_src_b + v.stretch_p_b as f64 * eff_rate >= v.trim_end
                        } else {
                            v.pos >= v.trim_end
                        };
                        if v.env.is_finished() || at_end {
                            finished_voice = true;
                            break;
                        }
                    }
                    (finished_voice, v.reserved)
                }
                _ => continue,
            };
            if done {
                finished[si] = true;
                if let Some(p) = partner {
                    if p < finished.len() {
                        finished[p] = true;
                    }
                }
            }
        }
        for (i, is_finished) in finished.iter().enumerate() {
            if *is_finished {
                slots[i] = Slot::Free;
            }
        }
    }

    fn finish_block(&mut self, stereo: &mut [f32], frames: usize) {
        let n = frames.min(MAX_BLOCK_FRAMES);
        let mut mix_l = [0.0_f32; MAX_BLOCK_FRAMES];
        let mut mix_r = [0.0_f32; MAX_BLOCK_FRAMES];
        let mut send_l = [0.0_f32; MAX_BLOCK_FRAMES];
        let mut send_r = [0.0_f32; MAX_BLOCK_FRAMES];
        let mut any_send = false;
        let capture_bounce = self.shared.bounce_enabled.load(Ordering::Relaxed);
        let mut stem_l = [[0.0_f32; MAX_BLOCK_FRAMES]; GROUPS];
        let mut stem_r = [[0.0_f32; MAX_BLOCK_FRAMES]; GROUPS];
        // Per-group fader LPF/HPF assignments.
        for g in 0..GROUPS {
            let a = self.fader_assign[g];
            if a == 3 || a == 4 {
                let v = self.fader_value[g];
                let(fc, mode) = if a == 3 {
                    (exp_map(18_000.0, 250.0, v), SvfMode::Low)
                } else {
                    (exp_map(40.0, 6_000.0, v), SvfMode::High)
                };
                let fx = &mut self.group_filters[g];
                fx[0].set(fc, 1.2);
                fx[1].set(fc, 1.2);
                let bus = &mut self.group_bus[g];
                for f in 0..n {
                    bus[f * 2] = fx[0].process(bus[f * 2], mode);
                    bus[f * 2 + 1] = fx[1].process(bus[f * 2 + 1], mode);
                }
            }
        }
        for f in 0..n {
            let mut l = 0.0_f32;
            let mut r = 0.0_f32;
            let mut sl = 0.0_f32;
            let mut sr = 0.0_f32;
            for g in 0..GROUPS {
                if self.solo_mask != 0 && (self.solo_mask & (1 << g)) == 0 {
                    continue;
                }
                let fa = self.fader_assign[g];
                let fv = self.fader_value[g];
                let mut gain = match fa {
                    0 => fv * 1.3,
                    10 => 0.2 + 1.4 * fv,
                    _ => 1.0,
                };
                if self.group_mod_depth[g] > 0.0 {
                    let phase = self.group_lfo_phase[g]
                        + f as f32 * self.group_mod_rate[g] / self.sample_rate;
                    let lfo = 0.5 + 0.5 * (phase * std::f32::consts::TAU).sin();
                    gain *= 1.0 - self.group_mod_depth[g] * 0.85 * lfo;
                }
                let gl = self.group_bus[g][f * 2] * gain;
                let gr = self.group_bus[g][f * 2 + 1] * gain;
                if capture_bounce {
                    stem_l[g][f] = gl;
                    stem_r[g][f] = gr;
                }
                l += gl;
                r += gr;
                let s = if fa == 5 { fv } else { self.group_send[g] };
                sl += gl * s;
                sr += gr * s;
            }
            if sl != 0.0 || sr != 0.0 {
                any_send = true;
            }
            mix_l[f] = l;
            mix_r[f] = r;
            send_l[f] = sl;
            send_r[f] = sr;
        }
        for g in 0..GROUPS {
            if self.group_mod_depth[g] > 0.0 {
                let adv = n as f32 * self.group_mod_rate[g] / self.sample_rate;
                self.group_lfo_phase[g] = (self.group_lfo_phase[g] + adv).fract();
            }
        }
        // Fader automation playback (linear interpolation by pattern tick).
        if self.playing && !self.recording {
            for g in 0..GROUPS {
                let len = self.patterns[g].len_ticks.max(1) as u32;
                let tick = (self.seq_tick.max(0.0) as u32) % len;
                let (is_empty, val, has) = {
                    let auto = &self.fader_auto[g];
                    if auto.is_empty() {
                        (true, 0.0, false)
                    } else {
                        let mut prev = auto[0];
                        let mut next = auto[auto.len() - 1];
                        for &pt in auto.iter() {
                            if pt.0 <= tick {
                                prev = pt;
                            } else {
                                next = pt;
                                break;
                            }
                        }
                        if prev.0 == next.0 {
                            (false, prev.1, true)
                        } else {
                            let t = (tick.saturating_sub(prev.0)) as f32
                                / (next.0 - prev.0) as f32;
                            (false, prev.1 + (next.1 - prev.1) * t, true)
                        }
                    }
                };
                if !is_empty && has {
                    self.fader_value[g] = val.clamp(0.0, 1.0);
                    if self.fader_assign[g] == 1 {
                        self.group_mod_depth[g] = self.fader_value[g];
                    } else if self.fader_assign[g] == 11 {
                        self.group_mod_rate[g] = 0.5 + self.fader_value[g] * 11.5;
                    }
                }
            }
        }
        // Master pocus send bus (group sends -> chosen effect -> added to mix).
        if any_send && self.master_fx.is_active() {
            self.master_fx.process(&mut send_l[..n], &mut send_r[..n]);
            for f in 0..n {
                mix_l[f] += send_l[f];
                mix_r[f] += send_r[f];
            }
        }
        // Summa master compressor.
        self.master_comp.process(&mut mix_l[..n], &mut mix_r[..n]);
        // Metronome click (mode 0 off, 1 rec-only, 2 always while playing).
        if self.playing
            && self.metronome_mode > 0
            && (self.metronome_mode == 2 || self.recording)
            && self.metronome_volume > 0.001
        {
            let beat_samples = ((self.beat_ticks as f64 / PPQN as f64)
                * (60.0 / self.tempo_bpm.max(1.0) as f64)
                * self.sample_rate as f64)
                .round()
                .max(1.0) as usize;
            let decay = (-1.0 / (0.018 * self.sample_rate)).exp();
            for f in 0..n {
                if self.click_countdown == 0 {
                    self.click_env = 1.0;
                    self.click_phase = 0.0;
                    self.click_countdown = beat_samples;
                }
                if self.click_env > 0.0005 {
                    self.click_phase += 1.0 / self.sample_rate;
                    let click = (self.click_phase * 1000.0 * std::f32::consts::TAU).sin()
                        * self.click_env
                        * self.metronome_volume
                        * 0.35;
                    mix_l[f] += click;
                    mix_r[f] += click;
                    self.click_env *= decay;
                }
                self.click_countdown = self.click_countdown.saturating_sub(1);
            }
        }
        // Punch-in pocus performance layer.
        self.punch.process(&mut mix_l[..n], &mut mix_r[..n]);
        // Necto loop: capture 2 s of the performance, then loop it.
        if self.loop_enabled && !self.loop_l.is_empty() {
            let len = self.loop_l.len();
            for f in 0..n {
                if self.loop_capturing {
                    self.loop_l[self.loop_w] = mix_l[f];
                    self.loop_r[self.loop_w] = mix_r[f];
                } else {
                    mix_l[f] = self.loop_l[self.loop_w];
                    mix_r[f] = self.loop_r[self.loop_w];
                }
                self.loop_w += 1;
                if self.loop_w >= len {
                    self.loop_w = 0;
                    self.loop_capturing = false;
                }
            }
        }
        let mut block_peak_l = 0.0_f32;
        let mut block_peak_r = 0.0_f32;
        let shared = self.shared.clone();
        let mut bounce_guard = if capture_bounce {
            shared.bounce.lock().ok()
        } else {
            None
        };
        if let Some(b) = bounce_guard.as_mut() {
            b.sample_rate = self.sample_rate as u32;
            b.mix.reserve(n * 2);
            if b.stems_enabled {
                for g in 0..GROUPS {
                    b.stems[g].reserve(n * 2);
                }
            }
        }
        for f in 0..n {
            let l = soft_limit(mix_l[f] * self.master_gain);
            let r = soft_limit(mix_r[f] * self.master_gain);
            stereo[f * 2] = l;
            stereo[f * 2 + 1] = r;
            block_peak_l = block_peak_l.max(l.abs());
            block_peak_r = block_peak_r.max(r.abs());
            if let Some(b) = bounce_guard.as_mut() {
                b.mix.push(l);
                b.mix.push(r);
                if b.stems_enabled {
                    for g in 0..GROUPS {
                        let sl = soft_limit(stem_l[g][f] * self.master_gain);
                        let sr = soft_limit(stem_r[g][f] * self.master_gain);
                        b.stems[g].push(sl);
                        b.stems[g].push(sr);
                    }
                }
            }
        }
        drop(bounce_guard);
        self.peak_l = block_peak_l.max(self.peak_l * 0.80);
        self.peak_r = block_peak_r.max(self.peak_r * 0.80);
    }

    fn publish_telemetry(&mut self, _frames_hint: u32) {
        let tick = self.seq_tick.max(0.0).floor() as u32;
        let bar_ticks = self.bar_ticks.max(1);
        // Show bar position inside the active group's pattern (1..N bars),
        // matching the original's per-group pattern length.
        let active_len = self
            .patterns
            .get(self.active_group as usize)
            .map(|p| p.len_ticks.max(1))
            .unwrap_or(bar_ticks);
        let local_tick = tick % active_len;
        let bar = local_tick / bar_ticks + 1;
        let in_bar = local_tick % bar_ticks;
        let beat = in_bar / PPQN + 1;
        let step = (in_bar / (bar_ticks / 16).max(1)) % 16;
        let s = &self.shared;
        s.transport_state
            .store(if self.playing { 1 } else { 0 }, Ordering::Relaxed);
        s.active_group.store(self.active_group, Ordering::Relaxed);
        s.active_voices
            .store(self.active_voice_units() as u32, Ordering::Relaxed);
        s.tempo_centi_bpm
            .store((self.tempo_bpm * 100.0).round() as u32, Ordering::Relaxed);
        s.playhead_tick.store(tick, Ordering::Relaxed);
        s.bar.store(bar, Ordering::Relaxed);
        s.beat.store(beat, Ordering::Relaxed);
        s.step.store(step, Ordering::Relaxed);
        s.peak_left_bits
            .store(self.peak_l.to_bits(), Ordering::Relaxed);
        s.peak_right_bits
            .store(self.peak_r.to_bits(), Ordering::Relaxed);
        for g in 0..GROUPS {
            let mut mask = 0u32;
            for p in 0..PADS_PER_GROUP {
                let idx = g * PADS_PER_GROUP + p;
                if self.led_until_frame[idx] > self.frame_counter {
                    mask |= 1 << p;
                }
            }
            s.pad_led_masks[g].store(mask, Ordering::Relaxed);
        }
        let seq = s.sequence.load(Ordering::Relaxed).wrapping_add(1);
        s.sequence.store(seq, Ordering::Relaxed);
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use sampler_assets::{LoadedSample, SampleBank};
    use sampler_model::{FactoryPack, NoteEvent, SampleMeta};

    fn bank_with(mono_impulses: usize, stereo: bool) -> Arc<SampleBank> {
        let mut samples = Vec::new();
        for i in 0..mono_impulses {
            let channels = if stereo { 2 } else { 1 };
            let mut data = vec![0.0_f32; 12_000 * channels];
            // A continuous burst so onsets and long tails can be measured.
            for f in 0..12_000 {
                let s = (f as f32 * 0.2).sin() * 0.8;
                data[f * channels] = s;
                if stereo {
                    data[f * channels + 1] = s * 0.5;
                }
            }
            let frames = data.len() / channels;
            let meta = SampleMeta {
                id: 1 + i as u32,
                name: format!("test {i}"),
                category: "drums".into(),
                rom: true,
                file: format!("{i}.wav"),
                sha256: String::new(),
                frames: frames as u64,
                sample_rate: 48_000,
                channels: channels as u16,
                bits: 16,
                duration_sec: frames as f32 / 48_000.0,
                root_note: None,
                bpm_hint: None,
            };
            samples.push(LoadedSample {
                meta: meta.clone(),
                buffer: SampleBuffer::from_interleaved(48_000, channels as u16, data),
            });
        }
        let pack = FactoryPack {
            schema_version: 1,
            pack_version: "test".into(),
            name: "test".into(),
            generated_by: "test".into(),
            samples: samples.iter().map(|s| s.meta.clone()).collect(),
        };
        Arc::new(SampleBank::from_loaded(pack, samples))
    }

    fn make_engine(samples: usize, stereo: bool) -> Engine {
        Engine::new(
            48_000,
            bank_with(samples, stereo),
            command_queue(),
            Arc::new(SharedState::new()),
        )
    }

    fn render(engine: &mut Engine, frames: usize) -> Vec<f32> {
        let mut out = vec![0.0_f32; frames * 2];
        engine.process_interleaved(&mut out, 2);
        out
    }

    #[test]
    fn command_queue_triggers_pad_and_renders_audio() {
        let mut engine = make_engine(1, false);
        engine.register_pad_assignment(0, 0, 1, PadPatch::default());
        assert!(engine.post_command(Command::PadDown {
            group: 0,
            pad: 0,
            velocity: 127
        }));
        let out = render(&mut engine, 512);
        let peak = out.iter().fold(0.0_f32, |a, b| a.max(b.abs()));
        assert!(peak > 0.1, "expected audible pad, peak={peak}");
        let t = engine.shared().read();
        assert_eq!(t.notes_triggered, 1);
        assert_eq!(t.pad_led_masks[0], 1);
    }

    #[test]
    fn replacing_events_keeps_playhead_position() {
        let mut compiled = CompiledPattern::from_pattern(&Pattern::default());
        let mk = |tick: u32, pad: u8| NoteEvent {
            tick,
            duration_ticks: 24,
            pad,
            velocity: 100,
        };
        compiled.replace_events(vec![mk(0, 0), mk(192, 4)].into(), 384, 50.0);
        assert_eq!(compiled.next_abs_tick(0.0), Some(192.0));
        compiled.replace_events(vec![mk(0, 0), mk(100, 6)].into(), 384, 150.0);
        assert_eq!(compiled.next_abs_tick(0.0), Some(384.0));
        compiled.replace_events(Vec::new().into(), 384, 10.0);
        assert_eq!(compiled.next_abs_tick(0.0), None);
    }

    #[test]
    fn polyphony_is_limited_to_twelve_mono_units() {
        let mut engine = make_engine(12, false);
        for pad in 0..12 {
            engine.register_pad_assignment(0, pad, 1 + pad as u32, PadPatch::default());
            engine.handle_pad_down(0, pad, 100);
        }
        assert_eq!(engine.active_voice_units(), 12);
        engine.handle_pad_down(0, 0, 100);
        assert!(engine.active_voice_units() <= 12);
        assert_eq!(engine.active_voice_units(), 12);
    }

    #[test]
    fn stereo_samples_use_two_voice_units() {
        let mut engine = make_engine(6, true);
        for pad in 0..6 {
            engine.register_pad_assignment(0, pad, 1 + pad as u32, PadPatch::default());
            engine.handle_pad_down(0, pad, 100);
        }
        assert_eq!(engine.active_voice_count(), 6);
        assert_eq!(engine.active_voice_units(), 12);
        engine.handle_pad_down(0, 0, 100);
        assert_eq!(engine.active_voice_units(), 12);
        assert_eq!(engine.active_voice_count(), 6);
    }

    #[test]
    fn oneshot_is_monophonic_per_pad() {
        let mut engine = make_engine(1, false);
        engine.register_pad_assignment(0, 0, 1, PadPatch::default());
        engine.handle_pad_down(0, 0, 100);
        engine.handle_pad_down(0, 0, 100);
        // Old releasing voice plus new active voice can coexist briefly.
        assert!(engine.active_voice_count() <= 2);
        let _ = render(&mut engine, 512);
        assert!(engine.active_voice_count() <= 2);
    }

    #[test]
    fn mute_group_chokes_other_pads() {
        let mut engine = make_engine(2, false);
        let mut patch = PadPatch::default();
        patch.mute_group = Some(1);
        engine.register_pad_assignment(0, 0, 1, patch.clone());
        engine.register_pad_assignment(0, 1, 2, patch);
        engine.handle_pad_down(0, 0, 100);
        engine.handle_pad_down(0, 1, 100);
        // First voice is released, second active.
        let releasing = engine
            .slots
            .iter()
            .filter(|s| matches!(s, Slot::Active(v) if v.env.is_releasing()))
            .count();
        assert_eq!(releasing, 1);
    }

    #[test]
    fn claves_transposes_root_sample_across_pads() {
        let mut engine = make_engine(2, false);
        engine.register_pad_assignment(0, 0, 1, PadPatch::default());
        engine.register_pad_assignment(0, 9, 2, PadPatch::default());
        engine.post_command(Command::SetClaves {
            enabled: true,
            group: 0,
            pad: 9,
            octave: 0,
        });
        let _ = render(&mut engine, 64);
        engine.handle_pad_down(0, 0, 100);
        let voice = engine
            .slots
            .iter()
            .find_map(|s| match s {
                Slot::Active(v) => Some(v),
                _ => None,
            })
            .expect("voice active");
        // Pad index 0 is top-left => semitone offset 9 in claves mode.
        assert_eq!(voice.sample_idx, 1);
        let expected = sampler_dsp::semitone_ratio(9.0) * (48_000.0 / 48_000.0);
        assert!((voice.rate - expected as f64).abs() < 1e-3);
    }

    #[test]
    fn claves_scale_changes_intervals() {
        let mut engine = make_engine(2, false);
        engine.register_pad_assignment(0, 0, 1, PadPatch::default());
        engine.register_pad_assignment(0, 9, 2, PadPatch::default());
        engine.post_command(Command::SetClaves {
            enabled: true,
            group: 0,
            pad: 9,
            octave: 0,
        });
        engine.post_command(Command::SetClavesScale { scale: 1 }); // major
        let _ = render(&mut engine, 64);
        engine.handle_pad_down(0, 0, 100);
        let voice = engine
            .slots
            .iter()
            .find_map(|s| match s {
                Slot::Active(v) => Some(v),
                _ => None,
            })
            .expect("voice active");
        // Degree 9 in major = 16 semitones.
        let expected = sampler_dsp::semitone_ratio(16.0);
        assert!((voice.rate - expected as f64).abs() < 1e-3);
    }

    #[test]
    fn group_gain_scales_output() {
        let mut engine = make_engine(1, false);
        engine.register_pad_assignment(0, 0, 1, PadPatch::default());
        engine.post_command(Command::SetGroupGain { group: 0, gain: 0.25 });
        engine.post_command(Command::PadDown {
            group: 0,
            pad: 0,
            velocity: 127,
        });
        let out = render(&mut engine, 256);
        let peak = out.iter().fold(0.0_f32, |a, b| a.max(b.abs()));
        assert!(peak > 0.0 && peak < 0.5, "unexpected peak {peak}");
    }

    #[test]
    fn swing_delays_odd_sixteenth_steps() {
        assert_eq!(CompiledPattern::swung_tick(24, 0.0), 24.0);
        assert_eq!(CompiledPattern::swung_tick(24, 1.0), 32.0);
        assert_eq!(CompiledPattern::swung_tick(48, 1.0), 48.0);
    }

    #[test]
    fn sequenced_oneshot_plays_past_its_step_duration() {
        let mut engine = make_engine(1, false);
        engine.register_pad_assignment(0, 0, 1, PadPatch::default());
        engine.set_tempo(120.0);
        let mut pattern = Pattern::default();
        pattern.events = vec![NoteEvent {
            tick: 0,
            duration_ticks: 24,
            pad: 0,
            velocity: 127,
        }];
        engine.load_pattern(0, pattern);
        engine.play();
        // 1/16 at 120 BPM = 6000 frames, release 0.03s = 1440 frames. Without
        // the fix the oneshot would be gone by frame ~7440.
        let _ = render(&mut engine, 8_000);
        assert_eq!(engine.active_voice_count(), 1);
    }

    #[test]
    fn sequenced_key_voice_respects_step_duration() {
        let mut engine = make_engine(1, false);
        let mut patch = PadPatch::default();
        patch.play_mode = PlayMode::Key;
        engine.register_pad_assignment(0, 0, 1, patch);
        engine.set_tempo(120.0);
        let mut pattern = Pattern::default();
        pattern.events = vec![NoteEvent {
            tick: 0,
            duration_ticks: 24,
            pad: 0,
            velocity: 127,
        }];
        engine.load_pattern(0, pattern);
        engine.play();
        let _ = render(&mut engine, 8_000);
        assert_eq!(engine.active_voice_count(), 0);
    }

    #[test]
    fn sequencer_triggers_at_sample_accurate_offsets() {
        let mut engine = make_engine(1, false);
        engine.register_pad_assignment(0, 0, 1, PadPatch::default());
        engine.set_tempo(120.0);
        let mut pattern = Pattern::default();
        pattern.events = vec![
            NoteEvent { tick: 0, duration_ticks: 24, pad: 0, velocity: 127 },
            NoteEvent { tick: 24, duration_ticks: 24, pad: 0, velocity: 127 },
        ];
        engine.load_pattern(0, pattern);
        engine.play();
        // 1/16 at 120 BPM = 6000 frames. Render 7000 frames.
        let out = render(&mut engine, 7000);
        assert_eq!(engine.notes_triggered(), 2);
        // A new note starts at 6000 frames; verify left channel energy after 6000.
        let before: f32 = out[0..5990 * 2].iter().map(|v| v.abs()).sum();
        let after: f32 = out[6100 * 2..6990 * 2].iter().map(|v| v.abs()).sum();
        assert!(before > 0.0, "first event should sound at tick 0");
        assert!(after > 0.0, "second event at tick 24 should sound after ~6000 frames");
    }

    #[test]
    fn one_bar_loop_repeats_four_on_the_floor() {
        let mut engine = make_engine(1, false);
        engine.register_pad_assignment(0, 0, 1, PadPatch::default());
        engine.set_tempo(240.0); // 1 bar 4/4 = 1 second = 48000 frames
        let mut pattern = Pattern::default();
        pattern.events = (0..4)
            .map(|i| NoteEvent {
                tick: i * 96,
                duration_ticks: 24,
                pad: 0,
                velocity: 120,
            })
            .collect();
        engine.load_pattern(0, pattern);
        engine.play();
        // Render two bars minus a little: 8 notes, the 9th starts exactly at 96,000.
        let _ = render(&mut engine, 95_500);
        assert_eq!(engine.notes_triggered(), 8);
    }

    #[test]
    fn stop_silences_releases_and_rewinds() {
        let mut engine = make_engine(1, false);
        engine.register_pad_assignment(0, 0, 1, PadPatch::default());
        let mut pattern = Pattern::default();
        pattern.events = vec![NoteEvent { tick: 0, duration_ticks: 24, pad: 0, velocity: 127 }];
        engine.load_pattern(0, pattern);
        engine.play();
        let _ = render(&mut engine, 256);
        assert!(engine.is_playing());
        engine.post_command(Command::Stop);
        let _ = render(&mut engine, 2048);
        assert!(!engine.is_playing());
        assert_eq!(engine.active_voice_units(), 0);
        assert_eq!(engine.shared().read().playhead_tick, 0);
    }

    #[test]
    fn empty_pad_is_silent_but_does_not_crash() {
        let mut engine = make_engine(1, false);
        engine.handle_pad_down(3, 11, 100);
        let out = render(&mut engine, 256);
        assert!(out.iter().all(|v| *v == 0.0));
    }

    #[test]
    fn midi_note_command_maps_to_active_group_pad() {
        let cmd = midi_note_command(38, 100, 1);
        match cmd {
            Command::PadDown { group, pad, velocity } => {
                assert_eq!(group, 1);
                assert_eq!(pad, 2);
                assert_eq!(velocity, 100);
            }
            _ => panic!("expected PadDown"),
        }
        assert!(matches!(
            midi_note_command(38, 0, 1),
            Command::PadUp { group: 1, pad: 2 }
        ));
    }

    #[test]
    fn master_pocus_send_and_compressor_shape_the_mix() {
        fn setup() -> Engine {
            let mut e = make_engine(1, false);
            e.register_pad_assignment(0, 0, 1, PadPatch::default());
            e.post_command(Command::PadDown {
                group: 0,
                pad: 0,
                velocity: 127,
            });
            e
        }
        let mut dry = setup();
        let dry_out = render(&mut dry, 2048);

        // Effect selected but all sends zero -> unchanged dry mix.
        let mut unsent = setup();
        unsent.post_command(Command::SetMasterFx {
            kind: 3,
            x: 1.0,
            y: 0.5,
        });
        let unsent_out = render(&mut unsent, 2048);
        let diff_unsent = dry_out
            .iter()
            .zip(unsent_out.iter())
            .map(|(a, b)| (a - b).abs())
            .fold(0.0_f32, f32::max);
        assert!(diff_unsent < 1e-5, "send=0 should keep dry mix: {diff_unsent}");

        // Distortion send on group A changes the output immediately.
        let mut wet = setup();
        wet.post_command(Command::SetMasterFx {
            kind: 3,
            x: 0.8,
            y: 0.6,
        });
        wet.post_command(Command::SetGroupSend { group: 0, send: 1.0 });
        let wet_out = render(&mut wet, 2048);
        let diff_wet = dry_out
            .iter()
            .zip(wet_out.iter())
            .map(|(a, b)| (a - b).abs())
            .fold(0.0_f32, f32::max);
        assert!(diff_wet > 1e-4, "master distortion send did not change mix: {diff_wet}");
        assert!(wet_out.iter().all(|v| v.is_finite()));

        // Master compressor with drive changes level and stays bounded.
        let mut comp = setup();
        comp.post_command(Command::SetMasterCompressor {
            drive: 1.0,
            speed: 0.8,
        });
        let comp_out = render(&mut comp, 2048);
        let diff_comp = dry_out
            .iter()
            .zip(comp_out.iter())
            .map(|(a, b)| (a - b).abs())
            .fold(0.0_f32, f32::max);
        assert!(diff_comp > 1e-4, "master compressor did not change mix");
        assert!(comp_out.iter().all(|v| v.is_finite()));
    }

    #[test]
    fn solo_mask_mutes_non_soloed_groups() {
        let mut engine = make_engine(2, false);
        engine.register_pad_assignment(1, 0, 2, PadPatch::default());
        engine.post_command(Command::SetSoloMask(1)); // solo group A
        engine.post_command(Command::PadDown {
            group: 1,
            pad: 0,
            velocity: 127,
        });
        let out = render(&mut engine, 256);
        let peak = out.iter().fold(0.0_f32, |a, b| a.max(b.abs()));
        assert!(peak < 1e-6, "soloed-out group B should be silent: {peak}");
        engine.post_command(Command::SetSoloMask(2)); // solo group B
        let out = render(&mut engine, 256);
        let peak = out.iter().fold(0.0_f32, |a, b| a.max(b.abs()));
        assert!(peak > 0.01, "soloed group B should be audible: {peak}");
        engine.post_command(Command::SetSoloMask(0));
        let out = render(&mut engine, 256);
        assert!(out.iter().all(|v| v.is_finite()));
    }

    #[test]
    fn metronome_clicks_follow_mode_and_recording_flag() {
        let mut engine = make_engine(0, false);
        engine.play();
        engine.post_command(Command::SetMetronome {
            mode: 1,
            volume: 1.0,
        });
        let quiet = render(&mut engine, 2048);
        let peak = quiet.iter().fold(0.0_f32, |a, b| a.max(b.abs()));
        assert!(peak < 1e-6, "rec-only metronome should be silent when not recording");
        engine.post_command(Command::SetRecording(true));
        let rec = render(&mut engine, 4096);
        let peak = rec.iter().fold(0.0_f32, |a, b| a.max(b.abs()));
        assert!(peak > 0.01, "metronome should click while recording: {peak}");
        assert!(rec.iter().all(|v| v.is_finite()));
    }

    #[test]
    fn punch_commands_drive_punch_bank_and_modify_output() {
        fn setup() -> Engine {
            let mut e = make_engine(1, false);
            e.register_pad_assignment(0, 0, 1, PadPatch::default());
            let mut pattern = Pattern::default();
            pattern.events = vec![NoteEvent {
                tick: 0,
                duration_ticks: 24,
                pad: 0,
                velocity: 127,
            }];
            e.load_pattern(0, pattern);
            e.play();
            e
        }
        let mut dry = setup();
        let mut wet = setup();
        let _ = render(&mut dry, 480);
        let _ = render(&mut wet, 480);
        assert!(wet.post_command(Command::PunchDown { slot: 2, depth: 1.0 }));
        assert!(wet.post_command(Command::PunchMove { slot: 2, depth: 0.8 }));
        let a = render(&mut dry, 2048);
        let b = render(&mut wet, 2048);
        assert!(wet.punch.depth(2) > 0.7);
        let diff = a
            .iter()
            .zip(b.iter())
            .map(|(x, y)| (x - y).abs())
            .fold(0.0_f32, f32::max);
        assert!(diff > 1e-3, "punch fx did not change engine mix: {diff}");
        assert!(b.iter().all(|v| v.is_finite()));
        assert!(wet.post_command(Command::PunchUp { slot: 2 }));
        let c = render(&mut wet, 2048);
        assert!(c.iter().all(|v| v.is_finite()));
        assert_eq!(wet.punch.active_count(), 0);
    }

    #[test]
    fn bounce_capture_records_mix_and_stems() {
        let mut engine = make_engine(1, false);
        engine.register_pad_assignment(0, 0, 1, PadPatch::default());
        let mut pattern = Pattern::default();
        pattern.events = vec![NoteEvent {
            tick: 24,
            duration_ticks: 24,
            pad: 0,
            velocity: 127,
        }];
        engine.load_pattern(0, pattern);
        engine.play();
        {
            let mut b = engine.shared().bounce.lock().unwrap();
            b.clear(true);
        }
        engine
            .shared()
            .bounce_enabled
            .store(true, Ordering::Relaxed);
        assert!(engine.post_command(Command::PadDown {
            group: 0,
            pad: 0,
            velocity: 127,
        }));
        let _ = render(&mut engine, 2048);
        engine
            .shared()
            .bounce_enabled
            .store(false, Ordering::Relaxed);
        let b = engine.shared().bounce.lock().unwrap();
        assert_eq!(b.mix.len(), 2048 * 2);
        assert!(b.mix.iter().any(|v| v.abs() > 0.01), "bounce mix should contain audio");
        assert_eq!(b.stems[0].len(), 2048 * 2);
        assert!(b.stems[0].iter().any(|v| v.abs() > 0.005));
        assert!(b.stems[1].iter().all(|v| v.abs() < 1e-6));
        assert!(b.sample_rate > 0);
    }

    #[test]
    fn midi_out_emits_pad_and_sequencer_notes() {
        let mut engine = make_engine(1, false);
        engine.register_pad_assignment(0, 3, 1, PadPatch::default());
        engine
            .shared()
            .midi_out_enabled
            .store(true, Ordering::Relaxed);
        engine.handle_pad_down(0, 3, 100);
        {
            let q = engine.shared().midi_out.lock().unwrap();
            assert_eq!(q.len(), 1);
            assert_eq!(q[0][0], 0x99); // channel 10 -> index 9
            assert_eq!(q[0][1], 39);
            assert_eq!(q[0][2], 100);
        }
        engine.handle_pad_up(0, 3);
        {
            let mut q = engine.shared().midi_out.lock().unwrap();
            assert_eq!(q.len(), 2);
            assert_eq!(q[1][0], 0x89);
            assert_eq!(q[1][1], 39);
            q.clear();
        }
        // Sequencer event emits note on plus a scheduled note off.
        let mut pattern = Pattern::default();
        pattern.events = vec![NoteEvent {
            tick: 0,
            duration_ticks: 24,
            pad: 3,
            velocity: 90,
        }];
        engine.load_pattern(0, pattern);
        engine.play();
        let _ = render(&mut engine, 48_000);
        let q = engine.shared().midi_out.lock().unwrap();
        assert!(q.iter().any(|m| m[0] == 0x99 && m[1] == 39 && m[2] == 90));
        assert!(q.iter().any(|m| m[0] == 0x89 && m[1] == 39));
        assert!(q.len() >= 2);
    }
}
