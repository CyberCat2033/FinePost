//! Single-line, round-ended stroke lettering. All coordinates are embedded
//! here so exports do not depend on installed fonts or a window system.
use crate::Result;
use image::{GrayImage, Rgba, RgbaImage, imageops};

const TRACKING: u8 = 3;
const LINE_HEIGHT: f64 = 20.0;

pub(super) fn render(value: &str, bounds: (u32, u32)) -> Result<RgbaImage> {
    let value = value.trim_matches(' ');
    if value.is_empty() {
        return Err("watermark text cannot be empty".into());
    }
    // Two units of padding on either side, including room for the shadow.
    let mut span = 4.0 - f64::from(TRACKING);
    for c in value.chars() {
        span += f64::from(glyph(c)?.0 + TRACKING);
    }
    let (w, h) = super::fit(span, LINE_HEIGHT, bounds);
    let mut mask = GrayImage::new(2 * w, 2 * h);
    let scale = (f64::from(mask.width()) / span).min(f64::from(mask.height()) / LINE_HEIGHT);
    let mut pen = 2.0;
    for c in value.chars() {
        let (width, paths) = glyph(c)?;
        for path in paths.split_ascii_whitespace() {
            let mut points = path.as_bytes().as_chunks::<2>().0.iter().map(|&[x, y]| {
                let unit = |v: u8| f64::from((v as char).to_digit(16).unwrap());
                (
                    ((pen + unit(x)) * scale) as f32,
                    ((2.0 + unit(y)) * scale) as f32,
                )
            });
            if let Some(mut start) = points.next() {
                let radius = 0.8 * scale as f32;
                if points.len() == 0 {
                    stroke(&mut mask, start, start, radius);
                }
                for end in points {
                    stroke(&mut mask, start, end, radius);
                    start = end;
                }
            }
        }
        pen += f64::from(width + TRACKING);
    }
    let ink = imageops::thumbnail(&mask, w, h);
    drop(mask);
    let offset = (scale as f32 * 0.4).round().max(1.0) as u32;
    let sigma = (scale as f32 * 0.3).max(0.6);
    let shadow = if sigma <= 3.0 {
        imageops::blur(&ink, sigma)
    } else {
        imageops::fast_blur(&ink, sigma)
    };
    Ok(RgbaImage::from_fn(w, h, |x, y| {
        let white = f32::from(ink.get_pixel(x, y)[0]);
        let black = if y >= offset {
            f32::from(shadow.get_pixel(x, y - offset)[0]) * 0.75
        } else {
            0.0
        };
        // White ink over a translucent black shadow, as straight RGBA.
        let alpha = white + black * (1.0 - white / 255.0);
        let color = (255.0 * white / alpha.max(1.0)).round() as u8;
        Rgba([color, color, color, alpha.round() as u8])
    }))
}

// Coverage is the union of round-capped segments on the 2x sample grid.
// A one-sample transition at the contour keeps thin diagonals smooth.
fn stroke(mask: &mut GrayImage, (ax, ay): (f32, f32), (bx, by): (f32, f32), radius: f32) {
    let (dx, dy) = (bx - ax, by - ay);
    let length2 = (dx * dx + dy * dy).max(f32::EPSILON);
    let edge = radius + 0.5;
    let right = ((ax.max(bx) + edge).ceil() as u32).min(mask.width());
    let bottom = ((ay.max(by) + edge).ceil() as u32).min(mask.height());
    for y in (ay.min(by) - edge) as u32..bottom {
        for x in (ax.min(bx) - edge) as u32..right {
            let px = x as f32 + 0.5 - ax;
            let py = y as f32 + 0.5 - ay;
            let t = ((px * dx + py * dy) / length2).clamp(0.0, 1.0);
            let distance = ((px - t * dx).powi(2) + (py - t * dy).powi(2)).sqrt();
            let coverage = (255.0 * (edge - distance).clamp(0.0, 1.0)).round() as u8;
            let sample = &mut mask.get_pixel_mut(x, y)[0];
            *sample = (*sample).max(coverage);
        }
    }
}

// Each glyph gives its width and polylines separated by spaces. Each hex
// pair is one (x,y) point. Cap line 2, x-height 5, baseline C, descender F.
// The only data parsed by the renderer are these static coordinates.
fn glyph(c: char) -> Result<(u8, &'static str)> {
    Ok(match c {
        'A' | 'А' => (8, "0C428C 2868"),
        'B' | 'В' => (7, "0C02526364665707 5768797A6B5C0C"),
        'C' | 'С' => (8, "8372622213040A1B2C6C7B8A"),
        'D' => (8, "0C0242637485897A6B4C0C"),
        'E' | 'Е' => (7, "72020C7C 0767"),
        'F' => (7, "72020C 0767"),
        'G' => (8, "8372622213040A1B2C6C7B8A8747"),
        'H' | 'Н' => (8, "020C 828C 0787"),
        'I' => (4, "0242 222C 0C4C"),
        'J' => (6, "626A5B4C2C1B0A09"),
        'K' | 'К' => (8, "020C 8209 367C"),
        'L' => (7, "020C7C"),
        'M' | 'М' => (10, "0C0259A2AC"),
        'N' => (8, "0C028C82"),
        'O' | 'О' => (8, "226273848A7B6C2C1B0A041322"),
        'P' | 'Р' => (7, "0C0252637476675808"),
        'Q' => (8, "226273848A7B6C2C1B0A041322 598D"),
        'R' => (7, "0C0252637476675808 487C"),
        'S' => (7, "73622213040516275768797A6B5C1C0B"),
        'T' | 'Т' => (8, "0282 424C"),
        'U' => (8, "02091B2C6C7B8982"),
        'V' => (8, "024C82"),
        'W' => (12, "022C65ACC2"),
        'X' | 'Х' => (8, "028C 820C"),
        'Y' => (8, "024782 474C"),
        'Z' => (8, "02820C8C"),

        'a' | 'а' => (6, "06254556676C 683818090B1C4C6A"),
        'b' => (6, "020C 07254556676A5B4C2C0A"),
        'c' | 'с' => (6, "66452516070A1B2C4C6B"),
        'd' => (6, "626C 67452516070A1B2C4C6A"),
        'e' | 'е' => (6, "09696756452516070A1B2C4C6B"),
        'f' => (4, "4232232C 0545"),
        'g' => (6, "656D5E4F2F1E 67452516070A1B2C4C6A"),
        'h' => (6, "020C 07254556676C"),
        'i' => (0, "02 050C"),
        'j' => (2, "22 252E1F0F"),
        'k' => (6, "020C 650A 286C"),
        'l' => (1, "020B1C"),
        'm' => (10, "050C 07253546575C 57758596A7AC"),
        'n' => (6, "050C 07254556676C"),
        'o' | 'о' => (6, "254556676A5B4C2C1B0A071625"),
        'p' | 'р' => (6, "050F 07254556676A5B4C2C0A"),
        'q' => (6, "656F 67452516070A1B2C4C6A"),
        'r' => (4, "050C 08162545"),
        's' => (5, "564515060718394A5B4C1C0B"),
        't' => (4, "222B3C4C 0545"),
        'u' => (6, "050A1B2C4C6A 656C"),
        'v' => (6, "053C65"),
        'w' => (10, "052C578CA5"),
        'x' | 'х' => (6, "056C 650C"),
        'y' | 'у' => (6, "053C 651E0F"),
        'z' => (6, "05650C6C"),

        'Б' => (7, "72020C5C6B7A79685707"),
        'Г' => (7, "0C0272"),
        'Д' => (10, "0E0CACAE 1C2A32828C"),
        'Ё' => (7, "72020C7C 0767 20 50"),
        'Ж' => (12, "02570C 626C 5777 C277CC"),
        'З' => (7, "0322526374655737 5768797A6B5C2C0B"),
        'И' => (8, "020C828C"),
        'Й' => (8, "020C828C 20315160"),
        'Л' => (8, "0C1B2922828C"),
        'П' => (8, "0C02828C"),
        'У' => (8, "0249 822B1C0C"),
        'Ф' => (10, "525C 337394A5A8997A3A1908051433"),
        'Ц' => (9, "020C7C72 7C9C9E"),
        'Ч' => (7, "020617285878 727C"),
        'Ш' => (10, "020CAC A2AC 525C"),
        'Щ' => (12, "020CCCCE 525C A2AC"),
        'Ъ' => (9, "02222C7C8B9A98877727"),
        'Ы' => (10, "020C4C5B6A68574707 A2AC"),
        'Ь' => (7, "020C5C6B7A78675707"),
        'Э' => (8, "03226273848A7B6C2C0B 3787"),
        'Ю' => (12, "020C 0747 62A2B3C4CABBAC6C5B4A445362"),
        'Я' => (7, "7C7222130406172878 380C"),

        'б' => (6, "624323140609 07254556676A5B4C2C1B0A07"),
        'в' => (6, "0C054556574808 48596A5B4C0C"),
        'г' => (5, "0C0555"),
        'д' => (8, "0E0C8C8E 1C2A25656C"),
        'ё' => (6, "09696756452516070A1B2C4C6B 12 52"),
        'ж' => (10, "05480C 555C 4868 A568AC"),
        'з' => (6, "062545565738 38596A5B4C2C0B"),
        'и' => (6, "050C656C"),
        'й' => (6, "050C656C 12234352"),
        'к' => (6, "050C 6509 286C"),
        'л' => (6, "0C1B25656C"),
        'м' => (8, "0C054A858C"),
        'н' => (6, "050C 656C 0868"),
        'п' => (6, "0C05656C"),
        'т' => (6, "0565 353C"),
        'ф' => (10, "525F 254557758596A7AA9B8C6C5B4C2C1B0A071625"),
        'ц' => (8, "050C6C65 6C8C8E"),
        'ч' => (6, "0508192969 656C"),
        'ш' => (8, "050C8C85 454C"),
        'щ' => (10, "050CACAE 454C 858C"),
        'ъ' => (8, "05252C6C7B8A796929"),
        'ы' => (8, "050C3C4B5A493909 858C"),
        'ь' => (5, "050C3C4B5A493909"),
        'э' => (6, "06254556676A5B4C2C0B 2868"),
        'ю' => (9, "050C 0838 557586979A8B7C5C4B3A374655"),
        'я' => (6, "6C65251607182969 290C"),

        '0' => (7, "225263747A6B5C2C1B0A041322 1A64"),
        '1' => (5, "04222C 0C5C"),
        '2' => (7, "04132252637475670C7C"),
        '3' => (7, "0272365667787A6B5C2C0B"),
        '4' => (7, "525C 520979"),
        '5' => (7, "7202065667787A6B5C2C0B"),
        '6' => (7, "6352321407091B2C5C6B7A7867562608"),
        '7' => (7, "02722C"),
        '8' => (7, "2252637466572716051422 2718090A1B2C5C6B7A7857"),
        '9' => (7, "1B2C4C6A777463522213040617285877"),

        '@' => (
            12,
            "9D7E4E2D1C0A0614234282A3B4C6C8BA9A8985 8765554637394A6A89",
        ),
        '©' => (12, "4282A3B4C6C8BAAB8C4C2B1A0806142342 8565554648596989"),
        '#' => (8, "321C 625C 0585 0989"),
        '.' => (0, "0C"),
        '_' => (7, "0D7D"),
        '-' => (5, "0858"),
        '/' => (6, "620D"),
        ':' => (0, "06 0B"),
        '+' => (6, "0868 353B"),
        '&' => (8, "8C1513224253544508090B1C4C6B88"),
        '!' => (0, "0209 0C"),
        '?' => (6, "041322425364655739 3C"),
        '(' => (3, "321406091B3D"),
        ')' => (3, "022436392B0D"),
        '\'' => (1, "1205"),
        ',' => (1, "1B0E"),
        ' ' => (2, ""),
        '"' => (3, "0205 3235"),
        '$' => (6, "6353231405164758696A5B1B0A 313D"),
        '%' => (8, "0C82 0222250502 696C8C8969"),
        '*' => (6, "3138 0466 0664"),
        ';' => (1, "16 1B0E"),
        '<' => (6, "63076B"),
        '=' => (6, "0565 0969"),
        '>' => (6, "03670B"),
        '[' => (3, "32020D3D"),
        '\\' => (6, "026C"),
        ']' => (3, "02323D0D"),
        '^' => (6, "063266"),
        '`' => (2, "0123"),
        '{' => (4, "421325260728291B4C"),
        '|' => (0, "010D"),
        '}' => (4, "023325264728293B0C"),
        '~' => (7, "081626485876"),
        _ => return Err("unsupported watermark text character".into()),
    })
}

#[test]
fn unsupported_characters_are_rejected_even_at_the_edges() {
    for value in ["🦀", "abc漢", "a\n", "\tB", "café", "a\u{a0}b"] {
        assert!(render(value, (128, 64)).is_err());
    }
}
