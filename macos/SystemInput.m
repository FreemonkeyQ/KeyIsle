#import "SystemInput.h"
#import <ApplicationServices/ApplicationServices.h>

static NSString *property(TISInputSourceRef s, CFStringRef key) {
  return s ? (__bridge NSString *)TISGetInputSourceProperty(s, key) : nil;
}
static NSArray *inputs(void) {
  return CFBridgingRelease(
             TISCreateInputSourceList((__bridge CFDictionaryRef) @{
               (__bridge NSString *)kTISPropertyInputSourceCategory :
                   (__bridge NSString *)kTISCategoryKeyboardInputSource,
               (__bridge NSString *)
               kTISPropertyInputSourceIsSelectCapable : @YES,
               (__bridge NSString *)kTISPropertyInputSourceIsEnabled : @YES
             },
                                      false))
             ?: @[];
}
NSArray *SIInputSources(void) {
  NSMutableArray *result = [NSMutableArray array];
  for (id item in inputs()) {
    TISInputSourceRef s = (__bridge TISInputSourceRef)item;
    NSString *idStr = property(s, kTISPropertyInputSourceID);
    if (idStr)
      [result addObject:@{
        @"id" : idStr,
        @"name" : property(s, kTISPropertyLocalizedName) ?: idStr
      }];
  }
  return result;
}
NSString *SICurrentSource(void) {
  TISInputSourceRef s = TISCopyCurrentKeyboardInputSource();
  NSString *identifier = [property(s, kTISPropertyInputSourceID) copy];
  if (s)
    CFRelease(s);
  return identifier ?: @"";
}
BOOL SISelectSource(NSString *identifier, NSError **error) {
  for (id item in inputs()) {
    TISInputSourceRef s = (__bridge TISInputSourceRef)item;
    if (![property(s, kTISPropertyInputSourceID) isEqual:identifier])
      continue;
    OSStatus status = TISSelectInputSource(s);
    if (status == noErr)
      return YES;
    if (error)
      *error = [NSError errorWithDomain:NSOSStatusErrorDomain
                                   code:status
                               userInfo:nil];
    return NO;
  }
  if (error)
    *error = [NSError
        errorWithDomain:@"InputSource"
                   code:1
               userInfo:@{NSLocalizedDescriptionKey : @"输入源当前不可用"}];
  return NO;
}
NSDictionary *SIApplication(NSURL *url) {
  NSString *identifier =
      url ? [NSBundle bundleWithURL:url].bundleIdentifier : nil;
  if (!identifier.length)
    return nil;
  NSString *name = [NSFileManager.defaultManager displayNameAtPath:url.path]
                       .stringByDeletingPathExtension;
  return @{
    @"id" : identifier,
    @"name" : name ?: identifier,
    @"source" : @"",
    @"english" : @NO
  };
}
static id ax(AXUIElementRef element, CFStringRef attribute) {
  CFTypeRef value = NULL;
  if (!element || AXUIElementCopyAttributeValue(element, attribute, &value) !=
                      kAXErrorSuccess)
    return nil;
  return CFBridgingRelease(value);
}
static id frontElement(CFStringRef attr) {
  NSRunningApplication *front =
      NSWorkspace.sharedWorkspace.frontmostApplication;
  if (!front ||
      front.processIdentifier == NSProcessInfo.processInfo.processIdentifier ||
      !AXIsProcessTrusted())
    return nil;
  AXUIElementRef app = AXUIElementCreateApplication(front.processIdentifier);
  AXUIElementSetMessagingTimeout(app, 0.15);
  id elem = ax(app, attr);
  CFRelease(app);
  return elem;
}
// Build identity only from accessibility metadata. Never read the field's
// text/value.
NSDictionary *SIFocus(BOOL atMouse) {
  if (!AXIsProcessTrusted())
    return nil;
  id node = nil;
  if (atMouse) {
    CGEventRef ev = CGEventCreate(NULL);
    if (!ev)
      return nil;
    CGPoint p = CGEventGetLocation(ev);
    CFRelease(ev);
    AXUIElementRef root = AXUIElementCreateSystemWide(), hit = NULL;
    AXUIElementSetMessagingTimeout(root, 0.15);
    AXUIElementCopyElementAtPosition(root, p.x, p.y, &hit);
    CFRelease(root);
    node = CFBridgingRelease(hit);
  } else
    node = frontElement(kAXFocusedUIElementAttribute);
  if (!node || CFGetTypeID((__bridge CFTypeRef)node) != AXUIElementGetTypeID())
    return nil;
  pid_t pid = 0;
  AXUIElementGetPid((__bridge AXUIElementRef)node, &pid);
  NSRunningApplication *app =
      [NSRunningApplication runningApplicationWithProcessIdentifier:pid];
  if (!app.bundleIdentifier ||
      pid == NSProcessInfo.processInfo.processIdentifier)
    return nil;
  NSMutableArray *path = [NSMutableArray array];
  NSString *label = nil;
  for (NSUInteger depth = 0; node && depth < 14; depth++) {
    AXUIElementRef e = (__bridge AXUIElementRef)node;
    NSString *role = ax(e, kAXRoleAttribute), *sub = ax(e, kAXSubroleAttribute);
    if ([sub isEqual:@"AXSecureTextField"])
      return nil;
    if (!role || [role isEqual:@"AXApplication"] || [role isEqual:@"AXWindow"])
      break;
    NSString *identifier = ax(e, kAXIdentifierAttribute);
    if (depth == 0)
      label = ax(e, kAXRoleDescriptionAttribute) ?: role;
    if (identifier.length) {
      [path addObject:@[ role, identifier ]];
      break;
    }
    id parent = ax(e, kAXParentAttribute);
    NSArray *children =
        ax((__bridge AXUIElementRef)parent, kAXChildrenAttribute);
    NSUInteger idx = [children indexOfObject:node];
    [path addObject:@[ role, @(idx == NSNotFound ? 0 : idx) ]];
    node = parent;
  }
  if (!path.count)
    return nil;
  NSData *data = [NSJSONSerialization dataWithJSONObject:path
                                                 options:0
                                                   error:nil];
  return @{
    @"app" : app.bundleIdentifier,
    @"match" : [data base64EncodedStringWithOptions:0],
    @"name" : [NSString
        stringWithFormat:@"%@ · %@", app.localizedName ?: app.bundleIdentifier,
                         label ?: @""]
  };
}
NSRect SIFrontWindowFrame(void) {
  id window = frontElement(kAXFocusedWindowAttribute);
  id p = ax((__bridge AXUIElementRef)window, kAXPositionAttribute),
     s = ax((__bridge AXUIElementRef)window, kAXSizeAttribute);
  CGPoint origin;
  CGSize size;
  if (!p || !s ||
      !AXValueGetValue((__bridge AXValueRef)p, kAXValueTypeCGPoint, &origin) ||
      !AXValueGetValue((__bridge AXValueRef)s, kAXValueTypeCGSize, &size))
    return NSZeroRect;
  CGFloat top = NSMaxY(NSScreen.screens.firstObject.frame);
  return NSMakeRect(origin.x, top - origin.y - size.height, size.width,
                    size.height);
}
static NSDictionary *keyNames(void) {
  static NSDictionary *map;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    map = @{
      @0 : @"a",
      @1 : @"s",
      @2 : @"d",
      @3 : @"f",
      @4 : @"h",
      @5 : @"g",
      @6 : @"z",
      @7 : @"x",
      @8 : @"c",
      @9 : @"v",
      @11 : @"b",
      @12 : @"q",
      @13 : @"w",
      @14 : @"e",
      @15 : @"r",
      @16 : @"y",
      @17 : @"t",
      @18 : @"1",
      @19 : @"2",
      @20 : @"3",
      @21 : @"4",
      @22 : @"6",
      @23 : @"5",
      @24 : @"=",
      @25 : @"9",
      @26 : @"7",
      @27 : @"-",
      @28 : @"8",
      @29 : @"0",
      @30 : @"]",
      @31 : @"o",
      @32 : @"u",
      @33 : @"[",
      @34 : @"i",
      @35 : @"p",
      @36 : @"Return",
      @37 : @"l",
      @38 : @"j",
      @39 : @"'",
      @40 : @"k",
      @41 : @";",
      @42 : @"\\",
      @43 : @",",
      @44 : @"/",
      @45 : @"n",
      @46 : @"m",
      @47 : @".",
      @48 : @"Tab",
      @49 : @"Space",
      @50 : @"`",
      @51 : @"Delete",
      @96 : @"F5",
      @97 : @"F6",
      @98 : @"F7",
      @99 : @"F3",
      @100 : @"F8",
      @101 : @"F9",
      @103 : @"F11",
      @109 : @"F10",
      @111 : @"F12",
      @118 : @"F4",
      @120 : @"F2",
      @122 : @"F1",
      @123 : @"Left",
      @124 : @"Right",
      @125 : @"Down",
      @126 : @"Up"
    };
  });
  return map;
}
NSString *SIKeyName(unsigned short code) { return keyNames()[@(code)]; }
NSInteger SIKeyCode(NSString *name) {
  for (NSNumber *key in keyNames())
    if ([keyNames()[key] caseInsensitiveCompare:name] == NSOrderedSame)
      return key.integerValue;
  return -1;
}
UInt32 SIModifiers(NSString *symbols) {
  return ([symbols containsString:@"⌘"] ? cmdKey : 0) |
         ([symbols containsString:@"⌥"] ? optionKey : 0) |
         ([symbols containsString:@"⌃"] ? controlKey : 0) |
         ([symbols containsString:@"⇧"] ? shiftKey : 0);
}
CGEventRef SIEnglishPunctuation(CGEventRef event) {
  CGEventFlags flags = CGEventGetFlags(event);
  if (flags & (kCGEventFlagMaskCommand | kCGEventFlagMaskControl |
               kCGEventFlagMaskAlternate))
    return event;
  static NSDictionary *pairs;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    pairs = @{
      @43 : @",<",
      @47 : @".>",
      @44 : @"/?",
      @41 : @";:",
      @39 : @"'\"",
      @33 : @"[{",
      @30 : @"]}",
      @42 : @"\\|",
      @27 : @"-_",
      @24 : @"=+",
      @50 : @"`~",
      @18 : @"1!",
      @19 : @"2@",
      @20 : @"3#",
      @21 : @"4$",
      @23 : @"5%",
      @22 : @"6^",
      @26 : @"7&",
      @28 : @"8*",
      @25 : @"9(",
      @29 : @"0)"
    };
  });
  NSString *keys =
      pairs[@(CGEventGetIntegerValueField(event, kCGKeyboardEventKeycode))];
  if (!keys)
    return event;
  UniChar ch = [keys characterAtIndex:(flags & kCGEventFlagMaskShift) ? 1 : 0];
  if (ch >= '0' && ch <= '9')
    return event;
  CGEventKeyboardSetUnicodeString(event, 1, &ch);
  return event;
}
