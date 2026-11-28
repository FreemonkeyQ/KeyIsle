#import <AppKit/AppKit.h>
#import <Carbon/Carbon.h>

NSArray<NSDictionary *> *SIInputSources(void);
NSString *SICurrentSource(void);
BOOL SISelectSource(NSString *identifier, NSError **error);
NSDictionary *SIApplication(NSURL *url);
NSDictionary *SIFocus(BOOL atMouse);
NSRect SIFrontWindowFrame(void);
NSString *SIKeyName(unsigned short key);
NSInteger SIKeyCode(NSString *name);
UInt32 SIModifiers(NSString *symbols);
CGEventRef SIEnglishPunctuation(CGEventRef event);
