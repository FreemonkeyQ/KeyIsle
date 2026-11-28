#import "Toolbar.h"
#import <WebKit/WebKit.h>
static NSString *const viewsID = @"KeyIsle.views";
static NSString *const cloudID = @"KeyIsle.cloud";
static NSString *const prefsID = @"KeyIsle.settings";
@interface KIToolbar ()
@property(weak) NSWindow *window;
@property NSToolbar *bar;
@property NSToolbarItemGroup *views;
@property NSArray<NSString *> *labels;
@property(copy) void (^action)(NSString *);
@property NSInteger selected;
@end

@implementation KIToolbar
- (instancetype)initWithWindow:(NSWindow *)window
                       webView:(WKWebView *)web
                        action:(void (^)(NSString *))action {
  if ((self = [super init])) {
    _window = window;
    _action = [action copy];
    window.styleMask |= NSWindowStyleMaskFullSizeContentView;
    window.titlebarAppearsTransparent = YES;
    window.titleVisibility = NSWindowTitleVisible;
    if (@available(macOS 11.0, *))
      window.toolbarStyle = NSWindowToolbarStyleUnified;
    _bar = [[NSToolbar alloc] initWithIdentifier:@"KeyIsle.Workspace"];
    _bar.delegate = self;
    _bar.displayMode = NSToolbarDisplayModeIconOnly;
    if (@available(macOS 13.0, *))
      _bar.centeredItemIdentifiers = [NSSet setWithObject:viewsID];
    else
      _bar.centeredItemIdentifier = viewsID;
    // AppKit owns the window buttons, drag area and fullscreen toolbar. The web
    // content starts at its layout guide even if the user resizes or enters
    // fullscreen.
    NSLayoutGuide *guide = window.contentLayoutGuide;
    web.translatesAutoresizingMaskIntoConstraints = NO;
    [NSLayoutConstraint activateConstraints:@[
      [web.topAnchor constraintEqualToAnchor:guide.topAnchor],
      [web.bottomAnchor constraintEqualToAnchor:guide.bottomAnchor],
      [web.leadingAnchor constraintEqualToAnchor:guide.leadingAnchor],
      [web.trailingAnchor constraintEqualToAnchor:guide.trailingAnchor]
    ]];
  }
  return self;
}
- (void)updateLabels:(NSArray<NSString *> *)labels
            selected:(NSInteger)selected {
  self.selected = selected;
  if (![labels isEqual:self.labels]) {
    self.labels = [labels copy];
    self.window.title = labels[5];
    // Rebuild just the localized toolbar when the user changes languages.
    self.window.toolbar = nil;
    while (self.bar.items.count)
      [self.bar removeItemAtIndex:0];
    self.window.toolbar = self.bar;
    if (!self.bar.items.count) {
      NSUInteger index = 0;
      for (NSString *item in [self toolbarDefaultItemIdentifiers:self.bar])
        [self.bar insertItemWithItemIdentifier:item atIndex:index++];
    }
  }
  self.views.selectedIndex = selected;
}
- (NSArray *)toolbarAllowedItemIdentifiers:(NSToolbar *)toolbar {
  return @[ NSToolbarFlexibleSpaceItemIdentifier, viewsID, cloudID, prefsID ];
}
- (NSArray *)toolbarDefaultItemIdentifiers:(NSToolbar *)toolbar {
  return @[
    NSToolbarFlexibleSpaceItemIdentifier, viewsID,
    NSToolbarFlexibleSpaceItemIdentifier, cloudID, prefsID
  ];
}
- (NSToolbarItem *)toolbar:(NSToolbar *)bar
        itemForItemIdentifier:(NSString *)identifier
    willBeInsertedIntoToolbar:(BOOL)inserting {
  if ([identifier isEqual:viewsID]) {
    NSArray *titles = [self.labels subarrayWithRange:NSMakeRange(0, 3)];
    self.views = [NSToolbarItemGroup
        groupWithItemIdentifier:viewsID
                         titles:titles
                  selectionMode:NSToolbarItemGroupSelectionModeSelectOne
                         labels:titles
                         target:self
                         action:@selector(changeView:)];
    self.views.label = self.labels[6];
    self.views.selectedIndex = self.selected;
#if __MAC_OS_X_VERSION_MAX_ALLOWED >= 270000
    if (@available(macOS 27.0, *))
      self.views.role = NSToolbarItemGroupRoleTabs;
#endif
    return self.views;
  }
  BOOL cloud = [identifier isEqual:cloudID];
  if (!cloud && ![identifier isEqual:prefsID])
    return nil;
  NSToolbarItem *item =
      [[NSToolbarItem alloc] initWithItemIdentifier:identifier];
  item.label = self.labels[cloud ? 3 : 4];
  item.toolTip = item.label;
  item.image = [NSImage
      imageWithSystemSymbolName:cloud ? @"icloud" : @"slider.horizontal.3"
       accessibilityDescription:item.label];
  if (@available(macOS 12.0, *)) {
    NSImageSymbolConfiguration *tint = [NSImageSymbolConfiguration
        configurationWithPaletteColors:@[ NSColor.controlAccentColor ]];
    item.image = [item.image imageWithSymbolConfiguration:tint];
  }
  item.bordered = YES;
  item.target = self;
  item.action = cloud ? @selector(openCloud:) : @selector(openPrefs:);
  return item;
}
- (void)changeView:(id)sender {
  NSInteger index = self.views.selectedIndex;
  if (index >= 0 && index < 3)
    self.action(@[ @"appTab", @"fieldTab", @"keyTab" ][index]);
}
- (void)openCloud:(id)sender {
  self.action(@"storage");
}
- (void)openPrefs:(id)sender {
  self.action(@"general");
}
@end

static NSString *cssColor(NSColor *color) {
  NSColor *rgb = [color colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
  return [NSString stringWithFormat:@"rgb(%ld %ld %ld)",
                                    lround(rgb.redComponent * 255),
                                    lround(rgb.greenComponent * 255),
                                    lround(rgb.blueComponent * 255)];
}
NSDictionary *KIWindowColors(NSWindow *window) {
  __block NSDictionary *theme;
  NSAppearance *appearance =
      window.effectiveAppearance ?: NSApp.effectiveAppearance;
  [appearance performAsCurrentDrawingAppearance:^{
    NSColor *accent = NSColor.controlAccentColor;
    theme = @{
      @"accent" : cssColor(accent),
      @"onAccent" : cssColor(NSColor.alternateSelectedControlTextColor),
      @"dark" : @([[appearance bestMatchFromAppearancesWithNames:@[
        NSAppearanceNameAqua, NSAppearanceNameDarkAqua
      ]] isEqual:NSAppearanceNameDarkAqua])
    };
  }];
  return theme ?: @{};
}
