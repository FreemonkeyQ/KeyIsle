#import <Foundation/Foundation.h>

static NSDictionary *KIAllStrings(void) {
  static NSDictionary *strings;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    strings =
#include "KeyIsleCatalog.inc"
    ;
  });
  return strings;
}
static NSDictionary *KIStrings(NSString *language) {
  return KIAllStrings()[language ?: @"en"] ?: KIAllStrings()[@"en"];
}
static NSString *KIPreferredLanguage(NSArray<NSString *> *preferred) {
  for (NSString *identifier in preferred) {
    NSString *language = [NSLocale componentsFromLocaleIdentifier:identifier][NSLocaleLanguageCode];
    if (language && KIAllStrings()[language])
      return language;
  }
  return @"en";
}
