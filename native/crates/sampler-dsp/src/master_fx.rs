//! Master pocus (7 send effects) and Summa master compressor.
//! All buffers are allocated in `prepare`; `process` is allocation-free.

use crate::punch::primitives::{exp_map, DelayLine, SvfMode, TptSvf};

pub const MASTER_FX_COUNT: usize = 8; // 0 off + 7 effects

pub const MASTER_FX_NAMES: [&str; MASTER_FX_COUNT] = [
    "OFF",
    "JINGLE ECHO",
    "NORTH POLE REVERB",
    "FROST DRIVE",
    "CAROL ENSEMBLE",
    "FROST FILTER",
    "SNOW COMPRESSOR",
    "WINTER WIDTH",
];

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum MasterFxKind {
    Off = 0,
    Echo = 1,
    Reverb = 2,
    Distortion = 3,
    Ensemble = 4,
    Filter = 5,
    Compressor = 6,
    DimensionExpander = 7,
}

impl MasterFxKind {
    pub fn from_u8(v: u8) -> Self {
        match v {
            1 => Self::Echo,
            2 => Self::Reverb,
            3 => Self::Distortion,
            4 => Self::Ensemble,
            5 => Self::Filter,
            6 => Self::Compressor,
            7 => Self::DimensionExpander,
            _ => Self::Off,
        }
    }
}

pub struct MasterFx {
    sr: f32,
    kind: MasterFxKind,
    x: f32,
    y: f32,
    // Echo
    echo_l: DelayLine,
    echo_r: DelayLine,
    echo_lp_l: f32,
    echo_lp_r: f32,
    // Reverb
    comb_l: [DelayLine; 4],
    comb_r: [DelayLine; 4],
    comb_lp_l: [f32; 4],
    comb_lp_r: [f32; 4],
    // Distortion / Filter
    svf_l: TptSvf,
    svf_r: TptSvf,
    // Ensemble / Dimension expander
    mod_l: DelayLine,
    mod_r: DelayLine,
    phase: f32,
    // Send-bus compressor
    comp_env: f32,
    comp_gain: f32,
}

impl MasterFx {
    pub fn new(sample_rate: f32) -> Self {
        let sr = sample_rate.max(8000.0);
        let mut fx = Self {
            sr,
            kind: MasterFxKind::Off,
            x: 0.5,
            y: 0.5,
            echo_l: DelayLine::new(),
            echo_r: DelayLine::new(),
            echo_lp_l: 0.0,
            echo_lp_r: 0.0,
            comb_l: std::array::from_fn(|_| DelayLine::new()),
            comb_r: std::array::from_fn(|_| DelayLine::new()),
            comb_lp_l: [0.0; 4],
            comb_lp_r: [0.0; 4],
            svf_l: TptSvf::new(sr),
            svf_r: TptSvf::new(sr),
            mod_l: DelayLine::new(),
            mod_r: DelayLine::new(),
            phase: 0.0,
            comp_env: 0.0,
            comp_gain: 1.0,
        };
        fx.prepare(sr);
        fx
    }

    pub fn prepare(&mut self, sample_rate: f32) {
        let sr = sample_rate.max(8000.0);
        self.sr = sr;
        let max_delay = (sr * 0.55) as usize;
        self.echo_l.prepare(max_delay);
        self.echo_r.prepare(max_delay);
        let comb_cap = (sr * 0.12) as usize;
        for i in 0..4 {
            self.comb_l[i].prepare(comb_cap);
            self.comb_r[i].prepare(comb_cap);
        }
        let mod_cap = (sr * 0.06) as usize;
        self.mod_l.prepare(mod_cap);
        self.mod_r.prepare(mod_cap);
        self.svf_l = TptSvf::new(sr);
        self.svf_r = TptSvf::new(sr);
        self.reset();
    }

    pub fn reset(&mut self) {
        self.echo_l.reset();
        self.echo_r.reset();
        self.echo_lp_l = 0.0;
        self.echo_lp_r = 0.0;
        for i in 0..4 {
            self.comb_l[i].reset();
            self.comb_r[i].reset();
        }
        self.comb_lp_l = [0.0; 4];
        self.comb_lp_r = [0.0; 4];
        self.svf_l.reset();
        self.svf_r.reset();
        self.mod_l.reset();
        self.mod_r.reset();
        self.phase = 0.0;
        self.comp_env = 0.0;
        self.comp_gain = 1.0;
    }

    pub fn set(&mut self, kind: MasterFxKind, x: f32, y: f32) {
        self.kind = kind;
        self.x = if x.is_finite() { x.clamp(0.0, 1.0) } else { 0.5 };
        self.y = if y.is_finite() { y.clamp(0.0, 1.0) } else { 0.5 };
    }

    pub fn kind(&self) -> MasterFxKind {
        self.kind
    }

    pub fn is_active(&self) -> bool {
        self.kind != MasterFxKind::Off
    }

    pub fn process(&mut self, left: &mut [f32], right: &mut [f32]) {
        if self.kind == MasterFxKind::Off {
            return;
        }
        let n = left.len().min(right.len());
        match self.kind {
            MasterFxKind::Off => {}
            MasterFxKind::Echo => self.process_echo(&mut left[..n], &mut right[..n]),
            MasterFxKind::Reverb => self.process_reverb(&mut left[..n], &mut right[..n]),
            MasterFxKind::Distortion => self.process_distortion(&mut left[..n], &mut right[..n]),
            MasterFxKind::Ensemble => self.process_ensemble(&mut left[..n], &mut right[..n]),
            MasterFxKind::Filter => self.process_filter(&mut left[..n], &mut right[..n]),
            MasterFxKind::Compressor => self.process_compressor(&mut left[..n], &mut right[..n]),
            MasterFxKind::DimensionExpander => self.process_dimension(&mut left[..n], &mut right[..n]),
        }
    }

    fn process_echo(&mut self, left: &mut [f32], right: &mut [f32]) {
        let delay = self.sr * exp_map(0.035, 0.430, self.x);
        let feedback = 0.15 + 0.65 * self.y;
        for i in 0..left.len() {
            let el = self.echo_l.read(delay);
            let er = self.echo_r.read(delay);
            self.echo_lp_l += 0.32 * (el - self.echo_lp_l);
            self.echo_lp_r += 0.32 * (er - self.echo_lp_r);
            self.echo_l.push(left[i] + self.echo_lp_l * feedback);
            self.echo_r.push(right[i] + self.echo_lp_r * feedback);
            left[i] = el;
            right[i] = er;
        }
    }

    fn process_reverb(&mut self, left: &mut [f32], right: &mut [f32]) {
        let base_ms = [29.7, 37.1, 41.1, 43.7];
        let size = 0.65 + 0.75 * self.x;
        let feedback = 0.58 + 0.30 * self.x;
        let damp = 0.18 + 0.62 * self.y;
        for i in 0..left.len() {
            let xl = left[i];
            let xr = right[i];
            let mut acc_l = 0.0;
            let mut acc_r = 0.0;
            for c in 0..4 {
                let dl = self.sr * base_ms[c] * 0.001 * size;
                let dr = self.sr * (base_ms[c] + 1.7) * 0.001 * size;
                let vl = self.comb_l[c].read(dl);
                let vr = self.comb_r[c].read(dr);
                self.comb_lp_l[c] += damp * (vl - self.comb_lp_l[c]);
                self.comb_lp_r[c] += damp * (vr - self.comb_lp_r[c]);
                self.comb_l[c].push(xl * 0.25 + self.comb_lp_l[c] * feedback);
                self.comb_r[c].push(xr * 0.25 + self.comb_lp_r[c] * feedback);
                acc_l += vl;
                acc_r += vr;
            }
            left[i] = acc_l * 0.45;
            right[i] = acc_r * 0.45;
        }
    }

    fn process_distortion(&mut self, left: &mut [f32], right: &mut [f32]) {
        let drive = 1.0 + 22.0 * self.x;
        let cutoff = exp_map(500.0, 9000.0, self.y);
        let q = 0.8 + 1.2 * self.y;
        self.svf_l.set(cutoff, q);
        self.svf_r.set(cutoff, q);
        for i in 0..left.len() {
            let dl = (left[i] * drive).tanh();
            let dr = (right[i] * drive).tanh();
            left[i] = self.svf_l.process(dl, SvfMode::Low);
            right[i] = self.svf_r.process(dr, SvfMode::Low);
        }
    }

    fn process_ensemble(&mut self, left: &mut [f32], right: &mut [f32]) {
        let rate = 0.12 + 5.0 * self.x;
        let inc = rate / self.sr;
        let depth_ms = 1.5 + 4.5 * self.y;
        let base_l = 0.010 * self.sr;
        let base_r = 0.014 * self.sr;
        let depth = depth_ms * 0.001 * self.sr;
        for i in 0..left.len() {
            self.phase += inc;
            if self.phase >= 1.0 {
                self.phase -= 1.0;
            }
            let lfo_l = (self.phase * std::f32::consts::TAU).sin();
            let lfo_r = ((self.phase + 0.25).fract() * std::f32::consts::TAU).sin();
            let dl = (base_l + lfo_l * depth).max(1.0);
            let dr = (base_r + lfo_r * depth).max(1.0);
            let vl = self.mod_l.read(dl);
            let vr = self.mod_r.read(dr);
            self.mod_l.push(left[i]);
            self.mod_r.push(right[i]);
            left[i] = left[i] * 0.55 + vl * 0.75;
            right[i] = right[i] * 0.55 + vr * 0.75;
        }
    }

    fn process_filter(&mut self, left: &mut [f32], right: &mut [f32]) {
        let q = 0.8 + 4.0 * self.y;
        let x = self.x;
        let (mode, cutoff) = if x <= 0.5 {
            (SvfMode::Low, exp_map(14_000.0, 220.0, (0.5 - x) * 2.0))
        } else {
            (SvfMode::High, exp_map(35.0, 8_000.0, (x - 0.5) * 2.0))
        };
        self.svf_l.set(cutoff, q);
        self.svf_r.set(cutoff, q);
        for i in 0..left.len() {
            left[i] = self.svf_l.process(left[i], mode);
            right[i] = self.svf_r.process(right[i], mode);
        }
    }

    fn process_compressor(&mut self, left: &mut [f32], right: &mut [f32]) {
        let drive = 1.0 + 7.0 * self.x;
        let attack_ms = 30.0 - 29.0 * self.y;
        let release_ms = 380.0 - 350.0 * self.y;
        let attack = 1.0 - (-1.0 / (attack_ms.max(0.2) * 0.001 * self.sr)).exp();
        let release = 1.0 - (-1.0 / (release_ms.max(1.0) * 0.001 * self.sr)).exp();
        let threshold = 0.25_f32;
        let ratio = 4.0_f32;
        for i in 0..left.len() {
            let l = left[i] * drive;
            let r = right[i] * drive;
            let level = l.abs().max(r.abs());
            let coeff = if level > self.comp_env { attack } else { release };
            self.comp_env += coeff * (level - self.comp_env);
            let target = if self.comp_env > threshold {
                (threshold + (self.comp_env - threshold) / ratio) / self.comp_env
            } else {
                1.0
            };
            self.comp_gain += 0.2 * (target - self.comp_gain);
            left[i] = l * self.comp_gain;
            right[i] = r * self.comp_gain;
        }
    }

    fn process_dimension(&mut self, left: &mut [f32], right: &mut [f32]) {
        let rate = 0.1 + 2.2 * self.x;
        let inc = rate / self.sr;
        let base = (2.5 + 15.0 * self.y) * 0.001 * self.sr;
        let depth = (1.5 + 2.5 * self.x) * 0.001 * self.sr;
        for i in 0..left.len() {
            self.phase += inc;
            if self.phase >= 1.0 {
                self.phase -= 1.0;
            }
            let mid = 0.5 * (left[i] + right[i]);
            let side = 0.5 * (left[i] - right[i]);
            self.mod_l.push(side);
            self.mod_r.push(mid);
            let lfo = (self.phase * std::f32::consts::TAU).sin();
            let d = (base + lfo * depth).max(1.0);
            let side_d = self.mod_l.read(d);
            let mid_d = self.mod_r.read(d);
            left[i] = mid + side_d;
            right[i] = mid_d * 0.4 - side_d + mid_d * 0.6;
        }
    }
}

/// Summa master compressor (drive / speed), bypassed at drive = 0.
pub struct MasterCompressor {
    sr: f32,
    drive: f32,
    speed: f32,
    env: f32,
    gain: f32,
}

impl MasterCompressor {
    pub fn new(sample_rate: f32) -> Self {
        Self {
            sr: sample_rate.max(8000.0),
            drive: 0.0,
            speed: 0.5,
            env: 0.0,
            gain: 1.0,
        }
    }

    pub fn prepare(&mut self, sample_rate: f32) {
        self.sr = sample_rate.max(8000.0);
        self.reset();
    }

    pub fn reset(&mut self) {
        self.env = 0.0;
        self.gain = 1.0;
    }

    pub fn set(&mut self, drive: f32, speed: f32) {
        self.drive = if drive.is_finite() {
            drive.clamp(0.0, 1.0)
        } else {
            0.0
        };
        self.speed = if speed.is_finite() {
            speed.clamp(0.0, 1.0)
        } else {
            0.5
        };
    }

    pub fn process(&mut self, left: &mut [f32], right: &mut [f32]) {
        if self.drive <= 0.001 {
            self.reset();
            return;
        }
        let n = left.len().min(right.len());
        let gain_in = 1.0 + 7.0 * self.drive;
        let attack_ms = 25.0 - 24.0 * self.speed;
        let release_ms = 320.0 - 290.0 * self.speed;
        let attack = 1.0 - (-1.0 / (attack_ms.max(0.2) * 0.001 * self.sr)).exp();
        let release = 1.0 - (-1.0 / (release_ms.max(1.0) * 0.001 * self.sr)).exp();
        let threshold = 0.30_f32;
        let ratio = 3.5_f32;
        for i in 0..n {
            let l = left[i] * gain_in;
            let r = right[i] * gain_in;
            let level = l.abs().max(r.abs());
            let coeff = if level > self.env { attack } else { release };
            self.env += coeff * (level - self.env);
            let target = if self.env > threshold {
                (threshold + (self.env - threshold) / ratio) / self.env
            } else {
                1.0
            };
            self.gain += 0.1 * (target - self.gain);
            let makeup = (gain_in).sqrt() * 0.55;
            left[i] = l * self.gain * makeup;
            right[i] = r * self.gain * makeup;
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn signal(n: usize) -> (Vec<f32>, Vec<f32>) {
        let mut l = Vec::with_capacity(n);
        let mut r = Vec::with_capacity(n);
        for i in 0..n {
            let t = i as f32 / 48_000.0;
            l.push((t * 440.0 * std::f32::consts::TAU).sin() * 0.35);
            r.push((t * 330.0 * std::f32::consts::TAU).sin() * 0.30);
        }
        (l, r)
    }

    #[test]
    fn every_master_fx_changes_the_send_and_stays_finite() {
        for kind in 1..=7u8 {
            let mut fx = MasterFx::new(48_000.0);
            fx.set(MasterFxKind::from_u8(kind), 0.8, 0.7);
            let (dry_l, dry_r) = signal(4096);
            let mut l = dry_l.clone();
            let mut r = dry_r.clone();
            for _ in 0..4 {
                fx.process(&mut l, &mut r);
            }
            assert!(
                l.iter().chain(r.iter()).all(|v| v.is_finite()),
                "master fx {kind} produced non-finite output"
            );
            let diff = dry_l
                .iter()
                .zip(l.iter())
                .map(|(a, b)| (a - b).abs())
                .fold(0.0_f32, f32::max);
            assert!(diff > 1e-4, "master fx {kind} did not change signal");
        }
    }

    #[test]
    fn master_compressor_is_bypassed_at_zero_drive() {
        let mut comp = MasterCompressor::new(48_000.0);
        let (dl, dr) = signal(512);
        let mut l = dl.clone();
        let mut r = dr.clone();
        comp.set(0.0, 0.5);
        comp.process(&mut l, &mut r);
        assert_eq!(l, dl);
        assert_eq!(r, dr);
        comp.set(1.0, 0.8);
        for _ in 0..4 {
            let mut l = signal(512).0;
            let mut r = signal(512).1;
            comp.process(&mut l, &mut r);
            assert!(l.iter().chain(r.iter()).all(|v| v.is_finite()));
        }
    }
}
