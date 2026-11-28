// Exercise the native command path with an isolated store and a dummy input
// target.
#import "../macos/Engine.m"

@interface RuleTestEngine : InputEngine
@property NSURL *directory;
@property NSString *selected;
@end
@implementation RuleTestEngine
- (NSURL *)loginURL {
  return [self.directory URLByAppendingPathComponent:@"test-agent.plist"];
}
- (void)publish {
}
- (void)updateDisplay {
}
- (void)applyFront {
}
- (void)choose:(NSString *)source {
  self.selected = source;
}
@end

static void check(BOOL condition, NSString *name) {
  if (!condition)
    @throw [NSException exceptionWithName:@"RuleTest" reason:name userInfo:nil];
}
static void checkPunctuation(unsigned short key, CGEventFlags modifiers,
                             UniChar expected) {
  CGEventRef event = CGEventCreateKeyboardEvent(NULL, key, true);
  UniChar initial = 0xff0c, result[2] = {0};
  UniCharCount length = 0;
  CGEventSetFlags(event, modifiers);
  CGEventKeyboardSetUnicodeString(event, 1, &initial);
  SIEnglishPunctuation(event);
  CGEventKeyboardGetUnicodeString(event, 2, &length, result);
  CFRelease(event);
  check(length == 1 && result[0] == expected,
        @"Unexpected punctuation or passthrough result");
}

int main(void) {
  @autoreleasepool {
    [NSApplication sharedApplication];
    NSFileManager *fm = NSFileManager.defaultManager;
    NSURL *dir = [fm.temporaryDirectory
        URLByAppendingPathComponent:NSUUID.UUID.UUIDString
                        isDirectory:YES];
    check([fm createDirectoryAtURL:dir
              withIntermediateDirectories:NO
                               attributes:nil
                                    error:nil],
          @"Test directory");
    RuleTestEngine *e = [RuleTestEngine new];
    e.directory = dir;
    e.configURL = [dir URLByAppendingPathComponent:@"settings.json"];
    e.settings = [@{
      @"enabled" : @YES,
      @"autoSync" : @NO,
      @"fallback" : @""
    } mutableCopy];
    e.apps = [@[ @{
      @"id" : @"test.app",
      @"name" : @"Fixture",
      @"source" : @"",
      @"english" : @NO
    } ] mutableCopy];
    e.positions = [@[ @{
      @"id" : @"one",
      @"app" : @"test.app",
      @"name" : @"Field",
      @"match" : @"field-token",
      @"source" : @""
    } ] mutableCopy];
    e.keys = [NSMutableDictionary dictionary];
    e.ignored = [NSMutableArray array];
    e.hotIDs = [NSMutableDictionary dictionary];
    e.hotRefs = [NSMutableArray array];
    e.conflicts = [NSMutableArray array];
    e.sync = [[KICloudSync alloc] initWithDevice:NSUUID.UUID.UUIDString
                                         records:@{}];
    int code = 0;
    @try {
      check([KIPreferredLanguage(@[@"sv-SE", @"de-DE"]) isEqual:@"de"] &&
            [KIPreferredLanguage(@[@"fi-FI"]) isEqual:@"en"] &&
            [KIStrings(@"ja")[@"cancel"] isEqual:@"キャンセル"],
            @"System language selection and native catalog fallback");
      NSWindow *window =
          [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 100, 100)
                                      styleMask:NSWindowStyleMaskTitled
                                        backing:NSBackingStoreBuffered
                                          defer:NO];
      window.appearance =
          [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
      NSDictionary *dark = KIWindowColors(window);
      check([dark[@"dark"] boolValue] && [dark[@"accent"] hasPrefix:@"rgb("],
            @"Dark appearance or system accent not resolved");
      window.appearance = [NSAppearance appearanceNamed:NSAppearanceNameAqua];
      check(![KIWindowColors(window)[@"dark"] boolValue],
            @"Light appearance not restored");

      [e command:@{
        @"op" : @"rule",
        @"id" : @"test.app",
        @"key" : @"source",
        @"value" : @"abc"
      }];
      [e command:@{
        @"op" : @"rule",
        @"id" : @"test.app",
        @"key" : @"english",
        @"value" : @YES
      }];
      [e command:@{
        @"op" : @"position",
        @"id" : @"one",
        @"key" : @"name",
        @"value" : @"Address"
      }];
      [e command:@{
        @"op" : @"position",
        @"id" : @"one",
        @"key" : @"source",
        @"value" : @"other"
      }];
      check([e match:@{@"app" : @"test.app", @"match" : @"field-token"}] &&
                [e.selected isEqual:@"other"],
            @"Position match");
      check(![e match:@{@"app" : @"test.app", @"match" : @"other-field"}],
            @"Unexpected position match");
      [e command:@{
        @"op" : @"setting",
        @"key" : @"fallback",
        @"value" : @"abc"
      }];
      NSDictionary *combo =
          @{@"modifierFlagsString" : @"⌃⌥⇧", @"keyCodeString" : @"j"};
      [e command:@{@"op" : @"shortcut", @"id" : @"abc", @"value" : combo}];
      check(e.hotRefs.count == 1 && !e.conflicts.count,
            @"Global hotkey registration");
      [e command:@{@"op" : @"shortcut", @"id" : @"other", @"value" : combo}];
      check([e.notice isEqual:@"shortcut-conflict"] && e.keys.count == 1,
            @"Shortcut conflict");
      [e command:@{@"op" : @"setting", @"key" : @"enabled", @"value" : @NO}];
      check(e.hotRefs.count == 0, @"Paused shortcut not removed");
      [e command:@{@"op" : @"setting", @"key" : @"enabled", @"value" : @YES}];
      check(e.hotRefs.count == 1, @"Resume did not register shortcut");
      NSDictionary *restored = SIReadArchive([e archive:nil], nil);
      check([restored[@"apps"] isEqual:e.apps] &&
                [restored[@"positions"] isEqual:e.positions] &&
                [restored[@"keys"] isEqual:e.keys] &&
                [restored[@"fallback"] isEqual:@"abc"],
            @"Backup round trip");
      NSDictionary *disk = [NSJSONSerialization
          JSONObjectWithData:[NSData dataWithContentsOfURL:e.configURL]
                     options:0
                       error:nil];
      check([disk[@"positions"] isEqual:e.positions] &&
                [disk[@"keys"] isEqual:e.keys],
            @"Disk state");
      [e command:@{@"op" : @"setting", @"key" : @"login", @"value" : @YES}];
      check([[NSDictionary
                dictionaryWithContentsOfURL:e.loginURL][@"ProgramArguments"]
                containsObject:@"--background"],
            @"Login agent creation");
      [e command:@{@"op" : @"setting", @"key" : @"login", @"value" : @NO}];
      check(![fm fileExistsAtPath:e.loginURL.path], @"Login agent removal");
      [e command:@{
        @"op" : @"shortcut",
        @"id" : @"abc",
        @"value" : NSNull.null
      }];
      [e command:@{@"op" : @"position", @"id" : @"one", @"key" : @"remove"}];
      [e command:@{@"op" : @"rule", @"id" : @"test.app", @"key" : @"remove"}];
      check(!e.keys.count && !e.positions.count && !e.apps.count &&
                [e.ignored containsObject:@"test.app"],
            @"Rule removal");
      checkPunctuation(43, 0, ',');
      checkPunctuation(47, 0, '.');
      checkPunctuation(44, kCGEventFlagMaskShift, '?');
      checkPunctuation(43, kCGEventFlagMaskCommand, 0xff0c);
      checkPunctuation(18, 0, 0xff0c);
      puts("PASS: native rule commands, field matching, Carbon registration "
           "and collisions, pause/resume, archive, persistence, launch agent, "
           "removal and punctuation mapping.");
    } @catch (NSException *ex) {
      fprintf(stderr, "%s\n", ex.reason.UTF8String);
      code = 1;
    } @finally {
      [fm removeItemAtURL:dir error:nil];
    }
    return code;
  }
}
