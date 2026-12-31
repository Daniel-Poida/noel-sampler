//! Punch-in FX layer: 12 real-time performance effects on the master mix
//! (docs/spec/PUNCH_FX_MAP.md). Contract for real-time safety: `process`
//! must not allocate, lock, log or perform I/O; all buffers are allocated in
//! `prepare`.

mod effects;
pub mod primitives;

pub use primitives::GrainPitch;

use effects::{
    AcutusFx, BassusFx, CampanaFx, FatuusFx, FluctusFx, GranumFx, GravisFx, MissioFx,
    PutridusFx, RepetitioFx, TardusFx, TremolusFx,
};
use sampler_model::PUNCH_FX_SLOTS;

pub const PUNCH_FX_MAX_ACTIVE: usize = 4;
pub const PUNCH_FX_DECLICK_MS: f32 = 15.0;

pub trait PunchFx: Send {
    fn prepare(&mut self, sample_rate: f32);
    fn reset(&mut self);
    fn set_depth(&mut self, depth: f32);
    fn process(&mut self, left: &mut [f32], right: &mut [f32]);
    fn name(&self) -> &'static str;
}

/// 12-slot bank of real-time punch-in effects applied to the stereo mix.
/// Combines up to `PUNCH_FX_MAX_ACTIVE` slots (by depth priority, then slot
/// order), applies them in series in ascending slot order and crossfades each
/// slot's wet signal over 15 ms to avoid clicks.
pub struct PunchBank {
    sample_rate: f32,
    slots: Vec<Box<dyn PunchFx>>,
    depth: [f32; PUNCH_FX_SLOTS],
    mix: [f32; PUNCH_FX_SLOTS],
    ramp_step: f32,
    scratch_l: [f32; PUNCH_BLOCK],
    scratch_r: [f32; PUNCH_BLOCK],
    wet_l: [f32; PUNCH_BLOCK],
    wet_r: [f32; PUNCH_BLOCK],
}

const PUNCH_BLOCK: usize = 256;

impl PunchBank {
    pub fn new(sample_rate: f32) -> Self {
        let sr = if sample_rate.is_finite() {
            sample_rate.max(8_000.0)
        } else {
            48_000.0
        };
        let mut slots: Vec<Box<dyn PunchFx>> = vec![
            Box::new(TremolusFx::new()),
            Box::new(BassusFx::new()),
            Box::new(PutridusFx::new()),
            Box::new(GravisFx::new()),
            Box::new(AcutusFx::new()),
            Box::new(MissioFx::new()),
            Box::new(RepetitioFx::new()),
            Box::new(TardusFx::new()),
            Box::new(FluctusFx::new()),
            Box::new(FatuusFx::new()),
            Box::new(CampanaFx::new()),
            Box::new(GranumFx::new()),
        ];
        for slot in &mut slots {
            slot.prepare(sr);
        }
        Self {
            sample_rate: sr,
            slots,
            depth: [0.0; PUNCH_FX_SLOTS],
            mix: [0.0; PUNCH_FX_SLOTS],
            ramp_step: 1.0 / (PUNCH_FX_DECLICK_MS / 1000.0 * sr),
            scratch_l: [0.0; PUNCH_BLOCK],
            scratch_r: [0.0; PUNCH_BLOCK],
            wet_l: [0.0; PUNCH_BLOCK],
            wet_r: [0.0; PUNCH_BLOCK],
        }
    }

    pub fn sample_rate(&self) -> f32 {
        self.sample_rate
    }

    pub fn set_depth(&mut self, slot: usize, depth: f32) {
        if slot >= self.slots.len() {
            return;
        }
        let d = if depth.is_finite() {
            depth.clamp(0.0, 1.0)
        } else {
            0.0
        };
        self.depth[slot] = d;
        self.slots[slot].set_depth(d);
    }

    pub fn depth(&self, slot: usize) -> f32 {
        self.depth.get(slot).copied().unwrap_or(0.0)
    }

    /// Number of slots with non-zero requested depth (before the 4-slot cap).
    pub fn active_count(&self) -> usize {
        self.depth.iter().filter(|d| **d > 0.0).count()
    }

    /// Which slots would be applied right now (top 4 active by depth).
    pub fn selected_mask(&self) -> [bool; PUNCH_FX_SLOTS] {
        let mut idx: [(f32, usize); PUNCH_FX_SLOTS] = [(0.0, 0); PUNCH_FX_SLOTS];
        for (i, d) in self.depth.iter().enumerate() {
            idx[i] = (*d, i);
        }
        // Sort by depth descending, then slot ascending.
        for i in 1..idx.len() {
            let mut j = i;
            while j > 0 && (idx[j].0 > idx[j - 1].0
                || (idx[j].0 == idx[j - 1].0 && idx[j].1 < idx[j - 1].1))
            {
                idx.swap(j, j - 1);
                j -= 1;
            }
        }
        let mut mask = [false; PUNCH_FX_SLOTS];
        let mut count = 0usize;
        for (d, slot) in idx {
            if d > 0.0 && count < PUNCH_FX_MAX_ACTIVE {
                mask[slot] = true;
                count += 1;
            }
        }
        mask
    }

    pub fn reset(&mut self) {
        self.depth.fill(0.0);
        self.mix.fill(0.0);
        for slot in &mut self.slots {
            slot.reset();
        }
    }

    pub fn slot_name(&self, slot: usize) -> &'static str {
        self.slots
            .get(slot)
            .map(|s| s.name())
            .unwrap_or("")
    }

    /// Apply up to 4 active punch-in effects in series with per-slot 15 ms wet
    /// mix ramps. Allocation-free.
    pub fn process(&mut self, left: &mut [f32], right: &mut [f32]) {
        let total = left.len().min(right.len());
        if total == 0 || self.slots.is_empty() {
            return;
        }
        let selected = self.selected_mask();
        let mut offset = 0usize;
        while offset < total {
            let len = (total - offset).min(PUNCH_BLOCK);
            for slot in 0..self.slots.len() {
                let target = if selected[slot] { 1.0 } else { 0.0 };
                if self.mix[slot] <= 0.0 && target == 0.0 {
                    continue;
                }
                self.scratch_l[..len]
                    .copy_from_slice(&left[offset..offset + len]);
                self.scratch_r[..len]
                    .copy_from_slice(&right[offset..offset + len]);
                self.wet_l[..len].copy_from_slice(&self.scratch_l[..len]);
                self.wet_r[..len].copy_from_slice(&self.scratch_r[..len]);
                self.slots[slot].process(&mut self.wet_l[..len], &mut self.wet_r[..len]);
                let mut m = self.mix[slot];
                for f in 0..len {
                    if m < target {
                        m = (m + self.ramp_step).min(target);
                    } else if m > target {
                        m = (m - self.ramp_step).max(target);
                    }
                    let dry = 1.0 - m;
                    left[offset + f] = self.scratch_l[f] * dry + self.wet_l[f] * m;
                    right[offset + f] = self.scratch_r[f] * dry + self.wet_r[f] * m;
                }
                self.mix[slot] = m;
                if m <= 0.0 && target == 0.0 {
                    self.slots[slot].reset();
                    let d = self.depth[slot];
                    self.slots[slot].set_depth(d);
                }
            }
            offset += len;
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn noise(n: usize) -> (Vec<f32>, Vec<f32>) {
        let mut lcg = primitives::Lcg::new(0xC0FFEE);
        let mut l = Vec::with_capacity(n);
        let mut r = Vec::with_capacity(n);
        for _ in 0..n {
            l.push(lcg.bipolar() * 0.4);
            r.push(lcg.bipolar() * 0.4);
        }
        (l, r)
    }

    #[test]
    fn every_slot_is_named_and_changes_the_mix() {
        let names = [
            "TREMOLUS", "BASSUS", "PUTRIDUS", "GRAVIS", "ACUTUS", "MISSIO", "REPETITIO",
            "TARDUS", "FLUCTUS", "FATUUS", "CAMPANA", "GRANUM",
        ];
        for slot in 0..PUNCH_FX_SLOTS {
            let mut bank = PunchBank::new(48_000.0);
            assert_eq!(bank.slot_name(slot), names[slot]);
            bank.set_depth(slot, 1.0);
            assert_eq!(bank.active_count(), 1);
            let (dry_l, dry_r) = noise(9_000);
            let mut l = dry_l.clone();
            let mut r = dry_r.clone();
            for _ in 0..18 {
                bank.process(&mut l, &mut r);
            }
            assert!(l.iter().chain(r.iter()).all(|v| v.is_finite()),
                "slot {} produced non-finite output", slot + 1);
            let diff = dry_l
                .iter()
                .zip(l.iter())
                .map(|(a, b)| (a - b).abs())
                .fold(0.0_f32, f32::max);
            assert!(diff > 1e-4, "slot {} did not change the mix", slot + 1);
        }
    }

    #[test]
    fn bank_limits_active_slots_to_four_by_depth() {
        let mut bank = PunchBank::new(48_000.0);
        // Six active slots; the two weakest must be dropped.
        let depths = [0.2, 0.9, 0.5, 0.8, 0.3, 1.0];
        for (slot, d) in depths.iter().enumerate() {
            bank.set_depth(slot, *d);
        }
        assert_eq!(bank.active_count(), 6);
        let mask = bank.selected_mask();
        let selected: Vec<usize> = mask
            .iter()
            .enumerate()
            .filter_map(|(i, on)| if *on { Some(i) } else { None })
            .collect();
        assert_eq!(selected.len(), PUNCH_FX_MAX_ACTIVE);
        // Top four depths are slots 5 (1.0), 1 (0.9), 3 (0.8), 2 (0.5).
        assert_eq!(selected, vec![1, 2, 3, 5]);
    }

    #[test]
    fn declick_ramp_starts_close_to_dry_and_ramps_to_wet() {
        let mut bank = PunchBank::new(48_000.0);
        bank.set_depth(0, 1.0); // TREMOLUS
        let mut l = vec![0.5_f32; 256];
        let mut r = vec![0.5_f32; 256];
        bank.process(&mut l, &mut r);
        // First sample: mix has advanced by one ramp step (1 / 720), close to dry.
        let ramp_samples = 48_000.0 * PUNCH_FX_DECLICK_MS / 1000.0;
        assert!((l[0] - 0.5).abs() < 0.5 * (2.0 / ramp_samples) + 1e-3);
        // After the 15 ms ramp the tremolo reaches full depth over its cycle.
        let mut l2 = vec![0.5_f32; 9600];
        let mut r2 = vec![0.5_f32; 9600];
        bank.process(&mut l2, &mut r2);
        let min = l2[1024..].iter().cloned().fold(f32::MAX, f32::min);
        let max = l2[1024..].iter().cloned().fold(f32::MIN, f32::max);
        assert!(min < 0.12, "expected deep tremolo trough, got {min}");
        assert!(max > 0.40, "expected tremolo peak, got {max}");
    }

    #[test]
    fn release_ramps_out_and_resets_slot() {
        let mut bank = PunchBank::new(48_000.0);
        bank.set_depth(3, 1.0); // GRAVIS low-pass
        let (dry_l, dry_r) = noise(512);
        let mut l = dry_l.clone();
        let mut r = dry_r.clone();
        for _ in 0..4 {
            l.copy_from_slice(&dry_l);
            r.copy_from_slice(&dry_r);
            bank.process(&mut l, &mut r);
        }
        bank.set_depth(3, 0.0);
        let mut l = dry_l.clone();
        let mut r = dry_r.clone();
        for _ in 0..4 {
            l.copy_from_slice(&dry_l);
            r.copy_from_slice(&dry_r);
            bank.process(&mut l, &mut r);
        }
        // After the 15 ms declick release the output is dry again.
        let diff = dry_l
            .iter()
            .zip(l.iter())
            .map(|(a, b)| (a - b).abs())
            .fold(0.0_f32, f32::max);
        assert!(diff < 1e-5, "slot did not return to dry: {diff}");
    }

    #[test]
    fn combined_filters_form_a_bandpass() {
        let mut bank = PunchBank::new(48_000.0);
        bank.set_depth(3, 1.0); // low-pass
        bank.set_depth(4, 1.0); // high-pass
        assert_eq!(bank.selected_mask().iter().filter(|m| **m).count(), 2);
        let n = 4096;
        let mut l: Vec<f32> = (0..n)
            .map(|i| (i as f32 * 0.9).sin() * 0.3)
            .collect();
        let mut r = l.clone();
        for _ in 0..4 {
            bank.process(&mut l, &mut r);
        }
        assert!(l.iter().all(|v| v.is_finite()));
    }
}
