//! Linux waveform decoder. See lib/linux_waveform.dart for the matching ABI.
use std::ffi::{c_char, CStr, OsStr};
use std::fs::File;
use std::os::unix::ffi::OsStrExt;
use std::path::Path;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::OnceLock;

use symphonia::core::codecs::registry::CodecRegistry;
use symphonia::core::formats::probe::Hint;
use symphonia::core::formats::TrackType;
use symphonia::core::io::MediaSourceStream;
use symphonia_opus::OpusDecoder;

// Match the Windows decoder: mean squared amplitude across all channels
// every 10 ms. Carry fractional frames across packets (e.g. 22,050 Hz).
#[derive(Default)]
struct Energy {
    windows: Vec<f64>,
    phase: u64,
    count: usize,
    sum: f64,
}

impl Energy {
    fn append(&mut self, samples: &[f32], channels: usize, rate: u32) {
        for frame in samples.chunks_exact(channels) {
            for &value in frame {
                if value.is_finite() {
                    let sample = f64::from(value.clamp(-1.0, 1.0));
                    self.sum += sample * sample;
                }
            }
            self.count += channels;
            self.phase += 100;
            if self.phase >= u64::from(rate) {
                self.phase -= u64::from(rate);
                self.flush();
            }
        }
    }

    fn flush(&mut self) {
        if self.count > 0 {
            self.windows.push(self.sum / self.count as f64);
            self.count = 0;
            self.sum = 0.0;
        }
    }
}

fn decode(path: &Path, cancelled: &AtomicBool) -> Option<Vec<f64>> {
    if cancelled.load(Ordering::Relaxed) || !path.is_file() {
        return None;
    }
    let file = File::open(path).ok()?;
    let stream = MediaSourceStream::new(Box::new(file), Default::default());
    let mut hint = Hint::new();
    if let Some(ext) = path.extension().and_then(OsStr::to_str) {
        hint.with_extension(ext);
    }
    let mut reader = symphonia::default::get_probe()
        .probe(&hint, stream, Default::default(), Default::default())
        .ok()?;
    let track = reader.default_track(TrackType::Audio)?;
    let id = track.id;
    let mut codecs = CodecRegistry::new();
    symphonia::default::register_enabled_codecs(&mut codecs);
    codecs.register_audio_decoder::<OpusDecoder>();
    let mut decoder = codecs
        .make_audio_decoder(track.codec_params.as_ref()?.audio()?, &Default::default())
        .ok()?;

    let mut energy = Energy::default();
    let mut samples = Vec::<f32>::new();
    while !cancelled.load(Ordering::Relaxed) {
        let Some(packet) = reader.next_packet().ok()? else {
            energy.flush();
            return (!energy.windows.is_empty()).then_some(energy.windows);
        };
        if packet.track_id != id {
            continue;
        }
        let buffer = decoder.decode(&packet).ok()?;
        let channels = buffer.spec().channels().count();
        let rate = buffer.spec().rate();
        if channels == 0 || rate < 100 {
            return None;
        }
        samples.resize(buffer.samples_interleaved(), 0.0);
        buffer.copy_to_slice_interleaved(&mut samples);
        energy.append(&samples, channels, rate);
    }
    None
}

// Dart owns this handle until the worker isolate finishes copying its output.
// The UI isolate may set the cancellation flag concurrently.
#[derive(Default)]
pub struct Job {
    cancelled: AtomicBool,
    result: OnceLock<Vec<f64>>,
}

#[no_mangle]
pub extern "C" fn waveform_new() -> *mut Job {
    Box::into_raw(Box::default())
}

/// # Safety
/// `job` must point to a live handle returned by waveform_new.
#[no_mangle]
pub unsafe extern "C" fn waveform_cancel(job: *const Job) {
    (*job).cancelled.store(true, Ordering::Relaxed);
}

/// # Safety
/// The caller supplies a live single-use job, a NUL-terminated path and a
/// writable length. The returned slice stays valid until waveform_free.
#[no_mangle]
pub unsafe extern "C" fn waveform_analyze(
    job: *const Job,
    path: *const c_char,
    length: *mut usize,
) -> *const f64 {
    let job = &*job;
    let path = Path::new(OsStr::from_bytes(CStr::from_ptr(path).to_bytes()));
    // No decoder panic may cross the FFI boundary for a malformed file.
    let result = std::panic::catch_unwind(|| decode(path, &job.cancelled));
    if let Ok(Some(samples)) = result {
        let data = job.result.get_or_init(|| samples);
        *length = data.len();
        return data.as_ptr();
    }
    *length = 0;
    std::ptr::null()
}

/// # Safety
/// Call exactly once after all operations on this job have finished.
#[no_mangle]
pub unsafe extern "C" fn waveform_free(job: *mut Job) {
    drop(Box::from_raw(job));
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn interleaved_samples_and_partial_windows() {
        let mut energy = Energy::default();
        energy.append(&[1.0, -1.0], 2, 200);
        energy.append(&[0.0, 0.0, -0.5, 0.5], 2, 200);
        energy.flush();
        assert_eq!(energy.windows, vec![0.5, 0.25]);
    }

    #[test]
    fn fractional_windows_do_not_drift() {
        let mut energy = Energy::default();
        energy.append(&vec![0.0; 22050], 1, 22050);
        energy.flush();
        assert_eq!(energy.windows, vec![0.0; 100]);
    }

    #[test]
    fn decode_demos_and_cancel() {
        for name in ["dusk", "orbit", "tide"] {
            let path = Path::new(env!("CARGO_MANIFEST_DIR"))
                .join(format!("../../assets/audio/{name}.mp3"));
            assert!(decode(&path, &AtomicBool::new(true)).is_none());
            let energy = decode(&path, &AtomicBool::new(false)).unwrap();
            assert!(energy.len() > 1000);
            assert!(energy.iter().all(|s| (0.0..=1.0).contains(s)));
            assert!(energy.iter().any(|s| *s > 0.0));
        }
    }
}
