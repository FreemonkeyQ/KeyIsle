#import <AppKit/AppKit.h>

void KIDrawMenuMark(void);
NSImage *KIStatusImage(void);
BOOL KIIsContextClick(NSEvent *event);
BOOL KIWindowIsFront(NSWindow *window);

@interface KIMenuBar : NSObject
@property (readonly) NSStatusItem *item;
@property (copy) void (^primaryAction)(void);
@property (copy) NSMenu *(^contextMenu)(void);
@end
