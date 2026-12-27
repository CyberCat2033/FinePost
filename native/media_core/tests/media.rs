use exif::{Field, In, Rational, Reader, Tag, Value, experimental::Writer};
use finepost_media_core::{
    CropMode::*,
    ExportRequest, ImportItem, ImportRequest, WatermarkMode, WatermarkSpec, compute_crop_rect,
    compute_embedding, export_for_platform, generate_thumbnail,
    hash::{dhash, sha256},
    prepare_vlm_image, probe_and_import_batch,
};
use image::{ImageEncoder, Rgb, RgbImage, codecs::jpeg::JpegEncoder};
use std::{fs, io::Cursor, path::Path, time::UNIX_EPOCH};
use tempfile::tempdir;

fn probe(path: &Path) -> ImportItem {
    let mut items = probe_and_import_batch(&ImportRequest {
        source_paths: vec![path.to_owned()],
        thumbnail_cache_dir: path.parent().unwrap().join("cache"),
        thumbnail_max_edge: 48,
        siglip_model_path: None,
    })
    .unwrap();
    let item = items.pop().unwrap();
    assert_eq!(item.error, None);
    item
}

fn jpeg(img: &RgbImage, quality: u8, tags: Vec<u8>) -> Vec<u8> {
    let mut buf = Vec::new();
    let mut encoder = JpegEncoder::new_with_quality(&mut buf, quality);
    encoder.set_exif_metadata(tags).unwrap();
    encoder.encode_image(img).unwrap();
    buf
}

fn exif_jpeg(orientation: u16) -> Vec<u8> {
    let ascii = |s: &str| Value::Ascii(vec![s.as_bytes().to_vec()]);
    let fields = [
        (Tag::Make, ascii("Canon ")),
        (Tag::Model, ascii("Canon EOS R6")),
        (Tag::Orientation, Value::Short(vec![orientation])),
        (Tag::DateTimeOriginal, ascii("2024:01:01 03:00:00")),
        (Tag::OffsetTimeOriginal, ascii("+03:00")),
        (Tag::DateTimeDigitized, ascii("2025:01:01 00:00:00")),
        (Tag::LensModel, ascii("Prime 50")),
        (
            Tag::FNumber,
            Value::Rational(vec![Rational::from((18, 10))]),
        ),
        (
            Tag::FocalLength,
            Value::Rational(vec![Rational::from((50, 1))]),
        ),
        (Tag::PhotographicSensitivity, Value::Short(vec![400])),
        (Tag::GPSLatitudeRef, ascii("N")),
        (
            Tag::GPSLatitude,
            Value::Rational(vec![Rational::from((1, 1)); 3]),
        ),
    ]
    .map(|(tag, value)| Field {
        tag,
        ifd_num: In::PRIMARY,
        value,
    });
    let mut writer = Writer::new();
    for field in &fields {
        writer.push_field(field);
    }
    let mut data = Cursor::new(Vec::new());
    writer.write(&mut data, true).unwrap();
    let pixels = RgbImage::from_fn(160, 80, |x, y| {
        Rgb([
            if x < 80 { 255 } else { 0 },
            if y < 40 { 255 } else { 0 },
            0,
        ])
    });
    jpeg(&pixels, 95, data.into_inner())
}

#[test]
fn reads_real_app1_and_strips_by_default_or_preserves_without_double_rotation() {
    let dir = tempdir().unwrap();
    let path = dir.path().join("photo.JPG");
    let bytes = exif_jpeg(6);
    fs::write(&path, &bytes).unwrap();
    let item = probe(&path);
    assert_eq!((item.width, item.height), (80, 160));
    assert_eq!(item.file_size_bytes, bytes.len() as u64);
    assert_eq!(item.sha256, Some(sha256(&bytes)));
    assert_eq!(item.captured_at_ms, Some(1704067200000));
    assert!(item.exif.has_gps);
    assert_eq!(item.exif.camera_model.as_deref(), Some("Canon EOS R6"));
    assert_eq!(item.exif.lens_model.as_deref(), Some("Prime 50"));
    assert_eq!(item.exif.focal_length_mm, Some(50.));
    assert_eq!(item.exif.aperture, Some(1.8));
    assert_eq!(item.exif.iso, Some(400));
    for strip_gps in [true, false] {
        let out = dir.path().join(format!("{strip_gps}.jpg"));
        let result = export_for_platform(&ExportRequest {
            source_path: path.clone(),
            output_path: out.clone(),
            strip_gps,
            crop_mode: Original,
            max_edge: 200,
            jpeg_quality: 92,
            watermark: Some(WatermarkSpec {
                mode: WatermarkMode::Text,
                text: Some("©".into()),
                ..Default::default()
            }),
        })
        .unwrap();
        assert_eq!(result.gps_stripped, strip_gps);
        let after = probe(&out);
        assert_eq!(after.exif.has_gps, !strip_gps);
        assert_eq!((after.width, after.height), (80, 160));
        let output = fs::read(out).unwrap();
        assert_eq!(
            Reader::new()
                .read_from_container(&mut Cursor::new(output))
                .is_err(),
            strip_gps
        );
    }
    assert_eq!(fs::read(path).unwrap(), bytes);
}

#[test]
fn applies_all_eight_orientations_before_vlm_encoding() {
    let dir = tempdir().unwrap();
    let path = dir.path().join("photo.jpeg");
    for (i, (red, green)) in [
        (true, true),
        (false, true),
        (false, false),
        (true, false),
        (true, true),
        (true, false),
        (false, false),
        (false, true),
    ]
    .into_iter()
    .enumerate()
    {
        fs::write(&path, exif_jpeg((i + 1) as u16)).unwrap();
        let data = prepare_vlm_image(&path, 200, 82).unwrap();
        let img = image::load_from_memory(&data).unwrap().to_rgb8();
        assert_eq!(img.dimensions(), if i < 4 { (160, 80) } else { (80, 160) });
        let pixel = img.get_pixel(10, 10);
        assert_eq!((pixel[0] > 128, pixel[1] > 128), (red, green));
    }
}

#[test]
fn hashes_raw_bytes_and_distinguishes_opposing_gradients_after_recompression() {
    assert_eq!(
        sha256(b"abc"),
        "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
    );
    let img = RgbImage::from_fn(256, 128, |x, y| {
        Rgb([if y < 64 { x as u8 } else { 255 - x as u8 }; 3])
    });
    let bits = |image| {
        let hash = dhash(image).unwrap();
        assert_eq!(hash.len(), 16);
        assert_eq!(hash, hash.to_ascii_lowercase());
        u64::from_str_radix(&hash, 16).unwrap()
    };
    let decode = |img, quality| {
        image::load_from_memory(&jpeg(img, quality, vec![]))
            .unwrap()
            .to_rgb8()
    };
    let original = decode(&img, 95);
    let compressed = decode(&original, 35);
    let other = image::imageops::flip_horizontal(&img);
    assert!((bits(&original) ^ bits(&compressed)).count_ones() <= 4);
    assert!((bits(&original) ^ bits(&other)).count_ones() >= 48);
}

#[test]
fn concurrent_thumbnail_writers_share_one_complete_jpeg() {
    let dir = tempdir().unwrap();
    let image = RgbImage::new(320, 160);
    let hash = sha256(image.as_raw());
    let start = std::sync::Barrier::new(8);
    std::thread::scope(|scope| {
        for _ in 0..8 {
            scope.spawn(|| {
                start.wait();
                let path = generate_thumbnail(&image, dir.path(), &hash, 48).unwrap();
                assert_eq!(image::image_dimensions(path).unwrap(), (48, 24));
            });
        }
    });
    assert_eq!(fs::read_dir(dir.path()).unwrap().count(), 1);
}

#[test]
fn reuses_thumbnail_and_falls_back_to_mtime_and_visual_histogram() {
    let dir = tempdir().unwrap();
    let path = dir.path().join("color.webp");
    RgbImage::from_pixel(120, 60, Rgb([42, 128, 170]))
        .save(&path)
        .unwrap();
    let item = probe(&path);
    assert_eq!(item.dominant_color_hex.as_deref(), Some("#2A80AA"));
    let mtime = path
        .metadata()
        .unwrap()
        .modified()
        .unwrap()
        .duration_since(UNIX_EPOCH)
        .unwrap();
    assert_eq!(item.captured_at_ms, Some(mtime.as_millis() as i64));
    let thumb = item.thumbnail_path.unwrap();
    assert_eq!(
        thumb,
        dir.path()
            .join("cache")
            .join(format!("{}_48.jpg", &item.sha256.unwrap()[..16]))
    );
    assert_eq!(image::image_dimensions(&thumb).unwrap(), (48, 24));
    fs::File::options()
        .write(true)
        .open(&thumb)
        .unwrap()
        .set_modified(UNIX_EPOCH)
        .unwrap();
    assert_eq!(probe(&path).thumbnail_path.as_ref(), Some(&thumb));
    assert_eq!(thumb.metadata().unwrap().modified().unwrap(), UNIX_EPOCH);
    assert_eq!(fs::read_dir(thumb.parent().unwrap()).unwrap().count(), 1);
    let fallback = compute_embedding(&path, Some(&dir.path().join("missing.onnx"))).unwrap();
    assert_eq!(fallback.embedding_model, "visual_hist_v1");
    assert_eq!(fallback.embedding.len(), 64);
    assert!((fallback.embedding.iter().map(|x| x * x).sum::<f32>() - 1.).abs() < 1e-5);
    assert_eq!(item.embedding, Some(fallback.embedding));
}

#[test]
fn crop_rects_and_exports_match_all_modes() {
    let dir = tempdir().unwrap();
    let src = dir.path().join("photo.png");
    RgbImage::from_pixel(600, 400, Rgb([40, 90, 120]))
        .save(&src)
        .unwrap();
    let out = dir.path().join("out.jpg");
    for (mode, rect, dimensions) in [
        (Original, (0, 0, 600, 400), (200, 133)),
        (Crop4x5, (140, 0, 320, 400), (160, 200)),
        (Crop1x1, (100, 0, 400, 400), (200, 200)),
        (Crop191x1, (0, 43, 600, 314), (200, 105)),
        (FitWhite, (0, 0, 600, 400), (200, 200)),
        (FitBlur, (0, 0, 600, 400), (200, 200)),
    ] {
        let r = compute_crop_rect(600, 400, mode).unwrap();
        assert_eq!((r.x, r.y, r.width, r.height), rect);
        let result = export_for_platform(&ExportRequest {
            source_path: src.clone(),
            output_path: out.clone(),
            crop_mode: mode,
            strip_gps: true,
            max_edge: 200,
            jpeg_quality: 95,
            watermark: None,
        })
        .unwrap();
        assert_eq!((result.width, result.height), dimensions);
        assert_eq!(result.file_size_bytes, out.metadata().unwrap().len());
        let img = image::open(&out).unwrap().to_rgb8();
        assert_eq!(img.dimensions(), dimensions);
        if matches!(mode, FitWhite) {
            assert!(img.get_pixel(6, 100).0.iter().all(|c| *c >= 250));
            assert!(img.get_pixel(9, 100)[0] < 60);
        } else {
            assert!(img.get_pixel(0, 0)[0].abs_diff(40) < 4);
        }
    }
    assert_eq!(fs::read_dir(dir.path()).unwrap().count(), 2);
}

#[test]
fn vlm_is_in_memory_only_and_capped() {
    let dir = tempdir().unwrap();
    let path = dir.path().join("large.png");
    RgbImage::new(900, 450).save(&path).unwrap();
    for (limit, expected) in [(1600, 768), (768, 768), (320, 320)] {
        let data = prepare_vlm_image(&path, limit, 82).unwrap();
        assert_eq!(
            image::guess_format(&data).unwrap(),
            image::ImageFormat::Jpeg
        );
        let img = image::load_from_memory(&data).unwrap();
        assert_eq!((img.width(), img.height()), (expected, expected / 2));
    }
    assert_eq!(fs::read_dir(dir.path()).unwrap().count(), 1);
}

#[test]
fn transparent_pixels_do_not_expose_hidden_color() {
    let dir = tempdir().unwrap();
    let path = dir.path().join("transparent.png");
    image::RgbaImage::from_pixel(32, 32, image::Rgba([255, 0, 0, 0]))
        .save(&path)
        .unwrap();
    assert_eq!(probe(&path).dominant_color_hex.as_deref(), Some("#FFFFFF"));
    let bytes = prepare_vlm_image(&path, 32, 82).unwrap();
    let rgb = image::load_from_memory(&bytes).unwrap().to_rgb8();
    assert!(rgb.as_raw().iter().all(|n| *n > 250));
}

#[test]
fn blur_softens_only_the_background() {
    let dir = tempdir().unwrap();
    let source_path = dir.path().join("split.png");
    let output_path = dir.path().join("fit.jpg");
    RgbImage::from_fn(400, 200, |x, _| Rgb([if x < 200 { 0 } else { 255 }; 3]))
        .save(&source_path)
        .unwrap();
    export_for_platform(&ExportRequest {
        source_path,
        output_path: output_path.clone(),
        crop_mode: FitBlur,
        strip_gps: true,
        max_edge: 200,
        jpeg_quality: 98,
        watermark: None,
    })
    .unwrap();
    let rgb = image::open(output_path).unwrap().to_rgb8();
    assert!((50..150).contains(&rgb.get_pixel(98, 10)[0]));
    assert!(rgb.get_pixel(98, 100)[0] < 10);
    assert!(rgb.get_pixel(102, 100)[0] > 245);
}

#[test]
fn sharpness_separates_blur_and_is_stable_across_resolutions() {
    let dir = tempdir().unwrap();
    let pattern = |scale: u32| {
        RgbImage::from_fn(512 * scale, 256 * scale, |x, y| {
            let square = 32 * scale;
            let white = (x / square + y / square).is_multiple_of(2);
            Rgb([if white { 255 } else { 0 }; 3])
        })
    };
    let measure = |name: &str, image: &RgbImage| {
        let path = dir.path().join(name);
        image.save(&path).unwrap();
        let score = probe(&path).sharpness_score.unwrap();
        assert!((0.0..=100.0).contains(&score));
        score
    };
    let source = pattern(1);
    let sharp = measure("sharp.png", &source);
    let large = measure("large.png", &pattern(2));
    let soft = measure("soft.png", &image::imageops::blur(&source, 6.0));
    assert!(sharp > 55.0 && soft < 20.0, "sharp={sharp}, soft={soft}");
    assert!((sharp - large).abs() < 5.0, "{sharp} vs {large}");
    assert_eq!(measure("again.png", &source), sharp);
    assert_eq!(measure("tiny.png", &RgbImage::new(1, 1)), 0.0);
    let step = RgbImage::from_fn(512, 96, |x, _| Rgb([if x < 256 { 0 } else { 255 }; 3]));
    assert!(measure("step.png", &step) > 55.0);
}

#[test]
fn only_decode_failure_omits_sharpness() {
    let dir = tempdir().unwrap();
    let good = dir.path().join("good.png");
    let bad = dir.path().join("corrupt.png");
    RgbImage::new(32, 32).save(&good).unwrap();
    fs::write(&bad, b"corrupt").unwrap();
    let items = probe_and_import_batch(&ImportRequest {
        source_paths: vec![good, bad],
        thumbnail_cache_dir: dir.path().to_owned(),
        thumbnail_max_edge: 0,
        siglip_model_path: None,
    })
    .unwrap();
    assert!(items.iter().all(|item| item.error.is_some()));
    assert_eq!(items[0].sharpness_score, Some(0.0));
    assert_eq!(items[1].sharpness_score, None);
}
