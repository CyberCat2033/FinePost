use crate::{Result, exif, hash};
use fast_image_resize::{FilterType, IntoImageView, ResizeAlg, ResizeOptions, Resizer};
use image::{
    DynamicImage, ImageDecoder, ImageEncoder, ImageFormat, ImageReader, RgbImage,
    codecs::jpeg::JpegEncoder,
};
use std::{
    fs,
    io::{Cursor, Write},
    path::{Path, PathBuf},
};
use tempfile::NamedTempFile;

pub(crate) struct Photo {
    pub pixels: RgbImage,
    pub metadata: Option<::exif::Exif>,
    pub file_size_bytes: u64,
    pub sha256: Option<String>,
}

pub(crate) fn decode(path: &Path, hash_source: bool) -> Result<Photo> {
    let extension = path.extension().unwrap_or_default().to_ascii_lowercase();
    let format = match extension.to_str() {
        Some("jpg" | "jpeg") => ImageFormat::Jpeg,
        Some("png") => ImageFormat::Png,
        Some("webp") => ImageFormat::WebP,
        _ => return Err("unsupported image extension (expected JPEG, PNG or WebP)".into()),
    };
    let bytes = fs::read(path)?;
    let mut decoder = ImageReader::with_format(Cursor::new(&bytes), format).into_decoder()?;
    image::Limits::default().reserve(decoder.total_bytes())?;
    let metadata = decoder.exif_metadata()?.and_then(exif::parse);
    let mut image = DynamicImage::from_decoder(decoder)?;
    if let Some(tags) = &metadata {
        image.apply_orientation(exif::orientation(tags));
    }
    Ok(Photo {
        pixels: opaque_rgb(image),
        metadata,
        file_size_bytes: bytes.len() as u64,
        sha256: hash_source.then(|| hash::sha256(&bytes)),
    })
}

// A JPEG has no alpha. Composite against white so hidden RGB is never exposed.
fn opaque_rgb(image: DynamicImage) -> RgbImage {
    if !image.color().has_alpha() {
        return image.into_rgb8();
    }
    let rgba = image.into_rgba8();
    RgbImage::from_fn(rgba.width(), rgba.height(), |x, y| {
        let [r, g, b, a] = rgba.get_pixel(x, y).0.map(u16::from);
        image::Rgb([r, g, b].map(|c| (255 - ((255 - c) * a + 127) / 255) as u8))
    })
}

pub(crate) fn resize(image: &impl IntoImageView, width: u32, height: u32) -> Result<RgbImage> {
    let mut resized = RgbImage::new(width, height);
    let opts = ResizeOptions::new().resize_alg(ResizeAlg::Convolution(FilterType::CatmullRom));
    Resizer::new().resize(image, &mut resized, &opts)?;
    Ok(resized)
}

pub(crate) fn contain(image: &impl IntoImageView, max_edge: u32) -> Result<RgbImage> {
    let (w, h) = (image.width(), image.height());
    let edge = w.max(h);
    let scale = |n| {
        ((f64::from(n) * f64::from(max_edge.min(edge)) / f64::from(edge)).round() as u32).max(1)
    };
    resize(image, scale(w), scale(h))
}

/// Measure at a fixed maximum resolution, independent of the thumbnail cache.
pub(crate) fn sharpness_score(image: &RgbImage) -> Result<f64> {
    let gray = if image.width().max(image.height()) > 512 {
        let small = contain(image, 512)?;
        image::imageops::grayscale(&small)
    } else {
        image::imageops::grayscale(image)
    };
    let (w, h) = gray.dimensions();
    if w < 3 || h < 3 {
        return Ok(0.0);
    }

    // Exclude the border so padding cannot create artificial edges. Integer
    // moments are exact for at most 512² samples in the range -1020..=1020.
    let mut sum = 0i64;
    let mut squares = 0i64;
    let luma = |x, y| i64::from(gray.get_pixel(x, y)[0]);
    for y in 1..h - 1 {
        for x in 1..w - 1 {
            let lap =
                luma(x - 1, y) + luma(x + 1, y) + luma(x, y - 1) + luma(x, y + 1) - 4 * luma(x, y);
            sum += lap;
            squares += lap * lap;
        }
    }
    let n = f64::from((w - 2) * (h - 2));
    let variance = (squares as f64 / n - (sum as f64 / n).powi(2)).max(0.0);
    // A Laplacian RMS deviation of ten luma levels scores 50.
    Ok(100.0 * variance / (variance + 100.0))
}

pub(crate) fn encode(image: &RgbImage, quality: u8, exif: Option<Vec<u8>>) -> Result<Vec<u8>> {
    if !(1..=100).contains(&quality) {
        return Err("jpeg_quality must be 1..100".into());
    }
    let mut bytes = Vec::new();
    let mut encoder = JpegEncoder::new_with_quality(&mut bytes, quality);
    if let Some(data) = exif {
        encoder.set_exif_metadata(data)?;
    }
    encoder.encode_image(image)?;
    Ok(bytes)
}

fn write_temp(path: &Path, bytes: &[u8]) -> Result<tempfile::TempPath> {
    let dir = path.parent().ok_or("invalid output path")?;
    fs::create_dir_all(dir)?;
    let mut temp = NamedTempFile::new_in(dir)?;
    temp.write_all(bytes)?;
    Ok(temp.into_temp_path())
}

pub(crate) fn atomic_write(path: &Path, bytes: &[u8]) -> Result<()> {
    write_temp(path, bytes)?.persist(path)?;
    Ok(())
}

pub fn generate_thumbnail(
    image: &RgbImage,
    cache_dir: &Path,
    sha256: &str,
    max_edge: u32,
) -> Result<PathBuf> {
    if max_edge == 0 {
        return Err("thumbnail_max_edge must be positive".into());
    }
    if sha256.len() != 64 || !sha256.bytes().all(|c| c.is_ascii_hexdigit()) {
        return Err("invalid SHA-256".into());
    }
    let path = cache_dir.join(format!("{}_{max_edge}.jpg", &sha256[..16]));
    if !path.is_file() {
        let thumb = contain(image, max_edge)?;
        // Duplicate inputs share a cache key. Never replace another worker's
        // completed JPEG, which may already be open for reading on Windows.
        let temp = write_temp(&path, &encode(&thumb, 82, None)?)?;
        match temp.persist_noclobber(&path) {
            Ok(()) => {}
            Err(e) if e.error.kind() == std::io::ErrorKind::AlreadyExists && path.is_file() => {}
            Err(e) => return Err(e.into()),
        }
    }
    Ok(path)
}

pub fn prepare_vlm_image(source_path: &Path, max_edge: u32, jpeg_quality: u8) -> Result<Vec<u8>> {
    if max_edge == 0 {
        return Err("max_edge must be positive".into());
    }
    let photo = decode(source_path, false)?;
    let image = contain(&photo.pixels, max_edge.min(768))?;
    encode(&image, jpeg_quality, None)
}
