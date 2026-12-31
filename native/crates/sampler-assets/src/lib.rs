//! WAV I/O, factory pack building and loading.

use std::collections::HashMap;
use std::fs;
use std::path::{Path, PathBuf};

use anyhow::{anyhow, bail, Context, Result};
use hound::{SampleFormat, WavReader, WavSpec, WavWriter};
use sampler_dsp::SampleBuffer;
use sampler_model::{FactoryPack, SampleMeta, FACTORY_SAMPLE_RATE, KIT_SAMPLE_BASE};
use sha2::{Digest, Sha256};

pub const PACK_SCHEMA_VERSION: u32 = 1;

/// Decode a WAV file into an in-memory f32 buffer.
pub fn decode_wav(path: &Path) -> Result<SampleBuffer> {
    let mut reader =
        WavReader::open(path).with_context(|| format!("open WAV {}", path.display()))?;
    let spec = reader.spec();
    let channels = spec.channels.max(1);
    let data: Vec<f32> = match spec.sample_format {
        SampleFormat::Float => reader
            .samples::<f32>()
            .collect::<std::result::Result<Vec<_>, _>>()?,
        SampleFormat::Int => {
            let scale = match spec.bits_per_sample {
                8 => 1.0 / 128.0,
                16 => 1.0 / 32768.0,
                24 => 1.0 / 8_388_608.0,
                _ => 1.0 / 2_147_483_648.0,
            };
            reader
                .samples::<i32>()
                .map(|s| s.map(|v| v as f32 * scale))
                .collect::<std::result::Result<Vec<_>, _>>()?
        }
    };
    Ok(SampleBuffer::from_interleaved(spec.sample_rate, channels, data))
}

/// Minimal typed WAV writer used by tests and the CLI renderer.
pub fn write_wav_f32(path: &Path, sample_rate: u32, channels: u16, data: &[f32]) -> Result<()> {
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent)?;
    }
    let spec = WavSpec {
        channels: channels.max(1),
        sample_rate,
        bits_per_sample: 32,
        sample_format: SampleFormat::Float,
    };
    let mut writer = WavWriter::create(path, spec)?;
    for &s in data {
        writer.write_sample(s)?;
    }
    writer.finalize()?;
    Ok(())
}

/// Minimal typed 16-bit PCM writer used by the CLI renderer.
pub fn write_wav_i16(path: &Path, sample_rate: u32, channels: u16, data: &[f32]) -> Result<()> {
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent)?;
    }
    let spec = WavSpec {
        channels: channels.max(1),
        sample_rate,
        bits_per_sample: 16,
        sample_format: SampleFormat::Int,
    };
    let mut writer = WavWriter::create(path, spec)?;
    for &s in data {
        let v = (s.clamp(-1.0, 1.0) * 32767.0).round() as i16;
        writer.write_sample(v)?;
    }
    writer.finalize()?;
    Ok(())
}

fn write_pcm16(path: &Path, buffer: &SampleBuffer) -> Result<()> {
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent)?;
    }
    let spec = WavSpec {
        channels: buffer.channels,
        sample_rate: buffer.sample_rate,
        bits_per_sample: 16,
        sample_format: SampleFormat::Int,
    };
    let mut writer = WavWriter::create(path, spec)?;
    for &s in &buffer.data {
        let v = (s.clamp(-1.0, 1.0) * 32767.0).round() as i16;
        writer.write_sample(v)?;
    }
    writer.finalize()?;
    Ok(())
}

fn category_for_rom(id: u32) -> &'static str {
    match id {
        1..=69 => "drums",
        70..=114 => "phrases",
        115..=127 => "instruments",
        128..=155 => "one_shots",
        156..=220 => "sfx_foley",
        _ => "unknown",
    }
}

/// Canonical display name: strip the three-digit bank prefix, trim and
/// collapse whitespace. The Noel bank filenames already carry the final names.
fn canonical_name(id: u32, file_stem: &str) -> String {
    let _ = id;
    let rest = file_stem
        .trim_start_matches(|c: char| c.is_ascii_digit())
        .trim();
    rest.split_whitespace().collect::<Vec<_>>().join(" ")
}

/// Parse the numeric prefix from filenames like `001 BATTLE KIK.wav` or
/// `198FINAL BREATH.wav`.
fn parse_valid_number(file_name: &str) -> Option<u32> {
    let bytes = file_name.as_bytes();
    if bytes.len() < 3 || !bytes[0..3].iter().all(|b| b.is_ascii_digit()) {
        return None;
    }
    let n = file_name[0..3].parse::<u32>().ok()?;
    if (1..=220).contains(&n) {
        Some(n)
    } else {
        None
    }
}

/// Build the compact factory pack from the raw folder. Strips ID3 metadata,
/// normalizes names, writes 16-bit PCM files and returns the manifest.
pub fn build_pack(raw_dir: &Path, out_dir: &Path) -> Result<FactoryPack> {
    let samples_dir = out_dir.join("samples");
    let kits_dir = out_dir.join("kits");
    fs::create_dir_all(&samples_dir)?;
    fs::create_dir_all(&kits_dir)?;

    let mut entries: Vec<(u32, PathBuf, String)> = Vec::new();
    for entry in fs::read_dir(raw_dir).with_context(|| format!("read {}", raw_dir.display()))? {
        let entry = entry?;
        let path = entry.path();
        if path.extension().and_then(|e| e.to_str()).map(|e| e.eq_ignore_ascii_case("wav")) != Some(true) {
            continue;
        }
        let name = entry.file_name().to_string_lossy().to_string();
        if let Some(id) = parse_valid_number(&name) {
            entries.push((id, path, name));
        }
    }
    entries.sort_by_key(|(id, _, _)| *id);
    if entries.len() != 220 {
        eprintln!(
            "warning: expected 220 numbered ROM samples, found {}",
            entries.len()
        );
    }

    let mut samples = Vec::with_capacity(entries.len() + 5);
    for (id, path, file_name) in entries {
        let buffer = decode_wav(&path)?;
        let stem = Path::new(&file_name)
            .file_stem()
            .and_then(|s| s.to_str())
            .unwrap_or(&file_name);
        let display = canonical_name(id, stem);
        let pcm_path = samples_dir.join(format!("{id:03}.wav"));
        write_pcm16(&pcm_path, &buffer)?;
        let mut hasher = Sha256::new();
        for &s in &buffer.data {
            let v = (s.clamp(-1.0, 1.0) * 32767.0).round() as i16;
            hasher.update(v.to_le_bytes());
        }
        let sha256 = hex(&hasher.finalize());
        samples.push(SampleMeta {
            id,
            name: display,
            category: category_for_rom(id).to_string(),
            rom: true,
            file: format!("samples/{id:03}.wav"),
            sha256,
            frames: buffer.frames as u64,
            sample_rate: buffer.sample_rate,
            channels: buffer.channels,
            bits: 16,
            duration_sec: buffer.frames as f32 / buffer.sample_rate as f32,
            root_note: None,
            bpm_hint: None,
        });
    }

    let kits_dir_in = raw_dir.join("KITS");
    if kits_dir_in.is_dir() {
        let mut kit_entries: Vec<PathBuf> = fs::read_dir(&kits_dir_in)?
            .filter_map(|e| e.ok().map(|e| e.path()))
            .filter(|p| p.extension().and_then(|e| e.to_str()).map(|e| e.eq_ignore_ascii_case("wav")) == Some(true))
            .collect();
        kit_entries.sort();
        for (i, path) in kit_entries.iter().enumerate() {
            let id = KIT_SAMPLE_BASE + (i as u32) + 1;
            let buffer = decode_wav(path)?;
            let pcm_path = kits_dir.join(format!("kit-{:03}.wav", i + 1));
            write_pcm16(&pcm_path, &buffer)?;
            let mut hasher = Sha256::new();
            for &s in &buffer.data {
                let v = (s.clamp(-1.0, 1.0) * 32767.0).round() as i16;
                hasher.update(v.to_le_bytes());
            }
            samples.push(SampleMeta {
                id,
                name: format!("NOEL KIT {:03}", i + 1),
                category: "kits".to_string(),
                rom: false,
                file: format!("kits/kit-{:03}.wav", i + 1),
                sha256: hex(&hasher.finalize()),
                frames: buffer.frames as u64,
                sample_rate: buffer.sample_rate,
                channels: buffer.channels,
                bits: 16,
                duration_sec: buffer.frames as f32 / buffer.sample_rate as f32,
                root_note: None,
                bpm_hint: None,
            });
        }
    }

    let pack = FactoryPack {
        schema_version: PACK_SCHEMA_VERSION,
        pack_version: "0.1.0".to_string(),
        name: "EP-1320 Noel Factory Pack".to_string(),
        generated_by: format!("sampler-assets {}", env!("CARGO_PKG_VERSION")),
        samples,
    };
    fs::write(out_dir.join("manifest.json"), serde_json::to_vec_pretty(&pack)?)?;
    Ok(pack)
}

fn hex(bytes: &[u8]) -> String {
    bytes.iter().map(|b| format!("{b:02x}")).collect()
}

/// Loaded sample buffer plus manifest metadata.
#[derive(Clone, Debug)]
pub struct LoadedSample {
    pub meta: SampleMeta,
    pub buffer: SampleBuffer,
}

/// In-memory bank of sample buffers, indexed by stable sample id.
#[derive(Clone, Debug)]
pub struct SampleBank {
    pub pack: FactoryPack,
    pub samples: Vec<LoadedSample>,
    index: HashMap<u32, usize>,
}

impl Default for SampleBank {
    fn default() -> Self {
        Self::empty()
    }
}

impl SampleBank {
    pub fn empty() -> Self {
        Self {
            pack: FactoryPack {
                schema_version: PACK_SCHEMA_VERSION,
                pack_version: "0.0.0".into(),
                name: "Empty".into(),
                generated_by: "manual".into(),
                samples: Vec::new(),
            },
            samples: Vec::new(),
            index: HashMap::new(),
        }
    }

    pub fn from_loaded(pack: FactoryPack, samples: Vec<LoadedSample>) -> Self {
        let mut index = HashMap::new();
        for (i, sample) in samples.iter().enumerate() {
            index.insert(sample.meta.id, i);
        }
        Self { pack, samples, index }
    }

    pub fn load_dir(pack_dir: &Path) -> Result<Self> {
        let manifest_path = pack_dir.join("manifest.json");
        let manifest = fs::read_to_string(&manifest_path)
            .with_context(|| format!("read manifest {}", manifest_path.display()))?;
        let pack: FactoryPack = serde_json::from_str(&manifest)?;
        let mut samples = Vec::with_capacity(pack.samples.len());
        for meta in &pack.samples {
            let path = pack_dir.join(&meta.file);
            let buffer = decode_wav(&path)
                .with_context(|| format!("load sample {} ({})", meta.id, path.display()))?;
            samples.push(LoadedSample {
                meta: meta.clone(),
                buffer,
            });
        }
        Ok(Self::from_loaded(pack, samples))
    }

    pub fn index_of(&self, id: u32) -> Option<usize> {
        self.index.get(&id).copied()
    }

    pub fn get(&self, index: usize) -> Option<&LoadedSample> {
        self.samples.get(index)
    }

    pub fn len(&self) -> usize {
        self.samples.len()
    }

    pub fn is_empty(&self) -> bool {
        self.samples.is_empty()
    }

    pub fn total_bytes(&self) -> usize {
        self.samples.iter().map(|s| s.buffer.data.len() * 4).sum()
    }
}

pub fn verify_pack(pack_dir: &Path) -> Result<()> {
    let bank = SampleBank::load_dir(pack_dir)?;
    if bank.len() < 220 {
        bail!("pack has only {} samples (expected at least 220)", bank.len());
    }
    for s in &bank.samples {
        if s.buffer.sample_rate != FACTORY_SAMPLE_RATE {
            bail!(
                "sample {} has sample rate {} (expected {})",
                s.meta.id,
                s.buffer.sample_rate,
                FACTORY_SAMPLE_RATE
            );
        }
        if s.buffer.data.iter().any(|v| !v.is_finite()) {
            bail!("sample {} contains non-finite values", s.meta.id);
        }
    }
    Ok(())
}

/// Collect a deterministic preview (first 12 peaks) for UI tests.
pub fn peak_preview(buffer: &SampleBuffer, buckets: usize) -> Vec<f32> {
    if buffer.frames == 0 || buckets == 0 {
        return Vec::new();
    }
    let step = (buffer.frames / buckets).max(1);
    let mut out = Vec::with_capacity(buckets);
    for b in 0..buckets {
        let start = b * step;
        let end = ((b + 1) * step).min(buffer.frames);
        let mut peak = 0.0_f32;
        for f in start..end {
            let s = buffer.data[f * buffer.channels as usize].abs();
            if s > peak {
                peak = s;
            }
        }
        out.push(peak);
    }
    out
}

pub fn ensure_pack_exists(pack_dir: &Path, raw_dir: &Path) -> Result<()> {
    if pack_dir.join("manifest.json").is_file() {
        return Ok(());
    }
    if !raw_dir.is_dir() {
        return Err(anyhow!(
            "factory pack missing at {} and raw folder not found at {}",
            pack_dir.display(),
            raw_dir.display()
        ));
    }
    build_pack(raw_dir, pack_dir)?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::time::{SystemTime, UNIX_EPOCH};

    fn temp_dir(tag: &str) -> PathBuf {
        let n = SystemTime::now().duration_since(UNIX_EPOCH).unwrap().as_nanos();
        std::env::temp_dir().join(format!("sampler-assets-{tag}-{n}"))
    }

    #[test]
    fn wav_roundtrip_float() {
        let dir = temp_dir("wav");
        let path = dir.join("tone.wav");
        let data = vec![0.0_f32, 0.5, -0.5, 1.0];
        write_wav_f32(&path, 48_000, 1, &data).unwrap();
        let buf = decode_wav(&path).unwrap();
        assert_eq!(buf.sample_rate, 48_000);
        assert_eq!(buf.channels, 1);
        assert_eq!(buf.frames, 4);
        assert!((buf.data[1] - 0.5).abs() < 1e-6);
        let _ = fs::remove_dir_all(dir);
    }

    #[test]
    fn canonical_names_strip_bank_prefix() {
        assert_eq!(canonical_name(1, "001 HOLLY KIK"), "HOLLY KIK");
        assert_eq!(canonical_name(130, "130 HO HO HO"), "HO HO HO");
        assert_eq!(canonical_name(166, "166 SLEIGH BELLS RUN"), "SLEIGH BELLS RUN");
    }

    #[test]
    fn build_pack_from_workspace_samples_if_present() {
        let raw = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../../Noel sounds");
        if !raw.is_dir() {
            eprintln!("skipping: raw sample folder not found at {}", raw.display());
            return;
        }
        let out = temp_dir("pack");
        let pack = build_pack(&raw, &out).unwrap();
        assert_eq!(pack.samples.len(), 225);
        let bank = SampleBank::load_dir(&out).unwrap();
        assert_eq!(bank.len(), 225);
        assert_eq!(bank.get(bank.index_of(1).unwrap()).unwrap().meta.name, "HOLLY KIK");
        verify_pack(&out).unwrap();
        let _ = fs::remove_dir_all(out);
    }
}
