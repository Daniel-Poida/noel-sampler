//! The 12 punch-in pocus effects (see docs/spec/PUNCH_FX_MAP.md).
//! Slot order matches the 3x4 pad matrix: 7,8,9 / 4,5,6 / 1,2,3 / .,0,intra.

use super::primitives::{
    exp_map, DelayLine, GrainPitch, Lcg, LoopRepeat, SvfMode, TptSvf,
};
use super::PunchFx;

#[inline]
fn smooth_toward(current: f32, target: f32, amount: f32) -> f32 {
    current + (target - current) * amount
}

// 1 — pad 7: TREMOLUS (mute slicer / tremolo)
pub struct TremolusFx {
    sr: f32,
    depth: f32,
    phase: f32,
}

impl TremolusFx {
    pub fn new() -> Self {
        Self {
            sr: 48_000.0,
            depth: 0.0,
            phase: 0.0,
        }
    }
}

impl PunchFx for TremolusFx {
    fn prepare(&mut self, sample_rate: f32) {
        self.sr = sample_rate.max(8000.0);
        self.reset();
    }
    fn reset(&mut self) {
        self.depth = 0.0;
        self.phase = 0.0;
    }
    fn set_depth(&mut self, depth: f32) {
        self.depth = if depth.is_finite() {
            depth.clamp(0.0, 1.0)
        } else {
            0.0
        };
    }
    fn process(&mut self, left: &mut [f32], right: &mut [f32]) {
        if self.depth <= 0.0 {
            return;
        }
        let rate = 3.0 + 8.0 * self.depth;
        let inc = rate / self.sr;
        let min_gain = 1.0 - 0.90 * self.depth;
        let n = left.len().min(right.len());
        for i in 0..n {
            self.phase += inc;
            if self.phase >= 1.0 {
                self.phase -= 1.0;
            }
            let lfo = 0.5 + 0.5 * (self.phase * std::f32::consts::TAU).sin();
            let gain = min_gain + (1.0 - min_gain) * lfo;
            left[i] *= gain;
            right[i] *= gain;
        }
    }
    fn name(&self) -> &'static str {
        "TREMOLUS"
    }
}

// 2 — pad 8: BASSUS (octave down, smooth pitch drop with pressure)
pub struct BassusFx {
    sr: f32,
    depth: f32,
    rate: f32,
    pitch: GrainPitch,
}

impl BassusFx {
    pub fn new() -> Self {
        Self {
            sr: 48_000.0,
            depth: 0.0,
            rate: 1.0,
            pitch: GrainPitch::new(),
        }
    }
}

impl PunchFx for BassusFx {
    fn prepare(&mut self, sample_rate: f32) {
        self.sr = sample_rate.max(8000.0);
        self.pitch.prepare(self.sr, 42.0);
        self.reset();
    }
    fn reset(&mut self) {
        self.depth = 0.0;
        self.rate = 1.0;
        self.pitch.reset();
    }
    fn set_depth(&mut self, depth: f32) {
        self.depth = if depth.is_finite() {
            depth.clamp(0.0, 1.0)
        } else {
            0.0
        };
    }
    fn process(&mut self, left: &mut [f32], right: &mut [f32]) {
        if self.depth <= 0.0 {
            return;
        }
        let target = 2.0_f32.powf(-self.depth);
        self.rate = smooth_toward(self.rate, target, 0.25);
        self.pitch.process_stereo(left, right, self.rate);
    }
    fn name(&self) -> &'static str {
        "BASSUS"
    }
}

// 3 — pad 9: PUTRIDUS (decimator / bitcrush)
pub struct PutridusFx {
    depth: f32,
    hold_l: f32,
    hold_r: f32,
    hold_count: u32,
}

impl PutridusFx {
    pub fn new() -> Self {
        Self {
            depth: 0.0,
            hold_l: 0.0,
            hold_r: 0.0,
            hold_count: 0,
        }
    }
}

impl PunchFx for PutridusFx {
    fn prepare(&mut self, _sample_rate: f32) {
        self.reset();
    }
    fn reset(&mut self) {
        self.depth = 0.0;
        self.hold_l = 0.0;
        self.hold_r = 0.0;
        self.hold_count = 0;
    }
    fn set_depth(&mut self, depth: f32) {
        self.depth = if depth.is_finite() {
            depth.clamp(0.0, 1.0)
        } else {
            0.0
        };
    }
    fn process(&mut self, left: &mut [f32], right: &mut [f32]) {
        if self.depth <= 0.0 {
            return;
        }
        let factor = 1 + (self.depth * 23.0).floor() as u32;
        let bits = 12.0 - 10.0 * self.depth;
        let levels = 2.0_f32.powf(bits - 1.0);
        let n = left.len().min(right.len());
        for i in 0..n {
            if self.hold_count == 0 {
                self.hold_l = left[i];
                self.hold_r = right[i];
                self.hold_count = factor - 1;
            } else {
                self.hold_count -= 1;
            }
            left[i] = (self.hold_l * levels).round() / levels;
            right[i] = (self.hold_r * levels).round() / levels;
        }
    }
    fn name(&self) -> &'static str {
        "PUTRIDUS"
    }
}

// 4 — pad 4: GRAVIS (low-pass filter)
pub struct GravisFx {
    sr: f32,
    depth: f32,
    svf_l: TptSvf,
    svf_r: TptSvf,
}

impl GravisFx {
    pub fn new() -> Self {
        Self {
            sr: 48_000.0,
            depth: 0.0,
            svf_l: TptSvf::new(48_000.0),
            svf_r: TptSvf::new(48_000.0),
        }
    }
}

impl PunchFx for GravisFx {
    fn prepare(&mut self, sample_rate: f32) {
        self.sr = sample_rate.max(8000.0);
        self.svf_l = TptSvf::new(self.sr);
        self.svf_r = TptSvf::new(self.sr);
        self.reset();
    }
    fn reset(&mut self) {
        self.depth = 0.0;
        self.svf_l.reset();
        self.svf_r.reset();
    }
    fn set_depth(&mut self, depth: f32) {
        self.depth = if depth.is_finite() {
            depth.clamp(0.0, 1.0)
        } else {
            0.0
        };
    }
    fn process(&mut self, left: &mut [f32], right: &mut [f32]) {
        if self.depth <= 0.0 {
            return;
        }
        let cutoff = exp_map(18_000.0, 160.0, self.depth);
        let q = 0.9 + 1.9 * self.depth;
        self.svf_l.set(cutoff, q);
        self.svf_r.set(cutoff, q);
        let n = left.len().min(right.len());
        for i in 0..n {
            left[i] = self.svf_l.process(left[i], SvfMode::Low);
            right[i] = self.svf_r.process(right[i], SvfMode::Low);
        }
    }
    fn name(&self) -> &'static str {
        "GRAVIS"
    }
}

// 5 — pad 5: ACUTUS (high-pass filter)
pub struct AcutusFx {
    sr: f32,
    depth: f32,
    svf_l: TptSvf,
    svf_r: TptSvf,
}

impl AcutusFx {
    pub fn new() -> Self {
        Self {
            sr: 48_000.0,
            depth: 0.0,
            svf_l: TptSvf::new(48_000.0),
            svf_r: TptSvf::new(48_000.0),
        }
    }
}

impl PunchFx for AcutusFx {
    fn prepare(&mut self, sample_rate: f32) {
        self.sr = sample_rate.max(8000.0);
        self.svf_l = TptSvf::new(self.sr);
        self.svf_r = TptSvf::new(self.sr);
        self.reset();
    }
    fn reset(&mut self) {
        self.depth = 0.0;
        self.svf_l.reset();
        self.svf_r.reset();
    }
    fn set_depth(&mut self, depth: f32) {
        self.depth = if depth.is_finite() {
            depth.clamp(0.0, 1.0)
        } else {
            0.0
        };
    }
    fn process(&mut self, left: &mut [f32], right: &mut [f32]) {
        if self.depth <= 0.0 {
            return;
        }
        let cutoff = exp_map(30.0, 5_500.0, self.depth);
        let q = 0.9 + 1.9 * self.depth;
        self.svf_l.set(cutoff, q);
        self.svf_r.set(cutoff, q);
        let n = left.len().min(right.len());
        for i in 0..n {
            left[i] = self.svf_l.process(left[i], SvfMode::High);
            right[i] = self.svf_r.process(right[i], SvfMode::High);
        }
    }
    fn name(&self) -> &'static str {
        "ACUTUS"
    }
}

// 6 — pad 6: MISSIO (echo throw / send FX)
pub struct MissioFx {
    sr: f32,
    depth: f32,
    delay_l: DelayLine,
    delay_r: DelayLine,
    lp_l: f32,
    lp_r: f32,
}

impl MissioFx {
    pub fn new() -> Self {
        Self {
            sr: 48_000.0,
            depth: 0.0,
            delay_l: DelayLine::new(),
            delay_r: DelayLine::new(),
            lp_l: 0.0,
            lp_r: 0.0,
        }
    }
}

impl PunchFx for MissioFx {
    fn prepare(&mut self, sample_rate: f32) {
        self.sr = sample_rate.max(8000.0);
        let max_samples = (self.sr * 0.35) as usize;
        self.delay_l.prepare(max_samples);
        self.delay_r.prepare(max_samples);
        self.reset();
    }
    fn reset(&mut self) {
        self.depth = 0.0;
        self.delay_l.reset();
        self.delay_r.reset();
        self.lp_l = 0.0;
        self.lp_r = 0.0;
    }
    fn set_depth(&mut self, depth: f32) {
        self.depth = if depth.is_finite() {
            depth.clamp(0.0, 1.0)
        } else {
            0.0
        };
    }
    fn process(&mut self, left: &mut [f32], right: &mut [f32]) {
        if self.depth <= 0.0 {
            return;
        }
        let d_l = self.sr * 0.180;
        let d_r = self.sr * 0.240;
        let feedback = 0.20 + 0.42 * self.depth;
        let wet = 0.70 * self.depth;
        let n = left.len().min(right.len());
        for i in 0..n {
            let e_l = self.delay_l.read(d_l);
            let e_r = self.delay_r.read(d_r);
            self.lp_l += 0.25 * (e_l - self.lp_l);
            self.lp_r += 0.25 * (e_r - self.lp_r);
            self.delay_l.push(left[i] + self.lp_l * feedback);
            self.delay_r.push(right[i] + self.lp_r * feedback);
            left[i] += e_l * wet;
            right[i] += e_r * wet;
        }
    }
    fn name(&self) -> &'static str {
        "MISSIO"
    }
}

// 7 — pad 1: REPETITIO (beat repeat)
pub struct RepetitioFx {
    sr: f32,
    depth: f32,
    repeat: LoopRepeat,
}

impl RepetitioFx {
    pub fn new() -> Self {
        Self {
            sr: 48_000.0,
            depth: 0.0,
            repeat: LoopRepeat::new(),
        }
    }
}

impl PunchFx for RepetitioFx {
    fn prepare(&mut self, sample_rate: f32) {
        self.sr = sample_rate.max(8000.0);
        self.repeat.prepare(self.sr, 0.60, 4.0);
        self.reset();
    }
    fn reset(&mut self) {
        self.depth = 0.0;
        self.repeat.reset();
    }
    fn set_depth(&mut self, depth: f32) {
        self.depth = if depth.is_finite() {
            depth.clamp(0.0, 1.0)
        } else {
            0.0
        };
    }
    fn process(&mut self, left: &mut [f32], right: &mut [f32]) {
        if self.depth <= 0.0 {
            return;
        }
        let loop_ms = exp_map(420.0, 80.0, self.depth);
        let len = ((loop_ms * 0.001 * self.sr).round() as usize).max(32);
        self.repeat.process_stereo(left, right, len);
    }
    fn name(&self) -> &'static str {
        "REPETITIO"
    }
}

// 8 — pad 2: TARDUS (tape stop)
pub struct TardusFx {
    sr: f32,
    depth: f32,
    rate: f32,
    pitch: GrainPitch,
}

impl TardusFx {
    pub fn new() -> Self {
        Self {
            sr: 48_000.0,
            depth: 0.0,
            rate: 1.0,
            pitch: GrainPitch::new(),
        }
    }
}

impl PunchFx for TardusFx {
    fn prepare(&mut self, sample_rate: f32) {
        self.sr = sample_rate.max(8000.0);
        self.pitch.prepare(self.sr, 38.0);
        self.reset();
    }
    fn reset(&mut self) {
        self.depth = 0.0;
        self.rate = 1.0;
        self.pitch.reset();
    }
    fn set_depth(&mut self, depth: f32) {
        self.depth = if depth.is_finite() {
            depth.clamp(0.0, 1.0)
        } else {
            0.0
        };
    }
    fn process(&mut self, left: &mut [f32], right: &mut [f32]) {
        if self.depth <= 0.0 {
            return;
        }
        let target = 1.0 - 0.94 * self.depth;
        self.rate = smooth_toward(self.rate, target, 0.35);
        self.pitch.process_stereo(left, right, self.rate.clamp(0.05, 1.0));
    }
    fn name(&self) -> &'static str {
        "TARDUS"
    }
}

// 9 — pad 3: FLUCTUS (filter LFO)
pub struct FluctusFx {
    sr: f32,
    depth: f32,
    phase: f32,
    svf_l: TptSvf,
    svf_r: TptSvf,
}

impl FluctusFx {
    pub fn new() -> Self {
        Self {
            sr: 48_000.0,
            depth: 0.0,
            phase: 0.0,
            svf_l: TptSvf::new(48_000.0),
            svf_r: TptSvf::new(48_000.0),
        }
    }
}

impl PunchFx for FluctusFx {
    fn prepare(&mut self, sample_rate: f32) {
        self.sr = sample_rate.max(8000.0);
        self.svf_l = TptSvf::new(self.sr);
        self.svf_r = TptSvf::new(self.sr);
        self.reset();
    }
    fn reset(&mut self) {
        self.depth = 0.0;
        self.phase = 0.0;
        self.svf_l.reset();
        self.svf_r.reset();
    }
    fn set_depth(&mut self, depth: f32) {
        self.depth = if depth.is_finite() {
            depth.clamp(0.0, 1.0)
        } else {
            0.0
        };
    }
    fn process(&mut self, left: &mut [f32], right: &mut [f32]) {
        if self.depth <= 0.0 {
            return;
        }
        let rate = 0.6 + 8.4 * self.depth;
        let inc = rate / self.sr;
        let range = 0.35 + 0.65 * self.depth;
        let n = left.len().min(right.len());
        for i in 0..n {
            self.phase += inc;
            if self.phase >= 1.0 {
                self.phase -= 1.0;
            }
            if i % 16 == 0 {
                let lfo = (self.phase * std::f32::consts::TAU).sin();
                let cutoff = 1_200.0 * 8.0_f32.powf(lfo * range);
                self.svf_l.set(cutoff, 1.8);
                self.svf_r.set(cutoff, 1.8);
            }
            left[i] = self.svf_l.process(left[i], SvfMode::Low);
            right[i] = self.svf_r.process(right[i], SvfMode::Low);
        }
    }
    fn name(&self) -> &'static str {
        "FLUCTUS"
    }
}

// 10 — pad .: FATUUS (pitch randomiser)
pub struct FatuusFx {
    sr: f32,
    depth: f32,
    pitch: GrainPitch,
    lcg: Lcg,
    step_samples: usize,
    step_accum: usize,
    semis: f32,
    rate: f32,
}

impl FatuusFx {
    pub fn new() -> Self {
        Self {
            sr: 48_000.0,
            depth: 0.0,
            pitch: GrainPitch::new(),
            lcg: Lcg::new(0x1320_FA70),
            step_samples: 4320,
            step_accum: 0,
            semis: 0.0,
            rate: 1.0,
        }
    }
}

impl PunchFx for FatuusFx {
    fn prepare(&mut self, sample_rate: f32) {
        self.sr = sample_rate.max(8000.0);
        self.pitch.prepare(self.sr, 46.0);
        self.step_samples = (self.sr * 0.090) as usize;
        self.reset();
    }
    fn reset(&mut self) {
        self.depth = 0.0;
        self.pitch.reset();
        self.lcg.reset(0x1320_FA70);
        self.step_accum = 0;
        self.semis = 0.0;
        self.rate = 1.0;
    }
    fn set_depth(&mut self, depth: f32) {
        self.depth = if depth.is_finite() {
            depth.clamp(0.0, 1.0)
        } else {
            0.0
        };
    }
    fn process(&mut self, left: &mut [f32], right: &mut [f32]) {
        if self.depth <= 0.0 {
            return;
        }
        let n = left.len().min(right.len());
        self.step_accum += n;
        while self.step_accum >= self.step_samples.max(1) {
            self.step_accum -= self.step_samples.max(1);
            let range = 2.0 + 10.0 * self.depth;
            self.semis = (self.lcg.bipolar() * range).clamp(-12.0, 12.0);
        }
        let target = 2.0_f32.powf(self.semis / 12.0);
        self.rate = smooth_toward(self.rate, target, 0.18);
        self.pitch.process_stereo(left, right, self.rate);
    }
    fn name(&self) -> &'static str {
        "FATUUS"
    }
}

// 11 — pad 0: CAMPANA (ring modulator, substitute for sample swap)
pub struct CampanaFx {
    sr: f32,
    depth: f32,
    phase: f32,
}

impl CampanaFx {
    pub fn new() -> Self {
        Self {
            sr: 48_000.0,
            depth: 0.0,
            phase: 0.0,
        }
    }
}

impl PunchFx for CampanaFx {
    fn prepare(&mut self, sample_rate: f32) {
        self.sr = sample_rate.max(8000.0);
        self.reset();
    }
    fn reset(&mut self) {
        self.depth = 0.0;
        self.phase = 0.0;
    }
    fn set_depth(&mut self, depth: f32) {
        self.depth = if depth.is_finite() {
            depth.clamp(0.0, 1.0)
        } else {
            0.0
        };
    }
    fn process(&mut self, left: &mut [f32], right: &mut [f32]) {
        if self.depth <= 0.0 {
            return;
        }
        let freq = 60.0 * (1_600.0_f32 / 60.0).powf(self.depth);
        let inc = freq / self.sr;
        let wet = 0.35 + 0.50 * self.depth;
        let n = left.len().min(right.len());
        for i in 0..n {
            self.phase += inc;
            if self.phase >= 1.0 {
                self.phase -= 1.0;
            }
            let carrier = (self.phase * std::f32::consts::TAU).sin();
            let dl = left[i];
            let dr = right[i];
            left[i] = dl * (1.0 - wet) + dl * carrier * 1.35 * wet;
            right[i] = dr * (1.0 - wet) + dr * carrier * 1.35 * wet;
        }
    }
    fn name(&self) -> &'static str {
        "CAMPANA"
    }
}

// 12 — pad intra: GRANUM (stutter / granuliser)
pub struct GranumFx {
    sr: f32,
    depth: f32,
    repeat: LoopRepeat,
}

impl GranumFx {
    pub fn new() -> Self {
        Self {
            sr: 48_000.0,
            depth: 0.0,
            repeat: LoopRepeat::new(),
        }
    }
}

impl PunchFx for GranumFx {
    fn prepare(&mut self, sample_rate: f32) {
        self.sr = sample_rate.max(8000.0);
        self.repeat.prepare(self.sr, 0.16, 2.0);
        self.reset();
    }
    fn reset(&mut self) {
        self.depth = 0.0;
        self.repeat.reset();
    }
    fn set_depth(&mut self, depth: f32) {
        self.depth = if depth.is_finite() {
            depth.clamp(0.0, 1.0)
        } else {
            0.0
        };
    }
    fn process(&mut self, left: &mut [f32], right: &mut [f32]) {
        if self.depth <= 0.0 {
            return;
        }
        let grain_ms = exp_map(95.0, 14.0, self.depth);
        let len = ((grain_ms * 0.001 * self.sr).round() as usize).max(32);
        self.repeat.process_stereo(left, right, len);
    }
    fn name(&self) -> &'static str {
        "GRANUM"
    }
}
