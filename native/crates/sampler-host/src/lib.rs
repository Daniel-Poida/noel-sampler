//! Desktop real-time audio host for Phase 0 (macOS CoreAudio, Windows WASAPI,
//! Linux ALSA). Mobile hosts (AVAudioEngine / Oboe) call the same Engine.

use anyhow::{anyhow, Result};
use std::sync::atomic::{AtomicU32, Ordering};
use std::sync::{Arc, Mutex};

use cpal::traits::{DeviceTrait, HostTrait, StreamTrait};
use cpal::{FromSample, Sample, SampleFormat, SizedSample, StreamConfig};
use sampler_engine::{Engine, MAX_BLOCK_FRAMES};

pub struct AudioHost {
    stream: cpal::Stream,
    pub sample_rate: u32,
    pub channels: u16,
    pub device_name: String,
}

impl AudioHost {
    /// Suspends rendering without dropping the engine (used when the app goes
    /// to background or the audio session is interrupted).
    pub fn pause(&mut self) -> Result<()> {
        self.stream
            .pause()
            .map_err(|e| anyhow!("audio pause failed: {e}"))
    }

    /// Restarts rendering on the existing stream, preserving the whole engine
    /// state (patterns, pads, effects). Always performs a stop/start cycle
    /// because cpal keeps its own `playing` flag set across iOS audio-session
    /// interruptions and would otherwise make `play()` a no-op.
    pub fn resume(&mut self) -> Result<()> {
        let _ = self.stream.pause();
        self.stream
            .play()
            .map_err(|e| anyhow!("audio resume failed: {e}"))
    }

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
            stream,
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


/// Shared buffer receiving captured input frames from the cpal input callback.
pub struct CaptureSink {
    pub samples: Mutex<Vec<f32>>,
    pub sample_rate: AtomicU32,
    pub channels: AtomicU32,
}

impl CaptureSink {
    pub fn new() -> Arc<Self> {
        Arc::new(Self {
            samples: Mutex::new(Vec::new()),
            sample_rate: AtomicU32::new(48_000),
            channels: AtomicU32::new(1),
        })
    }

    pub fn take(&self) -> (Vec<f32>, u32, u32) {
        let mut guard = self.samples.lock().unwrap_or_else(|e| e.into_inner());
        let data = std::mem::take(&mut *guard);
        (
            data,
            self.sample_rate.load(Ordering::Relaxed),
            self.channels.load(Ordering::Relaxed),
        )
    }
}

/// Active microphone / line-in capture stream (desktop via cpal).
pub struct InputCapture {
    _stream: cpal::Stream,
    pub sink: Arc<CaptureSink>,
    pub sample_rate: u32,
    pub channels: u16,
    pub device_name: String,
}

impl InputCapture {
    /// Start capturing from the default input device.
    /// source: 0 = LR stereo (or mono if device is mono), 1 = L, 2 = R, 3 = C.
    pub fn start<F>(source: u8, on_error: F) -> Result<Self>
    where
        F: FnMut(String) + Send + 'static,
    {
        let host = cpal::default_host();
        let device = host
            .default_input_device()
            .ok_or_else(|| anyhow!("no default audio input device"))?;
        let device_name = device.name().unwrap_or_else(|_| "default input".into());
        let supported = device
            .default_input_config()
            .map_err(|e| anyhow!("default input config failed: {e}"))?;
        let sample_format = supported.sample_format();
        let config: StreamConfig = supported.into();
        let channels = config.channels as usize;
        let sample_rate = config.sample_rate.0;
        let sink = CaptureSink::new();
        let stereo_lr = source == 0 && channels >= 2;
        sink.sample_rate.store(sample_rate, Ordering::Relaxed);
        sink.channels.store(if stereo_lr { 2 } else { 1 }, Ordering::Relaxed);

        let error_slot = Arc::new(Mutex::new(on_error));
        let err_fn = {
            let error_slot = error_slot.clone();
            move |err| {
                let msg = format!("input stream error: {err}");
                if let Ok(mut cb) = error_slot.lock() {
                    cb(msg);
                }
            }
        };
        let cb_sink = sink.clone();
        let callback = move |data: &[f32], _: &cpal::InputCallbackInfo| {
            capture_frames(data, channels, source, &cb_sink);
        };
        let stream = match sample_format {
            SampleFormat::F32 => device.build_input_stream(
                &config,
                move |data: &[f32], info| callback(data, info),
                err_fn,
                None,
            )?,
            SampleFormat::I16 => {
                let cb_sink = sink.clone();
                device.build_input_stream(
                    &config,
                    move |data: &[i16], _| {
                        let src: Vec<f32> = data.iter().map(|&v| v as f32 / 32768.0).collect();
                        capture_frames(&src, channels, source, &cb_sink);
                    },
                    err_fn,
                    None,
                )?
            }
            SampleFormat::U16 => {
                let cb_sink = sink.clone();
                device.build_input_stream(
                    &config,
                    move |data: &[u16], _| {
                        let src: Vec<f32> =
                            data.iter().map(|&v| (v as f32 - 32768.0) / 32768.0).collect();
                        capture_frames(&src, channels, source, &cb_sink);
                    },
                    err_fn,
                    None,
                )?
            }
            other => return Err(anyhow!("unsupported input sample format: {other:?}")),
        };
        stream
            .play()
            .map_err(|e| anyhow!("input stream play failed: {e}"))?;
        Ok(Self {
            _stream: stream,
            sink,
            sample_rate,
            channels: channels as u16,
            device_name,
        })
    }
}

fn capture_frames(data: &[f32], channels: usize, source: u8, sink: &CaptureSink) {
    if channels == 0 {
        return;
    }
    let mut out = sink.samples.lock().unwrap_or_else(|e| e.into_inner());
    for frame in data.chunks(channels) {
        if frame.is_empty() {
            continue;
        }
        let l = frame[0];
        let r = if channels > 1 { frame[1] } else { l };
        match source {
            0 if channels > 1 => {
                out.push(l);
                out.push(r);
            }
            1 => out.push(l),
            2 => out.push(r),
            _ => out.push((l + r) * 0.5),
        }
    }
}
