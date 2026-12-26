use crate::{
    Result, WatermarkSpec,
    image_ops::{atomic_write, contain, decode, encode, resize},
};
use fast_image_resize::images::CroppedImage;
use image::{Rgb, RgbImage, imageops, metadata::Orientation};
use serde::{Deserialize, Serialize};
use std::path::PathBuf;

#[derive(Clone, Copy, Debug, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum CropMode {
    Original,
    #[serde(rename = "crop_4_5")]
    Crop4x5,
    #[serde(rename = "crop_1_1")]
    Crop1x1,
    #[serde(rename = "crop_1_91_1")]
    Crop191x1,
    FitWhite,
    FitBlur,
}

#[derive(Debug, PartialEq, Serialize)]
pub struct CropRect {
    pub x: u32,
    pub y: u32,
    pub width: u32,
    pub height: u32,
}

/// Source coordinates after EXIF orientation. Both fit modes keep every pixel.
pub fn compute_crop_rect(width: u32, height: u32, mode: CropMode) -> Result<CropRect> {
    if width == 0 || height == 0 {
        return Err("dimensions must be positive".into());
    }
    let ratio = match mode {
        CropMode::Crop4x5 => 0.8,
        CropMode::Crop1x1 => 1.0,
        CropMode::Crop191x1 => 1.91,
        _ => {
            return Ok(CropRect {
                x: 0,
                y: 0,
                width,
                height,
            });
        }
    };
    let w = width.min((f64::from(height) * ratio).round() as u32).max(1);
    let h = height.min((f64::from(width) / ratio).round() as u32).max(1);
    Ok(CropRect {
        x: (width - w) / 2,
        y: (height - h) / 2,
        width: w,
        height: h,
    })
}

#[derive(Deserialize)]
pub struct ExportRequest {
    pub source_path: PathBuf,
    pub output_path: PathBuf,
    pub crop_mode: CropMode,
    #[serde(default = "strip_by_default")]
    pub strip_gps: bool,
    pub max_edge: u32,
    pub jpeg_quality: u8,
    pub watermark: Option<WatermarkSpec>,
}

fn strip_by_default() -> bool {
    true
}

#[derive(Serialize)]
pub struct ExportResult {
    pub output_path: PathBuf,
    pub width: u32,
    pub height: u32,
    pub file_size_bytes: u64,
    pub gps_stripped: bool,
    pub watermark_applied: bool,
}

fn square_fit(image: &RgbImage, max_edge: u32, white: bool) -> Result<RgbImage> {
    let (w, h) = image.dimensions();
    let side = max_edge.min(w.max(h));
    image::Limits::default().reserve_buffer(side, side, image::ColorType::Rgb8)?;
    let (mut canvas, padding) = if white {
        (
            RgbImage::from_pixel(side, side, Rgb([255; 3])),
            (side as f64 * 0.04).round() as u32,
        )
    } else {
        let rect = compute_crop_rect(w, h, CropMode::Crop1x1)?;
        let cover = CroppedImage::new(image, rect.x, rect.y, rect.width, rect.height)?;
        // Blur a small cover so cost stays bounded even for full-resolution exports.
        let edge = side.min(128);
        let small = resize(&cover, edge, edge)?;
        let blurred = imageops::blur(&small, edge as f32 * 0.05);
        (resize(&blurred, side, side)?, 0)
    };
    let inset = contain(image, side - 2 * padding)?;
    imageops::replace(
        &mut canvas,
        &inset,
        ((side - inset.width()) / 2).into(),
        ((side - inset.height()) / 2).into(),
    );
    Ok(canvas)
}

pub fn export_for_platform(req: &ExportRequest) -> Result<ExportResult> {
    if req.max_edge == 0 {
        return Err("max_edge must be positive".into());
    }
    if req.output_path.exists()
        && req.output_path.canonicalize()? == req.source_path.canonicalize()?
    {
        return Err("output must differ from source".into());
    }
    let photo = decode(&req.source_path, false)?;
    let img = photo.pixels;
    let (w, h) = img.dimensions();
    let mut image = match req.crop_mode {
        CropMode::FitWhite => square_fit(&img, req.max_edge, true)?,
        CropMode::FitBlur => square_fit(&img, req.max_edge, false)?,
        CropMode::Original if w.max(h) <= req.max_edge => img,
        mode => {
            let rect = compute_crop_rect(w, h, mode)?;
            let crop = CroppedImage::new(&img, rect.x, rect.y, rect.width, rect.height)?;
            contain(&crop, req.max_edge)?
        }
    };
    let watermark_applied = match &req.watermark {
        Some(mark) => mark.apply(&mut image)?,
        None => false,
    };
    let tags = photo.metadata.filter(|_| !req.strip_gps).map(|exif| {
        let mut data = exif.buf().to_vec();
        let _ = Orientation::remove_from_exif_chunk(&mut data);
        data
    });
    let bytes = encode(&image, req.jpeg_quality, tags)?;
    atomic_write(&req.output_path, &bytes)?;
    Ok(ExportResult {
        output_path: req.output_path.clone(),
        width: image.width(),
        height: image.height(),
        file_size_bytes: bytes.len() as u64,
        gps_stripped: req.strip_gps,
        watermark_applied,
    })
}
