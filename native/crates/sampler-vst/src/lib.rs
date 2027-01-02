//! Noel Sampler — VST3 instrument for macOS DAWs.
//!
//! Wraps the same Rust sampler engine as the app: 225 factory samples,
//! 4 groups × 12 pads, starter kit and demo groove. VST3 host transport starts
//! the sequencer and sets the tempo; MIDI notes 36–83 trigger all 48 pads.
//! The egui editor mirrors the Noel palette and triggers pads over a lock-free
//! queue.

use std::path::PathBuf;
use std::sync::Arc;

use crossbeam_queue::ArrayQueue;
use nice_plug::prelude::*;
use sampler_assets::SampleBank;
use sampler_engine::{command_queue, Command, Engine, SharedState};
use sampler_model::{NoteEvent as ModelNoteEvent, PadPatch, Pattern};

mod ui;
use ui::{SamplerEditor, MIN_WINDOW_SIZE};

/// First MIDI note mapped to group A pad 0; notes 36..83 cover all four groups.
const MIDI_BASE_NOTE: i32 = 36;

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

fn apply_starter_kit(engine: &mut Engine, bank: &SampleBank) {
    for &(group, pad, sample_id) in STARTER_KIT {
        if bank.index_of(sample_id).is_some() {
            engine.register_pad_assignment(group, pad, sample_id, PadPatch::default());
        }
    }
}

/// Original 16-step demo groove (same as the app's `apply_demo_patterns`).
fn apply_demo_patterns(engine: &mut Engine) {
    let step = 24u32; // 1/16 on 96 PPQN
    let mut drums = Pattern {
        name: "Demo Drums".into(),
        ..Pattern::default()
    };
    let mut push = |pad: u8, step_index: u32, velocity: u8| {
        drums.events.push(ModelNoteEvent {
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
        low.events.push(ModelNoteEvent {
            tick: s * step,
            duration_ticks: step * 2,
            pad: 0,
            velocity: 104,
        });
    }
    for s in [4, 12] {
        low.events.push(ModelNoteEvent {
            tick: s * step,
            duration_ticks: step,
            pad: 6,
            velocity: 96,
        });
    }
    engine.load_pattern(1, low);
}

fn resolve_pack_dir() -> Option<PathBuf> {
    if let Ok(path) = std::env::var("SAMPLER_PACK_DIR") {
        let path = PathBuf::from(path);
        if path.join("manifest.json").exists() {
            return Some(path);
        }
    }
    if let Ok(exe) = std::env::current_exe() {
        for ancestor in exe.ancestors().skip(1) {
            for rel in ["Resources/factory_pack", "factory_pack"] {
                let candidate = ancestor.join(rel);
                if candidate.join("manifest.json").exists() {
                    return Some(candidate);
                }
            }
        }
    }
    // Development fallback: <repo>/content/factory_pack.
    let dev = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../content/factory_pack");
    if dev.join("manifest.json").exists() {
        if let Ok(canonical) = dev.canonicalize() {
            return Some(canonical);
        }
    }
    None
}

fn gain_param(name: &'static str) -> FloatParam {
    FloatParam::new(name, 1.0, FloatRange::Linear { min: 0.0, max: 1.5 })
        .with_value_to_string(formatters::v2s_f32_rounded(2))
}

#[derive(Params)]
pub struct SamplerParams {
    #[id = "volume"]
    pub volume: FloatParam,
    #[id = "gain_a"]
    pub gain_a: FloatParam,
    #[id = "gain_b"]
    pub gain_b: FloatParam,
    #[id = "gain_c"]
    pub gain_c: FloatParam,
    #[id = "gain_d"]
    pub gain_d: FloatParam,
    #[id = "swing"]
    pub swing: FloatParam,
    #[id = "tempo"]
    pub tempo: FloatParam,
    #[id = "sync_tempo"]
    pub sync_tempo: BoolParam,
    #[id = "sequencer"]
    pub sequencer: BoolParam,
}

impl Default for SamplerParams {
    fn default() -> Self {
        Self {
            volume: gain_param("Volume"),
            gain_a: gain_param("Group A Gain"),
            gain_b: gain_param("Group B Gain"),
            gain_c: gain_param("Group C Gain"),
            gain_d: gain_param("Group D Gain"),
            swing: FloatParam::new("Swing", 0.0, FloatRange::Linear { min: 0.0, max: 0.75 })
                .with_value_to_string(formatters::v2s_f32_percentage(0)),
            tempo: FloatParam::new("Tempo", 120.0, FloatRange::Linear { min: 40.0, max: 240.0 })
                .with_unit(" BPM")
                .with_value_to_string(formatters::v2s_f32_rounded(1)),
            sync_tempo: BoolParam::new("Sync to Host Tempo", true),
            sequencer: BoolParam::new("Sequencer follows Host Transport", true),
        }
    }
}

pub struct NoelSamplerVst {
    params: Arc<SamplerParams>,
    shared: Arc<SharedState>,
    gui_triggers: Arc<ArrayQueue<(u8, u8, u8)>>,
    engine: Option<Engine>,
    scratch: Vec<f32>,
    last_volume: Option<f32>,
    last_gains: [Option<f32>; 4],
    last_swing: Option<f32>,
    last_tempo: Option<f32>,
    engine_playing: bool,
    editor_state: Arc<nice_plug_egui::EguiEditorState>,
    repaint_notifier: nice_plug_egui::RepaintNotifier,
    initial_editor: Option<SamplerEditor>,
}

impl Default for NoelSamplerVst {
    fn default() -> Self {
        let params = Arc::new(SamplerParams::default());
        let shared = Arc::new(SharedState::new());
        let gui_triggers = Arc::new(ArrayQueue::new(64));
        let editor_state = nice_plug_egui::EguiEditorState::from_size(MIN_WINDOW_SIZE, 1.0);
        let repaint_notifier = nice_plug_egui::RepaintNotifier::new();
        let initial_editor = Some(SamplerEditor::new(
            params.clone(),
            shared.clone(),
            gui_triggers.clone(),
        ));
        Self {
            params,
            shared,
            gui_triggers,
            engine: None,
            scratch: Vec::with_capacity(2 * 4096),
            last_volume: None,
            last_gains: [None; 4],
            last_swing: None,
            last_tempo: None,
            engine_playing: false,
            editor_state,
            repaint_notifier,
            initial_editor,
        }
    }
}

fn midi_to_pad(note: u8) -> (u8, u8) {
    let idx = ((note as i32 - MIDI_BASE_NOTE).rem_euclid(48)) as u8;
    (idx / 12, idx % 12)
}

fn handle_note_event(engine: &mut Engine, event: NoteEvent<()>) {
    match event {
        NoteEvent::NoteOn { key, velocity, .. } => {
            let (group, pad) = midi_to_pad(key.number_or_middle_c());
            let velocity = ((velocity.clamp(0.0, 1.0) * 127.0).round() as i32).clamp(1, 127) as u8;
            engine.post_command(Command::PadDown { group, pad, velocity });
        }
        NoteEvent::NoteOff { key, .. } => {
            let (group, pad) = midi_to_pad(key.number_or_middle_c());
            engine.post_command(Command::PadUp { group, pad });
        }
        NoteEvent::Choke { .. } => {
            engine.post_command(Command::AllNotesOff);
        }
        _ => {}
    }
}

fn copy_interleaved(output: &mut [&mut [f32]], offset: usize, interleaved: &[f32]) {
    let channels = output.len();
    if channels == 0 {
        return;
    }
    let frames = interleaved.len() / 2;
    for i in 0..frames {
        let l = interleaved[i * 2];
        let r = interleaved[i * 2 + 1];
        if channels == 1 {
            output[0][offset + i] = 0.5 * (l + r);
        } else {
            output[0][offset + i] = l;
            output[1][offset + i] = r;
            for channel in output.iter_mut().skip(2) {
                channel[offset + i] = 0.0;
            }
        }
    }
}

impl Plugin for NoelSamplerVst {
    const NAME: &'static str = "Noel Sampler";
    const VENDOR: &'static str = "Daniel Poida";
    const URL: &'static str = "https://github.com/Daniel-Poida/noel-sampler";
    const EMAIL: &'static str = "the.eloy@gmail.com";
    const VERSION: &'static str = env!("CARGO_PKG_VERSION");

    const AUDIO_IO_LAYOUTS: &'static [AudioIOLayout] = &[AudioIOLayout {
        main_input_channels: None,
        main_output_channels: Some(new_nonzero_u32(2)),
        aux_input_ports: &[],
        aux_output_ports: &[],
        names: PortNames::const_default(),
    }];

    const MIDI_INPUT: MidiConfig = MidiConfig::Basic;
    const MIDI_OUTPUT: MidiConfig = MidiConfig::None;
    const SAMPLE_ACCURATE_AUTOMATION: bool = false;

    type Editor = nice_plug_egui::EguiEditor<SamplerEditor>;
    type SysExMessage = ();
    type BackgroundTask = ();

    fn params(&self) -> Arc<dyn Params> {
        self.params.clone()
    }

    fn editor(&mut self, _async_executor: AsyncExecutor<Self>) -> Option<Self::Editor> {
        nice_plug_egui::create_egui_editor(
            self.editor_state.clone(),
            self.repaint_notifier.clone(),
            nice_plug_egui::EguiNiceSettings::new().with_tile("Noel Sampler"),
            self.initial_editor.take()?,
        )
    }

    fn activate(
        &mut self,
        _audio_io_layout: &AudioIOLayout,
        buffer_config: &BufferConfig,
        _context: &mut impl ActivateContext<Self>,
    ) -> bool {
        let sample_rate = buffer_config.sample_rate.max(8_000.0) as u32;
        let Some(pack_dir) = resolve_pack_dir() else {
            nice_error!("Noel Sampler VST3: factory_pack not found");
            self.engine = None;
            return false;
        };
        let bank = match SampleBank::load_dir(&pack_dir) {
            Ok(bank) => Arc::new(bank),
            Err(err) => {
                nice_error!("Noel Sampler VST3: failed to load factory_pack: {err}");
                self.engine = None;
                return false;
            }
        };
        let mut engine = Engine::new(
            sample_rate,
            bank.clone(),
            command_queue(),
            self.shared.clone(),
        );
        apply_starter_kit(&mut engine, &bank);
        apply_demo_patterns(&mut engine);
        engine.set_tempo(self.params.tempo.value());
        self.engine = Some(engine);
        self.last_volume = None;
        self.last_gains = [None; 4];
        self.last_swing = None;
        self.last_tempo = None;
        self.engine_playing = false;
        if self.scratch.len() < 2 * 4096 {
            self.scratch = vec![0.0; 2 * 4096];
        }
        true
    }

    fn reset(&mut self) {
        if let Some(engine) = self.engine.as_mut() {
            engine.stop();
        }
        self.engine_playing = false;
    }

    fn deactivate(&mut self) {
        self.engine = None;
    }

    fn process(
        &mut self,
        buffer: &mut Buffer,
        _aux: &mut AuxiliaryBuffers,
        context: &mut impl ProcessContext<Self>,
    ) -> ProcessStatus {
        let frames = buffer.samples();
        if frames == 0 {
            return ProcessStatus::Normal;
        }
        let Some(engine) = self.engine.as_mut() else {
            for channel in buffer.as_slice() {
                channel.fill(0.0);
            }
            return ProcessStatus::Normal;
        };

        // GUI pad triggers (lock-free queue filled by the egui editor).
        while let Some((group, pad, velocity)) = self.gui_triggers.pop() {
            engine.post_command(Command::PadDown { group, pad, velocity });
        }

        // Parameters → engine commands (only when the value changed).
        let volume = self.params.volume.value();
        if self.last_volume != Some(volume) {
            self.last_volume = Some(volume);
            engine.post_command(Command::SetMasterGain(volume));
        }
        let gains = [
            self.params.gain_a.value(),
            self.params.gain_b.value(),
            self.params.gain_c.value(),
            self.params.gain_d.value(),
        ];
        for group in 0..4 {
            if self.last_gains[group] != Some(gains[group]) {
                self.last_gains[group] = Some(gains[group]);
                engine.post_command(Command::SetGroupGain {
                    group: group as u8,
                    gain: gains[group],
                });
            }
        }
        let swing = self.params.swing.value();
        if self.last_swing != Some(swing) {
            self.last_swing = Some(swing);
            engine.post_command(Command::SetSwing(swing));
        }

        // Host transport: start/stop the sequencer and follow host tempo.
        let (host_playing, host_tempo) = {
            let transport = context.transport();
            (transport.playing, transport.tempo)
        };
        let want_play = self.params.sequencer.value() && host_playing;
        if want_play != self.engine_playing {
            self.engine_playing = want_play;
            engine.post_command(if want_play {
                Command::Play
            } else {
                Command::Stop
            });
        }
        let target_tempo = if self.params.sync_tempo.value() {
            host_tempo.map(|tempo| tempo as f32).unwrap_or_else(|| self.params.tempo.value())
        } else {
            self.params.tempo.value()
        };
        let target_tempo = target_tempo.clamp(40.0, 399.0);
        if self.last_tempo != Some(target_tempo) {
            self.last_tempo = Some(target_tempo);
            engine.set_tempo(target_tempo);
        }

        // Sample-accurate MIDI handling: split the block at note event timings.
        let channels = buffer.channels();
        let output = buffer.as_slice();
        let mut next_event = context.next_event();
        let mut pos = 0usize;
        while pos < frames {
            while let Some(event) = next_event {
                if event.timing() as usize <= pos {
                    handle_note_event(engine, event);
                    next_event = context.next_event();
                } else {
                    break;
                }
            }
            let seg_end = next_event
                .map(|event| (event.timing() as usize).min(frames))
                .unwrap_or(frames);
            let seg_frames = seg_end.saturating_sub(pos).max(1).min(frames - pos);
            let needed = seg_frames * 2;
            if self.scratch.len() < needed {
                self.scratch.resize(needed, 0.0);
            }
            let segment = &mut self.scratch[..needed];
            engine.process_interleaved(segment, 2);
            copy_interleaved(output, pos, segment);
            pos += seg_frames;
            if seg_frames == 0 {
                break;
            }
            let _ = channels;
        }
        ProcessStatus::Normal
    }
}

impl Vst3Plugin for NoelSamplerVst {
    const VST3_CLASS_ID: [u8; 16] = *b"NoelSamplerVST3!";
    const VST3_SUBCATEGORIES: &'static [Vst3SubCategory] = &[
        Vst3SubCategory::Instrument,
        Vst3SubCategory::Sampler,
        Vst3SubCategory::Synth,
        Vst3SubCategory::Stereo,
    ];
}

nice_export_vst3!(NoelSamplerVst);

#[cfg(test)]
mod tests {
    use super::*;
    use nice_plug::midi::{Channel, Key, VoiceID};
    use std::sync::atomic::Ordering;

    #[test]
    fn midi_notes_map_to_all_48_pads() {
        assert_eq!(midi_to_pad(36), (0, 0));
        assert_eq!(midi_to_pad(47), (0, 11));
        assert_eq!(midi_to_pad(48), (1, 0));
        assert_eq!(midi_to_pad(60), (2, 0));
        assert_eq!(midi_to_pad(72), (3, 0));
        assert_eq!(midi_to_pad(83), (3, 11));
        assert_eq!(midi_to_pad(84), (0, 0));
    }

    #[test]
    fn starter_kit_and_midi_trigger_render_audio() {
        let pack = resolve_pack_dir().expect("factory_pack should be found");
        let bank = Arc::new(SampleBank::load_dir(&pack).expect("load factory_pack"));
        let shared = Arc::new(SharedState::new());
        let mut engine = Engine::new(48_000, bank.clone(), command_queue(), shared);
        apply_starter_kit(&mut engine, &bank);
        apply_demo_patterns(&mut engine);
        handle_note_event(
            &mut engine,
            NoteEvent::NoteOn {
                timing: 0,
                voice_id: VoiceID::Wildcard,
                channel: Channel::Wildcard,
                key: Key::Number(36),
                velocity: 1.0,
            },
        );
        let mut out = vec![0.0f32; 4800 * 2];
        engine.process_interleaved(&mut out, 2);
        let peak = out.iter().fold(0.0f32, |m, v| m.max(v.abs()));
        assert!(peak > 0.001, "expected audible audio, peak={peak}");
    }

    #[test]
    fn demo_groove_renders_when_transport_plays() {
        let pack = resolve_pack_dir().expect("factory_pack should be found");
        let bank = Arc::new(SampleBank::load_dir(&pack).expect("load factory_pack"));
        let shared = Arc::new(SharedState::new());
        let mut engine = Engine::new(48_000, bank.clone(), command_queue(), shared.clone());
        apply_starter_kit(&mut engine, &bank);
        apply_demo_patterns(&mut engine);
        engine.play();
        let mut out = vec![0.0f32; 4800 * 2];
        engine.process_interleaved(&mut out, 2);
        let peak = out.iter().fold(0.0f32, |m, v| m.max(v.abs()));
        assert!(peak > 0.001, "expected sequencer audio, peak={peak}");
        assert_eq!(shared.transport_state.load(Ordering::Relaxed), 1);
        assert!(shared.active_voices.load(Ordering::Relaxed) > 0);
    }
}
