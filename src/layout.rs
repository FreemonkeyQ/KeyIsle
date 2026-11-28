//! Startup overrides shared by the native window and the HeroUI theme.
use base64::{engine::general_purpose::STANDARD, Engine};
use serde_json::json;
use std::{collections::BTreeMap, fs, path::PathBuf};

pub struct Layout {
    pub title: String,
    pub width: f64,
    pub height: f64,
    styles: BTreeMap<&'static str, String>,
}

fn candidates(name: &str) -> Vec<PathBuf> {
    let mut paths = vec![PathBuf::from(name), PathBuf::from("app").join(name)];
    if let Ok(exe) = std::env::current_exe() {
        if let Some(dir) = exe.parent() {
            for parent in [
                dir.to_path_buf(),
                dir.join(".."),
                dir.join("../.."),
                dir.join("../../.."),
            ] {
                paths.push(parent.join(name));
            }
        }
    }
    paths
}

fn number(value: &str, min: f64, max: f64) -> Option<f64> {
    value
        .parse::<f64>()
        .ok()
        .filter(|v| v.is_finite())
        .map(|v| v.clamp(min, max))
}

fn colour(value: &str) -> Option<String> {
    let hex = value.trim_start_matches('#');
    ([3, 6].contains(&hex.len()) && hex.bytes().all(|byte| byte.is_ascii_hexdigit()))
        .then(|| format!("#{hex}"))
}

impl Layout {
    pub fn load() -> Self {
        let mut layout = Self {
            title: "KeyIsle".into(),
            width: 940.0,
            height: 680.0,
            styles: BTreeMap::new(),
        };
        let mut veil: u8 = 0;
        let input = candidates("layout.txt")
            .iter()
            .find_map(|file| fs::read_to_string(file).ok())
            .unwrap_or_default();
        for line in input
            .lines()
            .map(str::trim)
            .filter(|line| !line.starts_with('#'))
        {
            let Some((key, value)) = line.split_once('=') else {
                continue;
            };
            let value = value.trim();
            match key.trim().to_lowercase().as_str() {
                "title" if !value.is_empty() => layout.title = value.into(),
                "width" => layout.width = number(value, 400.0, 4000.0).unwrap_or(layout.width),
                "height" => layout.height = number(value, 300.0, 4000.0).unwrap_or(layout.height),
                "veil_alpha" => veil = value.parse().unwrap_or(veil),
                "glows" if value.eq_ignore_ascii_case("true") || value == "1" => {
                    layout.styles.insert(
                        "--page-glow",
                        "radial-gradient(ellipse at 5% 0%, var(--accent-soft), transparent 60%)"
                            .into(),
                    );
                }
                key => {
                    let token = match key {
                        "text" => "--foreground",
                        "text_weak" => "--muted",
                        "accent" => "--accent",
                        "ok" => "--success",
                        "warn" => "--warning",
                        "hairline" => "--border",
                        "card_fill" => "--surface",
                        "rules_fill" => "--rules-fill",
                        "panel_fill" => "--panel-fill",
                        "strip_fill" => "--strip-fill",
                        "page_top" => "--page-top",
                        "page_bottom" => "--page-bottom",
                        _ => "",
                    };
                    if !token.is_empty() {
                        if let Some(colour) = colour(value) {
                            layout.styles.insert(token, colour);
                        }
                        continue;
                    }
                    let (token, min, max) = match key {
                        "content_width" => ("--content-width", 320., 3000.),
                        "side_margin" => ("--side-margin", 0., 200.),
                        "card_padding" => ("--card-padding", 0., 48.),
                        "row_height" => ("--row-height", 16., 80.),
                        "row_gap" => ("--row-gap", 0., 40.),
                        "detail_width" => ("--detail-width", 0., 600.),
                        _ => continue,
                    };
                    if let Some(n) = number(value, min, max) {
                        layout.styles.insert(token, format!("{n}px"));
                    }
                }
            }
        }
        for path in candidates("assets/background.png") {
            let Ok(bytes) = fs::read(path) else { continue };
            if image::load_from_memory(&bytes).is_ok() {
                let alpha = f32::from(veil) / 255.;
                layout.styles.insert("--wallpaper", format!("linear-gradient(rgb(255 255 255 / {alpha}), rgb(255 255 255 / {alpha})), url(data:image/png;base64,{})", STANDARD.encode(bytes)));
                break;
            }
        }
        layout
    }

    pub fn script(&self, screenshot: bool) -> String {
        let config = json!({ "title": self.title, "styles": self.styles, "screenshot": screenshot, "nativeSnapshot": cfg!(target_os = "macos") });
        format!("window.desktop = {config};")
    }
}
