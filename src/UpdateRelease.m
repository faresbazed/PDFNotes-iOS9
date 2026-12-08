#import "UpdateRelease.h"

NSString *const PDFUpdateReleaseEndpoint = @"https://api.github.com/repos/faresbazed/PDFNotes-iOS9/releases/latest";

NSArray<NSString *> *PDFUpdateTrustRootNames(NSString *host) {
    host = [host lowercaseString];
    if ([host isEqualToString:@"api.github.com"] || [host isEqualToString:@"github.com"]) {
        return @[@"Sectigo-Root-E46", @"Sectigo-Root-R46"];
    }
    if ([host isEqualToString:@"release-assets.githubusercontent.com"]) return @[@"ISRG-Root-X1"];
    return @[];
}

const NSUInteger PDFUpdateMaxAttempts = 3;

PDFUpdateFailure PDFClassifyUpdateFailure(NSError *error, NSInteger httpStatus) {
    if (error) {
        if (![error.domain isEqualToString:NSURLErrorDomain]) return PDFUpdateFailurePermanent;
        switch (error.code) {
            case NSURLErrorTimedOut:
            case NSURLErrorCannotFindHost:
            case NSURLErrorCannotConnectToHost:
            case NSURLErrorNetworkConnectionLost:
            case NSURLErrorDNSLookupFailed:
            case NSURLErrorNotConnectedToInternet:
                return PDFUpdateFailureTransient;
            // A rejected trust challenge cancels the request.
            case NSURLErrorCancelled:
            case NSURLErrorSecureConnectionFailed:
            case NSURLErrorServerCertificateHasBadDate:
            case NSURLErrorServerCertificateUntrusted:
            case NSURLErrorServerCertificateHasUnknownRoot:
            case NSURLErrorServerCertificateNotYetValid:
            case NSURLErrorClientCertificateRejected:
            case -1206: // NSURLErrorClientCertificateRequired, which GNUstep does not declare
                return PDFUpdateFailureSecurity;
            default:
                return PDFUpdateFailurePermanent;
        }
    }
    switch (httpStatus) {
        case 200: return PDFUpdateFailureNone;
        case 408: case 500: case 502: case 503: case 504: return PDFUpdateFailureTransient;
        default: return PDFUpdateFailurePermanent;
    }
}

NSTimeInterval PDFUpdateRetryDelay(NSUInteger failedAttempts) {
    if (failedAttempts < 1 || failedAttempts >= PDFUpdateMaxAttempts) return 0;
    return 2.0 * (NSTimeInterval)(1u << (failedAttempts - 1));
}

static NSArray *VersionParts(id version) {
    if (![version isKindOfClass:[NSString class]] || [version length] > 64) return nil;
    if ([version hasPrefix:@"v"] || [version hasPrefix:@"V"]) version = [version substringFromIndex:1];
    NSArray *parts = [version componentsSeparatedByString:@"."];
    NSCharacterSet *nonDigits = [[NSCharacterSet characterSetWithCharactersInString:@"0123456789"] invertedSet];
    NSMutableArray *normalized = [NSMutableArray arrayWithCapacity:parts.count];
    for (NSString *part in parts) {
        if (!part.length || [part rangeOfCharacterFromSet:nonDigits].location != NSNotFound) return nil;
        NSUInteger start = 0;
        while (start + 1 < part.length && [part characterAtIndex:start] == '0') start++;
        [normalized addObject:[part substringFromIndex:start]];
    }
    return normalized;
}

static NSComparisonResult CompareVersions(NSArray *a, NSArray *b) {
    for (NSUInteger i = 0; i < MAX(a.count, b.count); i++) {
        NSString *left = i < a.count ? [a objectAtIndex:i] : @"0";
        NSString *right = i < b.count ? [b objectAtIndex:i] : @"0";
        if (left.length != right.length) return left.length < right.length ? NSOrderedAscending : NSOrderedDescending;
        NSComparisonResult order = [left compare:right options:NSLiteralSearch];
        if (order != NSOrderedSame) return order;
    }
    return NSOrderedSame;
}

BOOL PDFUpdateVersionsMatch(NSString *a, NSString *b) {
    NSArray *left = VersionParts(a);
    NSArray *right = VersionParts(b);
    return left && right && CompareVersions(left, right) == NSOrderedSame;
}

PDFUpdateReleaseStatus PDFParseUpdateRelease(id json, NSString *installedVersion, NSDictionary **update) {
    if (update) *update = nil;
    if (![json isKindOfClass:[NSDictionary class]]) return PDFUpdateReleaseInvalid;
    id tag = [json objectForKey:@"tag_name"];
    NSArray *latest = VersionParts(tag);
    NSArray *installed = VersionParts(installedVersion);
    if (!latest || !installed) return PDFUpdateReleaseInvalid;
    if (CompareVersions(latest, installed) != NSOrderedDescending) return PDFUpdateReleaseCurrent;
    id assets = [json objectForKey:@"assets"];
    if (![assets isKindOfClass:[NSArray class]]) return PDFUpdateReleaseInvalid;
    NSString *trustedURL = [NSString stringWithFormat:@"https://github.com/faresbazed/PDFNotes-iOS9/releases/download/%@/PDFNotes.ipa", tag];
    for (id asset in assets) {
        if (![asset isKindOfClass:[NSDictionary class]] || ![[asset objectForKey:@"name"] isEqual:@"PDFNotes.ipa"]) continue;
        id url = [asset objectForKey:@"browser_download_url"];
        id digest = [asset objectForKey:@"digest"];
        id size = [asset objectForKey:@"size"];
        NSCharacterSet *nonHex = [[NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdef"] invertedSet];
        if (![trustedURL isEqual:url] || ![digest isKindOfClass:[NSString class]] || [digest length] != 71 ||
            ![digest hasPrefix:@"sha256:"] || [[digest substringFromIndex:7] rangeOfCharacterFromSet:nonHex].location != NSNotFound ||
            ![size isKindOfClass:[NSNumber class]] || [size doubleValue] < 1 || [size doubleValue] > 32 * 1024 * 1024 ||
            [size doubleValue] != [size unsignedIntegerValue]) return PDFUpdateReleaseInvalid;
        if (update) *update = @{@"url": [NSURL URLWithString:trustedURL], @"version": tag,
                                @"sha256": [digest substringFromIndex:7], @"size": size};
        return PDFUpdateReleaseAvailable;
    }
    return PDFUpdateReleaseMissingIPA;
}
