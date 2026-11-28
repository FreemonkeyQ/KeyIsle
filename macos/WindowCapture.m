#import "WindowCapture.h"
#import <ScreenCaptureKit/ScreenCaptureKit.h>
void KICaptureOwnWindow(NSWindow *window, void (^completion)(NSData *)) {
  if (@available(macOS 14.4, *)) {
    CGWindowID target = (CGWindowID)window.windowNumber;
    [SCShareableContent
        getCurrentProcessShareableContentWithCompletionHandler:^(
            SCShareableContent *content, NSError *error) {
          SCWindow *own = nil;
          for (SCWindow *candidate in content.windows)
            if (candidate.windowID == target) {
              own = candidate;
              break;
            }
          if (!own) {
            completion(nil);
            return;
          }
          SCContentFilter *filter =
              [[SCContentFilter alloc] initWithDesktopIndependentWindow:own];
          SCStreamConfiguration *config = [SCStreamConfiguration new];
          config.width = lround(own.frame.size.width * filter.pointPixelScale);
          config.height =
              lround(own.frame.size.height * filter.pointPixelScale);
          config.showsCursor = NO;
          config.ignoreShadowsSingleWindow = YES;
          [SCScreenshotManager
              captureImageWithFilter:filter
                       configuration:config
                   completionHandler:^(CGImageRef image,
                                       NSError *captureError) {
                     if (!image) {
                       completion(nil);
                       return;
                     }
                     NSBitmapImageRep *rep =
                         [[NSBitmapImageRep alloc] initWithCGImage:image];
                     completion([rep
                         representationUsingType:NSBitmapImageFileTypePNG
                                      properties:@{}]);
                   }];
        }];
  } else
    completion(nil);
}
