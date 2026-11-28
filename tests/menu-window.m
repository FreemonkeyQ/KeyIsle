// Exercise the actual NSStatusBarButton action and window delegate. The test
// engine never starts input monitoring, reads user settings or touches iCloud.
#import "../macos/AppDelegate.m"
#import "MenuBar.h"

@interface InputEngine (WindowTest)
- (void)updateDisplay;
- (NSMenu *)makeStatusMenu;
@end
@interface FixtureEngine : InputEngine
@property NSArray *fixtureApps;
@end
@implementation FixtureEngine
- (void)publish {
  if (!self.stateChanged)
    return;
  NSDictionary *settings = [self valueForKey:@"settings"];
  self.stateChanged(@{
    @"apps": self.fixtureApps ?: @[], @"positions": @[], @"settings": settings,
    @"sources": @[@{@"id": @"abc", @"name": @"ABC"}, @{@"id": @"pinyin", @"name": @"Pinyin"}],
    @"current": @"abc", @"count": @12, @"strings": KIStrings(self.language)
  });
}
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
// SwiftUI Table on macOS is backed by an NSTableView. Look for the editor's
// three columns so the sidebar's outline view cannot satisfy this check.
static NSTableView *rulesTable(NSView *view) {
  if ([view isKindOfClass:NSTableView.class] && [(NSTableView *)view numberOfColumns] == 3)
    return (NSTableView *)view;
  for (NSView *child in view.subviews) {
    NSTableView *found = rulesTable(child);
    if (found)
      return found;
  }
  return nil;
}
static void captureSample(NSWindow *window, NSString *language, NSString *directory) {
  [window displayIfNeeded];
  __block BOOL saved = NO;
  KICaptureOwnWindow(window, ^(NSData *png) {
    dispatch_async(dispatch_get_main_queue(), ^{
      NSString *name = [NSString stringWithFormat:@"workspace-%@.png", language];
      saved = png && [png writeToFile:[directory stringByAppendingPathComponent:name] atomically:YES];
    });
  });
  waitFor(^BOOL{ return saved; }, @"native documentation screenshot");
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
    engine.fixtureApps = @[
      @{@"id":@"com.apple.finder", @"name":@"Finder", @"source":@"", @"english":@NO},
      @{@"id":@"com.apple.Terminal", @"name":@"Terminal", @"source":@"abc", @"english":@YES},
      @{@"id":@"com.apple.TextEdit", @"name":@"TextEdit", @"source":@"pinyin", @"english":@NO}
    ];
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
    waitFor(^BOOL{ return rulesTable(first.contentView).numberOfRows == 3; }, @"render saved rules");
    NSString *directory = NSProcessInfo.processInfo.environment[@"KEYISLE_SAMPLE_DIR"];
    for (NSString *language in @[@"en", @"zh"]) {
      [engine setValue:[@{@"lang":language, @"enabled":@YES, @"style":@"glass",
          @"anchor":@"free", @"fallback":@""} mutableCopy] forKey:@"settings"];
      [engine publish];
      waitFor(^BOOL{
        return [rulesTable(first.contentView).tableColumns.firstObject.title isEqual:KIStrings(language)[@"app"]];
      }, @"localized table headers");
      if (directory.length)
        captureSample(first, language, directory);
    }
    [first setContentSize:NSMakeSize(510, 450)];
    engine.fixtureApps = @[engine.fixtureApps.lastObject];
    [engine publish];
    waitFor(^BOOL{
      NSTableView *table = rulesTable(first.contentView);
      return table.numberOfRows == 1 && table.visibleRect.size.width >= 400;
    }, @"rule update and compact navigation retain all three columns");
    [host openSettings:nil];
    waitFor(^BOOL{ return !rulesTable(first.contentView); }, @"Settings replaces the rule table");
    puts("PASS: native rule table, language change, compact window, live rule update and Settings routing.");
    puts("PASS: template icon, primary/secondary clicks, background launch, toggle, close, Dock reopen and minimize.");
  }
  puts("Window suite complete.");
  return 0;
}
