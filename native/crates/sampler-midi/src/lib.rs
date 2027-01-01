//! MIDI parsing, routing and real device connections (CoreMIDI / WinMM / ALSA
//! through `midir` on desktop). Android/iOS hosts will provide their own
//! connection adapters behind the same routing API.

use std::sync::Arc;

use anyhow::{anyhow, Result};
use midir::{MidiInput as MidirInput, MidiInputConnection, MidiOutput as MidirOutput, MidiOutputConnection};
use sampler_model::midi_note_to_pad;
use serde::Serialize;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum MidiMessage {
    NoteOff { channel: u8, note: u8, velocity: u8 },
    NoteOn { channel: u8, note: u8, velocity: u8 },
    ControlChange { channel: u8, controller: u8, value: u8 },
    ProgramChange { channel: u8, program: u8 },
    PitchBend { channel: u8, value: u16 },
    Clock,
    Start,
    Continue,
    Stop,
    ActiveSensing,
    Other,
}

/// Parse a raw short MIDI message. Multi-byte SysEx is ignored (returns None).
pub fn parse_message(bytes: &[u8]) -> Option<MidiMessage> {
    let status = *bytes.first()?;
    if status < 0x80 {
        return None;
    }
    let channel = status & 0x0F;
    let data1 = *bytes.get(1).unwrap_or(&0) & 0x7F;
    let data2 = *bytes.get(2).unwrap_or(&0) & 0x7F;
    let msg = match status & 0xF0 {
        0x80 => MidiMessage::NoteOff { channel, note: data1, velocity: data2 },
        0x90 => {
            if data2 == 0 {
                MidiMessage::NoteOff { channel, note: data1, velocity: 0 }
            } else {
                MidiMessage::NoteOn { channel, note: data1, velocity: data2 }
            }
        }
        0xB0 => MidiMessage::ControlChange { channel, controller: data1, value: data2 },
        0xC0 => MidiMessage::ProgramChange { channel, program: data1 },
        0xE0 => MidiMessage::PitchBend {
            channel,
            value: (data1 as u16) | ((data2 as u16) << 7),
        },
        0xF0 => match status {
            0xF8 => MidiMessage::Clock,
            0xFA => MidiMessage::Start,
            0xFB => MidiMessage::Continue,
            0xFC => MidiMessage::Stop,
            0xFE => MidiMessage::ActiveSensing,
            _ => MidiMessage::Other,
        },
        _ => MidiMessage::Other,
    };
    Some(msg)
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum MidiAction {
    PadDown { pad: u8, velocity: u8, channel: u8, note: u8 },
    PadUp { pad: u8, channel: u8, note: u8 },
    Clock,
    Start,
    Continue,
    Stop,
    ControlChange { controller: u8, value: u8, channel: u8 },
    PitchBend { value: u16, channel: u8 },
    ProgramChange { program: u8, channel: u8 },
    Other,
}

/// Routing: any MIDI note maps to one of the 12 pads (wrapping by octave).
/// `channel_filter` is 0-based (0..15); None accepts all channels.
pub fn route_message(bytes: &[u8], channel_filter: Option<u8>) -> Option<MidiAction> {
    let msg = parse_message(bytes)?;
    let channel_ok = |ch: u8| channel_filter.map(|f| f & 0x0F == ch).unwrap_or(true);
    let action = match msg {
        MidiMessage::NoteOn { channel, note, velocity } if channel_ok(channel) => MidiAction::PadDown {
            pad: midi_note_to_pad(note) as u8,
            velocity,
            channel,
            note,
        },
        MidiMessage::NoteOff { channel, note, .. } if channel_ok(channel) => MidiAction::PadUp {
            pad: midi_note_to_pad(note) as u8,
            channel,
            note,
        },
        MidiMessage::ControlChange { channel, controller, value } if channel_ok(channel) => {
            MidiAction::ControlChange { controller, value, channel }
        }
        MidiMessage::PitchBend { channel, value } if channel_ok(channel) => {
            MidiAction::PitchBend { value, channel }
        }
        MidiMessage::ProgramChange { channel, program } if channel_ok(channel) => {
            MidiAction::ProgramChange { program, channel }
        }
        MidiMessage::Clock => MidiAction::Clock,
        MidiMessage::Start => MidiAction::Start,
        MidiMessage::Continue => MidiAction::Continue,
        MidiMessage::Stop => MidiAction::Stop,
        _ => MidiAction::Other,
    };
    Some(action)
}

pub fn note_on_bytes(channel: u8, note: u8, velocity: u8) -> [u8; 3] {
    [0x90 | (channel & 0x0F), note & 0x7F, velocity & 0x7F]
}

pub fn note_off_bytes(channel: u8, note: u8) -> [u8; 3] {
    [0x80 | (channel & 0x0F), note & 0x7F, 0]
}

#[derive(Clone, Debug, Serialize)]
pub struct MidiStatus {
    pub inputs: Vec<String>,
    pub outputs: Vec<String>,
    pub connected_input: Option<String>,
    pub connected_output: Option<String>,
}

/// Desktop MIDI connection manager. The UI/MIDI callback receives raw bytes and
/// forwards them to the engine command queue without blocking the audio thread.
pub struct MidiService {
    input_connection: Option<MidiInputConnection<()>>,
    output_connection: Option<MidiOutputConnection>,
    connected_input: Option<String>,
    connected_output: Option<String>,
    input_name: String,
    output_name: String,
}

impl Default for MidiService {
    fn default() -> Self {
        Self::new()
    }
}

impl MidiService {
    pub fn new() -> Self {
        Self {
            input_connection: None,
            output_connection: None,
            connected_input: None,
            connected_output: None,
            input_name: "Noel Sampler Input".to_string(),
            output_name: "Noel Sampler Output".to_string(),
        }
    }

    pub fn list_ports() -> Result<(Vec<String>, Vec<String>)> {
        let input = MidirInput::new("Noel Sampler Probe In")
            .map_err(|e| anyhow!("MIDI input init failed: {e}"))?;
        let inputs: Vec<String> = input
            .ports()
            .iter()
            .filter_map(|p| input.port_name(p).ok())
            .collect();
        let output = MidirOutput::new("Noel Sampler Probe Out")
            .map_err(|e| anyhow!("MIDI output init failed: {e}"))?;
        let outputs: Vec<String> = output
            .ports()
            .iter()
            .filter_map(|p| output.port_name(p).ok())
            .collect();
        Ok((inputs, outputs))
    }

    pub fn status(&self) -> MidiStatus {
        let (inputs, outputs) = Self::list_ports().unwrap_or_default();
        MidiStatus {
            inputs,
            outputs,
            connected_input: self.connected_input.clone(),
            connected_output: self.connected_output.clone(),
        }
    }

    pub fn connect_input<F>(&mut self, index: usize, callback: F) -> Result<String>
    where
        F: FnMut(&[u8]) + Send + 'static,
    {
        self.disconnect_input();
        let input = MidirInput::new(&self.input_name)
            .map_err(|e| anyhow!("MIDI input init failed: {e}"))?;
        let ports = input.ports();
        let port = ports
            .get(index)
            .ok_or_else(|| anyhow!("MIDI input port {index} not found ({} available)", ports.len()))?
            .clone();
        let name = input
            .port_name(&port)
            .unwrap_or_else(|_| format!("MIDI Input {index}"));
        let mut cb = callback;
        let conn = input
            .connect(
                &port,
                "noel-sampler-in",
                move |_timestamp, message, _| cb(message),
                (),
            )
            .map_err(|e| anyhow!("MIDI input connect failed: {e}"))?;
        self.input_connection = Some(conn);
        self.connected_input = Some(name.clone());
        Ok(name)
    }

    pub fn connect_output(&mut self, index: usize) -> Result<String> {
        self.disconnect_output();
        let output = MidirOutput::new(&self.output_name)
            .map_err(|e| anyhow!("MIDI output init failed: {e}"))?;
        let ports = output.ports();
        let port = ports
            .get(index)
            .ok_or_else(|| anyhow!("MIDI output port {index} not found ({} available)", ports.len()))?
            .clone();
        let name = output
            .port_name(&port)
            .unwrap_or_else(|_| format!("MIDI Output {index}"));
        let conn = output
            .connect(&port, "noel-sampler-out")
            .map_err(|e| anyhow!("MIDI output connect failed: {e}"))?;
        self.output_connection = Some(conn);
        self.connected_output = Some(name.clone());
        Ok(name)
    }

    pub fn disconnect_input(&mut self) {
        self.input_connection = None;
        self.connected_input = None;
    }

    pub fn disconnect_output(&mut self) {
        self.output_connection = None;
        self.connected_output = None;
    }

    pub fn disconnect_all(&mut self) {
        self.disconnect_input();
        self.disconnect_output();
    }

    pub fn output_connected(&self) -> bool {
        self.output_connection.is_some()
    }

    pub fn input_connected(&self) -> bool {
        self.input_connection.is_some()
    }

    pub fn send_raw(&mut self, bytes: &[u8]) -> Result<()> {
        match self.output_connection.as_mut() {
            Some(conn) => conn
                .send(bytes)
                .map_err(|e| anyhow!("MIDI send failed: {e}")),
            None => Err(anyhow!("MIDI output is not connected")),
        }
    }

    pub fn send_note_on(&mut self, channel: u8, note: u8, velocity: u8) -> Result<()> {
        self.send_raw(&note_on_bytes(channel, note, velocity))
    }

    pub fn send_note_off(&mut self, channel: u8, note: u8) -> Result<()> {
        self.send_raw(&note_off_bytes(channel, note))
    }
}

/// Test/dev helper: consumes bytes from a callback and turns them into actions.
pub struct MidiRouter {
    pub channel_filter: Option<u8>,
    actions: Arc<std::sync::Mutex<Vec<MidiAction>>>,
}

impl MidiRouter {
    pub fn new(channel_filter: Option<u8>) -> Self {
        Self {
            channel_filter,
            actions: Arc::new(std::sync::Mutex::new(Vec::new())),
        }
    }

    pub fn handle(&self, bytes: &[u8]) {
        if let Some(action) = route_message(bytes, self.channel_filter) {
            self.actions.lock().unwrap().push(action);
        }
    }

    pub fn take(&self) -> Vec<MidiAction> {
        std::mem::take(&mut *self.actions.lock().unwrap())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_note_on_off_and_zero_velocity() {
        assert_eq!(
            parse_message(&[0x90, 60, 100]),
            Some(MidiMessage::NoteOn { channel: 0, note: 60, velocity: 100 })
        );
        assert_eq!(
            parse_message(&[0x93, 60, 0]),
            Some(MidiMessage::NoteOff { channel: 3, note: 60, velocity: 0 })
        );
        assert_eq!(parse_message(&[0xF8]), Some(MidiMessage::Clock));
        assert_eq!(parse_message(&[0xFA]), Some(MidiMessage::Start));
        assert_eq!(parse_message(&[0xFC]), Some(MidiMessage::Stop));
    }

    #[test]
    fn routes_any_octave_to_twelve_pads() {
        // Note 36 -> pad 0, note 38 -> pad 2, note 48 -> pad 0.
        match route_message(&[0x90, 38, 90], None).unwrap() {
            MidiAction::PadDown { pad, velocity, channel, .. } => {
                assert_eq!(pad, 2);
                assert_eq!(velocity, 90);
                assert_eq!(channel, 0);
            }
            other => panic!("unexpected {other:?}"),
        }
        assert!(matches!(
            route_message(&[0x99, 60, 100], None).unwrap(),
            MidiAction::PadDown { pad: 0, channel: 9, .. }
        ));
        assert!(matches!(
            route_message(&[0x85, 38, 0], None).unwrap(),
            MidiAction::PadUp { pad: 2, .. }
        ));
    }

    #[test]
    fn channel_filter_blocks_other_channels() {
        assert!(matches!(
            route_message(&[0x99, 38, 100], Some(9)),
            Some(MidiAction::PadDown { pad: 2, .. })
        ));
        assert!(matches!(
            route_message(&[0x90, 38, 100], Some(9)),
            Some(MidiAction::Other)
        ));
    }

    #[test]
    fn builds_note_bytes() {
        assert_eq!(note_on_bytes(9, 36, 110), [0x99, 36, 110]);
        assert_eq!(note_off_bytes(9, 36), [0x89, 36, 0]);
    }

    #[test]
    fn router_collects_actions() {
        let router = MidiRouter::new(None);
        router.handle(&[0x90, 36, 80]);
        router.handle(&[0xF8]);
        let actions = router.take();
        assert_eq!(actions.len(), 2);
        assert!(matches!(actions[0], MidiAction::PadDown { pad: 0, .. }));
        assert_eq!(actions[1], MidiAction::Clock);
    }
}
