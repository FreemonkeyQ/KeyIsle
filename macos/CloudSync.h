#import <Foundation/Foundation.h>

// Each Mac writes one file. Revisions include tombstones so an offline peer
// cannot resurrect a rule that a newer revision removed.
@interface KICloudSync : NSObject
@property(readonly) NSString *device;
@property(readonly) NSMutableDictionary *records;
- (instancetype)initWithDevice:(NSString *)device
                       records:(NSDictionary *)records;
- (BOOL)trackValues:(NSDictionary *)values;
- (BOOL)mergeRecords:(NSDictionary *)remote;
- (NSDictionary *)values;
- (NSDictionary *)outgoing;
@end

NSDictionary *KIExchange(NSURL *folder, NSString *device,
                         NSDictionary *outgoing, NSError **error);

BOOL KIHasSyncFiles(NSURL *folder);
NSDictionary *KIReadSyncedRules(NSURL *folder, BOOL *downloading, NSError **error);
