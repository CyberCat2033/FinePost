use finepost_media_core::ffi::*;
use image::{Rgb, RgbImage};
use serde_json::{Value, json};
use std::{
    ffi::{CStr, CString, c_char},
    fs, ptr, slice,
};
use tempfile::tempdir;

type JsonCall = extern "C" fn(*const c_char) -> *mut c_char;

fn take(raw: *mut c_char) -> Value {
    assert!(!raw.is_null());
    let json = unsafe { CStr::from_ptr(raw) }.to_bytes();
    let value = serde_json::from_slice(json).unwrap();
    fp_free_string(raw);
    value
}

fn call(f: JsonCall, data: Value) -> Value {
    let request = CString::new(data.to_string()).unwrap();
    let mut response = take(f(request.as_ptr()));
    assert_eq!(response["ok"], true, "{response}");
    response["data"].take()
}

#[test]
fn round_trip_all_success_payloads_and_ordered_partial_failure() {
    assert_eq!(
        take(fp_version()),
        json!({"ok":true,"data":{"version":env!("CARGO_PKG_VERSION"),"onnx_runtime":true,"cpu_only":true}})
    );
    let dir = tempdir().unwrap();
    let src = dir.path().join("кадр.png");
    let last = dir.path().join("last.jpg");
    let pixels = RgbImage::from_pixel(120, 80, Rgb([100, 130, 220]));
    pixels.save(&src).unwrap();
    pixels.save(&last).unwrap();
    let data = call(
        fp_probe_and_import_batch,
        json!({
            "source_paths":[src, "bad.jxl", last],
            "thumbnail_cache_dir":dir.path().join("thumbs"),
            "thumbnail_max_edge":60,
            "siglip_model_path":dir.path().join("missing.onnx")
        }),
    );
    let items = data["items"].as_array().unwrap();
    assert_eq!(items.len(), 3);
    assert_eq!(items[0]["file_name"], "кадр.png");
    assert_eq!(items[0]["width"], 120);
    assert_eq!(items[0]["sharpness_score"], 0.0);
    assert_eq!(items[1].get("sharpness_score"), Some(&Value::Null));
    assert_eq!(items[0]["height"], 80);
    assert_eq!(items[0]["exif"]["has_gps"], false);
    assert_eq!(items[0]["embedding_model"], "visual_hist_v1");
    assert_eq!(items[0]["embedding"].as_array().unwrap().len(), 64);
    assert_eq!(items[0]["error"], Value::Null);
    assert_eq!(items[1]["source_path"], "bad.jxl");
    assert!(items[1]["error"].as_str().unwrap().contains("unsupported"));
    assert_eq!(items[2]["source_path"], json!(last));
    assert_eq!(items[2]["error"], Value::Null);
    let embedding = call(
        fp_compute_embedding,
        json!({"source_path":src,"siglip_model_path":null}),
    );
    assert_eq!(embedding["embedding"], items[0]["embedding"]);
    assert_eq!(embedding["embedding_model"], items[0]["embedding_model"]);

    let input =
        CString::new(json!({"source_path":src,"max_edge":60,"jpeg_quality":82}).to_string())
            .unwrap();
    let buf = fp_prepare_vlm_image(input.as_ptr());
    assert!(buf.error.is_null() && !buf.data.is_null() && buf.len > 0);
    let jpeg = unsafe { slice::from_raw_parts(buf.data, buf.len) };
    let img = image::load_from_memory(jpeg).unwrap();
    fp_free_bytes(buf);
    assert_eq!((img.width(), img.height()), (60, 40));

    let out = dir.path().join("output.jpg");
    let result = call(
        fp_export_for_platform,
        json!({
            "source_path":src,"output_path":out,"crop_mode":"crop_4_5","max_edge":50,"jpeg_quality":90
        }),
    );
    assert_eq!(
        result,
        json!({"output_path":out,"width":40,"height":50,"file_size_bytes":out.metadata().unwrap().len(),"gps_stripped":true,"watermark_applied":false})
    );
    let unmarked = fs::read(&out).unwrap();
    for (mark, identical) in [
        (Value::Null, true),
        (json!({"mode":"off","logo_path":"missing.png"}), true),
        (json!({"mode":"text","text":"©"}), false),
    ] {
        let result = call(
            fp_export_for_platform,
            json!({
                "source_path":src,"output_path":out,"crop_mode":"crop_4_5","max_edge":50,
                "jpeg_quality":90,"watermark":mark
            }),
        );
        assert_eq!(result["watermark_applied"], !identical);
        assert_eq!(fs::read(&out).unwrap() == unmarked, identical, "{mark}");
    }
    let rect = call(
        fp_compute_crop_rect,
        json!({"width":120,"height":80,"crop_mode":"crop_1_91_1"}),
    );
    assert_eq!(rect, json!({"x":0,"y":8,"width":120,"height":63}));
}

#[test]
fn malformed_and_null_requests_release_errors() {
    for input in [ptr::null(), c"{".as_ptr(), c"{}".as_ptr()] {
        for f in [
            fp_probe_and_import_batch as JsonCall,
            fp_compute_embedding,
            fp_export_for_platform,
            fp_compute_crop_rect,
        ] {
            let response = take(f(input));
            assert_eq!(response["ok"], false);
            assert!(!response["error"].as_str().unwrap().is_empty());
        }
        let buf = fp_prepare_vlm_image(input);
        assert!(buf.data.is_null() && buf.len == 0 && !buf.error.is_null());
        fp_free_bytes(buf);
    }
    fp_free_string(ptr::null_mut());
    fp_free_bytes(FpByteBuffer {
        data: ptr::null_mut(),
        len: 0,
        error: ptr::null_mut(),
    });
}

#[test]
fn invalid_options_leave_existing_files_intact() {
    let dir = tempdir().unwrap();
    let src = dir.path().join("src.jpg");
    RgbImage::new(40, 40).save(&src).unwrap();
    let original = fs::read(&src).unwrap();
    let out = dir.path().join("out.jpg");
    fs::write(&out, b"old").unwrap();
    for (target, mode, limit, q) in [
        (&src, "original", 40, 90),
        (&out, "original", 0, 90),
        (&out, "original", 40, 101),
        (&out, "bad", 40, 90),
    ] {
        let request = CString::new(json!({
            "source_path":src,"output_path":target,"crop_mode":mode,"max_edge":limit,"jpeg_quality":q,"strip_gps":true
        }).to_string()).unwrap();
        assert_eq!(take(fp_export_for_platform(request.as_ptr()))["ok"], false);
    }
    assert_eq!(fs::read(src).unwrap(), original);
    assert_eq!(fs::read(out).unwrap(), b"old");
    assert_eq!(fs::read_dir(dir.path()).unwrap().count(), 2);
}
