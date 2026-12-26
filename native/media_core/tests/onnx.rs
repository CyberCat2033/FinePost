use finepost_media_core::{ImportRequest, compute_embedding, probe_and_import_batch};
use image::{Rgb, RgbImage};
use std::fs;
use tempfile::tempdir;

// ONNX IR 8, opset 13. All nested protobuf messages here fit a one-byte length.
fn model(spatial: &[u8]) -> Vec<u8> {
    fn field(tag: u8, data: &[u8]) -> Vec<u8> {
        assert!(data.len() < 128);
        [&[tag, data.len() as u8], data].concat()
    }
    fn value(name: u8, shape: &[u8]) -> Vec<u8> {
        let tensor = [vec![8, 1], field(0x12, shape)].concat();
        [field(0x0a, &[name]), field(0x12, &field(0x0a, &tensor))].concat()
    }
    let nc = b"\x0a\x02\x08\x01\x0a\x02\x08\x03";
    let graph = [
        field(0x0a, b"\x0a\x01x\x12\x01y\x22\x11GlobalAveragePool"),
        field(0x0a, b"\x0a\x01y\x12\x01z\x22\x07Flatten"),
        field(0x12, b"test"),
        field(0x5a, &value(b'x', &[nc.as_slice(), spatial].concat())),
        field(0x62, &value(b'z', nc)),
    ]
    .concat();
    [vec![8, 8], field(0x3a, &graph), field(0x42, &[16, 13])].concat()
}

#[test]
fn runs_cpu_inference_with_static_and_dynamic_shapes_and_reuses_sessions() {
    let dir = tempdir().unwrap();
    let source = dir.path().join("color.png");
    RgbImage::from_pixel(19, 31, Rgb([255, 0, 128]))
        .save(&source)
        .unwrap();
    for (name, shape) in [
        (
            "224",
            b"\x0a\x03\x08\xe0\x01\x0a\x03\x08\xe0\x01".as_slice(),
        ),
        ("rect", b"\x0a\x02\x08\x17\x0a\x02\x08\x2a"),
        ("dynamic", b"\x0a\x03\x12\x01H\x0a\x03\x12\x01W"),
    ] {
        let path = dir.path().join(format!("{name}.onnx"));
        fs::write(&path, model(shape)).unwrap();
        let vector = compute_embedding(&source, Some(&path)).unwrap();
        assert_eq!(vector.embedding_model, "siglip-base-patch16-224-q8");
        let v = vector.embedding;
        assert_eq!(v.len(), 3);
        assert!((v.iter().map(|x| x * x).sum::<f32>() - 1.).abs() < 1e-5);
        assert!(
            (v[0] - std::f32::consts::FRAC_1_SQRT_2).abs() < 0.001
                && (v[1] + std::f32::consts::FRAC_1_SQRT_2).abs() < 0.001
        );
        assert!((v[2] - 0.00277).abs() < 0.0001);
        // Reopening this path as a fresh model would fail.
        fs::write(&path, b"no longer a model").unwrap();
        let items = probe_and_import_batch(&ImportRequest {
            source_paths: vec![source.clone(), source.clone()],
            thumbnail_cache_dir: dir.path().join("cache"),
            thumbnail_max_edge: 16,
            siglip_model_path: Some(dir.path().join(".").join(path.file_name().unwrap())),
        })
        .unwrap();
        for item in items {
            assert_eq!(item.error, None);
            assert_eq!(item.embedding.as_ref(), Some(&v));
            assert_eq!(item.embedding_model, Some("siglip-base-patch16-224-q8"));
        }
    }
}
