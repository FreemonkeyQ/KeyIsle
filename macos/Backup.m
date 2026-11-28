#import "Backup.h"
#import "SystemInput.h"

static NSString *string(id v) {
  return [v isKindOfClass:NSString.class] ? v : nil;
}
static NSDictionary *invalid(NSError **error) {
  if (error)
    *error = [NSError errorWithDomain:@"InputRules"
                                 code:2
                             userInfo:@{
                               NSLocalizedDescriptionKey :
                                   @"无法识别规则文件，已有规则已保留。"
                             }];
  return nil;
}
NSData *SIArchive(NSArray *apps, NSArray *positions, NSDictionary *keys,
                  NSString *fallback, NSError **error) {
  NSMutableDictionary *rules = [NSMutableDictionary dictionary],
                      *names = [NSMutableDictionary dictionary];
  NSMutableArray *order = [NSMutableArray array];
  for (NSDictionary *app in apps) {
    NSString *bid = app[@"id"];
    NSMutableDictionary *rule = [@{
      @"ForceEnglishSymbols" : app[@"english"] ?: @NO
    } mutableCopy];
    if ([app[@"source"] length])
      rule[@"id"] = app[@"source"];
    rules[bid] = rule;
    names[bid] = app[@"name"];
    [order addObject:bid];
  }
  return [NSKeyedArchiver archivedDataWithRootObject:@{
    @"autoInput" : rules,
    @"orderOfAppsRule" : order,
    @"shortcutOfInput" : keys,
    @"craftPositions" : positions,
    @"craftDefault" : fallback ?: @"",
    @"craftNames" : names
  }
                               requiringSecureCoding:YES
                                               error:error];
}
NSDictionary *SIReadArchive(NSData *data, NSError **error) {
  if (!data.length || data.length > 8 * 1024 * 1024)
    return invalid(error);
  NSSet *classes = [NSSet setWithArray:@[
    NSDictionary.class, NSArray.class, NSString.class, NSNumber.class
  ]];
  NSDictionary *root = nil;
  @try {
    root = [NSKeyedUnarchiver unarchivedObjectOfClasses:classes
                                               fromData:data
                                                  error:error];
  } @catch (NSException *exception) {
    return invalid(error);
  }
  if (![root isKindOfClass:NSDictionary.class] ||
      ![root[@"autoInput"] isKindOfClass:NSDictionary.class])
    return invalid(error);
  NSDictionary *input = root[@"autoInput"],
               *keys = root[@"shortcutOfInput"] ?: @{},
               *names = root[@"craftNames"] ?: @{};
  NSArray *positions = root[@"craftPositions"] ?: @[],
          *order = root[@"orderOfAppsRule"] ?: @[];
  if (![keys isKindOfClass:NSDictionary.class] ||
      ![positions isKindOfClass:NSArray.class] ||
      ![names isKindOfClass:NSDictionary.class] ||
      ![order isKindOfClass:NSArray.class])
    return invalid(error);
  NSMutableOrderedSet *ids = [NSMutableOrderedSet orderedSet];
  for (id bid in order)
    if (string(bid) && input[bid])
      [ids addObject:bid];
  [ids addObjectsFromArray:input.allKeys];
  NSMutableArray *apps = [NSMutableArray array],
                 *places = [NSMutableArray array];
  for (id bid in ids) {
    id rule = input[bid];
    if (!string(bid).length || ![rule isKindOfClass:NSDictionary.class] ||
        (rule[@"id"] && !string(rule[@"id"])) ||
        (rule[@"ForceEnglishSymbols"] &&
         ![rule[@"ForceEnglishSymbols"] isKindOfClass:NSNumber.class]))
      return invalid(error);
    NSURL *url =
        [NSWorkspace.sharedWorkspace URLForApplicationWithBundleIdentifier:bid];
    [apps addObject:@{@"id":bid,@"name":SIApplication(url)[@"name"] ?: string(names[bid]) ?: bid,
          @"source":rule[@"id"] ?: @"", @"english":@([rule[@"ForceEnglishSymbols"] boolValue])}];
  }
  for (id p in positions) {
    if (![p isKindOfClass:NSDictionary.class])
      return invalid(error);
    for (NSString *key in @[ @"id", @"app", @"match", @"name", @"source" ])
      if (!string(p[key]))
        return invalid(error);
    [places addObject:p];
  }
  for (id key in keys) {
    id binding = keys[key];
    if (!string(key).length || ![binding isKindOfClass:NSDictionary.class] ||
        !string(binding[@"modifierFlagsString"]) ||
        !string(binding[@"keyCodeString"]).length)
      return invalid(error);
  }
  if (root[@"craftDefault"] && !string(root[@"craftDefault"]))
    return invalid(error);
  return @{
    @"apps" : apps,
    @"positions" : places,
    @"keys" : keys,
    @"fallback" : root[@"craftDefault"] ?: @""
  };
}
