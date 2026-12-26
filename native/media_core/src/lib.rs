//! FinePost CPU-only native media processing.
pub mod embedding;
pub mod exif;
pub mod export;
pub mod ffi;
pub mod hash;
pub mod image_ops;
mod watermark;

pub use embedding::{Embedding, compute_embedding};
pub use export::{
    CropMode, CropRect, ExportRequest, ExportResult, compute_crop_rect, export_for_platform,
};
pub use image_ops::{generate_thumbnail, prepare_vlm_image};
pub use watermark::{WatermarkAnchor, WatermarkMode, WatermarkSpec};

use rayon::prelude::*;
use serde::{Deserialize, Serialize};
use std::{path::PathBuf, time::UNIX_EPOCH};

pub type Result<T> = std::result::Result<T, Box<dyn std::error::Error + Send + Sync>>;

#[derive(Deserialize)]
pub struct ImportRequest {
    pub source_paths: Vec<PathBuf>,
    pub thumbnail_cache_dir: PathBuf,
    pub thumbnail_max_edge: u32,
    pub siglip_model_path: Option<PathBuf>,
}

#[derive(Default, Debug, Serialize)]
pub struct ImportItem {
    pub source_path: PathBuf,
    pub file_name: String,
    pub file_size_bytes: u64,
    pub width: u32,
    pub height: u32,
    pub captured_at_ms: Option<i64>,
    pub exif: exif::ExifSummary,
    pub sha256: Option<String>,
    pub phash: Option<String>,
    pub sharpness_score: Option<f64>,
    pub thumbnail_path: Option<PathBuf>,
    pub embedding: Option<Vec<f32>>,
    pub embedding_model: Option<&'static str>,
    pub dominant_color_hex: Option<String>,
    pub error: Option<String>,
}

fn import_item(item: &mut ImportItem, req: &ImportRequest) -> Result<()> {
    let photo = image_ops::decode(&item.source_path, true)?;
    item.file_size_bytes = photo.file_size_bytes;
    (item.width, item.height) = photo.pixels.dimensions();
    item.sharpness_score = Some(image_ops::sharpness_score(&photo.pixels)?);
    if let Some(tags) = &photo.metadata {
        item.exif = exif::summary(tags);
        item.captured_at_ms = exif::captured_at_ms(tags);
    }
    if item.captured_at_ms.is_none() {
        let modified = item.source_path.metadata()?.modified()?;
        item.captured_at_ms = Some(match modified.duration_since(UNIX_EPOCH) {
            Ok(d) => d.as_millis() as i64,
            Err(e) => -(e.duration().as_millis() as i64),
        });
    }
    item.sha256 = photo.sha256;
    item.phash = Some(hash::dhash(&photo.pixels)?);
    item.dominant_color_hex = Some(hash::dominant_color_hex(&photo.pixels)?);
    item.thumbnail_path = Some(generate_thumbnail(
        &photo.pixels,
        &req.thumbnail_cache_dir,
        item.sha256.as_deref().ok_or("missing hash")?,
        req.thumbnail_max_edge,
    )?);
    let embedding = embedding::embed(&photo.pixels, req.siglip_model_path.as_deref())?;
    item.embedding = Some(embedding.embedding);
    item.embedding_model = Some(embedding.embedding_model);
    Ok(())
}

pub fn probe_and_import_batch(req: &ImportRequest) -> Result<Vec<ImportItem>> {
    // Limit the number of full-size decodes held in memory while waiting for inference.
    let workers = std::thread::available_parallelism()
        .map_or(1, |n| n.get())
        .min(4)
        .min(req.source_paths.len().max(1));
    let pool = rayon::ThreadPoolBuilder::new()
        .num_threads(workers)
        .build()?;
    Ok(pool.install(|| {
        req.source_paths
            .par_iter()
            .map(|path| {
                let mut item = ImportItem {
                    source_path: path.clone(),
                    file_name: path
                        .file_name()
                        .unwrap_or_default()
                        .to_string_lossy()
                        .into_owned(),
                    ..Default::default()
                };
                match std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| {
                    import_item(&mut item, req)
                })) {
                    Ok(Ok(())) => (),
                    Ok(Err(err)) => item.error = Some(err.to_string()),
                    Err(_) => item.error = Some("image processing failed".into()),
                }
                item
            })
            .collect()
    }))
}
