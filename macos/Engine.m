#import "Backup.h"
#import "KeyIsleStrings.h"
#import "CloudSync.h"
#import "SystemInput.h"
#import "Toolbar.h"
#import "WindowCapture.h"
#import <ApplicationServices/ApplicationServices.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <WebKit/WebKit.h>
#import <fcntl.h>
#import <sys/file.h>

static NSString *const instanceName = @"local.keyisle.desktop.show";
static NSString *const archiveName = @"KeyIsle.AutoInputRules";

@interface InputEngine : NSObject
@property NSWindow *window;
@property WKWebView *web;
@property KIToolbar *toolbarController;
@property BOOL readonly, capturing, english, trusted;
@property NSMutableDictionary *settings, *keys;
@property NSMutableArray *apps, *positions, *ignored;
@property NSArray *sources;
@property NSString *current, *lastFocus, *notice, *frontID;
@property NSURL *configURL;
@property NSStatusItem *statusItem;
@property NSPanel *floating;
@property NSTextField *floatLabel;
@property NSMutableDictionary *icons;
@property NSView *materialView;
@property NSString *materialStyle;
@property NSTimer *timer;
@property id mouseMonitor;
@property NSMutableDictionary<NSNumber *, NSString *> *hotIDs;
@property NSMutableArray<NSValue *> *hotRefs;
@property NSMutableArray<NSString *> *conflicts;
@property EventHandlerRef hotHandler;
@property CFMachPortRef tap;
@property CFRunLoopSourceRef tapSource;
@property NSInteger count;
@property KICloudSync *sync;
@property NSString *syncStatus;
@property NSDate *nextSync;
@property BOOL syncing, syncAgain, hasSyncedRules, readingSyncedRules;
@property NSUInteger syncGeneration;
@end

static InputEngine *engine;
static OSStatus hotkey(EventHandlerCallRef next, EventRef event, void *context);
static CGEventRef punctuation(CGEventTapProxy proxy, CGEventType type,
                              CGEventRef event, void *context);

@implementation InputEngine
- (NSURL *)cloudFolder {
  NSURL *home = NSFileManager.defaultManager.homeDirectoryForCurrentUser;
  NSURL *root = [home URLByAppendingPathComponent:
                          @"Library/Mobile Documents/com~apple~CloudDocs"
                                      isDirectory:YES];
  BOOL dir = NO;
  if (![NSFileManager.defaultManager fileExistsAtPath:root.path
                                          isDirectory:&dir] ||
      !dir)
    return nil;
  return [root URLByAppendingPathComponent:@"KeyIsle" isDirectory:YES];
}
- (NSURL *)loginURL {
  return [NSFileManager.defaultManager.homeDirectoryForCurrentUser
      URLByAppendingPathComponent:
          @"Library/LaunchAgents/local.keyisle.desktop.plist"];
}
- (NSDictionary *)stored {
  return @{
    @"version" : @1,
    @"apps" : self.apps,
    @"positions" : self.positions,
    @"keys" : self.keys,
    @"settings" : self.settings,
    @"ignored" : self.ignored,
    @"count" : @(self.count),
    @"device" : self.sync.device,
    @"records" : self.sync.records
  };
}
- (void)save {
  if (self.readonly)
    return;
  NSError *err = nil;
  NSData *data = [NSJSONSerialization dataWithJSONObject:self.stored
                                                 options:0
                                                   error:&err];
  [data writeToURL:self.configURL options:NSDataWritingAtomic error:&err];
  if (err)
    self.notice = err.localizedDescription;
}
- (void)publish {
  NSMutableDictionary *state = [self.stored mutableCopy];
  [state removeObjectsForKeys:@[ @"device", @"records", @"ignored" ]];
  state[@"theme"] = KIWindowColors(self.window);
  state[@"syncStatus"] = self.syncStatus ?: @"idle";
  NSURL *cloud = [self.cloudFolder URLByAppendingPathComponent:archiveName];
  NSDate *date = nil;
  [cloud getResourceValue:&date
                   forKey:NSURLContentModificationDateKey
                    error:nil];
  NSString *placeholder = [[@"." stringByAppendingString:archiveName] stringByAppendingPathExtension:@"icloud"];
  NSURL *stub = [cloud.URLByDeletingLastPathComponent URLByAppendingPathComponent:placeholder];
  state[@"hasCloudArchive"] = @(cloud && (date || [NSFileManager.defaultManager fileExistsAtPath:cloud.path] ||
      [NSFileManager.defaultManager fileExistsAtPath:stub.path]));
  state[@"hasSyncedRules"] = @(self.hasSyncedRules);
  state[@"readingSyncedRules"] = @(self.readingSyncedRules);
  state[@"cloudAvailable"] = @(cloud != nil);
  state[@"cloudDate"] = @(date.timeIntervalSince1970);
  state[@"login"] =
      @([NSFileManager.defaultManager fileExistsAtPath:self.loginURL.path]);
  state[@"trusted"] = @(self.trusted);
  state[@"capturing"] = @(self.capturing);
  state[@"sources"] = self.sources;
  state[@"current"] = self.current;
  if (!self.icons)
    self.icons = [NSMutableDictionary dictionary];
  for (NSDictionary *rule in self.apps) {
    NSString *bid = rule[@"id"];
    if (self.icons[bid])
      continue;
    NSURL *url =
        [NSWorkspace.sharedWorkspace URLForApplicationWithBundleIdentifier:bid];
    NSImage *icon =
        url ? [NSWorkspace.sharedWorkspace iconForFile:url.path] : nil;
    if (!icon)
      continue;
    NSImage *small = [NSImage imageWithSize:NSMakeSize(32, 32)
                                    flipped:NO
                             drawingHandler:^BOOL(NSRect rect) {
                               [icon drawInRect:rect
                                       fromRect:NSZeroRect
                                      operation:NSCompositingOperationSourceOver
                                       fraction:1];
                               return YES;
                             }];
    NSData *png = [[NSBitmapImageRep imageRepWithData:small.TIFFRepresentation]
        representationUsingType:NSBitmapImageFileTypePNG
                     properties:@{}];
    if (png)
      self.icons[bid] = [@"data:image/png;base64,"
          stringByAppendingString:[png base64EncodedStringWithOptions:0]];
  }
  state[@"icons"] = self.icons;
  state[@"conflicts"] = self.conflicts;
  state[@"notice"] = self.notice ?: @"";
  NSData *bytes = [NSJSONSerialization dataWithJSONObject:state
                                                  options:0
                                                    error:nil];
  if (!bytes)
    return;
  NSString *json = [[NSString alloc] initWithData:bytes
                                         encoding:NSUTF8StringEncoding];
  [self.web
      evaluateJavaScript:
          [NSString stringWithFormat:@"window.dispatchEvent(new "
                                     @"CustomEvent('input-state',{detail:%@}))",
                                     json]
       completionHandler:nil];
}
- (NSDictionary *)appRule:(NSString *)bid {
  for (NSDictionary *a in self.apps)
    if ([a[@"id"] isEqual:bid])
      return a;
  return nil;
}
- (void)addRunning:(NSRunningApplication *)app {
  if (app.activationPolicy != NSApplicationActivationPolicyRegular ||
      !app.bundleIdentifier ||
      app.processIdentifier == NSProcessInfo.processInfo.processIdentifier ||
      [self.ignored containsObject:app.bundleIdentifier] ||
      [self appRule:app.bundleIdentifier])
    return;
  NSDictionary *item = SIApplication(app.bundleURL);
  if (item)
    [self.apps addObject:item];
}
- (void)start {
  NSURL *support = [NSFileManager.defaultManager
                       URLsForDirectory:NSApplicationSupportDirectory
                              inDomains:NSUserDomainMask]
                       .firstObject;
  NSURL *dir = [support URLByAppendingPathComponent:@"KeyIsle" isDirectory:YES];
  self.configURL = [dir URLByAppendingPathComponent:@"settings.json"];
  if (!self.readonly) {
    NSError *error = nil;
    if (![NSFileManager.defaultManager createDirectoryAtURL:dir
                                withIntermediateDirectories:YES
                                                 attributes:nil
                                                      error:&error])
      self.notice = error.localizedDescription;
    else {
      static int lockFD;
      lockFD = open([[dir URLByAppendingPathComponent:@"instance.lock"]
                            .path fileSystemRepresentation],
                    O_CREAT | O_RDWR, 0600);
      if (lockFD >= 0 && flock(lockFD, LOCK_EX | LOCK_NB) != 0) {
        [NSDistributedNotificationCenter.defaultCenter
            postNotificationName:instanceName
                          object:nil
                        userInfo:nil
              deliverImmediately:YES];
        exit(0);
      }
    }
  }
  NSData *bytes = [NSData dataWithContentsOfURL:self.configURL];
  if (!bytes) {
    NSURL *legacy = [support
        URLByAppendingPathComponent:@"CraftAutoSwitchInput/settings.json"];
    bytes = [NSData dataWithContentsOfURL:legacy];
  }
  NSDictionary *old = bytes ? [NSJSONSerialization JSONObjectWithData:bytes
                                                              options:0
                                                                error:nil]
                            : nil;
  if (![old isKindOfClass:NSDictionary.class])
    old = nil;
  self.apps = [old[@"apps"] mutableCopy] ?: [NSMutableArray array];
  self.positions = [old[@"positions"] mutableCopy] ?: [NSMutableArray array];
  self.keys = [old[@"keys"] mutableCopy] ?: [NSMutableDictionary dictionary];
  self.ignored = [old[@"ignored"] mutableCopy] ?: [NSMutableArray array];
  self.settings = [@{
    @"enabled" : @YES,
    @"fallback" : @"",
    @"autoSync" : @NO,
    @"hideMenu" : @NO,
    @"floating" : @NO,
    @"anchor" : @"free",
    @"style" : @"glass",
    @"lang" : KIPreferredLanguage(NSLocale.preferredLanguages)
  } mutableCopy];
  if ([old[@"settings"] isKindOfClass:NSDictionary.class])
    [self.settings addEntriesFromDictionary:old[@"settings"]];
  if (!KIAllStrings()[self.settings[@"lang"]])
    self.settings[@"lang"] = KIPreferredLanguage(NSLocale.preferredLanguages);
  self.sync = [[KICloudSync alloc]
      initWithDevice:old[@"device"] ?: NSUUID.UUID.UUIDString
             records:old[@"records"] ?: @{}];
  self.count = [old[@"count"] integerValue];
  self.sources = SIInputSources();
  self.current = SICurrentSource();
  self.trusted = AXIsProcessTrusted();
  self.hotRefs = [NSMutableArray array];
  self.hotIDs = [NSMutableDictionary dictionary];
  self.conflicts = [NSMutableArray array];
  for (NSRunningApplication *a in NSWorkspace.sharedWorkspace
           .runningApplications)
    [self addRunning:a];
  [NSNotificationCenter.defaultCenter
      addObserver:self
         selector:@selector(colorsChanged:)
             name:NSSystemColorsDidChangeNotification
           object:nil];
  [self.window addObserver:self
                forKeyPath:@"effectiveAppearance"
                   options:0
                   context:NULL];
  if (self.readonly)
    return;
  [self save];
  [NSDistributedNotificationCenter.defaultCenter addObserver:self
                                                    selector:@selector(show:)
                                                        name:instanceName
                                                      object:nil];
  NSNotificationCenter *workspace =
      NSWorkspace.sharedWorkspace.notificationCenter;
  [workspace addObserver:self
                selector:@selector(activated:)
                    name:NSWorkspaceDidActivateApplicationNotification
                  object:nil];
  [workspace addObserver:self
                selector:@selector(launched:)
                    name:NSWorkspaceDidLaunchApplicationNotification
                  object:nil];
  for (NSString *name in @[
         (__bridge NSString *)kTISNotifySelectedKeyboardInputSourceChanged,
         (__bridge NSString *)kTISNotifyEnabledKeyboardInputSourcesChanged
       ])
    [NSDistributedNotificationCenter.defaultCenter
        addObserver:self
           selector:@selector(sourceChanged:)
               name:name
             object:nil];
  EventTypeSpec event = {kEventClassKeyboard, kEventHotKeyPressed};
  InstallEventHandler(GetApplicationEventTarget(), hotkey, 1, &event,
                      (__bridge void *)self, &_hotHandler);
  [self registerKeys];
  [self updateDisplay];
  [self updateMouse];
  [self applyFront];
  if ([self.settings[@"autoSync"] boolValue]) {
    [self.sync trackValues:self.ruleValues];
    [self exchange];
  }
  self.timer = [NSTimer scheduledTimerWithTimeInterval:0.4
                                               repeats:YES
                                                 block:^(NSTimer *t) {
                                                   [self tick];
                                                 }];
}
- (void)colorsChanged:(NSNotification *)notification {
  [self publish];
}
- (void)observeValueForKeyPath:(NSString *)key
                      ofObject:(id)object
                        change:(NSDictionary *)change
                       context:(void *)context {
  if (object == self.window && [key isEqual:@"effectiveAppearance"]) {
    [self publish];
    return;
  }
  [super observeValueForKeyPath:key
                       ofObject:object
                         change:change
                        context:context];
}
- (void)configureToolbar:(NSDictionary *)message {
  NSArray *labels = message[@"labels"];
  if (![labels isKindOfClass:NSArray.class] || labels.count != 7)
    return;
  for (id label in labels)
    if (![label isKindOfClass:NSString.class])
      return;
  if (!self.toolbarController) {
    __weak InputEngine *weakSelf = self;
    self.toolbarController = [[KIToolbar alloc]
        initWithWindow:self.window
               webView:self.web
                action:^(NSString *key) {
                  NSString *script = [NSString
                      stringWithFormat:
                          @"window.dispatchEvent(new "
                          @"CustomEvent('keyisle-toolbar',{detail:'%@'}))",
                          key];
                  [weakSelf.web evaluateJavaScript:script
                                 completionHandler:nil];
                }];
  }
  [self.toolbarController updateLabels:labels
                              selected:[message[@"selected"] integerValue]];
}
- (void)show:(id)sender {
  [NSApp activateIgnoringOtherApps:YES];
  [self.window makeKeyAndOrderFront:nil];
}
- (void)launched:(NSNotification *)n {
  NSUInteger before = self.apps.count;
  [self addRunning:n.userInfo[NSWorkspaceApplicationKey]];
  if (self.apps.count != before) {
    [self save];
    [self publish];
  }
}
- (void)activated:(NSNotification *)n {
  [self launched:n];
  self.lastFocus = nil;
  [self applyFront];
  [self positionFloat];
}
- (void)sourceChanged:(NSNotification *)n {
  self.current = SICurrentSource();
  self.sources = SIInputSources();
  if ([n.name isEqual:(__bridge NSString *)
                          kTISNotifyEnabledKeyboardInputSourcesChanged])
    [self registerKeys];
  [self refreshLabel];
  [self publish];
}
- (void)choose:(NSString *)source {
  if (!source.length || [SICurrentSource() isEqual:source])
    return;
  NSError *err = nil;
  if (SISelectSource(source, &err)) {
    self.count++;
    self.current = SICurrentSource();
    [self save];
  } else
    self.notice = [err.domain isEqual:@"InputSource"] ? @"source-unavailable" : err.localizedDescription;
  [self refreshLabel];
  [self publish];
}
- (void)applyFront {
  NSRunningApplication *app = NSWorkspace.sharedWorkspace.frontmostApplication;
  self.frontID = app.bundleIdentifier ?: @"";
  NSDictionary *rule = [self appRule:self.frontID];
  BOOL active =
      [self.settings[@"enabled"] boolValue] &&
      app.processIdentifier != NSProcessInfo.processInfo.processIdentifier &&
      app.activationPolicy == NSApplicationActivationPolicyRegular;
  self.english = active && [rule[@"english"] boolValue];
  [self updateTap];
  if (!active)
    return;
  if ([self hasPositionForFront] && [self match:SIFocus(NO)])
    return;
  [self choose:[rule[@"source"] length] ? rule[@"source"]
                                        : self.settings[@"fallback"]];
}
- (BOOL)hasPositionForFront {
  for (NSDictionary *position in self.positions) {
    if ([position[@"app"] isEqual:self.frontID] && [position[@"source"] length])
      return YES;
  }
  return NO;
}
- (BOOL)match:(NSDictionary *)focus {
  if (!focus)
    return NO;
  for (NSDictionary *p in self.positions) {
    if ([p[@"source"] length] && [p[@"app"] isEqual:focus[@"app"]] &&
        [p[@"match"] isEqual:focus[@"match"]]) {
      if (![self.lastFocus isEqual:p[@"id"]])
        [self choose:p[@"source"]];
      self.lastFocus = p[@"id"];
      return YES;
    }
  }
  return NO;
}
- (NSDictionary *)ruleValues {
  NSMutableDictionary *v = [NSMutableDictionary dictionary];
  // Only configured rules travel to the cloud. The running-app inventory is
  // local.
  for (NSDictionary *a in self.apps)
    if ([a[@"source"] length] || [a[@"english"] boolValue])
      v[[@"app:" stringByAppendingString:a[@"id"]]] = a;
  for (NSDictionary *p in self.positions)
    v[[@"position:" stringByAppendingString:p[@"id"]]] = p;
  for (NSString *source in self.keys)
    v[[@"key:" stringByAppendingString:source]] = self.keys[source];
  if ([self.settings[@"fallback"] length])
    v[@"fallback"] = self.settings[@"fallback"];
  return v;
}
- (void)applyCloud {
  NSDictionary *values = self.sync.values;
  for (NSString *key in self.sync.records) {
    id v = values[key];
    if ([key hasPrefix:@"app:"]) {
      NSString *bid = [key substringFromIndex:4];
      NSDictionary *old = [self appRule:bid];
      if (v) {
        [self.ignored removeObject:bid];
        if (old)
          self.apps[[self.apps indexOfObject:old]] = v;
        else
          [self.apps addObject:v];
      } else if (old) {
        NSMutableDictionary *row = [old mutableCopy];
        row[@"source"] = @"";
        row[@"english"] = @NO;
        self.apps[[self.apps indexOfObject:old]] = row;
      }
    } else if ([key hasPrefix:@"key:"]) {
      NSString *source = [key substringFromIndex:4];
      if (v)
        self.keys[source] = v;
      else
        [self.keys removeObjectForKey:source];
    } else if ([key hasPrefix:@"position:"]) {
      NSString *uid = [key substringFromIndex:9];
      NSUInteger idx = [self.positions
          indexOfObjectPassingTest:^BOOL(NSDictionary *r, NSUInteger i,
                                         BOOL *stop) {
            return [r[@"id"] isEqual:uid];
          }];
      if (idx != NSNotFound) {
        if (v)
          self.positions[idx] = v;
        else
          [self.positions removeObjectAtIndex:idx];
      } else if (v)
        [self.positions addObject:v];
    } else if ([key isEqual:@"fallback"])
      self.settings[@"fallback"] = v ?: @"";
  }
  [self registerKeys];
  self.lastFocus = nil;
  [self updateMouse];
  [self applyFront];
}
- (void)rulesChanged {
  if ([self.settings[@"autoSync"] boolValue] &&
      [self.sync trackValues:self.ruleValues]) {
    self.nextSync = [NSDate dateWithTimeIntervalSinceNow:0.7];
    self.syncStatus = @"pending";
    if (self.syncing)
      self.syncAgain = YES;
  }
}
- (void)exchange {
  if (self.readonly || ![self.settings[@"autoSync"] boolValue])
    return;
  if (self.syncing) {
    self.syncAgain = YES;
    return;
  }
  self.nextSync = [NSDate dateWithTimeIntervalSinceNow:20];
  NSURL *folder = [self.cloudFolder URLByAppendingPathComponent:@"Sync-v1"
                                                    isDirectory:YES];
  if (!folder) {
    self.syncStatus = @"offline";
    [self publish];
    return;
  }
  self.syncing = YES;
  self.syncStatus = @"syncing";
  [self publish];
  NSDictionary *outgoing = self.sync.outgoing;
  NSString *device = self.sync.device;
  NSUInteger generation = self.syncGeneration;
  dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
    NSError *err = nil;
    NSDictionary *result = KIExchange(folder, device, outgoing, &err);
    dispatch_async(dispatch_get_main_queue(), ^{
      self.syncing = NO;
      if (![self.settings[@"autoSync"] boolValue])
        return;
      if (generation != self.syncGeneration) {
        [self exchange];
        return;
      }
      if ([self.sync mergeRecords:result[@"records"] ?: @{}])
        [self applyCloud];
      if (result)
        self.hasSyncedRules = YES;
      self.syncStatus = result[@"status"] ?: @"offline";
      if (err)
        self.notice = err.localizedDescription;
      [self save];
      [self publish];
      if (self.syncAgain) {
        self.syncAgain = NO;
        self.nextSync = NSDate.date;
      }
    });
  });
}
- (void)tick {
  if ([self.settings[@"autoSync"] boolValue] && !self.syncing &&
      [self.nextSync timeIntervalSinceNow] <= 0)
    [self exchange];
  BOOL trusted = AXIsProcessTrusted();
  if (trusted != self.trusted) {
    self.trusted = trusted;
    [self updateMouse];
    [self updateTap];
    [self publish];
  }
  if (self.trusted && [self hasPositionForFront] &&
      [self.settings[@"enabled"] boolValue] && !self.capturing) {
    NSDictionary *focus = SIFocus(NO);
    if (focus && ![self match:focus] && self.lastFocus) {
      self.lastFocus = nil;
      [self applyFront];
    }
  }
  if (self.floating.visible && [self.settings[@"anchor"] isEqual:@"corner"])
    [self positionFloat];
}
- (void)updateMouse {
  if (self.mouseMonitor) {
    [NSEvent removeMonitor:self.mouseMonitor];
    self.mouseMonitor = nil;
  }
  if (!self.trusted || (!self.capturing && !self.positions.count))
    return;
  self.mouseMonitor = [NSEvent
      addGlobalMonitorForEventsMatchingMask:NSEventMaskLeftMouseDown
                                    handler:^(NSEvent *e) {
                                      BOOL capture =
                                          self.capturing &&
                                          (e.modifierFlags &
                                           NSEventModifierFlagFunction);
                                      if (!capture &&
                                          (self.capturing ||
                                           ![self hasPositionForFront] ||
                                           ![self.settings[@"enabled"]
                                               boolValue]))
                                        return;
                                      NSDictionary *hit = SIFocus(YES);
                                      // Focus often moves after mouse-down.
                                      // Prefer the resulting editable field
                                      // when it belongs to the same app, so
                                      // capture and later keyboard navigation
                                      // agree.
                                      dispatch_after(
                                          dispatch_time(DISPATCH_TIME_NOW,
                                                        100 * NSEC_PER_MSEC),
                                          dispatch_get_main_queue(), ^{
                                            NSDictionary *focus = SIFocus(NO);
                                            NSDictionary *target =
                                                [focus[@"app"]
                                                    isEqual:hit[@"app"]]
                                                    ? focus
                                                    : hit;
                                            if (capture) {
                                              if (!self.capturing)
                                                return;
                                              if (!target) {
                                                self.notice =
                                                    @"position-unavailable";
                                                [self publish];
                                                return;
                                              }
                                              BOOL exists = NO;
                                              for (NSDictionary *p in self
                                                       .positions) {
                                                if ([p[@"app"]
                                                        isEqual:target
                                                                    [@"app"]] &&
                                                    [p[@"match"]
                                                        isEqual:target
                                                                    [@"match"]])
                                                  exists = YES;
                                              }
                                              if (!exists) {
                                                NSMutableDictionary *p =
                                                    [target mutableCopy];
                                                p[@"id"] =
                                                    NSUUID.UUID.UUIDString;
                                                p[@"source"] = @"";
                                                [self.positions addObject:p];
                                              }
                                              self.capturing = NO;
                                              [self rulesChanged];
                                              [self updateMouse];
                                              [self save];
                                              [self show:nil];
                                              [self publish];
                                            } else if ([self.settings
                                                               [@"enabled"]
                                                           boolValue])
                                              [self match:target];
                                          });
                                    }];
}
- (void)updateTap {
  BOOL needed = self.english && self.trusted && !self.readonly;
  if (needed && !self.tap) {
    self.tap = CGEventTapCreate(
        kCGSessionEventTap, kCGHeadInsertEventTap, kCGEventTapOptionDefault,
        CGEventMaskBit(kCGEventKeyDown), punctuation, (__bridge void *)self);
    if (self.tap) {
      self.tapSource = CFMachPortCreateRunLoopSource(NULL, self.tap, 0);
      CFRunLoopAddSource(CFRunLoopGetMain(), self.tapSource,
                         kCFRunLoopCommonModes);
    } else {
      self.notice = @"punctuation-permission";
      [self publish];
    }
  }
  if (self.tap)
    CGEventTapEnable(self.tap, needed);
}
- (void)registerKeys {
  for (NSValue *v in self.hotRefs)
    UnregisterEventHotKey(v.pointerValue);
  [self.hotRefs removeAllObjects];
  [self.hotIDs removeAllObjects];
  [self.conflicts removeAllObjects];
  if (![self.settings[@"enabled"] boolValue])
    return;
  UInt32 index = 0;
  for (NSString *source in self.keys) {
    NSDictionary *v = self.keys[source];
    NSInteger key = SIKeyCode(v[@"keyCodeString"]);
    if (key < 0) {
      [self.conflicts addObject:source];
      continue;
    }
    EventHotKeyID hotID = {'CrIS', ++index};
    EventHotKeyRef ref = NULL;
    OSStatus result =
        RegisterEventHotKey((UInt32)key, SIModifiers(v[@"modifierFlagsString"]),
                            hotID, GetApplicationEventTarget(), 0, &ref);
    if (result == noErr) {
      self.hotIDs[@(index)] = source;
      [self.hotRefs addObject:[NSValue valueWithPointer:ref]];
    } else
      [self.conflicts addObject:source];
  }
}
- (void)refreshLabel {
  NSString *label = self.current;
  for (NSDictionary *s in self.sources)
    if ([s[@"id"] isEqual:self.current])
      label = s[@"name"];
  self.floatLabel.stringValue = label ?: @"—";
  [self.floatLabel sizeToFit];
  if (self.floating) {
    [self.floating
        setContentSize:NSMakeSize(
                           MAX(58, self.floatLabel.frame.size.width + 26), 32)];
    self.floatLabel.frame = self.floating.contentView.bounds;
    self.floatLabel.alignment = NSTextAlignmentCenter;
    self.floatLabel.frame = NSInsetRect(self.floatLabel.frame, 0, 6);
  }
  self.statusItem.button.toolTip =
      [NSString stringWithFormat:@"KeyIsle · %@", label ?: @"—"];
}
- (void)positionFloat {
  if (!self.floating.visible || ![self.settings[@"anchor"] isEqual:@"corner"])
    return;
  NSRect frame = SIFrontWindowFrame();
  if (NSIsEmptyRect(frame))
    frame = (NSApp.mainWindow.screen ?: NSScreen.mainScreen).visibleFrame;
  [self.floating
      setFrameTopLeftPoint:NSMakePoint(NSMaxX(frame) -
                                           self.floating.frame.size.width - 12,
                                       NSMaxY(frame) - 8)];
}
- (void)toggle:(id)sender {
  self.settings[@"enabled"] = @(![self.settings[@"enabled"] boolValue]);
  [self save];
  [self registerKeys];
  [self applyFront];
  [self updateDisplay];
  [self publish];
}
- (void)quit:(id)sender {
  [NSApp terminate:nil];
}
- (void)updateMaterial {
  NSString *style = self.settings[@"style"];
  if ([style isEqual:self.materialStyle])
    return;
  NSView *parent = self.web.superview;
  if (!parent)
    return;
  [self.materialView removeFromSuperview];
  NSView *surface = nil;
#if __MAC_OS_X_VERSION_MAX_ALLOWED >= 260000
  if (@available(macOS 26.0, *)) {
    if ([style isEqual:@"glass"]) {
      NSGlassEffectView *glass =
          [[NSGlassEffectView alloc] initWithFrame:parent.bounds];
      glass.cornerRadius = 0;
      surface = glass;
    }
  }
#endif
  if (!surface) {
    NSVisualEffectView *blur =
        [[NSVisualEffectView alloc] initWithFrame:parent.bounds];
    blur.blendingMode = NSVisualEffectBlendingModeBehindWindow;
    blur.material = NSVisualEffectMaterialUnderWindowBackground;
    blur.state = NSVisualEffectStateActive;
    surface = blur;
  }
  surface.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
  [parent addSubview:surface positioned:NSWindowBelow relativeTo:self.web];
  self.materialStyle = style;
  self.materialView = surface;
}
- (void)updateDisplay {
  self.window.opaque = NO;
  self.window.backgroundColor = NSColor.clearColor;
  self.window.titlebarAppearsTransparent = YES;
  self.window.titleVisibility = NSWindowTitleVisible;
  [self updateMaterial];
  if (![self.settings[@"hideMenu"] boolValue]) {
    if (!self.statusItem)
      self.statusItem = [NSStatusBar.systemStatusBar
          statusItemWithLength:NSSquareStatusItemLength];
    self.statusItem.button.image =
        [NSImage imageWithSystemSymbolName:@"keyboard"
                  accessibilityDescription:@"KeyIsle"];
    NSDictionary *strings = KIStrings(self.settings[@"lang"]);
    NSMenu *menu = [NSMenu new];
    NSMenuItem *show =
        [menu addItemWithTitle:strings[@"menuOpen"]
                        action:@selector(show:)
                 keyEquivalent:@""];
    show.target = self;
    NSMenuItem *toggle =
        [menu addItemWithTitle:strings[@"auto"]
                        action:@selector(toggle:)
                 keyEquivalent:@""];
    toggle.target = self;
    toggle.state = [self.settings[@"enabled"] boolValue]
                       ? NSControlStateValueOn
                       : NSControlStateValueOff;
    [menu addItem:[NSMenuItem separatorItem]];
    [menu addItemWithTitle:strings[@"menuQuit"]
                    action:@selector(quit:)
             keyEquivalent:@""]
        .target = self;
    self.statusItem.menu = menu;
  } else if (self.statusItem) {
    [NSStatusBar.systemStatusBar removeStatusItem:self.statusItem];
    self.statusItem = nil;
  }
  if (![self.settings[@"floating"] boolValue]) {
    [self.floating orderOut:nil];
    [self refreshLabel];
    return;
  }
  if (!self.floating) {
    self.floating =
        [[NSPanel alloc] initWithContentRect:NSMakeRect(0, 0, 100, 32)
                                   styleMask:NSWindowStyleMaskBorderless |
                                             NSWindowStyleMaskNonactivatingPanel
                                     backing:NSBackingStoreBuffered
                                       defer:NO];
    self.floating.level = NSFloatingWindowLevel;
    self.floating.hidesOnDeactivate = NO;
    self.floating.collectionBehavior =
        NSWindowCollectionBehaviorCanJoinAllSpaces |
        NSWindowCollectionBehaviorFullScreenAuxiliary;
    self.floating.opaque = NO;
    self.floating.backgroundColor = NSColor.clearColor;
    self.floating.hasShadow = YES;
    NSVisualEffectView *surface = [[NSVisualEffectView alloc]
        initWithFrame:self.floating.contentView.bounds];
    surface.wantsLayer = YES;
    surface.layer.cornerRadius = 12;
    surface.layer.masksToBounds = YES;
    surface.blendingMode = NSVisualEffectBlendingModeBehindWindow;
    surface.state = NSVisualEffectStateActive;
    self.floating.contentView = surface;
    self.floatLabel = [NSTextField labelWithString:@""];
    self.floatLabel.font = [NSFont systemFontOfSize:13
                                             weight:NSFontWeightSemibold];
    [surface addSubview:self.floatLabel];
    [self.floating center];
    NSString *origin = self.settings[@"floatOrigin"];
    if (origin)
      [self.floating setFrameOrigin:NSPointFromString(origin)];
    [NSNotificationCenter.defaultCenter
        addObserver:self
           selector:@selector(floatMoved:)
               name:NSWindowDidEndLiveResizeNotification
             object:self.floating];
    [NSNotificationCenter.defaultCenter addObserver:self
                                           selector:@selector(floatMoved:)
                                               name:NSWindowDidMoveNotification
                                             object:self.floating];
  }
  self.floating.movableByWindowBackground =
      [self.settings[@"anchor"] isEqual:@"free"];
  ((NSVisualEffectView *)self.floating.contentView).material =
      [self.settings[@"style"] isEqual:@"glass"]
          ? NSVisualEffectMaterialHUDWindow
          : NSVisualEffectMaterialPopover;
  [self refreshLabel];
  [self.floating orderFrontRegardless];
  [self positionFloat];
}
- (void)floatMoved:(NSNotification *)n {
  if (self.floating.visible && [self.settings[@"anchor"] isEqual:@"free"]) {
    self.settings[@"floatOrigin"] =
        NSStringFromPoint(self.floating.frame.origin);
    [self save];
  }
}
- (void)setLogin:(BOOL)on {
  NSError *error = nil;
  if (on) {
    NSURL *url = self.loginURL;
    [NSFileManager.defaultManager
               createDirectoryAtURL:url.URLByDeletingLastPathComponent
        withIntermediateDirectories:YES
                         attributes:nil
                              error:&error];
    NSString *exe = NSBundle.mainBundle.executablePath
                        ?: NSProcessInfo.processInfo.arguments.firstObject;
    NSDictionary *plist = @{
      @"Label" : @"local.keyisle.desktop",
      @"ProgramArguments" : @[ exe, @"--background" ],
      @"RunAtLoad" : @YES,
      @"LimitLoadToSessionType" : @"Aqua"
    };
    NSData *data = [NSPropertyListSerialization
        dataWithPropertyList:plist
                      format:NSPropertyListXMLFormat_v1_0
                     options:0
                       error:&error];
    if (!error)
      [data writeToURL:url options:NSDataWritingAtomic error:&error];
  } else if ([NSFileManager.defaultManager fileExistsAtPath:self.loginURL.path])
    [NSFileManager.defaultManager removeItemAtURL:self.loginURL error:&error];
  if (error)
    self.notice = error.localizedDescription;
}
- (void)pickApp {
  NSOpenPanel *panel = NSOpenPanel.openPanel;
  panel.allowedContentTypes = @[ UTTypeApplicationBundle ];
  panel.allowsMultipleSelection = YES;
  panel.directoryURL = [NSURL fileURLWithPath:@"/Applications" isDirectory:YES];
  [panel beginSheetModalForWindow:self.window
                completionHandler:^(NSModalResponse r) {
                  if (r != NSModalResponseOK)
                    return;
                  for (NSURL *url in panel.URLs) {
                    NSDictionary *a = SIApplication(url);
                    if (!a)
                      continue;
                    [self.ignored removeObject:a[@"id"]];
                    if (![self appRule:a[@"id"]])
                      [self.apps addObject:a];
                  }
                  [self save];
                  [self publish];
                }];
}
- (NSData *)archive:(NSError **)error {
  return SIArchive(self.apps, self.positions, self.keys,
                   self.settings[@"fallback"], error);
}
- (void)restore:(NSData *)data {
  NSError *err = nil;
  NSDictionary *rules = SIReadArchive(data, &err);
  if (!rules) {
    self.notice = [err.domain isEqual:@"InputRules"] ? @"invalid-file" : (err.localizedDescription ?: @"invalid-file");
    [self publish];
    return;
  }
  [self confirmRestore:rules synced:NO];
}
- (void)confirmRestore:(NSDictionary *)rules synced:(BOOL)synced {
  NSAlert *confirm = [NSAlert new];
  NSDictionary *strings = KIStrings(self.settings[@"lang"]);
  confirm.messageText = strings[@"import"];
  confirm.informativeText = [NSString stringWithFormat:@"%@ %lu · %@ %lu · %@ %lu\n%@",
      strings[@"appTab"], (unsigned long)[rules[@"apps"] count],
      strings[@"fieldTab"], (unsigned long)[rules[@"positions"] count],
      strings[@"keyTab"], (unsigned long)[rules[@"keys"] count], strings[@"replaceRules"]];
  [confirm addButtonWithTitle:strings[@"import"]];
  [confirm addButtonWithTitle:strings[@"cancel"]];
  [confirm beginSheetModalForWindow:self.window
                  completionHandler:^(NSModalResponse r) {
                    if (r != NSAlertFirstButtonReturn)
                      return;
                    NSMutableArray *apps = [rules[@"apps"] mutableCopy];
                    if (synced) {
                      NSArray *restoredIDs = [apps valueForKey:@"id"];
                      [self.ignored removeObjectsInArray:restoredIDs];
                      NSSet *configured = [NSSet setWithArray:restoredIDs];
                      for (NSDictionary *app in self.apps) {
                        if ([configured containsObject:app[@"id"]])
                          continue;
                        NSMutableDictionary *row = [app mutableCopy];
                        row[@"source"] = @"";
                        row[@"english"] = @NO;
                        [apps addObject:row];
                      }
                    } else {
                      [self.ignored removeAllObjects];
                    }
                    self.apps = apps;
                    self.positions = [rules[@"positions"] mutableCopy];
                    self.keys = [rules[@"keys"] mutableCopy];
                    self.settings[@"fallback"] = rules[@"fallback"];
                    [self rulesChanged];
                    self.capturing = NO;
                    self.lastFocus = nil;
                    [self registerKeys];
                    [self updateMouse];
                    [self applyFront];
                    [self save];
                    self.notice = @"imported";
                    [self publish];
                  }];
}
- (void)transfer:(NSString *)action {
  NSError *error = nil;
  if ([action isEqual:@"export"]) {
    NSSavePanel *panel = NSSavePanel.savePanel;
    panel.nameFieldStringValue = archiveName;
    [panel beginSheetModalForWindow:self.window
                  completionHandler:^(NSModalResponse r) {
                    if (r != NSModalResponseOK)
                      return;
                    NSError *err = nil;
                    NSData *data = [self archive:&err];
                    if (data)
                      [data writeToURL:panel.URL
                               options:NSDataWritingAtomic
                                 error:&err];
                    self.notice = err.localizedDescription ?: @"exported";
                    [self publish];
                  }];
    return;
  }
  if ([action isEqual:@"import"]) {
    NSOpenPanel *panel = NSOpenPanel.openPanel;
    panel.allowedContentTypes =
        @[ [UTType typeWithFilenameExtension:@"AutoInputRules"] ?: UTTypeData ];
    [panel beginSheetModalForWindow:self.window
                  completionHandler:^(NSModalResponse r) {
                    if (r != NSModalResponseOK)
                      return;
                    NSError *err = nil;
                    NSData *data =
                        [NSData dataWithContentsOfURL:panel.URL
                                              options:NSDataReadingMappedIfSafe
                                                error:&err];
                    if (err) {
                      self.notice = err.localizedDescription;
                      [self publish];
                    } else
                      [self restore:data];
                  }];
    return;
  }
  NSURL *folder = self.cloudFolder,
        *url = [folder URLByAppendingPathComponent:archiveName];
  if (!folder) {
    self.notice = @"cloud-unavailable";
    [self publish];
    return;
  }
  if ([action isEqual:@"restoreSync"]) {
    if (self.readingSyncedRules)
      return;
    self.readingSyncedRules = YES;
    [self publish];
    NSURL *syncFolder = [folder URLByAppendingPathComponent:@"Sync-v1" isDirectory:YES];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
      BOOL downloading = NO;
      NSError *err = nil;
      NSDictionary *rules = KIReadSyncedRules(syncFolder, &downloading, &err);
      dispatch_async(dispatch_get_main_queue(), ^{
        self.readingSyncedRules = NO;
        if (!rules)
          self.notice = err.localizedDescription ?: (downloading ? @"downloading" : @"cloud-unavailable");
        [self publish];
        if (rules)
          [self confirmRestore:rules synced:YES];
      });
    });
    return;
  }
  NSFileCoordinator *coordinator =
      [[NSFileCoordinator alloc] initWithFilePresenter:nil];
  __block NSError *operationError = nil;
  if ([action isEqual:@"upload"]) {
    [NSFileManager.defaultManager createDirectoryAtURL:folder
                           withIntermediateDirectories:YES
                                            attributes:nil
                                                 error:&error];
    NSData *data = error ? nil : [self archive:&error];
    if (data)
      [coordinator
          coordinateWritingItemAtURL:url
                             options:NSFileCoordinatorWritingForReplacing
                               error:&error
                          byAccessor:^(NSURL *dest) {
                            [data writeToURL:dest
                                     options:NSDataWritingAtomic
                                       error:&operationError];
                          }];
    self.notice = (error ?: operationError).localizedDescription ?: @"uploaded";
  } else {
    NSString *status = nil;
    [url getResourceValue:&status
                   forKey:NSURLUbiquitousItemDownloadingStatusKey
                    error:nil];
    if ([status isEqual:NSURLUbiquitousItemDownloadingStatusNotDownloaded] ||
        ![NSFileManager.defaultManager fileExistsAtPath:url.path]) {
      [NSFileManager.defaultManager startDownloadingUbiquitousItemAtURL:url
                                                                  error:&error];
      self.notice = error.localizedDescription ?: @"downloading";
    } else {
      __block NSData *data = nil;
      [coordinator
          coordinateReadingItemAtURL:url
                             options:0
                               error:&error
                          byAccessor:^(NSURL *src) {
                            data = [NSData
                                dataWithContentsOfURL:src
                                              options:NSDataReadingMappedIfSafe
                                                error:&operationError];
                          }];
      if (data) {
        [self restore:data];
        return;
      }
      self.notice = (error ?: operationError).localizedDescription
                        ?: @"cloud-unavailable";
    }
  }
  [self publish];
}
- (void)command:(NSDictionary *)msg {
  NSString *op = msg[@"op"], *key = msg[@"key"], *identifier = msg[@"id"];
  id value = msg[@"value"];
  if (self.readonly && [op isEqual:@"windowSnapshot"]) {
    // Wait until AppKit has committed the unified toolbar and WK content.
    dispatch_after(
        dispatch_time(DISPATCH_TIME_NOW, 250 * NSEC_PER_MSEC),
        dispatch_get_main_queue(), ^{
          KICaptureOwnWindow(self.window, ^(NSData *png) {
            dispatch_async(dispatch_get_main_queue(), ^{
              NSString *result =
                  png ? [@"data:image/png;base64,"
                            stringByAppendingString:
                                [png base64EncodedStringWithOptions:0]]
                      : @"ready";
              [self.web
                  evaluateJavaScript:
                      [NSString
                          stringWithFormat:@"window.ipc.postMessage('%@')",
                                           result]
                   completionHandler:nil];
            });
          });
        });
    return;
  }
  if ([op isEqual:@"toolbar"]) {
    [self configureToolbar:msg];
    return;
  }
  if ([op isEqual:@"refreshCloud"]) {
    NSURL *folder = [self.cloudFolder URLByAppendingPathComponent:@"Sync-v1" isDirectory:YES];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
      BOOL available = KIHasSyncFiles(folder);
      dispatch_async(dispatch_get_main_queue(), ^{
        self.hasSyncedRules = available;
        [self publish];
      });
    });
    return;
  }
  if ([op isEqual:@"get"] || self.readonly) {
    [self publish];
    return;
  }
  self.notice = nil;
  if ([op isEqual:@"setting"]) {
    if ([key isEqual:@"autoSync"]) {
      self.syncGeneration++;
      self.settings[key] = @([value boolValue]);
      self.syncStatus = @"idle";
      if ([value boolValue]) {
        [self.sync trackValues:self.ruleValues];
        self.nextSync = NSDate.date;
      }
    } else if ([@[ @"enabled", @"floating", @"hideMenu" ] containsObject:key] &&
               [value isKindOfClass:NSNumber.class])
      self.settings[key] = @([value boolValue]);
    else if ([key isEqual:@"login"])
      [self setLogin:[value boolValue]];
    else if ([key isEqual:@"fallback"] && [value isKindOfClass:NSString.class])
      self.settings[key] = value;
    else {
      NSDictionary *choices = @{
        @"anchor" : @[ @"free", @"corner" ],
        @"style" : @[ @"glass", @"blur" ],
        @"lang" : KIAllStrings().allKeys
      };
      if ([choices[key] containsObject:value])
        self.settings[key] = value;
    }
    [self updateDisplay];
    [self registerKeys];
    [self applyFront];
  } else if ([op isEqual:@"pick"]) {
    [self pickApp];
    return;
  } else if ([op isEqual:@"permission"]) {
    AXIsProcessTrustedWithOptions(
        (__bridge CFDictionaryRef)
            @{(__bridge NSString *)kAXTrustedCheckOptionPrompt : @YES});
    [NSWorkspace.sharedWorkspace
        openURL:
            [NSURL URLWithString:@"x-apple.systempreferences:com.apple."
                                 @"preference.security?Privacy_Accessibility"]];
  } else if ([op isEqual:@"capture"]) {
    self.capturing = [value boolValue] && self.trusted;
    if ([value boolValue] && !self.trusted)
      self.notice = @"ax-required";
    [self updateMouse];
  } else if ([op isEqual:@"rule"] || [op isEqual:@"position"]) {
    BOOL isApp = [op isEqual:@"rule"];
    NSMutableArray *rows = isApp ? self.apps : self.positions;
    NSUInteger i = [rows indexOfObjectPassingTest:^BOOL(
                             NSDictionary *r, NSUInteger idx, BOOL *stop) {
      return [r[@"id"] isEqual:identifier];
    }];
    if (i == NSNotFound) {
      [self publish];
      return;
    }
    if ([key isEqual:@"remove"]) {
      if (isApp && ![self.ignored containsObject:identifier])
        [self.ignored addObject:identifier];
      [rows removeObjectAtIndex:i];
    } else {
      NSMutableDictionary *row = [rows[i] mutableCopy];
      if ([key isEqual:@"source"] && [value isKindOfClass:NSString.class])
        row[key] = value;
      if (isApp && [key isEqual:@"english"] &&
          [value isKindOfClass:NSNumber.class])
        row[key] = value;
      if (!isApp && [key isEqual:@"name"] &&
          [value isKindOfClass:NSString.class] && [value length])
        row[key] = value;
      rows[i] = row;
    }
    self.lastFocus = nil;
    [self updateMouse];
    [self applyFront];
  } else if ([op isEqual:@"shortcut"]) {
    if (![identifier isKindOfClass:NSString.class])
      return;
    if (value == NSNull.null)
      [self.keys removeObjectForKey:identifier];
    else if ([value isKindOfClass:NSDictionary.class] &&
             [value[@"modifierFlagsString"] isKindOfClass:NSString.class] &&
             [value[@"keyCodeString"] isKindOfClass:NSString.class] &&
             SIKeyCode(value[@"keyCodeString"]) >= 0) {
      NSInteger keycode = SIKeyCode(value[@"keyCodeString"]);
      if (!SIModifiers(value[@"modifierFlagsString"]) &&
          ![value[@"keyCodeString"] hasPrefix:@"F"]) {
        self.notice = @"need-modifier";
        [self publish];
        return;
      }
      for (NSString *other in self.keys)
        if (![other isEqual:identifier] &&
            SIKeyCode(self.keys[other][@"keyCodeString"]) == keycode &&
            SIModifiers(self.keys[other][@"modifierFlagsString"]) ==
                SIModifiers(value[@"modifierFlagsString"])) {
          self.notice = @"shortcut-conflict";
          [self publish];
          return;
        }
      id previous = self.keys[identifier];
      self.keys[identifier] = value;
      [self registerKeys];
      if ([self.conflicts containsObject:identifier]) {
        if (previous)
          self.keys[identifier] = previous;
        else
          [self.keys removeObjectForKey:identifier];
        self.notice = @"shortcut-conflict";
      }
    }
    [self registerKeys];
  } else if ([op isEqual:@"syncNow"]) {
    [self exchange];
    return;
  } else if ([@[ @"export", @"import", @"upload", @"download", @"restoreSync" ]
                 containsObject:op]) {
    [self transfer:op];
    return;
  }
  [self rulesChanged];
  [self save];
  [self publish];
}
@end

static OSStatus hotkey(EventHandlerCallRef next, EventRef event,
                       void *context) {
  EventHotKeyID key = {};
  if (GetEventParameter(event, kEventParamDirectObject, typeEventHotKeyID, NULL,
                        sizeof(key), NULL, &key) != noErr ||
      key.signature != 'CrIS')
    return eventNotHandledErr;
  InputEngine *e = (__bridge InputEngine *)context;
  NSString *source = e.hotIDs[@(key.id)];
  if (source)
    [e choose:source];
  return noErr;
}
static CGEventRef punctuation(CGEventTapProxy proxy, CGEventType type,
                              CGEventRef event, void *context) {
  InputEngine *e = (__bridge InputEngine *)context;
  if (type == kCGEventTapDisabledByTimeout ||
      type == kCGEventTapDisabledByUserInput) {
    if (e.english)
      CGEventTapEnable(e.tap, true);
    return event;
  }
  return type == kCGEventKeyDown && e.english && !IsSecureEventInputEnabled()
             ? SIEnglishPunctuation(event)
             : event;
}
void input_start(void *window, void *view, bool readonly) {
  engine = [InputEngine new];
  engine.window = (__bridge NSWindow *)window;
  engine.web = (__bridge WKWebView *)view;
  engine.readonly = readonly;
  [engine start];
}
void input_command(const char *json) {
  NSData *data = [[NSString stringWithUTF8String:json]
      dataUsingEncoding:NSUTF8StringEncoding];
  id msg = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
  if ([msg isKindOfClass:NSDictionary.class] &&
      [msg[@"op"] isKindOfClass:NSString.class])
    [engine command:msg];
}
