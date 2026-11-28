#import <Foundation/Foundation.h>
NSData *SIArchive(NSArray *apps, NSArray *positions, NSDictionary *keys,
                  NSString *fallback, NSError **error);
NSDictionary *SIReadArchive(NSData *data, NSError **error);
