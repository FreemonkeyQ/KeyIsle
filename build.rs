use std::{env, fs, path::Path, process::Command};

fn npm(args: &[&str]) {
    let executable = if cfg!(windows) { "npm.cmd" } else { "npm" };
    let status = Command::new(executable)
        .current_dir("ui")
        .args(args)
        .status()
        .expect("building the desktop UI requires Node.js and npm");
    assert!(status.success(), "npm {} failed", args.join(" "));
}

fn main() {
    if env::var("CARGO_CFG_TARGET_OS").as_deref() == Ok("macos") {
        println!("cargo:rerun-if-changed=macos");
        println!("cargo:rerun-if-changed=scripts/locales.py");
        let out = env::var("OUT_DIR").unwrap();
        let status = Command::new("python3")
            .args(["scripts/locales.py", &format!("{out}/KeyIsleCatalog.inc")])
            .status()
            .expect("building native translations requires Python 3");
        assert!(status.success(), "invalid translation catalogs");
        cc::Build::new()
            .include(out)
            .files([
                "macos/Engine.m",
                "macos/Toolbar.m",
                "macos/WindowCapture.m",
                "macos/SystemInput.m",
                "macos/Backup.m",
                "macos/CloudSync.m",
            ])
            .flag("-Wno-unused-parameter")
            .flag("-fobjc-arc")
            .flag("-fblocks")
            .flag("-Wno-deprecated-declarations")
            .compile("input_engine");
        println!("cargo:rustc-link-arg=-Wl,-weak_framework,ScreenCaptureKit");
        for framework in [
            "AppKit",
            "Carbon",
            "ApplicationServices",
            "WebKit",
            "UniformTypeIdentifiers",
        ] {
            println!("cargo:rustc-link-lib=framework={framework}");
        }
    }
    for input in [
        "src",
        "index.html",
        "vite.config.ts",
        "package.json",
        "package-lock.json",
    ] {
        println!("cargo:rerun-if-changed=ui/{input}");
    }
    let lock = fs::read("ui/package-lock.json").expect("missing frontend lockfile");
    let installed = Path::new("ui/node_modules/.keyisle-lock");
    if fs::read(installed).ok().as_ref() != Some(&lock) {
        npm(&["ci", "--no-audit", "--no-fund"]);
        fs::write(installed, lock).expect("could not record frontend dependency versions");
    }
    let out = env::var("OUT_DIR").expect("Cargo build output directory");
    npm(&[
        "run",
        "build",
        "--",
        "--outDir",
        &format!("{out}/ui"),
        "--emptyOutDir",
    ]);
}
