use ::exif::{Context, DateTime, Exif, In, Reader, Tag, Value};
use image::metadata::Orientation;
use serde::Serialize;

#[derive(Debug, Default, Serialize)]
pub struct ExifSummary {
    pub camera_model: Option<String>,
    pub lens_model: Option<String>,
    pub focal_length_mm: Option<f64>,
    pub aperture: Option<f64>,
    pub iso: Option<u32>,
    pub has_gps: bool,
}

pub(crate) fn parse(mut bytes: Vec<u8>) -> Option<Exif> {
    // Some WebP encoders retain the JPEG APP1 prefix.
    if bytes.starts_with(b"Exif\0\0") {
        bytes.drain(..6);
    }
    Reader::new()
        .continue_on_error(true)
        .read_raw(bytes)
        .or_else(|e| e.distill_partial_result(|_| {}))
        .ok()
}

fn value(exif: &Exif, tag: Tag) -> Option<&Value> {
    Some(&exif.get_field(tag, In::PRIMARY)?.value)
}

pub fn orientation(exif: &Exif) -> Orientation {
    value(exif, Tag::Orientation)
        .and_then(|v| v.get_uint(0))
        .and_then(|n| Orientation::from_exif(n.try_into().ok()?))
        .unwrap_or(Orientation::NoTransforms)
}

fn ascii(exif: &Exif, tag: Tag) -> Option<&[u8]> {
    let Value::Ascii(v) = value(exif, tag)? else {
        return None;
    };
    Some(v.first()?)
}

pub fn summary(exif: &Exif) -> ExifSummary {
    let text = |tag| {
        let s = String::from_utf8_lossy(ascii(exif, tag)?);
        let s = s.trim();
        (!s.is_empty()).then(|| s.to_owned())
    };
    let rational = |tag| {
        let Value::Rational(v) = value(exif, tag)? else {
            return None;
        };
        let n = v.first()?.to_f64();
        n.is_finite().then_some(n)
    };
    let camera_model = match (text(Tag::Make), text(Tag::Model)) {
        (Some(make), Some(model))
            if !model
                .get(..make.len())
                .is_some_and(|s| s.eq_ignore_ascii_case(&make)) =>
        {
            Some(format!("{make} {model}"))
        }
        (make, model) => model.or(make),
    };
    ExifSummary {
        camera_model,
        lens_model: text(Tag::LensModel),
        focal_length_mm: rational(Tag::FocalLength),
        aperture: rational(Tag::FNumber),
        iso: value(exif, Tag::PhotographicSensitivity).and_then(|v| v.get_uint(0)),
        has_gps: exif.fields().any(|f| f.tag.context() == Context::Gps) || has_gps_pointer(exif),
    }
}

// kamadak-exif consumes the pointer even for an empty or damaged GPS directory.
fn has_gps_pointer(exif: &Exif) -> bool {
    let bytes = exif.buf();
    let little = exif.little_endian();
    let word = |b| {
        if little {
            u16::from_le_bytes(b)
        } else {
            u16::from_be_bytes(b)
        }
    };
    let offset = |b| {
        if little {
            u32::from_le_bytes(b)
        } else {
            u32::from_be_bytes(b)
        }
    };
    let [_, _, _, _, a, b, c, d, ..] = bytes else {
        return false;
    };
    let mut pos = offset([*a, *b, *c, *d]) as usize;
    for _ in 0..8 {
        let Some([a, b, rest @ ..]) = bytes.get(pos..) else {
            break;
        };
        let size = usize::from(word([*a, *b])) * 12;
        let Some((entries, tail)) = rest.split_at_checked(size) else {
            break;
        };
        if entries
            .as_chunks::<12>()
            .0
            .iter()
            .any(|e| word([e[0], e[1]]) == Tag::GPSInfoIFDPointer.number())
        {
            return true;
        }
        let [a, b, c, d, ..] = tail else { break };
        pos = offset([*a, *b, *c, *d]) as usize;
        if pos == 0 {
            break;
        }
    }
    false
}

pub fn captured_at_ms(exif: &Exif) -> Option<i64> {
    use Tag as T;
    [
        (
            T::DateTimeOriginal,
            T::OffsetTimeOriginal,
            T::SubSecTimeOriginal,
        ),
        (
            T::DateTimeDigitized,
            T::OffsetTimeDigitized,
            T::SubSecTimeDigitized,
        ),
        (T::DateTime, T::OffsetTime, T::SubSecTime),
    ]
    .into_iter()
    .find_map(|(date, zone, sub)| {
        let mut dt = DateTime::from_ascii(ascii(exif, date)?).ok()?;
        if let Some(offset) = ascii(exif, zone) {
            let _ = dt.parse_offset(offset);
        }
        if let Some(frac) = ascii(exif, sub) {
            let _ = dt.parse_subsec(frac);
        }
        epoch_ms(dt)
    })
}

// Count completed Gregorian years and months. Unzoned EXIF dates are treated as UTC.
fn epoch_ms(dt: DateTime) -> Option<i64> {
    let y = i64::from(dt.year);
    let leap = y % 4 == 0 && (y % 100 != 0 || y % 400 == 0);
    let months = [
        31,
        28 + i64::from(leap),
        31,
        30,
        31,
        30,
        31,
        31,
        30,
        31,
        30,
        31,
    ];
    let month = usize::from(dt.month.checked_sub(1)?);
    let day = i64::from(dt.day);
    if y == 0
        || day == 0
        || day > *months.get(month)?
        || dt.hour > 23
        || dt.minute > 59
        || dt.second > 59
    {
        return None;
    }
    let before = |year: i64| {
        let n = year - 1;
        365 * n + n / 4 - n / 100 + n / 400
    };
    let days = before(y) - before(1970) + months[..month].iter().sum::<i64>() + day - 1;
    let minutes = (days * 24 + i64::from(dt.hour)) * 60 + i64::from(dt.minute)
        - i64::from(dt.offset.unwrap_or(0));
    Some(
        (minutes * 60 + i64::from(dt.second)) * 1000
            + i64::from(dt.nanosecond.unwrap_or(0) / 1_000_000),
    )
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn validates_dates_and_uses_offset_and_milliseconds() {
        let mut dt = DateTime::from_ascii(b"1970:01:01 02:00:00").unwrap();
        dt.parse_offset(b"+02:00").unwrap();
        dt.parse_subsec(b"1234").unwrap();
        assert_eq!(epoch_ms(dt), Some(123));
        assert_eq!(
            epoch_ms(DateTime::from_ascii(b"1900:02:29 00:00:00").unwrap()),
            None
        );
        assert_eq!(
            epoch_ms(DateTime::from_ascii(b"2000:02:29 00:00:00").unwrap()),
            Some(951782400000)
        );
    }
}
