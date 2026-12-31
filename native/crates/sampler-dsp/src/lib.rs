//! Real-time-safe DSP primitives shared by the engine and tools.

pub mod master_fx;
pub mod punch;
pub use punch::primitives::{exp_map, SvfMode, TptSvf};

use std::f32::consts::PI;

/// Decoded audio buffer, always held in memory for allocation-free playback.
#[derive(Clone, Debug)]
pub struct SampleBuffer {
    pub sample_rate: u32,
    pub channels: u16,
    pub frames: usize,
    /// Interleaved f32 samples.
    pub data: Vec<f32>,
}

impl SampleBuffer {
    pub fn from_interleaved(sample_rate: u32, channels: u16, data: Vec<f32>) -> Self {
        let ch = channels.max(1) as usize;
        let frames = data.len() / ch;
        Self {
            sample_rate,
            channels: ch as u16,
            frames,
            data,
        }
    }

    pub fn mono(sample_rate: u32, data: Vec<f32>) -> Self {
        let frames = data.len();
        Self {
            sample_rate,
            channels: 1,
            frames,
            data,
        }
    }

    #[inline]
    pub fn is_stereo(&self) -> bool {
        self.channels >= 2
    }

    /// Cubic Hermite interpolation. `pos` is a fractional frame index.
    #[inline]
    pub fn sample_channel(&self, pos: f64, channel: usize) -> f32 {
        if self.frames == 0 {
            return 0.0;
        }
        let ch = channel.min(self.channels as usize - 1);
        let i = pos.floor() as isize;
        let frac = (pos - i as f64) as f32;
        if i < 0 || i as usize >= self.frames {
            return 0.0;
        }
        let idx = |frame: isize| -> f32 {
            if frame < 0 || frame as usize >= self.frames {
                0.0
            } else {
                self.data[frame as usize * self.channels as usize + ch]
            }
        };
        let xm1 = idx(i - 1);
        let x0 = idx(i);
        let x1 = idx(i + 1);
        let x2 = idx(i + 2);
        // 4-point, 3rd-order Hermite (Catmull-Rom slopes).
        let c0 = x0;
        let c1 = 0.5 * (x1 - xm1);
        let c2 = xm1 - 2.5 * x0 + 2.0 * x1 - 0.5 * x2;
        let c3 = 0.5 * (x2 - xm1) + 1.5 * (x0 - x1);
        ((c3 * frac + c2) * frac + c1) * frac + c0
    }

    #[inline]
    pub fn sample_stereo(&self, pos: f64) -> (f32, f32) {
        if self.is_stereo() {
            (
                self.sample_channel(pos, 0),
                self.sample_channel(pos, 1),
            )
        } else {
            let s = self.sample_channel(pos, 0);
            (s, s)
        }
    }
}

/// Linear attack / sustain / exponential-free linear release envelope.
#[derive(Clone, Debug)]
pub struct Envelope {
    stage: Stage,
    level: f32,
    attack_step: f32,
    release_step: f32,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Stage {
    Idle,
    Attack,
    Sustain,
    Release,
}

impl Envelope {
    pub fn new(sample_rate: f32, attack_sec: f32, release_sec: f32) -> Self {
        let sr = sample_rate.max(1.0);
        let attack = attack_sec.max(0.0);
        let release = release_sec.max(0.0005);
        Self {
            stage: Stage::Idle,
            level: 0.0,
            attack_step: if attack <= 0.0001 { 1.0 } else { 1.0 / (attack * sr) },
            release_step: 1.0 / (release * sr),
        }
    }

    pub fn trigger(&mut self) {
        self.level = 0.0;
        self.stage = if self.attack_step >= 1.0 {
            self.level = 1.0;
            Stage::Sustain
        } else {
            Stage::Attack
        };
    }

    pub fn note_off(&mut self) {
        if self.stage != Stage::Idle {
            self.stage = Stage::Release;
        }
    }

    #[inline]
    pub fn next(&mut self) -> f32 {
        match self.stage {
            Stage::Idle => 0.0,
            Stage::Attack => {
                self.level += self.attack_step;
                if self.level >= 1.0 {
                    self.level = 1.0;
                    self.stage = Stage::Sustain;
                }
                self.level
            }
            Stage::Sustain => 1.0,
            Stage::Release => {
                self.level -= self.release_step;
                if self.level <= 0.0 {
                    self.level = 0.0;
                    self.stage = Stage::Idle;
                }
                self.level
            }
        }
    }

    #[inline]
    pub fn is_finished(&self) -> bool {
        self.stage == Stage::Idle
    }

    #[inline]
    pub fn level(&self) -> f32 {
        self.level
    }

    #[inline]
    pub fn is_releasing(&self) -> bool {
        self.stage == Stage::Release
    }

    /// Force a short de-click release by replacing the release slope.
    pub fn fast_release(&mut self, sample_rate: f32, seconds: f32) {
        if self.stage != Stage::Idle {
            let sr = sample_rate.max(1.0);
            self.release_step = 1.0 / (seconds.max(0.0005) * sr);
            self.stage = Stage::Release;
        }
    }
}

/// Equal-gain balance: center = 1.0 on both channels, hard pan = 0 on the other.
#[inline]
pub fn pan_gains(pan: f32) -> (f32, f32) {
    let p = pan.clamp(-1.0, 1.0);
    let gain_l = if p > 0.0 { 1.0 - p } else { 1.0 };
    let gain_r = if p < 0.0 { 1.0 + p } else { 1.0 };
    (gain_l, gain_r)
}

#[inline]
pub fn semitone_ratio(semitones: f32) -> f32 {
    2.0_f32.powf(semitones / 12.0)
}

/// Soft limiter used on the master bus; transparent for low levels.
#[inline]
pub fn soft_limit(x: f32) -> f32 {
    if x > 0.94 {
        0.94 + 0.05 * ((x - 0.94) * 2.0).tanh()
    } else if x < -0.94 {
        -0.94 - 0.05 * ((-x - 0.94) * 2.0).tanh()
    } else {
        x
    }
}

/// Cosine crossfade gain in [0, 1] for fractional position.
#[inline]
pub fn cosine_gain(fraction: f32) -> f32 {
    0.5 - 0.5 * (fraction.clamp(0.0, 1.0) * PI).cos()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn envelope_attacks_sustains_and_releases_to_idle() {
        let mut env = Envelope::new(1000.0, 0.01, 0.01);
        env.trigger();
        let mut last = 0.0;
        for _ in 0..10 {
            last = env.next();
        }
        assert!((last - 1.0).abs() < 1e-5, "attack should reach 1.0, got {last}");
        assert!((env.next() - 1.0).abs() < 1e-6);
        env.note_off();
        for _ in 0..10 {
            env.next();
        }
        assert!(env.is_finished());
    }

    #[test]
    fn hermite_reads_interpolated_values() {
        let buf = SampleBuffer::mono(48_000, vec![0.0, 1.0, 0.0, 0.0, 0.0, 0.0]);
        // At exact integer positions the interpolator returns the original sample.
        assert!((buf.sample_channel(1.0, 0) - 1.0).abs() < 1e-6);
        // Between 0 and 1 the value is strictly between the neighbours.
        let mid = buf.sample_channel(0.5, 0);
        assert!(mid > 0.5 && mid < 1.0);
        assert_eq!(buf.sample_channel(100.0, 0), 0.0);
    }

    #[test]
    fn pan_law_is_transparent_at_center() {
        assert_eq!(pan_gains(0.0), (1.0, 1.0));
        assert_eq!(pan_gains(-1.0), (1.0, 0.0));
        assert_eq!(pan_gains(1.0), (0.0, 1.0));
    }

    #[test]
    fn soft_limit_is_bounded() {
        assert!(soft_limit(10.0) < 1.0);
        assert!(soft_limit(-10.0) > -1.0);
        assert!((soft_limit(0.5) - 0.5).abs() < 1e-7);
    }
}
