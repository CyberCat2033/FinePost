use crate::{
    Result,
    image_ops::{decode, resize},
};
use image::{RgbImage, imageops};
use ort::{
    ep,
    session::Session,
    value::{Tensor, TensorElementType, ValueType},
};
use serde::Serialize;
use std::{
    collections::{HashMap, hash_map::Entry},
    path::{Path, PathBuf},
    sync::{LazyLock, Mutex, OnceLock},
};

#[derive(Serialize, Debug)]
pub struct Embedding {
    pub embedding: Vec<f32>,
    pub embedding_model: &'static str,
}

pub fn compute_embedding(
    source_path: &Path,
    siglip_model_path: Option<&Path>,
) -> Result<Embedding> {
    embed(&decode(source_path, false)?.pixels, siglip_model_path)
}

pub(crate) fn embed(image: &RgbImage, model: Option<&Path>) -> Result<Embedding> {
    let (mut embedding, embedding_model) = match model {
        Some(path) if path.try_exists()? => (
            infer(image, &path.canonicalize()?)?,
            "siglip-base-patch16-224-q8",
        ),
        _ => (descriptor(image)?, "visual_hist_v1"),
    };
    let norm = embedding
        .iter()
        .map(|&v| f64::from(v).powi(2))
        .sum::<f64>()
        .sqrt();
    if !norm.is_finite() || norm == 0.0 {
        return Err("invalid embedding norm".into());
    }
    for v in &mut embedding {
        *v = (f64::from(*v) / norm) as f32;
    }
    Ok(Embedding {
        embedding,
        embedding_model,
    })
}

fn load_session(path: &Path) -> ort::Result<Session> {
    let threads = std::thread::available_parallelism().map_or(1, |n| n.get().min(4));
    static ENV: LazyLock<ort::Result<ort::environment::Environment>> =
        LazyLock::new(|| ort::init().with_telemetry(false).build());
    let env = ENV.as_ref().map_err(|e| ort::Error::new(e.to_string()))?;
    Session::builder(env)?
        .with_no_environment_execution_providers()?
        .with_execution_providers([ep::CPU::default().build().error_on_failure()])?
        .with_intra_threads(threads)?
        .with_intra_op_spinning(false)?
        .commit_from_file(path)
}

fn infer(image: &RgbImage, path: &Path) -> Result<Vec<f32>> {
    static SESSIONS: OnceLock<Mutex<HashMap<PathBuf, Session>>> = OnceLock::new();
    let mut sessions = SESSIONS
        .get_or_init(Mutex::default)
        .lock()
        .map_err(|_| "ONNX cache poisoned")?;
    let session = match sessions.entry(path.to_owned()) {
        Entry::Occupied(entry) => entry.into_mut(),
        Entry::Vacant(entry) => entry.insert(load_session(path)?),
    };
    let [input] = session.inputs() else {
        return Err("expected one SigLIP image input".into());
    };
    let ValueType::Tensor {
        ty: TensorElementType::Float32,
        shape,
        ..
    } = input.dtype()
    else {
        return Err("expected float32 SigLIP image input".into());
    };
    let (h, w) = match &shape[..] {
        [1 | -1, 3 | -1, h, w] => (*h, *w),
        [] => (-1, -1),
        _ => return Err("expected NCHW SigLIP input".into()),
    };
    let dimension = |n| if n == -1 { 224 } else { n };
    let (h, w) = (dimension(h), dimension(w));
    if h <= 0 || w <= 0 || h.saturating_mul(w) > 4096 * 4096 {
        return Err("invalid SigLIP input dimensions".into());
    }
    let resized = resize(image, w as u32, h as u32)?;
    let len = (w * h) as usize;
    let mut values = vec![0f32; 3 * len];
    for (i, pixel) in resized.pixels().enumerate() {
        for c in 0..3 {
            values[c * len + i] = (f32::from(pixel[c]) / 255.0 - 0.5) / 0.5;
        }
    }
    let tensor = Tensor::from_array(([1, 3, h, w], values))?;
    let outputs = session.run(ort::inputs![tensor])?;
    let (shape, values) = ["pooler_output", "embeddings", "image_embeds"]
        .into_iter()
        .chain(outputs.keys())
        .filter_map(|name| outputs.get(name))
        .find_map(|v| v.try_extract_tensor::<f32>().ok())
        .ok_or("no float32 SigLIP output")?;
    pool(shape, values)
}

fn pool(shape: &[i64], values: &[f32]) -> Result<Vec<f32>> {
    match shape {
        [_] | [1, _] => Ok(values.to_vec()),
        [1, tokens, dim] if *dim > 0 && *tokens > 0 => {
            let mut pooled = vec![0f32; *dim as usize];
            for row in values.chunks_exact(pooled.len()) {
                for (sum, v) in pooled.iter_mut().zip(row) {
                    *sum += v;
                }
            }
            for v in &mut pooled {
                *v /= *tokens as f32;
            }
            Ok(pooled)
        }
        _ => Err("expected a vector or [1, tokens, dim] SigLIP output".into()),
    }
}

// Each quadrant votes into eight saturation-weighted hue bins, four value
// bins and four magnitude-weighted luminance gradient directions.
fn descriptor(image: &RgbImage) -> Result<Vec<f32>> {
    let small = resize(image, 32, 32)?;
    let gray = imageops::grayscale(&small);
    let mut bins = vec![0f32; 64];
    for (x, y, pixel) in small.enumerate_pixels() {
        let start = (y / 16 * 2 + x / 16) as usize * 16;
        let cell = &mut bins[start..start + 16];
        let [r, g, b] = pixel.0.map(f32::from);
        let v = r.max(g).max(b);
        let chroma = v - r.min(g).min(b);
        if chroma > 0.0 {
            let hue = if v == r {
                (g - b) / chroma
            } else if v == g {
                2.0 + (b - r) / chroma
            } else {
                4.0 + (r - g) / chroma
            };
            cell[((hue.rem_euclid(6.0) * 8.0 / 6.0) as usize) % 8] += chroma / v;
        }
        cell[8 + v as usize / 64] += 1.0;
        if x < 31 && y < 31 {
            let luma = |x, y| f32::from(gray.get_pixel(x, y)[0]);
            let dx = luma(x + 1, y) - luma(x, y);
            let dy = luma(x, y + 1) - luma(x, y);
            let angle = dy.atan2(dx).rem_euclid(std::f32::consts::PI);
            cell[12 + ((angle * 4.0 / std::f32::consts::PI) as usize) % 4] += dx.hypot(dy) / 255.0;
        }
    }
    Ok(bins)
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn pools_tokens_along_the_sequence_axis() {
        assert_eq!(
            pool(&[1, 2, 3], &[0., 1., 2., 4., 5., 6.]).unwrap(),
            [2., 3., 4.]
        );
    }
}
