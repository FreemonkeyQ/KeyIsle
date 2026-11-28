#import "MenuBar.h"

// Two offset keycaps represent switching. The island is punched out of the
// front keycap so both the outline and its counter stay legible at 1x.
void KIDrawMenuMark(void) {
  NSBezierPath *back = [NSBezierPath bezierPath];
  [back moveToPoint:NSMakePoint(5, 14.8)];
  [back curveToPoint:NSMakePoint(7.7, 16) controlPoint1:NSMakePoint(5.5, 15.6) controlPoint2:NSMakePoint(6.5, 16)];
  [back lineToPoint:NSMakePoint(15.9, 16)];
  [back curveToPoint:NSMakePoint(18.7, 13.2) controlPoint1:NSMakePoint(17.5, 16) controlPoint2:NSMakePoint(18.7, 14.8)];
  [back lineToPoint:NSMakePoint(18.7, 7.6)];
  back.lineWidth = 1.6;
  back.lineCapStyle = NSLineCapStyleRound;
  [back stroke];

  NSBezierPath *front = [NSBezierPath bezierPathWithRoundedRect:NSMakeRect(1, 1.8, 15.6, 11.8)
                                                          xRadius:2.9 yRadius:2.9];
  front.windingRule = NSWindingRuleEvenOdd;
  [front moveToPoint:NSMakePoint(3.1, 5.4)];
  [front curveToPoint:NSMakePoint(7.3, 8.6) controlPoint1:NSMakePoint(4.8, 5.8) controlPoint2:NSMakePoint(5.5, 8.6)];
  [front curveToPoint:NSMakePoint(11, 10.7) controlPoint1:NSMakePoint(9.1, 8.6) controlPoint2:NSMakePoint(9.6, 10.7)];
  [front curveToPoint:NSMakePoint(14.6, 6.1) controlPoint1:NSMakePoint(12.7, 10.7) controlPoint2:NSMakePoint(13.6, 7.9)];
  [front curveToPoint:NSMakePoint(3.1, 5.4) controlPoint1:NSMakePoint(11.6, 4.1) controlPoint2:NSMakePoint(6.4, 4.2)];
  [front closePath];
  [front fill];
}

NSImage *KIStatusImage(void) {
  NSImage *image = [NSImage imageWithSize:NSMakeSize(20, 18) flipped:NO
      drawingHandler:^BOOL(NSRect bounds) {
        [NSColor.blackColor set];
        KIDrawMenuMark();
        return YES;
      }];
  image.template = YES;
  image.accessibilityDescription = @"KeyIsle";
  return image;
}

BOOL KIIsContextClick(NSEvent *event) {
  return event.type == NSEventTypeRightMouseUp ||
         (event.modifierFlags & NSEventModifierFlagControl) != 0;
}

BOOL KIWindowIsFront(NSWindow *window) {
  return window.isVisible && !window.isMiniaturized && window.isOnActiveSpace &&
         NSApp.isActive && (window.isKeyWindow || window.attachedSheet.isKeyWindow);
}

@implementation KIMenuBar
- (instancetype)init {
  if ((self = [super init])) {
    _item = [NSStatusBar.systemStatusBar statusItemWithLength:NSSquareStatusItemLength];
    NSStatusBarButton *button = _item.button;
    button.image = KIStatusImage();
    button.accessibilityLabel = @"KeyIsle";
    button.target = self;
    button.action = @selector(pressed:);
    [button sendActionOn:NSEventMaskLeftMouseUp | NSEventMaskRightMouseUp];
  }
  return self;
}
- (void)pressed:(NSStatusBarButton *)button {
  if (KIIsContextClick(NSApp.currentEvent)) {
    NSMenu *menu = self.contextMenu();
    [menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(NSMinX(button.bounds), NSMinY(button.bounds) - 3) inView:button];
  } else {
    self.primaryAction();
  }
}
- (void)dealloc {
  [NSStatusBar.systemStatusBar removeStatusItem:_item];
}
@end
