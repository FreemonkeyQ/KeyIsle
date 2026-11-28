#import "AppDelegate.h"
#import "Engine.h"
#import "KeyIsleStrings.h"
#import "WindowCapture.h"
#import <WebKit/WebKit.h>

@interface KIAppDelegate () <NSWindowDelegate,
                                     WKScriptMessageHandler, WKNavigationDelegate>
@property InputEngine *engine;
@property NSWindow *window;
@property WKWebView *editor;
@property NSString *snapshotPath, *menuLanguage;
@property BOOL editorReady, openSettingsWhenReady, takingSnapshot;
@end

@implementation KIAppDelegate
- (void)applicationDidFinishLaunching:(NSNotification *)notification {
  NSArray *args = NSProcessInfo.processInfo.arguments;
  NSUInteger capture = [args indexOfObject:@"--screenshot"];
  if (capture != NSNotFound && capture + 1 < args.count)
    self.snapshotPath = args[capture + 1];
  self.engine = [InputEngine new];
  self.engine.readonly = self.snapshotPath != nil;
  __weak KIAppDelegate *weakSelf = self;
  self.engine.showMainWindow = ^{ [weakSelf showWindow:nil]; };
  [self.engine start];
  [self updateApplicationMenu];
  if (self.snapshotPath || ![args containsObject:@"--background"])
    [self showWindow:nil];
  if (self.snapshotPath)
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 45 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
      fputs("Window capture timed out\n", stderr);
      exit(1);
    });
}
- (void)createEditor {
  self.window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 940, 680)
      styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable |
                NSWindowStyleMaskResizable | NSWindowStyleMaskFullSizeContentView
      backing:NSBackingStoreBuffered defer:NO];
  self.window.releasedWhenClosed = NO;
  self.window.delegate = self;
  self.window.title = @"KeyIsle";
  self.window.minSize = NSMakeSize(470, 360);
  self.window.opaque = NO;
  self.window.backgroundColor = NSColor.clearColor;
  self.window.titlebarAppearsTransparent = YES;
  [self.window center];
  if (!self.snapshotPath)
    [self.window setFrameAutosaveName:@"KeyIsle.Workspace"];

  WKWebViewConfiguration *configuration = [WKWebViewConfiguration new];
  configuration.websiteDataStore = WKWebsiteDataStore.nonPersistentDataStore;
  NSString *bootstrap = [NSString stringWithFormat:
      @"window.desktop={title:'KeyIsle',nativeSnapshot:true,screenshot:%@};"
       "window.ipc={postMessage:m=>window.webkit.messageHandlers.keyisle.postMessage(JSON.parse(m))};",
      self.snapshotPath ? @"true" : @"false"];
  [configuration.userContentController addUserScript:[[WKUserScript alloc]
      initWithSource:bootstrap injectionTime:WKUserScriptInjectionTimeAtDocumentStart forMainFrameOnly:YES]];
  [configuration.userContentController addScriptMessageHandler:self name:@"keyisle"];
  self.editor = [[WKWebView alloc] initWithFrame:self.window.contentView.bounds configuration:configuration];
  self.editor.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
  self.editor.underPageBackgroundColor = NSColor.clearColor;
  self.editor.navigationDelegate = self;
  [self.window.contentView addSubview:self.editor];
  [self.engine attachWindow:self.window webView:self.editor];
  [self loadEditor];
}
- (void)loadEditor {
  self.editorReady = NO;
  NSURL *url = [NSBundle.mainBundle URLForResource:@"index" withExtension:@"html"];
  NSError *error = nil;
  NSString *html = url ? [NSString stringWithContentsOfURL:url encoding:NSUTF8StringEncoding error:&error] : nil;
  if (!html) {
    NSLog(@"Could not open the bundled editor: %@", error ?: @"missing index.html");
    exit(1);
  }
  [self.editor loadHTMLString:html baseURL:nil];
}
- (void)webViewWebContentProcessDidTerminate:(WKWebView *)webView {
  [self loadEditor];
}
- (void)webView:(WKWebView *)webView decidePolicyForNavigationAction:(WKNavigationAction *)action
    decisionHandler:(void (^)(WKNavigationActionPolicy))reply {
  BOOL local = action.targetFrame.isMainFrame && [action.request.URL.absoluteString isEqual:@"about:blank"];
  reply(local ? WKNavigationActionPolicyAllow : WKNavigationActionPolicyCancel);
}
- (void)showWindow:(id)sender {
  if (!self.window)
    [self createEditor];
  [NSApp unhide:nil];
  if (self.window.miniaturized)
    [self.window deminiaturize:nil];
  [NSApp activateIgnoringOtherApps:YES];
  [self.window makeKeyAndOrderFront:nil];
  [self.engine publish];
}
- (BOOL)windowShouldClose:(NSWindow *)sender {
  [sender orderOut:nil];
  return NO;
}
- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)app {
  return NO;
}
- (BOOL)applicationShouldHandleReopen:(NSApplication *)app hasVisibleWindows:(BOOL)flag {
  [self showWindow:nil];
  return NO;
}
- (void)openSettings:(id)sender {
  [self showWindow:nil];
  self.openSettingsWhenReady = YES;
  [self presentPendingSettings];
}
- (void)presentPendingSettings {
  if (!self.editorReady || !self.openSettingsWhenReady)
    return;
  self.openSettingsWhenReady = NO;
  [self.editor evaluateJavaScript:@"window.dispatchEvent(new CustomEvent('keyisle-toolbar',{detail:'general'}))" completionHandler:nil];
}
- (void)updateApplicationMenu {
  NSString *language = self.engine.language;
  if ([language isEqual:self.menuLanguage])
    return;
  self.menuLanguage = language;
  NSDictionary *strings = KIStrings(language);
  NSMenu *bar = [NSMenu new];
  NSMenuItem *app = [bar addItemWithTitle:@"KeyIsle" action:nil keyEquivalent:@""];
  app.submenu = [[NSMenu alloc] initWithTitle:@"KeyIsle"];
  [app.submenu addItemWithTitle:strings[@"general"] action:@selector(openSettings:) keyEquivalent:@","].target = self;
  [app.submenu addItem:NSMenuItem.separatorItem];
  [app.submenu addItemWithTitle:strings[@"close"] action:@selector(performClose:) keyEquivalent:@"w"];
  [app.submenu addItemWithTitle:strings[@"menuHide"] action:@selector(hide:) keyEquivalent:@"h"];
  [app.submenu addItemWithTitle:strings[@"menuQuit"] action:@selector(terminate:) keyEquivalent:@"q"];

  NSMenuItem *edit = [bar addItemWithTitle:strings[@"editMenu"] action:nil keyEquivalent:@""];
  edit.submenu = [[NSMenu alloc] initWithTitle:edit.title];
  for (NSArray *item in @[@[@"cut", @"cut:", @"x"], @[@"copy", @"copy:", @"c"],
                           @[@"paste", @"paste:", @"v"], @[@"selectAll", @"selectAll:", @"a"]]) {
    [edit.submenu addItemWithTitle:strings[item[0]] action:NSSelectorFromString(item[1]) keyEquivalent:item[2]];
  }
  NSApp.mainMenu = bar;
}
- (void)userContentController:(WKUserContentController *)controller didReceiveScriptMessage:(WKScriptMessage *)message {
  if (!message.frameInfo.isMainFrame || message.webView != self.editor ||
      ![message.body isKindOfClass:NSDictionary.class])
    return;
  NSDictionary *command = message.body;
  NSString *op = command[@"op"];
  if (![op isKindOfClass:NSString.class])
    return;
  if ([op isEqual:@"windowSnapshot"]) {
    if (self.snapshotPath && !self.takingSnapshot)
      [self captureWindow];
    return;
  }
  [self.engine command:command];
  if ([op isEqual:@"toolbar"]) {
    self.editorReady = YES;
    [self presentPendingSettings];
    [self updateApplicationMenu];
  }
}
- (void)finishCapture:(NSData *)png {
  NSURL *url = [NSURL fileURLWithPath:self.snapshotPath];
  NSError *error = nil;
  if (!png || ![NSFileManager.defaultManager createDirectoryAtURL:url.URLByDeletingLastPathComponent
         withIntermediateDirectories:YES attributes:nil error:&error] ||
      ![png writeToURL:url options:NSDataWritingAtomic error:&error]) {
    NSLog(@"Window capture failed: %@", error);
    exit(1);
  }
  [NSApp terminate:nil];
}
- (void)captureWindow {
  self.takingSnapshot = YES;
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 250 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
    KICaptureOwnWindow(self.window, ^(NSData *png) {
      dispatch_async(dispatch_get_main_queue(), ^{
        if (png) {
          [self finishCapture:png];
        } else {
          [self.editor takeSnapshotWithConfiguration:nil completionHandler:^(NSImage *image, NSError *error) {
            NSBitmapImageRep *rep = image ? [NSBitmapImageRep imageRepWithData:image.TIFFRepresentation] : nil;
            [self finishCapture:[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}]];
          }];
        }
      });
    });
  });
}
@end
