#import "CloudSync.h"
static BOOL validValue(NSString *key, id value) {
  if (value == NSNull.null)
    return YES;
  if ([key isEqual:@"fallback"])
    return [value isKindOfClass:NSString.class];
  if (![value isKindOfClass:NSDictionary.class])
    return NO;
  NSArray *fields = nil;
  if ([key hasPrefix:@"app:"])
    fields = @[ @"id", @"name", @"source" ];
  if ([key hasPrefix:@"position:"])
    fields = @[ @"id", @"name", @"app", @"match", @"source" ];
  if ([key hasPrefix:@"key:"])
    fields = @[ @"modifierFlagsString", @"keyCodeString" ];
  if (!fields)
    return NO;
  for (NSString *f in fields)
    if (![value[f] isKindOfClass:NSString.class])
      return NO;
  if ([key hasPrefix:@"app:"] &&
      ![value[@"english"] isKindOfClass:NSNumber.class])
    return NO;
  if (value[@"id"] &&
      ![[key substringFromIndex:[key rangeOfString:@":"].location + 1]
          isEqual:value[@"id"]])
    return NO;
  return YES;
}
static BOOL validRecords(id dict) {
  if (![dict isKindOfClass:NSDictionary.class])
    return NO;
  for (id key in dict) {
    id r = dict[key];
    if (![key isKindOfClass:NSString.class] ||
        ![r isKindOfClass:NSDictionary.class] ||
        ![r[@"clock"] isKindOfClass:NSNumber.class] ||
        [r[@"clock"] longLongValue] <= 0 ||
        ![r[@"device"] isKindOfClass:NSString.class] ||
        ![r[@"device"] length] || !validValue(key, r[@"value"]))
      return NO;
  }
  return YES;
}
static BOOL newer(NSDictionary *a, NSDictionary *b) {
  if (!b)
    return YES;
  NSComparisonResult c = [a[@"clock"] compare:b[@"clock"]];
  return c == NSOrderedDescending ||
         (c == NSOrderedSame &&
          [a[@"device"] compare:b[@"device"]
                        options:NSLiteralSearch] == NSOrderedDescending);
}
@implementation KICloudSync
- (instancetype)initWithDevice:(NSString *)device
                       records:(NSDictionary *)records {
  if ((self = [super init])) {
    _device = [device copy];
    _records = validRecords(records) ? [records mutableCopy]
                                     : [NSMutableDictionary dictionary];
  }
  return self;
}
- (BOOL)trackValues:(NSDictionary *)values {
  long long clock = 0;
  for (NSDictionary *r in self.records.allValues)
    clock = MAX(clock, [r[@"clock"] longLongValue]);
  NSMutableSet *keys = [NSMutableSet setWithArray:self.records.allKeys];
  [keys addObjectsFromArray:values.allKeys];
  BOOL changed = NO;
  for (NSString *key in keys) {
    id value = values[key] ?: NSNull.null;
    if ([self.records[key][@"value"] isEqual:value])
      continue;
    self.records[key] =
        @{@"clock" : @(clock + 1), @"device" : self.device, @"value" : value};
    changed = YES;
  }
  return changed;
}
- (BOOL)mergeRecords:(NSDictionary *)remote {
  if (!validRecords(remote))
    return NO;
  BOOL changed = NO;
  for (NSString *key in remote)
    if (newer(remote[key], self.records[key])) {
      self.records[key] = remote[key];
      changed = YES;
    }
  return changed;
}
- (NSDictionary *)values {
  NSMutableDictionary *result = [NSMutableDictionary dictionary];
  for (NSString *key in self.records)
    if (self.records[key][@"value"] != NSNull.null)
      result[key] = self.records[key][@"value"];
  return result;
}
- (NSDictionary *)outgoing {
  NSMutableDictionary *result = [NSMutableDictionary dictionary];
  for (NSString *key in self.records)
    if ([self.records[key][@"device"] isEqual:self.device])
      result[key] = self.records[key];
  return result;
}
@end

static NSDictionary *readPeer(NSURL *url, NSError **err) {
  __block NSData *data = nil;
  __block NSError *inner = nil;
  NSFileCoordinator *coord = [NSFileCoordinator new];
  [coord coordinateReadingItemAtURL:url
                            options:0
                              error:err
                         byAccessor:^(NSURL *src) {
                           NSNumber *size = nil;
                           if (![src getResourceValue:&size
                                               forKey:NSURLFileSizeKey
                                                error:&inner])
                             return;
                           if (size.unsignedLongLongValue > 8 * 1024 * 1024) {
                             inner = [NSError
                                 errorWithDomain:NSCocoaErrorDomain
                                            code:NSFileReadTooLargeError
                                        userInfo:nil];
                             return;
                           }
                           data = [NSData
                               dataWithContentsOfURL:src
                                             options:NSDataReadingMappedIfSafe
                                               error:&inner];
                         }];
  if (!data) {
    if (inner && err)
      *err = inner;
    return nil;
  }
  id payload = [NSJSONSerialization JSONObjectWithData:data
                                               options:0
                                                 error:err];
  if (![payload isKindOfClass:NSDictionary.class] ||
      ![payload[@"version"] isEqual:@1] || !validRecords(payload[@"records"])) {
    if (err)
      *err = [NSError errorWithDomain:NSCocoaErrorDomain
                                 code:NSFileReadCorruptFileError
                             userInfo:nil];
    return nil;
  }
  return payload[@"records"];
}
static NSURL *peerURL(NSURL *candidate) {
  NSString *name = candidate.lastPathComponent;
  if ([name hasPrefix:@"."] && [name.pathExtension isEqual:@"icloud"])
    name = [name.stringByDeletingPathExtension substringFromIndex:1];
  if (![name.pathExtension isEqual:@"json"] ||
      ![[NSUUID alloc] initWithUUIDString:name.stringByDeletingPathExtension])
    return nil;
  return [candidate.lastPathComponent isEqual:name] ? candidate :
      [candidate.URLByDeletingLastPathComponent URLByAppendingPathComponent:name];
}

BOOL KIHasSyncFiles(NSURL *folder) {
  if (!folder)
    return NO;
  for (NSURL *candidate in [NSFileManager.defaultManager contentsOfDirectoryAtURL:folder
      includingPropertiesForKeys:@[] options:0 error:nil])
    if (peerURL(candidate))
      return YES;
  return NO;
}

static KICloudSync *readPeers(NSURL *folder, NSURL *own, NSDictionary **lastWritten,
                              BOOL *pending, BOOL *ownPending, NSError **error) {
  NSFileManager *fm = NSFileManager.defaultManager;
  NSArray *files = [fm
        contentsOfDirectoryAtURL:folder
      includingPropertiesForKeys:@[ NSURLUbiquitousItemDownloadingStatusKey ]
                         options:0
                           error:error];
  if (!files)
    return nil;
  KICloudSync *peers = [[KICloudSync alloc] initWithDevice:@"" records:@{}];
  BOOL found = NO;
  for (NSURL *candidate in files) {
    NSURL *url = peerURL(candidate);
    if (!url)
      continue;
    found = YES;
    NSString *status = nil;
    [url getResourceValue:&status
                   forKey:NSURLUbiquitousItemDownloadingStatusKey
                    error:nil];
    if ([status isEqual:NSURLUbiquitousItemDownloadingStatusNotDownloaded] ||
        ![url isEqual:candidate]) {
      if (![fm startDownloadingUbiquitousItemAtURL:url error:error])
        return nil;
      *pending = YES;
      if ([url isEqual:own])
        *ownPending = YES;
      continue;
    }
    NSDictionary *records = readPeer(url, error);
    if (!records)
      return nil;
    if ([url isEqual:own])
      *lastWritten = records;
    [peers mergeRecords:records];
  }
  if (!own && !found) {
    if (error)
      *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileNoSuchFileError userInfo:nil];
    return nil;
  }
  return peers;
}

NSDictionary *KIReadSyncedRules(NSURL *folder, BOOL *downloading, NSError **error) {
  BOOL unused = NO;
  NSDictionary *lastWritten = nil;
  *downloading = NO;
  KICloudSync *peers = readPeers(folder, nil, &lastWritten, downloading, &unused, error);
  if (!peers || *downloading)
    return nil;
  NSDictionary *values = peers.values;
  NSMutableArray *apps = [NSMutableArray array], *positions = [NSMutableArray array];
  NSMutableDictionary *keys = [NSMutableDictionary dictionary];
  for (NSString *key in [values.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
    if ([key hasPrefix:@"app:"])
      [apps addObject:values[key]];
    else if ([key hasPrefix:@"position:"])
      [positions addObject:values[key]];
    else if ([key hasPrefix:@"key:"])
      keys[[key substringFromIndex:4]] = values[key];
  }
  return @{@"apps": apps, @"positions": positions, @"keys": keys,
           @"fallback": values[@"fallback"] ?: @""};
}

NSDictionary *KIExchange(NSURL *folder, NSString *device,
                         NSDictionary *outgoing, NSError **error) {
  NSFileManager *fm = NSFileManager.defaultManager;
  if (![fm createDirectoryAtURL:folder
          withIntermediateDirectories:YES
                           attributes:nil
                                error:error])
    return nil;
  NSURL *own = [folder
      URLByAppendingPathComponent:[device
                                      stringByAppendingPathExtension:@"json"]];
  NSDictionary *lastWritten = nil;
  BOOL pending = NO, ownPending = NO;
  KICloudSync *peers = readPeers(folder, own, &lastWritten, &pending, &ownPending, error);
  if (!peers)
    return nil;
  // Preserve newer revisions if the same device's local database was restored
  // from backup.
  KICloudSync *merged = [[KICloudSync alloc] initWithDevice:device
                                                    records:outgoing];
  [merged mergeRecords:lastWritten ?: @{}];
  NSDictionary *toWrite = merged.outgoing;
  if (!ownPending && ![toWrite isEqual:lastWritten]) {
    NSData *bytes =
        [NSJSONSerialization dataWithJSONObject:@{
          @"version" : @1,
          @"records" : toWrite
        }
                                        options:NSJSONWritingSortedKeys
                                          error:error];
    if (!bytes)
      return nil;
    __block BOOL ok = NO;
    __block NSError *inner = nil;
    [[NSFileCoordinator new]
        coordinateWritingItemAtURL:own
                           options:NSFileCoordinatorWritingForReplacing
                             error:error
                        byAccessor:^(NSURL *dest) {
                          ok = [bytes writeToURL:dest
                                         options:NSDataWritingAtomic
                                           error:&inner];
                        }];
    if (!ok) {
      if (inner && error)
        *error = inner;
      return nil;
    }
  }
  NSNumber *uploaded = nil;
  NSError *uploadError = nil;
  [own getResourceValue:&uploaded
                 forKey:NSURLUbiquitousItemIsUploadedKey
                  error:nil];
  [own getResourceValue:&uploadError
                 forKey:NSURLUbiquitousItemUploadingErrorKey
                  error:nil];
  if (uploadError) {
    if (error)
      *error = uploadError;
    return nil;
  }
  return @{
    @"records" : peers.records,
    @"status" : pending  ? @"downloading"
    : uploaded.boolValue ? @"synced"
                         : @"pending"
  };
}
