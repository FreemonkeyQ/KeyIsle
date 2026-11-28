//! Capture WebKit's composed pixels, including content clipped by the scrolling list.
use super::CaptureEvent;
use block2::RcBlock;
use objc2::AnyThread;
use objc2_app_kit::{NSBitmapImageFileType, NSBitmapImageRep, NSImage};
use objc2_foundation::{NSDictionary, NSError};
use tao::event_loop::EventLoopProxy;
use wry::{WebView, WebViewExtMacOS};

pub fn capture(view: &WebView, proxy: EventLoopProxy<CaptureEvent>) {
    let done = RcBlock::new(move |image: *mut NSImage, error: *mut NSError| {
        // WebKit owns both callback arguments for the duration of this block.
        let data = unsafe { image.as_ref() }
            .and_then(NSImage::TIFFRepresentation)
            .and_then(|data| NSBitmapImageRep::initWithData(NSBitmapImageRep::alloc(), &data))
            .and_then(|bitmap| unsafe {
                bitmap.representationUsingType_properties(
                    NSBitmapImageFileType::PNG,
                    &NSDictionary::new(),
                )
            });
        let result = data.map(|png| png.to_vec()).ok_or_else(|| {
            unsafe { error.as_ref() }
                .map(ToString::to_string)
                .unwrap_or_else(|| "WebKit returned an empty snapshot".into())
        });
        let _ = proxy.send_event(CaptureEvent::Finished(result));
    });
    // Called on the window event loop. WebKit copies the completion block.
    unsafe {
        view.webview()
            .takeSnapshotWithConfiguration_completionHandler(None, &done)
    };
}
