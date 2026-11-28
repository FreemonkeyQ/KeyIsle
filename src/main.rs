//! Native host for the bundled, offline HeroUI rule editor.
#[cfg(target_os = "macos")]
mod engine;
mod layout;
mod probe;
#[cfg(target_os = "macos")]
mod snapshot;

use base64::{engine::general_purpose::STANDARD, Engine};
use std::{
    error::Error,
    fs,
    path::Path,
    time::{Duration, Instant},
};
use tao::{
    dpi::LogicalSize,
    event::{Event, WindowEvent},
    event_loop::{ControlFlow, EventLoopBuilder},
    platform::run_return::EventLoopExtRunReturn,
    window::WindowBuilder,
};
use wry::WebViewBuilder;

enum CaptureEvent {
    #[cfg(target_os = "macos")]
    Ready,
    #[cfg(target_os = "macos")]
    Command(String),
    Finished(Result<Vec<u8>, String>),
}

fn save_screenshot(path: &Path, bytes: Vec<u8>) -> Result<(), Box<dyn Error>> {
    if let Some(parent) = path.parent().filter(|p| !p.as_os_str().is_empty()) {
        fs::create_dir_all(parent)?;
    }
    fs::write(path, bytes)?;
    Ok(())
}

fn desktop(screenshot: Option<&str>) -> Result<(), Box<dyn Error>> {
    let layout = layout::Layout::load();
    let mut events = EventLoopBuilder::<CaptureEvent>::with_user_event().build();
    let window = WindowBuilder::new()
        .with_title(&layout.title)
        .with_inner_size(LogicalSize::new(layout.width, layout.height))
        .with_min_inner_size(LogicalSize::new(400, 300))
        .with_visible(!std::env::args().any(|s| s == "--background"))
        .with_focused(screenshot.is_none())
        .build(&events)?;
    let proxy = events.create_proxy();
    #[cfg(target_os = "macos")]
    let snapshot_proxy = proxy.clone();
    let capture = screenshot.is_some();
    let builder = WebViewBuilder::new()
        .with_transparent(cfg!(target_os = "macos") && !capture)
        .with_initialization_script(layout.script(screenshot.is_some()))
        .with_navigation_handler(|url| url == "about:blank")
        .with_new_window_req_handler(|_, _| wry::NewWindowResponse::Deny)
        .with_html(include_str!(concat!(env!("OUT_DIR"), "/ui/index.html")))
        .with_ipc_handler(move |request| {
            #[cfg(target_os = "macos")]
            if request.body().starts_with("{") {
                let _ = proxy.send_event(CaptureEvent::Command(request.body().clone()));
                return;
            }
            if !capture {
                return;
            }
            let message = request.body();
            #[cfg(target_os = "macos")]
            let event = match message.as_str() {
                "ready" => CaptureEvent::Ready,
                data if data.starts_with("data:image/png;base64,") => CaptureEvent::Finished(
                    STANDARD
                        .decode(&data["data:image/png;base64,".len()..])
                        .map_err(|e| e.to_string()),
                ),
                _ => CaptureEvent::Finished(Err(message.clone())),
            };
            #[cfg(not(target_os = "macos"))]
            let event = CaptureEvent::Finished(
                message
                    .strip_prefix("data:image/png;base64,")
                    .ok_or_else(|| message.clone())
                    .and_then(|encoded| STANDARD.decode(encoded).map_err(|e| e.to_string())),
            );
            let _ = proxy.send_event(event);
        });
    #[cfg(any(target_os = "windows", target_os = "macos"))]
    let _view = builder.build(&window)?;
    #[cfg(not(any(target_os = "windows", target_os = "macos")))]
    let _view = {
        use tao::platform::unix::WindowExtUnix;
        use wry::WebViewBuilderExtUnix;
        builder.build_gtk(window.default_vbox().ok_or("missing window container")?)?
    };

    #[cfg(target_os = "macos")]
    engine::start(&window, &_view, capture);
    let deadline = Instant::now() + Duration::from_secs(45);
    let mut result = Ok(());
    events.run_return(|event, _, flow| {
        *flow = if screenshot.is_some() {
            ControlFlow::WaitUntil(deadline)
        } else {
            ControlFlow::Wait
        };
        match event {
            #[cfg(target_os = "macos")]
            Event::UserEvent(CaptureEvent::Command(message)) => engine::command(&message),
            #[cfg(target_os = "macos")]
            Event::UserEvent(CaptureEvent::Ready) => {
                snapshot::capture(&_view, snapshot_proxy.clone())
            }
            Event::UserEvent(CaptureEvent::Finished(image)) => {
                if let Some(path) = screenshot {
                    result = image
                        .map_err(Into::into)
                        .and_then(|bytes| save_screenshot(Path::new(path), bytes));
                    *flow = ControlFlow::Exit;
                }
            }
            #[cfg(target_os = "macos")]
            Event::Reopen { .. } if !capture => {
                window.set_visible(true);
                window.set_focus();
            }
            Event::WindowEvent {
                event: WindowEvent::CloseRequested,
                ..
            } => {
                #[cfg(target_os = "macos")]
                if !capture {
                    window.set_visible(false);
                    return;
                }
                if screenshot.is_some() {
                    result = Err("window closed before screenshot was captured".into());
                }
                *flow = ControlFlow::Exit;
            }
            _ if screenshot.is_some() && Instant::now() >= deadline => {
                result = Err("timed out waiting for the desktop screenshot".into());
                *flow = ControlFlow::Exit;
            }
            _ => {}
        }
    });
    result
}

fn main() -> Result<(), Box<dyn Error>> {
    let args: Vec<String> = std::env::args().skip(1).collect();
    match args.first().map(String::as_str) {
        Some("--colours") if args.len() >= 2 => {
            probe::colours(&args[1]);
            return Ok(());
        }
        Some("--probe") if args.len() >= 2 => probe::run(&args[1]),
        Some("--diff") if args.len() >= 3 => probe::diff(&args[1], &args[2]),
        Some("--runs") if args.len() >= 2 => probe::runs(&args[1]),
        Some("--mask") if args.len() >= 2 => probe::mask(&args[1]),
        Some("--rows") if args.len() >= 2 => probe::rows(
            &args[1],
            args.get(2).and_then(|s| s.parse().ok()).unwrap_or(16),
        ),
        Some("--screenshot") => {
            return desktop(Some(
                args.get(1).ok_or("--screenshot requires an output path")?,
            ))
        }
        _ => return desktop(None),
    }
    Ok(())
}
