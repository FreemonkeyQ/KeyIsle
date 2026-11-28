#import <AppKit/AppKit.h>
@class WKWebView;

@interface KIToolbar : NSObject <NSToolbarDelegate>
- (instancetype)initWithWindow:(NSWindow *)window
                       webView:(WKWebView *)web
                        action:(void (^)(NSString *))action;
- (void)updateLabels:(NSArray<NSString *> *)labels selected:(NSInteger)selected;
@end
NSDictionary *KIWindowColors(NSWindow *window);
