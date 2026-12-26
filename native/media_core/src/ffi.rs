//! Requests must be null or valid NUL-terminated strings for the duration of a call.
//! Return each allocation unchanged, exactly once, to its matching free function.
use crate::{
    CropMode, Result, compute_crop_rect, compute_embedding, export_for_platform, prepare_vlm_image,
    probe_and_import_batch,
};
use serde::{Deserialize, Serialize, de::DeserializeOwned};
use serde_json::json;
use std::{
    ffi::{CStr, CString, c_char},
    panic::{UnwindSafe, catch_unwind},
    path::PathBuf,
    ptr,
};

#[repr(C)]
pub struct FpByteBuffer {
    pub data: *mut u8,
    pub len: usize,
    pub error: *mut c_char,
}

fn request<T: DeserializeOwned>(ptr: *const c_char) -> Result<T> {
    if ptr.is_null() {
        return Err("null request".into());
    }
    // SAFETY: the caller keeps the request alive until the call returns.
    let bytes = unsafe { CStr::from_ptr(ptr) }.to_bytes();
    Ok(serde_json::from_slice(bytes)?)
}

fn string(s: String) -> *mut c_char {
    CString::new(s)
        .unwrap_or_else(|_| c"invalid string".to_owned())
        .into_raw()
}

fn json_call<T: Serialize>(work: impl FnOnce() -> Result<T> + UnwindSafe) -> *mut c_char {
    catch_unwind(|| {
        let response = match work() {
            Ok(data) => json!({"ok":true,"data":data}),
            Err(err) => json!({"ok":false,"error":err.to_string()}),
        };
        string(response.to_string())
    })
    .unwrap_or_else(|_| {
        c"{\"ok\":false,\"error\":\"media processing failed\"}"
            .to_owned()
            .into_raw()
    })
}

#[unsafe(no_mangle)]
pub extern "C" fn fp_version() -> *mut c_char {
    json_call(|| {
        Ok(json!({"version":env!("CARGO_PKG_VERSION"),"onnx_runtime":true,"cpu_only":true}))
    })
}

#[unsafe(no_mangle)]
#[allow(
    clippy::not_unsafe_ptr_arg_deref,
    reason = "frozen C signature, caller owns the returned string"
)]
pub extern "C" fn fp_free_string(ptr: *mut c_char) {
    let _ = catch_unwind(|| {
        if !ptr.is_null() {
            // SAFETY: only strings returned by CString::into_raw are accepted.
            drop(unsafe { CString::from_raw(ptr) });
        }
    });
}

#[unsafe(no_mangle)]
pub extern "C" fn fp_free_bytes(buf: FpByteBuffer) {
    let _ = catch_unwind(|| {
        if !buf.data.is_null() {
            // SAFETY: fp_prepare_vlm_image transfers a boxed slice of exactly len bytes.
            drop(unsafe { Box::from_raw(ptr::slice_from_raw_parts_mut(buf.data, buf.len)) });
        }
        fp_free_string(buf.error);
    });
}

#[unsafe(no_mangle)]
pub extern "C" fn fp_probe_and_import_batch(request_json: *const c_char) -> *mut c_char {
    json_call(|| Ok(json!({"items":probe_and_import_batch(&request(request_json)?)?})))
}

#[unsafe(no_mangle)]
pub extern "C" fn fp_compute_embedding(request_json: *const c_char) -> *mut c_char {
    #[derive(Deserialize)]
    struct Request {
        source_path: PathBuf,
        siglip_model_path: Option<PathBuf>,
    }
    json_call(|| {
        let req: Request = request(request_json)?;
        compute_embedding(&req.source_path, req.siglip_model_path.as_deref())
    })
}

#[unsafe(no_mangle)]
pub extern "C" fn fp_prepare_vlm_image(request_json: *const c_char) -> FpByteBuffer {
    #[derive(Deserialize)]
    struct Request {
        source_path: PathBuf,
        max_edge: u32,
        #[serde(default = "default_quality")]
        jpeg_quality: u8,
    }
    fn default_quality() -> u8 {
        82
    }
    let failure = |error| FpByteBuffer {
        data: ptr::null_mut(),
        len: 0,
        error,
    };
    catch_unwind(|| {
        let result = request::<Request>(request_json)
            .and_then(|req| prepare_vlm_image(&req.source_path, req.max_edge, req.jpeg_quality));
        match result {
            Ok(bytes) => FpByteBuffer {
                len: bytes.len(),
                data: Box::into_raw(bytes.into_boxed_slice()).cast(),
                error: ptr::null_mut(),
            },
            Err(err) => failure(string(err.to_string())),
        }
    })
    .unwrap_or_else(|_| failure(c"media processing failed".to_owned().into_raw()))
}

#[unsafe(no_mangle)]
pub extern "C" fn fp_export_for_platform(request_json: *const c_char) -> *mut c_char {
    json_call(|| export_for_platform(&request(request_json)?))
}

#[unsafe(no_mangle)]
pub extern "C" fn fp_compute_crop_rect(request_json: *const c_char) -> *mut c_char {
    #[derive(Deserialize)]
    struct Request {
        width: u32,
        height: u32,
        crop_mode: CropMode,
    }
    json_call(|| {
        let req: Request = request(request_json)?;
        compute_crop_rect(req.width, req.height, req.crop_mode)
    })
}
