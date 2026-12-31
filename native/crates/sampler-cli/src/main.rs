use std::io::{self, Read};
use std::path::PathBuf;
use std::sync::atomic::Ordering;
use std::sync::Arc;
use std::time::Duration;

use anyhow::{bail, Context, Result};
use sampler_assets::{build_pack, verify_pack, write_wav_i16, SampleBank};
use sampler_engine::{command_queue, Command, Engine, SharedState};
use sampler_ffi::apply_starter_setup;
use sampler_host::AudioHost;
use sampler_midi::{route_message, MidiAction, MidiService};
use sampler_model::FACTORY_SAMPLE_RATE;

fn arg_value(args: &[String], flag: &str) -> Option<String> {
    args.iter()
        .position(|a| a == flag)
        .and_then(|i| args.get(i + 1))
        .cloned()
}

fn has_flag(args: &[String], flag: &str) -> bool {
    args.iter().any(|a| a == flag)
}

fn human_mb(bytes: usize) -> f32 {
    bytes as f32 / 1_000_000.0
}

fn main() -> Result<()> {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let Some(cmd) = args.first().map(String::as_str) else {
        print_help();
        return Ok(());
    };
    let rest = &args[1..];
    match cmd {
        "pack" => cmd_pack(rest),
        "verify" => cmd_verify(rest),
        "render" => cmd_render(rest),
        "midi-list" => cmd_midi_list(),
        "play" => cmd_play(rest),
        "help" | "--help" | "-h" => {
            print_help();
            Ok(())
        }
        other => bail!("unknown command: {other} (run `sampler-cli help`)"),
    }
}

fn print_help() {
    println!(
        "sampler-cli — Noel Sampler Phase 0 tools\n\
         \n\
         Commands:\n\
           pack [--raw <dir>] [--out <dir>] [--force]   Build compact factory pack (strips ID3)\n\
           verify [--pack <dir>]                        Verify factory pack\n\
           render [--pack <dir>] [--out <file>] [--seconds N]  Render original demo groove offline\n\
           midi-list                                    List available MIDI input/output ports\n\
           play [--pack <dir>] [--seconds N] [--midi-in N] [--midi-out N]  Live audio + demo\n"
    );
}

fn default_pack() -> PathBuf {
    PathBuf::from("content/factory_pack")
}

fn default_raw() -> PathBuf {
    PathBuf::from("Noel sounds")
}

fn cmd_pack(args: &[String]) -> Result<()> {
    let raw = arg_value(args, "--raw").map(PathBuf::from).unwrap_or_else(default_raw);
    let out = arg_value(args, "--out").map(PathBuf::from).unwrap_or_else(default_pack);
    let manifest = out.join("manifest.json");
    if manifest.is_file() && !has_flag(args, "--force") {
        println!("pack already exists at {} (use --force to rebuild)", out.display());
        return cmd_verify(&["--pack".into(), out.display().to_string()]);
    }
    if !raw.is_dir() {
        bail!("raw sample folder not found: {}", raw.display());
    }
    let pack = build_pack(&raw, &out).with_context(|| format!("build pack into {}", out.display()))?;
    let rom = pack.samples.iter().filter(|s| s.category != "kits").count();
    let kits = pack.samples.len() - rom;
    let total_frames: u64 = pack.samples.iter().map(|s| s.frames).sum();
    println!(
        "built pack: {} samples ({} ROM + {} KITS), {:.1} s audio, manifest {}",
        pack.samples.len(),
        rom,
        kits,
        total_frames as f32 / FACTORY_SAMPLE_RATE as f32,
        manifest.display()
    );
    cmd_verify(&["--pack".into(), out.display().to_string()])
}

fn cmd_verify(args: &[String]) -> Result<()> {
    let pack_dir = arg_value(args, "--pack").map(PathBuf::from).unwrap_or_else(default_pack);
    verify_pack(&pack_dir)?;
    let bank = SampleBank::load_dir(&pack_dir)?;
    let total_bytes = bank.total_bytes();
    let duration: f32 = bank.samples.iter().map(|s| s.buffer.frames as f32 / s.buffer.sample_rate as f32).sum();
    println!(
        "pack OK: {} samples, {:.1} MB decoded f32, {:.1} s total",
        bank.len(),
        human_mb(total_bytes),
        duration
    );
    Ok(())
}

fn cmd_render(args: &[String]) -> Result<()> {
    let pack_dir = arg_value(args, "--pack").map(PathBuf::from).unwrap_or_else(default_pack);
    let out = arg_value(args, "--out")
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from("artifacts/phase0-demo.wav"));
    let seconds: f32 = arg_value(args, "--seconds")
        .and_then(|v| v.parse().ok())
        .unwrap_or(6.0);
    let bank = Arc::new(SampleBank::load_dir(&pack_dir)?);
    let commands = command_queue();
    let shared = Arc::new(SharedState::new());
    let mut engine = Engine::new(FACTORY_SAMPLE_RATE, bank.clone(), commands.clone(), shared.clone());
    apply_starter_setup(&mut engine, &bank);
    engine.set_tempo(120.0);
    engine.play();
    let frames = (seconds * FACTORY_SAMPLE_RATE as f32) as usize;
    let mut out_data = vec![0.0_f32; frames * 2];
    engine.process_interleaved(&mut out_data, 2);
    let peak = out_data.iter().fold(0.0_f32, |a, b| a.max(b.abs()));
    let rms = (out_data.iter().map(|v| v * v).sum::<f32>() / out_data.len() as f32).sqrt();
    write_wav_i16(&out, FACTORY_SAMPLE_RATE, 2, &out_data)?;
    let telemetry = shared.read();
    println!(
        "rendered {} frames ({:.2} s) to {} | peak {:.3} rms {:.4} notes {} voices {}",
        frames,
        seconds,
        out.display(),
        peak,
        rms,
        telemetry.notes_triggered,
        telemetry.active_voices
    );
    Ok(())
}

fn cmd_midi_list() -> Result<()> {
    let (inputs, outputs) = MidiService::list_ports()?;
    println!("MIDI inputs ({}):", inputs.len());
    for (i, name) in inputs.iter().enumerate() {
        println!("  [{i}] {name}");
    }
    println!("MIDI outputs ({}):", outputs.len());
    for (i, name) in outputs.iter().enumerate() {
        println!("  [{i}] {name}");
    }
    Ok(())
}

fn cmd_play(args: &[String]) -> Result<()> {
    let pack_dir = arg_value(args, "--pack").map(PathBuf::from).unwrap_or_else(default_pack);
    let seconds: f32 = arg_value(args, "--seconds")
        .and_then(|v| v.parse().ok())
        .unwrap_or(6.0);
    let midi_in: Option<usize> = arg_value(args, "--midi-in").and_then(|v| v.parse().ok());
    let midi_out: Option<usize> = arg_value(args, "--midi-out").and_then(|v| v.parse().ok());
    let bank = Arc::new(SampleBank::load_dir(&pack_dir)?);
    let commands = command_queue();
    let shared = Arc::new(SharedState::new());
    let make_commands = commands.clone();
    let make_shared = shared.clone();
    let make_bank = bank.clone();
    let host = AudioHost::start(
        move |sample_rate, _channels| {
            let mut engine = Engine::new(sample_rate, make_bank.clone(), make_commands, make_shared);
            apply_starter_setup(&mut engine, &make_bank);
            engine.set_tempo(120.0);
            engine
        },
        |err| eprintln!("{err}"),
    )?;
    println!(
        "audio: {} @ {} Hz, {} ch",
        host.device_name, host.sample_rate, host.channels
    );
    let _ = commands.push(Command::Play);

    let mut midi = MidiService::new();
    if let Some(index) = midi_in {
        let cmds = commands.clone();
        let shared_in = shared.clone();
        let name = midi.connect_input(index, move |bytes| {
            let group = shared_in.active_group.load(Ordering::Relaxed);
            match route_message(bytes, None) {
                Some(MidiAction::PadDown { pad, velocity, .. }) => {
                    let _ = cmds.push(Command::PadDown { group, pad, velocity });
                }
                Some(MidiAction::PadUp { pad, .. }) => {
                    let _ = cmds.push(Command::PadUp { group, pad });
                }
                Some(MidiAction::Start) | Some(MidiAction::Continue) => {
                    let _ = cmds.push(Command::Play);
                }
                Some(MidiAction::Stop) => {
                    let _ = cmds.push(Command::Stop);
                }
                _ => {}
            }
        })?;
        println!("MIDI input connected: {name}");
    }
    if let Some(index) = midi_out {
        let name = midi.connect_output(index)?;
        println!("MIDI output connected: {name}");
    }

    if seconds > 0.0 {
        std::thread::sleep(Duration::from_secs_f32(seconds));
        let t = shared.read();
        println!(
            "played {:.1} s | notes {} voices {} peak L/R {:.3}/{:.3}",
            seconds, t.notes_triggered, t.active_voices, t.peak_left, t.peak_right
        );
    } else {
        println!("playing; press Enter to stop");
        let mut buf = String::new();
        let _ = io::stdin().read_to_string(&mut buf);
    }
    drop(host);
    Ok(())
}
