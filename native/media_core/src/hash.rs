use crate::{Result, image_ops::resize};
use image::RgbImage;
use sha2::{Digest, Sha256};

pub fn sha256(bytes: &[u8]) -> String {
    format!("{:x}", Sha256::digest(bytes))
}

pub fn dhash(image: &RgbImage) -> Result<String> {
    let small = resize(image, 9, 8)?;
    let gray = image::imageops::grayscale(&small);
    let mut bits = 0u64;
    for row in gray.as_raw().as_chunks::<9>().0 {
        for pair in row.windows(2) {
            bits = bits << 1 | u64::from(pair[0] > pair[1]);
        }
    }
    Ok(format!("{bits:016x}"))
}

pub fn dominant_color_hex(image: &RgbImage) -> Result<String> {
    let small = resize(image, 48, 48)?;
    // Quantize for voting only. Return the winning bin's actual mean RGB.
    let mut bins = [[0u32; 4]; 512];
    for pixel in small.pixels() {
        let [r, g, b] = pixel.0.map(u32::from);
        let index = (r >> 5) << 6 | (g >> 5) << 3 | (b >> 5);
        let bin = &mut bins[index as usize];
        for (sum, v) in bin.iter_mut().zip([r, g, b, 1]) {
            *sum += v;
        }
    }
    let [r, g, b, count] = *bins
        .iter()
        .filter(|v| v[3] > 0)
        .max_by_key(|&&[r, g, b, n]| {
            let high = r.max(g).max(b) / n;
            let low = r.min(g).min(b) / n;
            let midtone = (60..=450).contains(&(high + low));
            let colorful = (30..=190).contains(&(high - low));
            n * if midtone && colorful {
                6
            } else if midtone {
                2
            } else {
                1
            }
        })
        .ok_or("empty image")?;
    Ok(format!(
        "#{:02X}{:02X}{:02X}",
        r / count,
        g / count,
        b / count
    ))
}
