use finepost_media_core::{ExportRequest, export_for_platform};
use image::{Rgb, RgbImage, Rgba, RgbaImage};
use serde_json::{Value, json};
use std::{fs, path::Path};
use tempfile::tempdir;

fn request(dir: &Path, mark: Value) -> ExportRequest {
    serde_json::from_value(json!({
        "source_path": dir.join("photo.png"),
        "output_path": dir.join("export.jpg"),
        "crop_mode": "crop_1_1",
        "max_edge": 160,
        "jpeg_quality": 100,
        "watermark": mark
    }))
    .unwrap()
}

fn export(req: &ExportRequest) -> RgbImage {
    let result = export_for_platform(req).unwrap();
    assert!(result.gps_stripped);
    image::open(&req.output_path).unwrap().to_rgb8()
}

#[test]
fn png_anchors_and_alpha_are_relative_to_final_crop() {
    let dir = tempdir().unwrap();
    let dir = dir.path();
    RgbImage::new(480, 240).save(dir.join("photo.png")).unwrap();
    let logo = dir.join("logo.png");
    RgbaImage::from_pixel(120, 60, Rgba([255, 255, 255, 128]))
        .save(&logo)
        .unwrap();
    // The 160x160 export should contain a 64x32 mark. Align the edges
    // with JPEG blocks so every pixel inside and outside can be checked.
    for (anchor, left, top) in [
        ("top_left", 16, 16),
        ("top_center", 48, 16),
        ("top_right", 80, 16),
        ("center_left", 16, 64),
        ("center", 48, 64),
        ("center_right", 80, 64),
        ("bottom_left", 16, 112),
        ("bottom_center", 48, 112),
        ("bottom_right", 80, 112),
    ] {
        let photo = export(&request(
            dir,
            json!({
                "mode":"png", "anchor":anchor, "opacity":0.5,
                "scale":0.4, "margin_ratio":0.1, "logo_path":logo
            }),
        ));
        assert_eq!(photo.dimensions(), (160, 160));
        for (x, y, p) in photo.enumerate_pixels() {
            let inside = (left..left + 64).contains(&x) && (top..top + 32).contains(&y);
            let expected = if inside { 64 } else { 0 };
            assert!(p[0].abs_diff(expected) <= 1, "{anchor} at {x},{y}: {p:?}");
        }
    }
}

#[test]
fn tall_logo_fits_half_height_and_transparent_rgb_stays_hidden() {
    let dir = tempdir().unwrap();
    let dir = dir.path();
    RgbImage::new(320, 160).save(dir.join("photo.png")).unwrap();
    let logo = dir.join("logo.webp");
    RgbaImage::from_fn(20, 40, |x, _| {
        if x < 10 {
            Rgba([255, 0, 0, 0])
        } else {
            Rgba([0, 255, 0, 255])
        }
    })
    .save(&logo)
    .unwrap();
    let mut req = request(
        dir,
        json!({
            "mode":"png", "logo_path":logo, "opacity":2, "margin_ratio":-1, "scale":1
        }),
    );
    req.crop_mode = finepost_media_core::CropMode::Original;
    let photo = export(&req);
    assert_eq!(photo.dimensions(), (160, 80));
    // Default bottom right, 20x40 after height limiting.
    assert!(photo.get_pixel(155, 35)[1] < 5);
    assert!(photo.get_pixel(155, 42)[1] > 245);
    assert!(photo.get_pixel(159, 79)[1] > 245);
    assert!(photo.get_pixel(144, 60).0.iter().all(|c| *c < 5));
    assert!(photo.pixels().all(|p| p[0] < 10));
}

#[test]
fn png_clamps_scale_opacity_and_margin() {
    let dir = tempdir().unwrap();
    let dir = dir.path();
    RgbImage::new(160, 160).save(dir.join("photo.png")).unwrap();
    let logo = dir.join("logo.png");
    RgbaImage::from_pixel(80, 40, Rgba([255; 4]))
        .save(&logo)
        .unwrap();
    let render = |scale, opacity, margin| {
        export(&request(
            dir,
            json!({
                "mode":"png", "logo_path":logo, "anchor":"top_left",
                "scale":scale, "opacity":opacity, "margin_ratio":margin
            }),
        ))
    };
    let large = render(1.0, 3.0, 2.0);
    assert_eq!(large, render(0.6, 1.0, 0.2));
    assert!(large.get_pixel(31, 40)[0] < 2);
    assert!(large.get_pixel(32, 32)[0] > 250);
    assert!(large.get_pixel(127, 79)[0] > 250);
    assert!(large.get_pixel(128, 79)[0] < 2);
    let small = render(-1.0, -1.0, -1.0);
    assert_eq!(small, render(0.04, 0.05, 0.0));
    assert!(small.get_pixel(1, 1)[0].abs_diff(13) <= 2);
    assert!(small.get_pixel(8, 1)[0] < 2);
}

#[test]
fn text_has_antialiased_ink_shadow_and_clear_opposite_corner() {
    let dir = tempdir().unwrap();
    let dir = dir.path();
    RgbImage::from_pixel(480, 320, Rgb([120; 3]))
        .save(dir.join("photo.png"))
        .unwrap();
    for (anchor, text, left, top) in [
        ("top_left", "@Finepost 19!", 32, 32),
        ("bottom_right", "© Ёлка ёж", 96, 240),
    ] {
        let mut req = request(
            dir,
            json!({
                "mode":"text", "anchor":anchor, "text":text, "scale":0.6,
                "opacity":1.0, "margin_ratio":0.1
            }),
        );
        req.max_edge = 320;
        let photo = export(&req);
        let mut white = 0;
        let mut edge = 0;
        let mut shadow = 0;
        for (x, y, p) in photo.enumerate_pixels() {
            if (left..left + 192).contains(&x) && (top..top + 48).contains(&y) {
                white += usize::from(p[0] > 245);
                edge += usize::from((150..210).contains(&p[0]));
                shadow += usize::from(p[0] < 100);
            } else {
                assert!(p[0].abs_diff(120) <= 2, "{anchor} at {x},{y}: {p:?}");
            }
        }
        assert!(
            white > 100 && edge > 50 && shadow > 50,
            "{anchor}: {white}/{edge}/{shadow}"
        );
        req.watermark.as_mut().unwrap().opacity = 0.35;
        let faint = export(&req);
        let peak = faint.pixels().map(|p| p[0]).max().unwrap();
        assert!((160..175).contains(&peak));
    }
}

#[test]
fn all_supported_non_space_characters_render_ink() {
    let dir = tempdir().unwrap();
    let dir = dir.path();
    RgbImage::new(64, 64).save(dir.join("photo.png")).unwrap();
    let render = |c: char| {
        export(&request(
            dir,
            json!({
                "mode":"text", "text":c.to_string(), "scale":0.6,"opacity":1.0
            }),
        ))
    };
    for c in ('!'..='~').chain('А'..='я').chain("Ёё©".chars()) {
        let photo = render(c);
        assert!(photo.pixels().any(|p| p[0] > 200), "{c}");
    }
}

#[test]
fn invalid_marks_return_sanitized_errors_and_preserve_output() {
    let dir = tempdir().unwrap();
    let dir = dir.path();
    RgbImage::new(32, 32).save(dir.join("photo.png")).unwrap();
    let logo = dir.join("private-logo.png");
    fs::write(&logo, b"private data").unwrap();
    let out = dir.join("export.jpg");
    fs::write(&out, b"previous").unwrap();
    for mark in [
        json!({"mode":"text","text":"  \n\t "}),
        json!({"mode":"text"}),
        json!({"mode":"text","text":"private漢"}),
        json!({"mode":"png"}),
        json!({"mode":"png","logo_path":dir.join("private-missing.png")}),
        json!({"mode":"png","logo_path":dir}),
        json!({"mode":"png","logo_path":logo}),
    ] {
        let err = export_for_platform(&request(dir, mark))
            .err()
            .unwrap()
            .to_string();
        assert!(
            err.contains("watermark") && !err.contains("private") && !err.contains('/'),
            "{err}"
        );
        assert_eq!(fs::read(&out).unwrap(), b"previous");
    }
    assert_eq!(fs::read_dir(dir).unwrap().count(), 3);
}
