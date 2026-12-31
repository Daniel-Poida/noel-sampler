//! Allocation-free DSP building blocks for the 12 punch-in pocus effects.
//! Every buffer is sized in `prepare`; `process` only touches stack state.

use std::f32::consts::PI;

#[inline]
pub fn exp_map(a: f32, b: f32, t: f32) -> f32 {
    a * (b / a).powf(t.clamp(0.0, 1.0))
}

/// Deterministic linear congruential generator (fixed seed per effect).
#[derive(Clone, Copy)]
pub struct Lcg {
    state: u32,
}

impl Lcg {
    pub fn new(seed: u32) -> Self {
        Self {
            state: seed ^ 0x9E37_79B9,
        }
    }

    pub fn reset(&mut self, seed: u32) {
        self.state = seed ^ 0x9E37_79B9;
    }

    #[inline]
    pub fn next_u32(&mut self) -> u32 {
        let mut x = self.state;
        x ^= x << 13;
        x ^= x >> 17;
        x ^= x << 5;
        self.state = x;
        x
    }

    /// Uniform in [0, 1).
    #[inline]
    pub fn next_f32(&mut self) -> f32 {
        (self.next_u32() >> 8) as f32 / 16_777_216.0
    }

    /// Uniform in [-1, 1).
    #[inline]
    pub fn bipolar(&mut self) -> f32 {
        self.next_f32() * 2.0 - 1.0
    }
}

#[derive(Clone, Copy)]
pub enum SvfMode {
    Low,
    High,
}

/// TPT state-variable filter (Zavalishin). Stable across the full range
/// when cutoff is clamped below Nyquist / 2.
pub struct TptSvf {
    sr: f32,
    a1: f32,
    a2: f32,
    a3: f32,
    k: f32,
    ic1: f32,
    ic2: f32,
    g: f32,
}

impl TptSvf {
    pub fn new(sample_rate: f32) -> Self {
        let mut f = Self {
            sr: sample_rate.max(8000.0),
            a1: 0.0,
            a2: 0.0,
            a3: 0.0,
            k: 1.0,
            ic1: 0.0,
            ic2: 0.0,
            g: 0.0,
        };
        f.set(1000.0, 0.707);
        f
    }

    pub fn reset(&mut self) {
        self.ic1 = 0.0;
        self.ic2 = 0.0;
    }

    /// Fast coefficient update (per block or per few samples).
    pub fn set(&mut self, cutoff_hz: f32, q: f32) {
        let nyq = self.sr * 0.45;
        let fc = cutoff_hz.clamp(20.0, nyq.max(40.0));
        let g = (PI * fc / self.sr).tan();
        let k = 1.0 / q.max(0.3);
        let a1 = 1.0 / (1.0 + g * (g + k));
        self.g = g;
        self.k = k;
        self.a1 = a1;
        self.a2 = g * a1;
        self.a3 = g * self.a2;
    }

    #[inline]
    pub fn process(&mut self, v0: f32, mode: SvfMode) -> f32 {
        let v3 = v0 - self.ic2;
        let v1 = self.a1 * self.ic1 + self.a2 * v3;
        let v2 = self.ic2 + self.a2 * self.ic1 + self.a3 * v3;
        self.ic1 = 2.0 * v1 - self.ic1;
        self.ic2 = 2.0 * v2 - self.ic2;
        match mode {
            SvfMode::Low => v2,
            SvfMode::High => v0 - self.k * v1 - v2,
        }
    }
}

/// Read a circular buffer at a fractional position (wraps around).
#[inline]
pub fn read_ring(buf: &[f32], pos: f32) -> f32 {
    let cap = buf.len();
    if cap == 0 {
        return 0.0;
    }
    let capf = cap as f32;
    let p = pos.rem_euclid(capf);
    let floor = p.floor();
    let i0 = (floor as usize) % cap;
    let i1 = if i0 + 1 >= cap { 0 } else { i0 + 1 };
    let frac = p - floor;
    buf[i0] + (buf[i1] - buf[i0]) * frac
}

/// Circular delay line with fractional read.
pub struct DelayLine {
    buf: Vec<f32>,
    w: usize,
}

impl DelayLine {
    pub fn new() -> Self {
        Self {
            buf: Vec::new(),
            w: 0,
        }
    }

    pub fn prepare(&mut self, max_samples: usize) {
        let cap = max_samples.max(8);
        self.buf = vec![0.0; cap];
        self.w = 0;
    }

    pub fn reset(&mut self) {
        self.buf.fill(0.0);
        self.w = 0;
    }

    #[inline]
    pub fn push(&mut self, x: f32) {
        if self.buf.is_empty() {
            return;
        }
        self.buf[self.w] = x;
        self.w += 1;
        if self.w >= self.buf.len() {
            self.w = 0;
        }
    }

    #[inline]
    pub fn read(&self, delay_samples: f32) -> f32 {
        if self.buf.is_empty() {
            return 0.0;
        }
        read_ring(&self.buf, self.w as f32 - delay_samples)
    }
}

impl Default for DelayLine {
    fn default() -> Self {
        Self::new()
    }
}

/// Dual-grain Hann-windowed granular pitch/varispeed shifter (stereo linked).
/// `rate` is output/input speed: 0.5 = octave down, 0.06 = near tape stop,
/// 1.0 = transparent, 2.0 = octave up.
pub struct GrainPitch {
    sr: f32,
    grain: usize,
    cap: usize,
    buf_l: Vec<f32>,
    buf_r: Vec<f32>,
    w: usize,
    p_a: usize,
    p_b: usize,
    r_a: f32,
    r_b: f32,
    primed: bool,
}

impl GrainPitch {
    pub fn new() -> Self {
        Self {
            sr: 48_000.0,
            grain: 0,
            cap: 0,
            buf_l: Vec::new(),
            buf_r: Vec::new(),
            w: 0,
            p_a: 0,
            p_b: 0,
            r_a: 0.0,
            r_b: 0.0,
            primed: false,
        }
    }

    pub fn prepare(&mut self, sample_rate: f32, window_ms: f32) {
        let sr = sample_rate.max(8000.0);
        let window_ms = window_ms.clamp(4.0, 80.0);
        let grain = ((sr * window_ms / 1000.0).round() as usize).max(48);
        // Enough history for both grains at rate up to 2.0.
        let cap = ((sr * 0.30) as usize).max(grain * 4 + 128);
        self.sr = sr;
        self.grain = grain;
        self.cap = cap;
        self.buf_l = vec![0.0; cap];
        self.buf_r = vec![0.0; cap];
        self.reset();
    }

    pub fn reset(&mut self) {
        self.buf_l.fill(0.0);
        self.buf_r.fill(0.0);
        self.w = 0;
        self.p_a = 0;
        self.p_b = self.grain / 2;
        self.r_a = 0.0;
        self.r_b = 0.0;
        self.primed = false;
    }

    #[inline]
    fn hann(p: usize, len: usize) -> f32 {
        0.5 - 0.5 * (2.0 * PI * (p as f32) / (len as f32)).cos()
    }

    pub fn process_stereo(&mut self, left: &mut [f32], right: &mut [f32], rate: f32) {
        if self.cap == 0 || self.grain < 16 {
            return;
        }
        let n = left.len().min(right.len());
        let rate = rate.clamp(0.05, 2.0);
        let capf = self.cap as f32;
        let lf = self.grain as f32;
        let d0 = (lf * (rate - 1.0).max(0.0) + 32.0).min(capf - lf - 16.0);
        for i in 0..n {
            let w = self.w;
            self.buf_l[w] = left[i];
            self.buf_r[w] = right[i];
            if !self.primed {
                self.primed = true;
                self.p_a = 0;
                self.p_b = self.grain / 2;
                let wf = w as f32;
                self.r_a = (wf - d0).rem_euclid(capf);
                self.r_b = (wf - d0 - (self.grain as f32 * 0.5) * (1.0 - rate))
                    .rem_euclid(capf);
            }
            let wa = Self::hann(self.p_a, self.grain);
            let wb = Self::hann(self.p_b, self.grain);
            left[i] = read_ring(&self.buf_l, self.r_a) * wa
                + read_ring(&self.buf_l, self.r_b) * wb;
            right[i] = read_ring(&self.buf_r, self.r_a) * wa
                + read_ring(&self.buf_r, self.r_b) * wb;

            self.w += 1;
            if self.w >= self.cap {
                self.w = 0;
            }
            self.r_a = (self.r_a + rate).rem_euclid(capf);
            self.r_b = (self.r_b + rate).rem_euclid(capf);
            self.p_a += 1;
            if self.p_a >= self.grain {
                self.p_a = 0;
                self.r_a = (self.w as f32 - d0).rem_euclid(capf);
            }
            self.p_b += 1;
            if self.p_b >= self.grain {
                self.p_b = 0;
                self.r_b = (self.w as f32 - d0).rem_euclid(capf);
            }
        }
    }
}

impl Default for GrainPitch {
    fn default() -> Self {
        Self::new()
    }
}

/// Captures the incoming signal into a circular buffer on the first pass and
/// then loops that captured slice with a short seam crossfade.
pub struct LoopRepeat {
    sr: f32,
    max_len: usize,
    xfade: usize,
    buf_l: Vec<f32>,
    buf_r: Vec<f32>,
    w: usize,
    loop_start: usize,
    loop_len: usize,
    pos: usize,
    filling: bool,
}

impl LoopRepeat {
    pub fn new() -> Self {
        Self {
            sr: 48_000.0,
            max_len: 0,
            xfade: 0,
            buf_l: Vec::new(),
            buf_r: Vec::new(),
            w: 0,
            loop_start: 0,
            loop_len: 0,
            pos: 0,
            filling: true,
        }
    }

    pub fn prepare(&mut self, sample_rate: f32, max_seconds: f32, crossfade_ms: f32) {
        let sr = sample_rate.max(8000.0);
        self.sr = sr;
        self.max_len = ((sr * max_seconds) as usize).max(1024);
        self.xfade = ((sr * crossfade_ms.clamp(0.5, 10.0) / 1000.0).round() as usize).max(4);
        self.buf_l = vec![0.0; self.max_len];
        self.buf_r = vec![0.0; self.max_len];
        self.reset();
    }

    pub fn reset(&mut self) {
        self.buf_l.fill(0.0);
        self.buf_r.fill(0.0);
        self.w = 0;
        self.loop_start = 0;
        self.loop_len = 0;
        self.pos = 0;
        self.filling = true;
    }

    pub fn process_stereo(&mut self, left: &mut [f32], right: &mut [f32], desired_len: usize) {
        if self.max_len == 0 {
            return;
        }
        let n = left.len().min(right.len());
        let len = desired_len
            .clamp(self.xfade * 2 + 8, self.max_len / 2)
            .min(self.max_len - 1);
        if len != self.loop_len {
            self.loop_len = len;
            self.filling = true;
            self.pos = 0;
        }
        for i in 0..n {
            if self.filling {
                self.buf_l[self.w] = left[i];
                self.buf_r[self.w] = right[i];
                if self.pos == 0 {
                    self.loop_start = self.w;
                }
                self.pos += 1;
                self.w += 1;
                if self.w >= self.max_len {
                    self.w = 0;
                }
                if self.pos >= self.loop_len {
                    self.filling = false;
                    self.pos = 0;
                }
            } else {
                // Loop period is loop_len - xfade. The first xfade samples of
                // each period fade the tail into the head so the wrap from
                // loop_start+P-1 to loop_start+P is seamless.
                let period = self.loop_len.saturating_sub(self.xfade).max(1);
                let p = self.pos.min(period - 1);
                let idx = (self.loop_start + p) % self.max_len;
                let mut ol = self.buf_l[idx];
                let mut or = self.buf_r[idx];
                if p < self.xfade {
                    let t = (p as f32 + 1.0) / self.xfade as f32;
                    let tail = (self.loop_start + period + p) % self.max_len;
                    ol = ol * t + self.buf_l[tail] * (1.0 - t);
                    or = or * t + self.buf_r[tail] * (1.0 - t);
                }
                left[i] = ol;
                right[i] = or;
                self.pos += 1;
                if self.pos >= period {
                    self.pos = 0;
                }
            }
        }
    }
}

impl Default for LoopRepeat {
    fn default() -> Self {
        Self::new()
    }
}
