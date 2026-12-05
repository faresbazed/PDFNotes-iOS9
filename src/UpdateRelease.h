#import <Foundation/Foundation.h>

typedef NS_ENUM(NSInteger, PDFUpdateReleaseStatus) {
    PDFUpdateReleaseInvalid,
    PDFUpdateReleaseCurrent,
    PDFUpdateReleaseMissingIPA,
    PDFUpdateReleaseAvailable,
};

extern NSString *const PDFUpdateReleaseEndpoint;
NSArray<NSString *> *PDFUpdateTrustRootNames(NSString *host);
BOOL PDFUpdateVersionsMatch(NSString *a, NSString *b);
PDFUpdateReleaseStatus PDFParseUpdateRelease(id json, NSString *installedVersion, NSDictionary **update);
