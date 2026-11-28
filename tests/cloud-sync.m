#import "CloudSync.h"
#import <stdlib.h>

static void require(BOOL ok, NSString *message) {
  if (!ok)
    @throw [NSException exceptionWithName:@"SyncTest"
                                   reason:message
                                 userInfo:nil];
}
static NSString *const left = @"00000000-0000-4000-8000-000000000001";
static NSString *const right = @"00000000-0000-4000-8000-000000000002";
static NSDictionary *exchange(KICloudSync *client, NSURL *folder) {
  NSError *error = nil;
  NSDictionary *result =
      KIExchange(folder, client.device, client.outgoing, &error);
  require(result != nil, error.localizedDescription ?: @"Exchange failed");
  [client mergeRecords:result[@"records"]];
  return result;
}
int main(int argc, const char **argv) {
  @autoreleasepool {
    BOOL live = argc == 2 && !strcmp(argv[1], "--live-icloud");
    NSFileManager *fm = NSFileManager.defaultManager;
    NSURL *base = live
                      ? [fm.homeDirectoryForCurrentUser
                            URLByAppendingPathComponent:
                                @"Library/Mobile Documents/com~apple~CloudDocs"]
                      : fm.temporaryDirectory;
    NSURL *dir = [base
        URLByAppendingPathComponent:[@"KeyIsle-Test-"
                                        stringByAppendingString:NSUUID.UUID
                                                                    .UUIDString]
                        isDirectory:YES];
    int result = 0;
    @try {
      require([fm fileExistsAtPath:base.path], @"Cloud Drive is unavailable");
      KICloudSync *a = [[KICloudSync alloc] initWithDevice:left records:@{}],
                  *b = [[KICloudSync alloc] initWithDevice:right records:@{}];
      NSDictionary *rule = @{
        @"id" : @"test.example",
        @"name" : @"Test Fixture",
        @"source" : @"demo.input",
        @"english" : @NO
      };
      [a trackValues:@{@"app:test.example" : rule}];
      exchange(a, dir);
      BOOL downloading = NO;
      NSError *error = nil;
      NSURL *absent = [dir URLByAppendingPathComponent:@"absent"];
      require(!KIHasSyncFiles(absent) && !KIReadSyncedRules(absent, &downloading, &error) &&
              ![fm fileExistsAtPath:absent.path], @"Reading missing sync must not create files");
      require(KIHasSyncFiles(dir), @"First upload should enable restore without a manual archive");
      NSDictionary *snapshot = KIReadSyncedRules(dir, &downloading, NULL);
      require(!downloading && [snapshot[@"apps"] isEqual:@[rule]] &&
              [fm contentsOfDirectoryAtPath:dir.path error:nil].count == 1,
              @"Restore on a fresh client must read configured rules without writing a peer file");
      exchange(b, dir);
      require([b.values isEqual:a.values],
              @"Second client did not receive initial rule");
      // Two offline replicas change different keys; one also deletes a rule.
      [a trackValues:@{@"fallback" : @"demo.last"}];
      NSMutableDictionary *changed = [b.values mutableCopy];
      changed[@"key:demo.input"] =
          @{@"modifierFlagsString" : @"⌃", @"keyCodeString" : @"j"};
      [b trackValues:changed];
      exchange(b, dir);
      exchange(a, dir);
      exchange(b, dir);
      require([a.values isEqual:b.values] && !a.values[@"app:test.example"] &&
                  a.values.count == 2,
              @"Offline edits or tombstone lost");
      NSMutableDictionary *aa = [a.values mutableCopy],
                          *bb = [b.values mutableCopy];
      aa[@"fallback"] = @"alpha";
      bb[@"fallback"] = @"bravo";
      [a trackValues:aa];
      [b trackValues:bb];
      exchange(a, dir);
      exchange(b, dir);
      exchange(a, dir);
      require([a.values isEqual:b.values] &&
                  [a.values[@"fallback"] isEqual:@"bravo"],
              @"Concurrent edits did not converge");
      KICloudSync *restarted = [[KICloudSync alloc] initWithDevice:left
                                                           records:a.records];
      require([restarted.values isEqual:b.values],
              @"Restart lost revision state");
      NSDictionary *position = @{@"id": @"p1", @"app": @"test.app", @"match": @"field",
                                 @"source": @"demo.input", @"name": @"Test position"};
      NSMutableDictionary *withPosition = [a.values mutableCopy];
      withPosition[@"position:p1"] = position;
      [a trackValues:withPosition];
      exchange(a, dir);
      snapshot = KIReadSyncedRules(dir, &downloading, NULL);
      require([snapshot[@"apps"] isEqual:@[]] && [snapshot[@"positions"] isEqual:@[position]] &&
              [snapshot[@"fallback"] isEqual:@"bravo"] &&
              [snapshot[@"keys"][@"demo.input"] isEqual:changed[@"key:demo.input"]],
              @"Restore must merge all rule types and honor deletions");
      if (!live) {
        NSURL *badFile = [dir URLByAppendingPathComponent:
            @"00000000-0000-4000-8000-000000000003.json"];
        [@"{}" writeToURL:badFile atomically:YES encoding:NSUTF8StringEncoding error:nil];
        error = nil;
        require(!KIReadSyncedRules(dir, &downloading, &error) && error != nil,
                @"A corrupt peer must prevent a partial restore");
      }
      puts("PASS: sync-only restore, fresh client, merged rules and deletions");
      puts("PASS: two clients, concurrent edits, offline deletion, restart");
      if (live) {
        NSURL *file = [dir URLByAppendingPathComponent:
                               [left stringByAppendingPathExtension:@"json"]];
        BOOL uploaded = NO, ubiquitous = NO;
        NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:90];
        while (deadline.timeIntervalSinceNow > 0) {
          [file removeAllCachedResourceValues];
          NSNumber *u = nil, *sent = nil;
          NSError *failure = nil;
          [file getResourceValue:&u forKey:NSURLIsUbiquitousItemKey error:nil];
          [file getResourceValue:&sent
                          forKey:NSURLUbiquitousItemIsUploadedKey
                           error:nil];
          [file getResourceValue:&failure
                          forKey:NSURLUbiquitousItemUploadingErrorKey
                           error:nil];
          if (failure)
            require(NO, failure.localizedDescription);
          ubiquitous = u.boolValue;
          uploaded = sent.boolValue;
          if (ubiquitous && uploaded)
            break;
          [NSThread sleepForTimeInterval:2];
        }
        printf("iCloud Drive metadata: ubiquitous=%d uploaded=%d\n", ubiquitous,
               uploaded);
        require(uploaded && ubiquitous,
                @"File exchange passed. macOS did not acknowledge upload "
                @"during this test.");
      }
    } @catch (NSException *ex) {
      fprintf(stderr, "%s\n", ex.reason.UTF8String);
      result = 1;
    } @finally {
      if ([fm fileExistsAtPath:dir.path]) {
        NSError *err = nil;
        if (![fm removeItemAtURL:dir error:&err]) {
          NSLog(@"Cleanup failed: %@ %@", dir, err);
          result = 1;
        } else
          puts("Removed isolated test folder.");
      }
    }
    return result;
  }
}
