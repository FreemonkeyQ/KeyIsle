#import <AppKit/AppKit.h>
@class WKWebView;

@interface InputEngine : NSObject
@property BOOL readonly;
@property (copy) void (^showMainWindow)(void);
@property (readonly) NSString *language;
- (void)start;
- (void)attachWindow:(NSWindow *)window webView:(WKWebView *)web;
- (void)command:(NSDictionary *)message;
- (void)publish;
@end
