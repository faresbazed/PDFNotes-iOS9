#import <Foundation/Foundation.h>

typedef NS_ENUM(NSInteger, PDFUpdateReleaseStatus) {
    PDFUpdateReleaseInvalid,
    PDFUpdateReleaseCurrent,
    PDFUpdateReleaseMissingIPA,
    PDFUpdateReleaseAvailable,
};

extern NSString *const PDFUpdateReleaseEndpoint;
NSArray<NSString *> *PDFUpdateTrustRootNames(NSString *host);

typedef NS_ENUM(NSInteger, PDFUpdateFailure) {
    PDFUpdateFailureNone,
    // The network dropped, timed out or the server was briefly unavailable: worth trying again.
    PDFUpdateFailureTransient,
    // The server's identity could not be trusted, or the request was stopped for that reason. Never retried.
    PDFUpdateFailureSecurity,
    // Any other error or unexpected HTTP status. Never retried.
    PDFUpdateFailurePermanent,
};

// httpStatus is ignored when error is set; pass 0 when there was no HTTP response.
PDFUpdateFailure PDFClassifyUpdateFailure(NSError *error, NSInteger httpStatus);
extern const NSUInteger PDFUpdateMaxAttempts; // 3, counting the first try
// Seconds to wait before the next try after failedAttempts tries, or 0 when no tries are left.
NSTimeInterval PDFUpdateRetryDelay(NSUInteger failedAttempts);
BOOL PDFUpdateVersionsMatch(NSString *a, NSString *b);
PDFUpdateReleaseStatus PDFParseUpdateRelease(id json, NSString *installedVersion, NSDictionary **update);
