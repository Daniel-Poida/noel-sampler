//! Desktop real-time audio host for Phase 0 (macOS CoreAudio, Windows WASAPI,
//! Linux ALSA). Mobile hosts (AVAudioEngine / Oboe) call the same Engine.

use anyhow::{anyhow, Result};
use cpal::traits::{DeviceTrait, HostTrait, StreamTrait};
use cpal::{FromSample, Sample, SampleFormat, SizedSample, StreamConfig};
use sampler_engine::{Engine, MAX_BLOCK_FRAMES};

pub struct AudioHost {
    _stream: cpal::Stream,
    pub sample_rate: u32,
    pub channels: u16,
    pub device_name: String,
}

impl AudioHost {
    /// Start the default output device. `make_engine` is called once with the
    /// actual device sample rate and channel count, and the engine is moved into
    /// the real-time callback. It is dropped when the stream is stopped.
    pub fn start<F, M>(make_engine: M, on_error: F) -> Result<Self>
    where
        F: FnMut(String) + Send + 'static,
        M: FnOnce(u32, usize) -> Engine,
    {
        let host = cpal::default_host();
        let device = host
            .default_output_device()
            .ok_or_else(|| anyhow!("no default audio output device"))?;
        let device_name = device.name().unwrap_or_else(|_| "default".into());
        let supported = device
            .default_output_config()
            .map_err(|e| anyhow!("default output config failed: {e}"))?;
        let sample_format = supported.sample_format();
        let config: StreamConfig = supported.into();
        let channels = config.channels as usize;
        let sample_rate = config.sample_rate.0;
        let mut engine = Some(make_engine(sample_rate, channels));

        let error_slot = std::sync::Arc::new(std::sync::Mutex::new(on_error));
        let err_fn = {
            let error_slot = error_slot.clone();
            move |err| {
                let msg = format!("audio stream error: {err}");
                if let Ok(mut cb) = error_slot.lock() {
                    cb(msg);
                }
            }
        };

        let stream = match sample_format {
            SampleFormat::F32 => device.build_output_stream(
                &config,
                move |data: &mut [f32], _| {
                    if let Some(engine) = engine.as_mut() {
                        render_device(data, channels, engine);
                    }
                },
                err_fn,
                None,
            )?,
            SampleFormat::I16 => device.build_output_stream(
                &config,
                move |data: &mut [i16], _| {
                    if let Some(engine) = engine.as_mut() {
                        render_device(data, channels, engine);
                    }
                },
                err_fn,
                None,
            )?,
            SampleFormat::U16 => device.build_output_stream(
                &config,
                move |data: &mut [u16], _| {
                    if let Some(engine) = engine.as_mut() {
                        render_device(data, channels, engine);
                    }
                },
                err_fn,
                None,
            )?,
            other => return Err(anyhow!("unsupported output sample format: {other:?}")),
        };
        stream.play().map_err(|e| anyhow!("audio stream play failed: {e}"))?;
        Ok(Self {
            _stream: stream,
            sample_rate,
            channels: channels as u16,
            device_name,
        })
    }
}

fn render_device<T>(data: &mut [T], channels: usize, engine: &mut Engine)
where
    T: Sample + SizedSample + FromSample<f32>,
{
    if channels == 0 {
        return;
    }
    let mut tmp = [0.0_f32; MAX_BLOCK_FRAMES * 2];
    let chunk_frames = MAX_BLOCK_FRAMES;
    for chunk in data.chunks_mut(channels * chunk_frames) {
        let frames = chunk.len() / channels;
        if frames == 0 {
            continue;
        }
        engine.process_interleaved(&mut tmp[..frames * 2], 2);
        for f in 0..frames {
            let l = tmp[f * 2];
            let r = tmp[f * 2 + 1];
            for ch in 0..channels {
                let s = if channels == 1 {
                    0.5 * (l + r)
                } else if ch == 0 {
                    l
                } else if ch == 1 {
                    r
                } else {
                    0.0
                };
                chunk[f * channels + ch] = T::from_sample(s);
            }
        }
    }
}
