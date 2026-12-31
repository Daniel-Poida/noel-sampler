//! Domain types and hardware-compatibility limits for the EP-1320 replica.

use serde::{Deserialize, Serialize};

pub const GROUPS: usize = 4;
pub const PADS_PER_GROUP: usize = 12;
pub const TOTAL_PADS: usize = GROUPS * PADS_PER_GROUP;
pub const PPQN: u32 = 96;
pub const MAX_MONO_VOICES: usize = 12;
pub const FADER_SLOTS: usize = 12;
pub const PROJECT_SLOTS: u8 = 9;
pub const PATTERNS_PER_GROUP: u16 = 99;
pub const SCENES_PER_PROJECT: u16 = 99;
pub const MAX_BARS: u16 = 99;
pub const FACTORY_SAMPLE_RATE: u32 = 48_000;
pub const ROM_SAMPLE_MIN: u32 = 1;
pub const ROM_SAMPLE_MAX: u32 = 220;
pub const KIT_SAMPLE_BASE: u32 = 1000;
pub const USER_SAMPLE_MIN: u32 = 221;
pub const USER_SAMPLE_MAX: u32 = 999;
pub const MAX_USER_SAMPLES: usize = 500;
pub const USER_MEMORY_BYTES: usize = 32 * 1024 * 1024;
pub const PUNCH_FX_SLOTS: usize = 12;
pub const DEMO_SLOTS: usize = 9;

/// MIDI note that maps to pad 0 of a group. Notes wrap modulo 12 so any octave
/// on a MIDI keyboard plays the 12 pads of the selected group.
pub const MIDI_PAD_BASE_NOTE: u8 = 36;

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum PlayMode {
    Oneshot,
    Key,
    Legato,
}

impl Default for PlayMode {
    fn default() -> Self {
        Self::Oneshot
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum TimeMode {
    Off,
    Bpm,
    Bar,
}

impl Default for TimeMode {
    fn default() -> Self {
        Self::Off
    }
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct PadPatch {
    pub amp: f32,
    pub pitch_semitones: f32,
    pub pan: f32,
    pub trim_start_frames: u64,
    /// `None` means "to the end of the sample".
    pub trim_len_frames: Option<u64>,
    pub attack_sec: f32,
    pub release_sec: f32,
    pub play_mode: PlayMode,
    pub time_mode: TimeMode,
    pub mute_group: Option<u8>,
    pub midi_channel: u8,
    pub root_note: u8,
}

impl Default for PadPatch {
    fn default() -> Self {
        Self {
            amp: 1.0,
            pitch_semitones: 0.0,
            pan: 0.0,
            trim_start_frames: 0,
            trim_len_frames: None,
            attack_sec: 0.0,
            release_sec: 0.03,
            play_mode: PlayMode::Oneshot,
            time_mode: TimeMode::Off,
            mute_group: None,
            midi_channel: 10,
            root_note: 60,
        }
    }
}

#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
pub struct PadConfig {
    pub sample_id: Option<u32>,
    pub patch: PadPatch,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct NoteEvent {
    /// Tick inside the pattern, 96 PPQN.
    pub tick: u32,
    pub duration_ticks: u32,
    /// Pad within the group (0..12).
    pub pad: u8,
    pub velocity: u8,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Pattern {
    pub name: String,
    pub length_bars: u16,
    pub time_sig_num: u8,
    pub time_sig_den: u8,
    pub events: Vec<NoteEvent>,
}

impl Default for Pattern {
    fn default() -> Self {
        Self {
            name: "Pattern".into(),
            length_bars: 1,
            time_sig_num: 4,
            time_sig_den: 4,
            events: Vec::new(),
        }
    }
}

impl Pattern {
    pub fn bar_ticks(&self) -> u32 {
        let num = self.time_sig_num.max(1) as u32;
        let den = self.time_sig_den.max(1) as u32;
        PPQN * 4 * num / den
    }

    pub fn length_ticks(&self) -> u32 {
        (self.length_bars.max(1) as u32) * self.bar_ticks()
    }

    /// 16-step grid used by the step buttons / Phase 0 demo.
    pub fn step_ticks(&self) -> u32 {
        (self.bar_ticks() / 16).max(1)
    }

    pub fn sorted_events(&self) -> Vec<NoteEvent> {
        let mut events = self.events.clone();
        events.sort_by_key(|e| e.tick);
        events
    }
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Scene {
    pub slot: u8,
    pub name: String,
    pub patterns: [Option<u16>; GROUPS],
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct SampleMeta {
    pub id: u32,
    pub name: String,
    pub category: String,
    pub rom: bool,
    pub file: String,
    pub sha256: String,
    pub frames: u64,
    pub sample_rate: u32,
    pub channels: u16,
    pub bits: u16,
    pub duration_sec: f32,
    pub root_note: Option<u8>,
    pub bpm_hint: Option<f32>,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct FactoryPack {
    pub schema_version: u32,
    pub pack_version: String,
    pub name: String,
    pub generated_by: String,
    pub samples: Vec<SampleMeta>,
}

impl FactoryPack {
    pub fn sample(&self, id: u32) -> Option<&SampleMeta> {
        self.samples.iter().find(|s| s.id == id)
    }
}

/// Maps a MIDI note to one of the 12 pads, wrapping across octaves.
pub fn midi_note_to_pad(note: u8) -> usize {
    ((note as i32 - MIDI_PAD_BASE_NOTE as i32).rem_euclid(PADS_PER_GROUP as i32)) as usize
}

/// Returns the pad-global index (0..48) for a group and pad.
pub fn pad_global_index(group: u8, pad: u8) -> Option<usize> {
    let g = group as usize;
    let p = pad as usize;
    if g < GROUPS && p < PADS_PER_GROUP {
        Some(g * PADS_PER_GROUP + p)
    } else {
        None
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn pattern_tick_math_is_hardware_compatible() {
        let p = Pattern::default();
        assert_eq!(p.bar_ticks(), 384);
        assert_eq!(p.step_ticks(), 24);
        assert_eq!(p.length_ticks(), 384);

        let mut p = Pattern::default();
        p.time_sig_num = 6;
        p.time_sig_den = 8;
        p.length_bars = 2;
        assert_eq!(p.bar_ticks(), 288);
        assert_eq!(p.length_ticks(), 576);
    }

    #[test]
    fn midi_notes_wrap_over_octaves() {
        assert_eq!(midi_note_to_pad(36), 0);
        assert_eq!(midi_note_to_pad(47), 11);
        assert_eq!(midi_note_to_pad(48), 0);
        assert_eq!(midi_note_to_pad(60), 0);
        assert_eq!(midi_note_to_pad(35), 11);
    }
}
