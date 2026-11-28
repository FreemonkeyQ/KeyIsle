#import <AppKit/AppKit.h>
// Produces a PNG of the app's own window, including the system toolbar.
void KICaptureOwnWindow(NSWindow *window, void (^completion)(NSData *png));
