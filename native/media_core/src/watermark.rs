use crate::Result;
use fast_image_resize::{FilterType, ResizeAlg, ResizeOptions, Resizer};
use image::{DynamicImage, ImageDecoder, ImageReader, RgbImage, RgbaImage};
use serde::Deserialize;
use std::path::{Path, PathBuf};

mod text;

#[derive(Clone, Copy, Debug, Default, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum WatermarkMode {
    #[default]
    Off,
    Text,
    Png,
}

#[derive(Clone, Copy, Debug, Default, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum WatermarkAnchor {
    TopLeft,
    TopCenter,
    TopRight,
    CenterLeft,
    Center,
    CenterRight,
    BottomLeft,
    BottomCenter,
    #[default]
    BottomRight,
}

#[derive(Debug, Deserialize)]
#[serde(default)]
pub struct WatermarkSpec {
    pub mode: WatermarkMode,
    pub text: Option<String>,
    pub logo_path: Option<PathBuf>,
    pub anchor: WatermarkAnchor,
    pub opacity: f64,
    pub scale: f64,
    pub margin_ratio: f64,
}

impl Default for WatermarkSpec {
    fn default() -> Self {
        Self {
            mode: WatermarkMode::Off,
            text: None,
            logo_path: None,
            anchor: WatermarkAnchor::BottomRight,
            opacity: 0.65,
            scale: 0.16,
            margin_ratio: 0.04,
        }
    }
}

impl WatermarkSpec {
    pub(crate) fn apply(&self, canvas: &mut RgbImage) -> Result<bool> {
        let (w, h) = canvas.dimensions();
        let bounds = || {
            (
                ((f64::from(w) * self.scale.clamp(0.04, 0.60)).round() as u32).max(1),
                (h / 2).max(1),
            )
        };
        let mark = match self.mode {
            WatermarkMode::Off => return Ok(false),
            WatermarkMode::Png => {
                let path = self
                    .logo_path
                    .as_deref()
                    .filter(|p| p.is_file())
                    .ok_or("watermark logo is missing or unreadable")?;
                logo(path, bounds()).map_err(|_| "cannot decode or resize watermark logo")?
            }
            WatermarkMode::Text => {
                text::render(self.text.as_deref().unwrap_or_default(), bounds())?
            }
        };

        use WatermarkAnchor::*;
        let margin = self.margin_ratio.clamp(0.0, 0.20);
        let inset = |side| (f64::from(side) * margin).round() as u32;
        let dx = w - mark.width();
        let dy = h - mark.height();
        let left = match self.anchor {
            TopLeft | CenterLeft | BottomLeft => inset(w),
            TopCenter | Center | BottomCenter => dx / 2,
            TopRight | CenterRight | BottomRight => dx - inset(w),
        };
        let top = match self.anchor {
            TopLeft | TopCenter | TopRight => inset(h),
            CenterLeft | Center | CenterRight => dy / 2,
            BottomLeft | BottomCenter | BottomRight => dy - inset(h),
        };

        // The JPEG canvas is already opaque. Blend the RGBA layer directly
        // into its destination rectangle without copying the entire photo.
        let opacity = self.opacity.clamp(0.05, 1.0);
        for (x, y, src) in mark.enumerate_pixels() {
            if src[3] == 0 {
                continue;
            }
            let alpha = f64::from(src[3]) * opacity / 255.0;
            let dst = canvas.get_pixel_mut(left + x, top + y);
            for (background, foreground) in dst.0.iter_mut().zip(src.0) {
                let base = f64::from(*background);
                *background = (base + (f64::from(foreground) - base) * alpha).round() as u8;
            }
        }
        Ok(true)
    }
}

fn fit(width: f64, height: f64, bounds: (u32, u32)) -> (u32, u32) {
    let factor = (f64::from(bounds.0) / width).min(f64::from(bounds.1) / height);
    let scaled = |n: f64| ((n * factor).round() as u32).max(1);
    (scaled(width), scaled(height))
}

const MAX_LOGO_BYTES: u64 = 64 * 1024 * 1024;

fn check_logo_size(width: u32, height: u32) -> Result<()> {
    let bytes = u64::from(width)
        .checked_mul(u64::from(height))
        .and_then(|n| n.checked_mul(4));
    if !(1..=8192).contains(&width)
        || !(1..=8192).contains(&height)
        || bytes.is_none_or(|n| n > MAX_LOGO_BYTES)
    {
        return Err("watermark logo exceeds size limits".into());
    }
    Ok(())
}

fn logo(path: &Path, bounds: (u32, u32)) -> Result<RgbaImage> {
    let mut reader = ImageReader::open(path)?.with_guessed_format()?;
    let mut limits = image::Limits::default();
    limits.max_alloc = Some(MAX_LOGO_BYTES);
    limits.max_image_width = Some(8192);
    limits.max_image_height = Some(8192);
    reader.limits(limits);
    // Check the header on the same decoder used to read pixels, including 16-bit PNGs.
    let decoder = reader.into_decoder()?;
    let (width, height) = decoder.dimensions();
    check_logo_size(width, height)?;
    if decoder.total_bytes() > MAX_LOGO_BYTES {
        return Err("watermark logo exceeds decode budget".into());
    }
    let src = DynamicImage::from_decoder(decoder)?.into_rgba8();
    let (w, h) = fit(f64::from(src.width()), f64::from(src.height()), bounds);
    check_logo_size(w, h)?;
    let mut dst = RgbaImage::new(w, h);
    // Filter premultiplied colors so hidden RGB cannot bleed across edges.
    let opts = ResizeOptions::new()
        .resize_alg(ResizeAlg::Convolution(FilterType::CatmullRom))
        .use_alpha(true);
    Resizer::new().resize(&src, &mut dst, &opts)?;
    Ok(dst)
}

#[test]
fn logo_dimensions_and_rgba_budget_are_bounded() {
    for (w, h) in [
        (0, 1),
        (1, 0),
        (8193, 1),
        (1, 8193),
        (4096, 4097),
        (u32::MAX, u32::MAX),
    ] {
        assert!(check_logo_size(w, h).is_err());
    }
    assert!(check_logo_size(8192, 2048).is_ok());
}
