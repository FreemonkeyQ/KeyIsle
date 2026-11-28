#import <AppKit/AppKit.h>

@interface InputEngine : NSObject
@property BOOL readonly;
@property (copy) void (^stateChanged)(NSDictionary *state);
@property (copy) void (^showMainWindow)(void);
@property (readonly) NSString *language;
- (void)start;
- (void)attachWindow:(NSWindow *)window editorView:(NSView *)view;
- (void)command:(NSDictionary *)message;
- (void)publish;
@end
