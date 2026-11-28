#import <AppKit/AppKit.h>

@interface KIWorkspace : NSObject
- (instancetype)initWithCommand:(void (^)(NSDictionary *))command;
@property(readonly) NSView *view;
- (void)update:(NSDictionary *)state;
- (void)openSettings;
@end
