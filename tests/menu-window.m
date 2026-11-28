// Exercise the actual NSStatusBarButton action and window delegate. The test
// engine never starts input monitoring, reads user settings or touches iCloud.
#import "../macos/AppDelegate.m"
#import "MenuBar.h"

@interface InputEngine (WindowTest)
- (void)updateDisplay;
- (NSMenu *)makeStatusMenu;
@end
@interface FixtureEngine : InputEngine
@end
@implementation FixtureEngine
- (void)publish {}
@end

static void require(BOOL ok, NSString *name) {
  if (!ok) {
    NSLog(@"FAIL: %@", name);
    exit(1);
  }
}
static void waitFor(BOOL (^condition)(void), NSString *name) {
  NSDate *end = [NSDate dateWithTimeIntervalSinceNow:5];
  while (!condition() && end.timeIntervalSinceNow > 0) {
    NSEvent *event = [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:[NSDate dateWithTimeIntervalSinceNow:.03]
                                          inMode:NSDefaultRunLoopMode dequeue:YES];
    if (event)
      [NSApp sendEvent:event];
  }
  if (!condition())
    NSLog(@"active=%d key=%@ main=%@", NSApp.active, NSApp.keyWindow, NSApp.mainWindow);
  require(condition(), name);
}
static void press(KIMenuBar *menu) {
  [NSApp sendAction:menu.item.button.action to:menu.item.button.target from:menu.item.button];
}
static NSEvent *clickEvent(NSEventType type, NSEventModifierFlags flags) {
  return [NSEvent mouseEventWithType:type location:NSZeroPoint modifierFlags:flags timestamp:0
      windowNumber:0 context:nil eventNumber:1 clickCount:1 pressure:0];
}
int main(void) {
  @autoreleasepool {
    NSApplication *app = NSApplication.sharedApplication;
    [app setActivationPolicy:NSApplicationActivationPolicyRegular];
    [app finishLaunching];
    KIAppDelegate *host = [KIAppDelegate new];
    FixtureEngine *engine = [FixtureEngine new];
    engine.readonly = YES;
    [engine setValue:[@{@"lang": @"en", @"style": @"glass", @"enabled": @YES} mutableCopy] forKey:@"settings"];
    host.engine = engine;
    engine.showMainWindow = ^{ [host showWindow:nil]; };
    [engine updateDisplay];
    KIMenuBar *menu = [engine valueForKey:@"menuBar"];
    require(menu.item.button.image.isTemplate && !host.window && !host.editor, @"lazy editor and template icon");
    require(KIIsContextClick(clickEvent(NSEventTypeRightMouseUp, 0)) &&
            KIIsContextClick(clickEvent(NSEventTypeLeftMouseUp, NSEventModifierFlagControl)) &&
            !KIIsContextClick(clickEvent(NSEventTypeLeftMouseUp, 0)), @"secondary click routing");
    press(menu);
    waitFor(^BOOL{ return KIWindowIsFront(host.window); }, @"first menu click must bring the window forward");
    NSWindow *first = host.window;
    require([[engine makeStatusMenu].itemArray.firstObject.title isEqual:@"Hide KeyIsle"], @"context action while visible");
    press(menu);
    require(!first.visible, @"second menu click must hide the window");
    require([[engine makeStatusMenu].itemArray.firstObject.title isEqual:@"Open KeyIsle"], @"context action while hidden");
    press(menu);
    waitFor(^BOOL{ return KIWindowIsFront(first); }, @"reopen the same window");
    [first performClose:nil];
    require(!first.visible && ![host applicationShouldTerminateAfterLastWindowClosed:app], @"closing must keep the service alive");
    [host applicationShouldHandleReopen:app hasVisibleWindows:NO];
    waitFor(^BOOL{ return KIWindowIsFront(first); }, @"Dock reopen");
    [first miniaturize:nil];
    waitFor(^BOOL{ return first.miniaturized; }, @"minimize");
    press(menu);
    waitFor(^BOOL{ return KIWindowIsFront(first); }, @"restore minimized window");
    require(first == host.window, @"single window identity");
    puts("PASS: template icon, primary/secondary clicks, background launch, toggle, close, Dock reopen and minimize.");
  }
  return 0;
}
