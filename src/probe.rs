//! `--probe <file.png>`: describe a picture's layout as text.
//!
//! Runs on the machine that holds the picture (this program is a Rust binary),
//! so the reference screenshot can be studied without any image viewer.
//!
//! Output: size, dominant tones, a stretched brightness map, and - the useful
//! part - horizontal bands built from noise-tolerant colour runs, which is
//! where cards, rows and controls sit.

use std::collections::HashMap;

fn luma(p: [u8; 4]) -> u32 {
    (299 * p[0] as u32 + 587 * p[1] as u32 + 114 * p[2] as u32) / 1000
}

/// Find the strongly coloured (not grey) patches in a picture: the blue, green
/// and pink marks. Greys have their channels close together; colour does not.
pub fn colours(path: &str) {
    let Ok(bytes) = std::fs::read(path) else {
        eprintln!("cannot read {path}");
        return;
    };
    let Some(img) = image::load_from_memory(&bytes).ok().map(|i| i.to_rgba8()) else {
        eprintln!("cannot decode {path}");
        return;
    };
    let (w, h) = (img.width() as usize, img.height() as usize);
    println!("coloured patches in {path} ({w}x{h}):");

    // collect coloured pixels, bucketed by coarse colour
    let mut buckets: std::collections::BTreeMap<String, (usize, usize, usize, usize, usize)> =
        std::collections::BTreeMap::new();
    for y in 0..h {
        for x in 0..w {
            let p = img.get_pixel(x as u32, y as u32).0;
            let (r, g, b) = (p[0] as i32, p[1] as i32, p[2] as i32);
            let spread = (r - g).abs().max((g - b).abs()).max((r - b).abs());
            if spread < 28 {
                continue;
            }
            let key = format!(
                "#{:02x}{:02x}{:02x}",
                (r / 32) * 32,
                (g / 32) * 32,
                (b / 32) * 32
            );
            let e = buckets.entry(key).or_insert((x, y, x, y, 0));
            e.0 = e.0.min(x);
            e.1 = e.1.min(y);
            e.2 = e.2.max(x);
            e.3 = e.3.max(y);
            e.4 += 1;
        }
    }
    let mut v: Vec<_> = buckets.into_iter().collect();
    v.sort_by(|a, b| b.1 .4.cmp(&a.1 .4));
    for (key, (x0, y0, x1, y1, n)) in v.iter().take(14) {
        println!("  {key}  x {x0:3}..{x1:3}  y {y0:3}..{y1:3}  {n} px");
    }
}

/// Print one row of colours every `step` pixels down the picture.
pub fn rows(path: &str, step: usize) {
    let Ok(bytes) = std::fs::read(path) else {
        eprintln!("cannot read {path}");
        return;
    };
    let Some(img) = image::load_from_memory(&bytes).ok().map(|i| i.to_rgba8()) else {
        eprintln!("cannot decode {path}");
        return;
    };
    let (w, h) = (img.width() as usize, img.height() as usize);
    let step = step.clamp(2, 64);
    println!("rows of {path} ({w}x{h}), every {step}px:");
    let hex = |x: usize, y: usize| {
        let p = img.get_pixel(x as u32, y as u32).0;
        format!("#{:02x}{:02x}{:02x}", p[0], p[1], p[2])
    };
    let mut y = 0usize;
    while y < h {
        print!("y={y:3}: ");
        let mut start = 0usize;
        let mut colour = hex(0, y);
        for x in 1..=w {
            let c = if x == w { String::new() } else { hex(x, y) };
            if c != colour {
                if x - start >= 10 {
                    print!("{start}..{}={colour} ", x - 1);
                }
                start = x;
                colour = c;
            }
        }
        println!();
        y += step;
    }
}

/// Draw an ASCII map of the coloured pixels, one character per cell, so the
/// blue/green/pink marks can be located precisely.
pub fn mask(path: &str) {
    let Ok(bytes) = std::fs::read(path) else {
        eprintln!("cannot read {path}");
        return;
    };
    let Some(img) = image::load_from_memory(&bytes).ok().map(|i| i.to_rgba8()) else {
        eprintln!("cannot decode {path}");
        return;
    };
    let (w, h) = (img.width() as usize, img.height() as usize);
    let cols = 150usize;
    let rows = ((h * cols) / w / 2).max(8);
    println!("colour mask of {path} ({w}x{h}); B=blue G=green R=red/pink");
    for ry in 0..rows {
        let y0 = ry * h / rows;
        let y1 = (((ry + 1) * h / rows).max(y0 + 1)).min(h);
        let mut line = String::new();
        for rx in 0..cols {
            let x0 = rx * w / cols;
            let x1 = (((rx + 1) * w / cols).max(x0 + 1)).min(w);
            let mut blue = 0;
            let mut green = 0;
            let mut red = 0;
            for y in y0..y1 {
                for x in x0..x1 {
                    let p = img.get_pixel(x as u32, y as u32).0;
                    let (r, g, b) = (p[0] as i32, p[1] as i32, p[2] as i32);
                    if b - r > 45 && b - g > 25 {
                        blue += 1;
                    } else if g - r > 35 && g - b > 20 {
                        green += 1;
                    } else if r - g > 40 && r - b > 25 {
                        red += 1;
                    }
                }
            }
            let best = blue.max(green).max(red);
            line.push(if best == 0 {
                ' '
            } else if best == blue {
                'B'
            } else if best == green {
                'G'
            } else {
                'R'
            });
        }
        println!("{y0:3} {line}");
    }
}

pub fn runs(path: &str) {
    let Ok(bytes) = std::fs::read(path) else {
        eprintln!("cannot read {path}");
        return;
    };
    let Some(img) = image::load_from_memory(&bytes).ok().map(|i| i.to_rgba8()) else {
        eprintln!("cannot decode {path}");
        return;
    };
    let (w, h) = (img.width() as usize, img.height() as usize);
    println!("runs in {path} ({w}x{h}):");

    let hex = |x: usize, y: usize| {
        let p = img.get_pixel(x as u32, y as u32).0;
        format!("#{:02x}{:02x}{:02x}", p[0], p[1], p[2])
    };

    for frac in [1, 3, 6, 10, 13, 20, 30, 50, 60, 70, 80, 90, 95] {
        let y = (frac * h / 100).min(h - 1);
        print!("row y={y:3}: ");
        let mut start = 0usize;
        let mut colour = hex(0, y);
        for x in 1..=w {
            let c = if x == w { String::new() } else { hex(x, y) };
            if c != colour {
                if x - start >= 6 {
                    print!("{start}..{}={colour} ", x - 1);
                }
                start = x;
                colour = c;
            }
        }
        println!();
    }

    for frac in [2, 5, 30, 50, 66, 74, 80, 92, 98] {
        let x = (frac * w / 100).min(w - 1);
        print!("col x={x:3}: ");
        let mut start = 0usize;
        let mut colour = hex(x, 0);
        for y in 1..=h {
            let c = if y == h { String::new() } else { hex(x, y) };
            if c != colour {
                if y - start >= 6 {
                    print!("{start}..{}={colour} ", y - 1);
                }
                start = y;
                colour = c;
            }
        }
        println!();
    }
}

pub fn diff(a_path: &str, b_path: &str) {
    let load = |path: &str| -> Option<image::RgbaImage> {
        let bytes = std::fs::read(path).ok()?;
        Some(image::load_from_memory(&bytes).ok()?.to_rgba8())
    };
    let (Some(a), Some(b)) = (load(a_path), load(b_path)) else {
        eprintln!("cannot read both pictures");
        return;
    };
    let w = (a.width().min(b.width())) as usize;
    let h = (a.height().min(b.height())) as usize;
    println!("diff {a_path} vs {b_path} over {w}x{h}:");

    let differ = |x: usize, y: usize| -> bool {
        let p = a.get_pixel(x as u32, y as u32).0;
        let q = b.get_pixel(x as u32, y as u32).0;
        (p[0] as i32 - q[0] as i32)
            .abs()
            .max((p[1] as i32 - q[1] as i32).abs())
            .max((p[2] as i32 - q[2] as i32).abs())
            > 12
    };

    let cols = 100usize;
    let rows = ((h * cols) / w / 2).max(8);
    let mut bands: Vec<(usize, usize)> = Vec::new();
    println!("\nmap (# = most cells differ, space = none):");
    for ry in 0..rows {
        let y0 = ry * h / rows;
        let y1 = (((ry + 1) * h / rows).max(y0 + 1)).min(h);
        let mut line = String::new();
        let mut total = 0usize;
        let mut count = 0usize;
        for rx in 0..cols {
            let x0 = rx * w / cols;
            let x1 = (((rx + 1) * w / cols).max(x0 + 1)).min(w);
            let mut bad = 0usize;
            let mut n = 0usize;
            for y in y0..y1 {
                for x in x0..x1 {
                    if differ(x, y) {
                        bad += 1;
                    }
                    n += 1;
                }
            }
            total += bad;
            count += n;
            let share = if n == 0 { 0.0 } else { bad as f64 / n as f64 };
            line.push(match share {
                s if s > 0.75 => '#',
                s if s > 0.5 => '*',
                s if s > 0.25 => '+',
                s if s > 0.08 => '-',
                s if s > 0.0 => '.',
                _ => ' ',
            });
        }
        bands.push((y0, 100 * total / count.max(1)));
        println!("{line}");
    }

    println!("\ndifference per row band (y from, % pixels differing):");
    for (y, percent) in bands.iter().filter(|(_, p)| *p > 30).take(10) {
        println!("  y {y:3}  {percent:3}%");
    }

    // Point samples on a grid, so two pictures can be compared cell by cell.
    println!("\nsamples (x,y: reference | mine):");
    for ty in 1..8 {
        let y = ty * h / 8;
        let mut line = String::new();
        for tx in 0..8 {
            let x = (tx * w / 8 + w / 16).min(w - 1);
            let p = a.get_pixel(x as u32, y as u32).0;
            let q = b.get_pixel(x as u32, y as u32).0;
            line.push_str(&format!(
                "({x:3},{y:3}) #{:02x}{:02x}{:02x}|#{:02x}{:02x}{:02x}  ",
                p[0], p[1], p[2], q[0], q[1], q[2]
            ));
        }
        println!("{line}");
    }
}

pub fn run(path: &str) {
    let Ok(bytes) = std::fs::read(path) else {
        eprintln!("cannot read {path}");
        return;
    };
    let Ok(decoded) = image::load_from_memory(&bytes) else {
        eprintln!("cannot decode {path}");
        return;
    };
    let rgba = decoded.to_rgba8();
    let w = rgba.width() as usize;
    let h = rgba.height() as usize;
    if w == 0 || h == 0 {
        eprintln!("{path} is empty");
        return;
    }
    let px = |x: usize, y: usize| rgba.get_pixel(x as u32, y as u32).0;
    println!(
        "file: {path}\nsize: {w}x{h}  aspect {:.3}",
        w as f64 / h as f64
    );

    // Dominant tones, to the nearest 4 levels.
    let mut coarse: HashMap<[u8; 3], usize> = HashMap::new();
    for y in 0..h {
        for x in 0..w {
            let p = px(x, y);
            *coarse
                .entry([p[0] & 0xfc, p[1] & 0xfc, p[2] & 0xfc])
                .or_insert(0) += 1;
        }
    }
    let total = w * h;
    let mut tones: Vec<([u8; 3], usize)> = coarse.into_iter().collect();
    tones.sort_by(|a, b| b.1.cmp(&a.1));
    let keep: Vec<[u8; 4]> = tones
        .iter()
        .take(6)
        .map(|(t, _)| [t[0], t[1], t[2], 255])
        .collect();
    println!("\ndominant tones:");
    for (tone, count) in tones.iter().take(8) {
        println!(
            "  #{:02x}{:02x}{:02x} {:5.2}%",
            tone[0],
            tone[1],
            tone[2],
            100.0 * *count as f64 / total as f64
        );
    }

    // Quantise every pixel to its nearest dominant tone, then find rectangles.
    let mut grid: Vec<u8> = Vec::with_capacity(w * h);
    for y in 0..h {
        for x in 0..w {
            let p = px(x, y);
            let mut best = 0u8;
            let mut distance = i32::MAX;
            for (index, tone) in keep.iter().enumerate() {
                let d = (p[0] as i32 - tone[0] as i32).abs()
                    + (p[1] as i32 - tone[1] as i32).abs()
                    + (p[2] as i32 - tone[2] as i32).abs();
                if d < distance {
                    distance = d;
                    best = index as u8;
                }
            }
            grid.push(best);
        }
    }
    let at = |x: usize, y: usize| grid[y * w + x];

    // Brightness map stretched to the 3rd..97th percentile band.
    let mut hist = [0usize; 256];
    for y in 0..h {
        for x in 0..w {
            hist[luma(px(x, y)) as usize] += 1;
        }
    }
    let pick = |fraction: f64| {
        let target = (total as f64 * fraction) as usize;
        let mut acc = 0usize;
        for (level, count) in hist.iter().enumerate() {
            acc += count;
            if acc >= target {
                return level as u32;
            }
        }
        255
    };
    let low = pick(0.03);
    let high = pick(0.97);
    let span = high.saturating_sub(low).max(1);
    let ramp: Vec<char> = "@%#*+=-:. ".chars().collect();
    let cols = 125usize;
    let rows = ((h * cols) / w / 2).max(8);
    println!("\nmap (dark=@ light=space, band {low}..{high}):");
    for ry in 0..rows {
        let y0 = ry * h / rows;
        let y1 = (((ry + 1) * h / rows).max(y0 + 1)).min(h);
        let mut line = String::new();
        for rx in 0..cols {
            let x0 = rx * w / cols;
            let x1 = (((rx + 1) * w / cols).max(x0 + 1)).min(w);
            let mut acc = 0u32;
            let mut n = 0u32;
            for y in y0..y1 {
                for x in x0..x1 {
                    acc += luma(px(x, y));
                    n += 1;
                }
            }
            let avg = if n == 0 { low } else { acc / n };
            let step = ((avg.saturating_sub(low)) * (ramp.len() as u32 - 1) / span) as usize;
            line.push(ramp[step.min(ramp.len() - 1)]);
        }
        println!("{line}");
    }

    // Tone map: each cell shows its dominant-tone letter, so blocks stand out.
    let letters = "ABCDEFGH";
    println!("\ntone map (A..F = dominant tones above, ? = other; 125 cols):");
    let cols2 = 125usize;
    let rows2 = ((h * cols2) / w / 2).max(8);
    for ry in 0..rows2 {
        let y0 = ry * h / rows2;
        let y1 = (((ry + 1) * h / rows2).max(y0 + 1)).min(h);
        let mut line = String::new();
        for rx in 0..cols2 {
            let x0 = rx * w / cols2;
            let x1 = (((rx + 1) * w / cols2).max(x0 + 1)).min(w);
            let mut tally = [0u32; 8];
            let mut n = 0u32;
            for y in y0..y1 {
                for x in x0..x1 {
                    tally[at(x, y) as usize] += 1;
                    n += 1;
                }
            }
            let mut best = 0usize;
            for index in 0..8 {
                if tally[index] > tally[best] {
                    best = index;
                }
            }
            line.push(if best < 6 && n > 0 {
                letters.chars().nth(best).unwrap_or('?')
            } else {
                '?'
            });
        }
        println!("{line}");
    }

    // Largest connected regions of each tone: the cards and panels, exactly.
    println!("\nregions (tone, bounding box, area, how rectangular):");
    let mut seen = vec![false; w * h];
    let mut regions: Vec<(u8, usize, usize, usize, usize, usize)> = Vec::new();
    for start in 0..w * h {
        if seen[start] {
            continue;
        }
        let tone = grid[start];
        let mut stack = vec![start];
        seen[start] = true;
        let mut area = 0usize;
        let (mut x0, mut x1, mut y0, mut y1) = (usize::MAX, 0usize, usize::MAX, 0usize);
        while let Some(index) = stack.pop() {
            let x = index % w;
            let y = index / w;
            area += 1;
            x0 = x0.min(x);
            x1 = x1.max(x);
            y0 = y0.min(y);
            y1 = y1.max(y);
            for (nx, ny) in [
                (x.wrapping_sub(1), y),
                (x + 1, y),
                (x, y.wrapping_sub(1)),
                (x, y + 1),
            ] {
                if nx < w && ny < h {
                    let next = ny * w + nx;
                    if !seen[next] && grid[next] == tone {
                        seen[next] = true;
                        stack.push(next);
                    }
                }
            }
        }
        if area > 1500 {
            regions.push((tone, x0, y0, x1, y1, area));
        }
    }
    regions.sort_by(|a, b| b.5.cmp(&a.5));
    for (tone, x0, y0, x1, y1, area) in regions.iter().take(24) {
        let box_area = (x1 - x0 + 1) * (y1 - y0 + 1);
        let colour = keep[*tone as usize];
        println!(
            "  {} #{:02x}{:02x}{:02x}  x {x0:3}..{x1:3} ({} wide)  y {y0:3}..{y1:3} ({} tall)  area {area:>6}  {:.0}% full",
            letters.chars().nth(*tone as usize).unwrap_or('?'),
            colour[0],
            colour[1],
            colour[2],
            x1 - x0 + 1,
            y1 - y0 + 1,
            if box_area > 0 {
                100.0 * *area as f64 / box_area as f64
            } else {
                0.0
            }
        );
    }

    // Horizontal bands: rows whose run boundaries match become one band.
    #[derive(Clone)]
    struct Band {
        y0: usize,
        y1: usize,
        runs: Vec<(usize, usize, u8)>,
    }
    let mut bands: Vec<Band> = Vec::new();
    let mut previous: Option<Vec<(usize, usize, u8)>> = None;
    for y in 0..h {
        let mut runs: Vec<(usize, usize, u8)> = Vec::new();
        for x in 0..w {
            let tone = at(x, y);
            match runs.last_mut() {
                Some(run) if run.2 == tone => run.1 += 1,
                _ => runs.push((x, 1, tone)),
            }
        }
        // Only boundaries at least 10px wide count, so text never splits a band.
        let mut clean: Vec<(usize, usize, u8)> = Vec::new();
        for (x, n, tone) in runs {
            if n < 12 {
                if let Some(last) = clean.last_mut() {
                    last.1 += n;
                    continue;
                }
            }
            clean.push((x, n, tone));
        }
        let same = match &previous {
            Some(before) => {
                before.len() == clean.len()
                    && before
                        .iter()
                        .zip(clean.iter())
                        .all(|(a, b)| a.0.abs_diff(b.0) <= 3 && a.2 == b.2)
            }
            None => false,
        };
        if same {
            if let Some(band) = bands.last_mut() {
                band.y1 = y;
            }
        } else {
            bands.push(Band {
                y0: y,
                y1: y,
                runs: clean.clone(),
            });
        }
        previous = Some(clean);
    }

    println!("\nbands (y range, then x offset + width as a tone letter):");
    let mut last_y = 0usize;
    for band in &bands {
        let height = band.y1 - band.y0 + 1;
        if height < 3 {
            continue;
        }
        if band.y0 > last_y + 1 {
            println!("  ...... gap {}..{}", last_y + 1, band.y0 - 1);
        }
        last_y = band.y1;
        let shape: Vec<String> = band
            .runs
            .iter()
            .map(|(x, n, tone)| {
                let letter = letters.chars().nth(*tone as usize).unwrap_or('?');
                format!("{x}:{n}{letter}")
            })
            .collect();
        // Mean colour of the widest run, so a band can be identified at a glance.
        let widest = band
            .runs
            .iter()
            .max_by_key(|(_, n, _)| *n)
            .map(|(_, _, t)| *t)
            .unwrap_or(0);
        let tone = keep[widest as usize];
        println!(
            "  y {:3}..{:3} h{:3} widest #{:02x}{:02x}{:02x}  {}",
            band.y0,
            band.y1,
            height,
            tone[0],
            tone[1],
            tone[2],
            shape.join(" ")
        );
    }

    // Vertical boundaries: columns where the quantised tone changes a lot.
    println!("\nvertical edges (x: how many rows differ from the column before):");
    let mut edges: Vec<(usize, usize)> = Vec::new();
    for x in 1..w {
        let mut diff = 0usize;
        for y in 0..h {
            if at(x, y) != at(x - 1, y) {
                diff += 1;
            }
        }
        if diff > h / 4 {
            edges.push((x, diff));
        }
    }
    for (x, diff) in edges {
        println!("  x={x:3} {diff:>4} rows");
    }
}
