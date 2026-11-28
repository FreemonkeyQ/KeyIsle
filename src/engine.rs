use objc2::rc::Retained;
use std::ffi::{c_char, c_void, CString};
use tao::{platform::macos::WindowExtMacOS, window::Window};
use wry::{WebView, WebViewExtMacOS};

unsafe extern "C" {
    fn input_start(window: *mut c_void, view: *mut c_void, readonly: bool);
    fn input_command(json: *const c_char);
}

pub fn start(window: &Window, view: &WebView, readonly: bool) {
    // Both Objective-C objects live on the main thread for the lifetime of the event loop.
    unsafe {
        input_start(
            window.ns_window(),
            Retained::as_ptr(&view.webview()) as *mut c_void,
            readonly,
        )
    }
}

pub fn command(message: &str) {
    if let Ok(json) = CString::new(message) {
        unsafe { input_command(json.as_ptr()) }
    }
}
