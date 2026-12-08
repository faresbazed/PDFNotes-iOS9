#import <Foundation/Foundation.h>
#import "UpdateRelease.h"
#include <stdio.h>
#include <stdlib.h>

static void Require(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "FAIL: %s\n", message);
        exit(1);
    }
}

static NSError *URLError(NSInteger code) {
    return [NSError errorWithDomain:NSURLErrorDomain code:code userInfo:nil];
}

int main(void) {
    @autoreleasepool {
        NSArray *sectigoRoots = @[@"Sectigo-Root-E46", @"Sectigo-Root-R46"];
        Require([PDFUpdateTrustRootNames(@"api.github.com") isEqual:sectigoRoots], "API uses Sectigo roots");
        Require([PDFUpdateTrustRootNames(@"GitHub.com") isEqual:sectigoRoots], "release origin uses Sectigo roots");
        Require([PDFUpdateTrustRootNames(@"release-assets.githubusercontent.com") isEqual:@[@"ISRG-Root-X1"]],
                "asset host uses the ISRG root");
        Require(PDFUpdateTrustRootNames(@"github.com.example.org").count == 0 &&
                PDFUpdateTrustRootNames(@"objects.githubusercontent.com").count == 0 &&
                PDFUpdateTrustRootNames(nil).count == 0, "never extend trust outside the exact release hosts");
        NSString *digest = @"244bb7e9e6ff5e519b21ae4e74870fa3a994863e2e51eaeacaea9eb05f76f8fd";
        NSString *url = @"https://github.com/faresbazed/PDFNotes-iOS9/releases/download/v4.10/PDFNotes.ipa";
        NSDictionary *asset = @{@"name": @"PDFNotes.ipa", @"browser_download_url": url,
                                @"size": @216020, @"digest": [@"sha256:" stringByAppendingString:digest]};
        NSDictionary *release = @{@"tag_name": @"v4.10", @"assets": @[@{@"name": @"README.md"}, asset]};
        NSDictionary *update = nil;
        Require(PDFParseUpdateRelease(release, @"4.9.2", &update) == PDFUpdateReleaseAvailable, "compare components numerically");
        Require([[[update objectForKey:@"url"] absoluteString] isEqual:url] &&
                [[update objectForKey:@"sha256"] isEqual:digest] &&
                [[update objectForKey:@"size"] isEqual:@216020] &&
                [[update objectForKey:@"version"] isEqual:@"v4.10"], "select the official IPA and its verification metadata");
        Require(PDFParseUpdateRelease(release, @"4.10.0", &update) == PDFUpdateReleaseCurrent && !update,
                "equivalent versions do not reinstall");
        Require(PDFParseUpdateRelease(release, @"5.0", NULL) == PDFUpdateReleaseCurrent, "never downgrade");
        Require(PDFUpdateVersionsMatch(@"v4.10", @"04.010.0"), "normalize version components");
        Require(!PDFUpdateVersionsMatch(@"4.10-beta", @"4.10"), "reject non-numeric bundle versions");
        Require(PDFParseUpdateRelease(@{@"tag_name": @"v4.10-beta"}, @"4.9", NULL) == PDFUpdateReleaseInvalid,
                "reject malformed tags");
        Require(PDFParseUpdateRelease(@{@"tag_name": @"v4.10", @"assets": @[]}, @"4.9", NULL) == PDFUpdateReleaseMissingIPA,
                "report a newer release without an IPA");
        Require(PDFParseUpdateRelease(@[], @"4.9", NULL) == PDFUpdateReleaseInvalid, "reject malformed JSON");
        NSMutableDictionary *badAsset = [asset mutableCopy];
        NSDictionary *badRelease = @{@"tag_name": @"v4.10", @"assets": @[badAsset]};
        [badAsset setObject:@"https://example.org/PDFNotes.ipa" forKey:@"browser_download_url"];
        Require(PDFParseUpdateRelease(badRelease, @"4.9", NULL) == PDFUpdateReleaseInvalid, "reject a different download origin");
        [badAsset setObject:url forKey:@"browser_download_url"];
        [badAsset removeObjectForKey:@"digest"];
        Require(PDFParseUpdateRelease(badRelease, @"4.9", NULL) == PDFUpdateReleaseInvalid, "require SHA-256 metadata");
        [badAsset setObject:[asset objectForKey:@"digest"] forKey:@"digest"];
        [badAsset setObject:@4294967296LL forKey:@"size"];
        Require(PDFParseUpdateRelease(badRelease, @"4.9", NULL) == PDFUpdateReleaseInvalid, "reject oversized IPA metadata");

        for (NSNumber *code in @[@(NSURLErrorTimedOut), @(NSURLErrorCannotFindHost), @(NSURLErrorCannotConnectToHost),
                                 @(NSURLErrorNetworkConnectionLost), @(NSURLErrorDNSLookupFailed), @(NSURLErrorNotConnectedToInternet)]) {
            Require(PDFClassifyUpdateFailure(URLError(code.integerValue), 0) == PDFUpdateFailureTransient,
                    "network drops and timeouts are transient");
        }
        for (NSNumber *code in @[@(NSURLErrorCancelled), @(NSURLErrorSecureConnectionFailed), @(NSURLErrorServerCertificateHasBadDate),
                                 @(NSURLErrorServerCertificateUntrusted), @(NSURLErrorServerCertificateHasUnknownRoot),
                                 @(NSURLErrorServerCertificateNotYetValid), @(NSURLErrorClientCertificateRejected),
                                 @(-1206)]) {
            Require(PDFClassifyUpdateFailure(URLError(code.integerValue), 503) == PDFUpdateFailureSecurity,
                    "trust failures are never transient, whatever the status");
        }
        Require(PDFClassifyUpdateFailure(URLError(NSURLErrorBadServerResponse), 0) == PDFUpdateFailurePermanent &&
                PDFClassifyUpdateFailure(URLError(NSURLErrorCannotWriteToFile), 0) == PDFUpdateFailurePermanent &&
                PDFClassifyUpdateFailure([NSError errorWithDomain:NSCocoaErrorDomain code:NSURLErrorTimedOut userInfo:nil], 0) ==
                    PDFUpdateFailurePermanent, "other errors, and look-alike codes from other domains, are permanent");
        Require(PDFClassifyUpdateFailure(nil, 200) == PDFUpdateFailureNone, "HTTP 200 without an error is not a failure");
        for (NSNumber *status in @[@408, @500, @502, @503, @504]) {
            Require(PDFClassifyUpdateFailure(nil, status.integerValue) == PDFUpdateFailureTransient,
                    "temporary server statuses are transient");
        }
        for (NSNumber *status in @[@0, @204, @301, @401, @403, @404, @429, @501]) {
            Require(PDFClassifyUpdateFailure(nil, status.integerValue) == PDFUpdateFailurePermanent,
                    "other statuses are permanent");
        }
        Require(PDFUpdateMaxAttempts == 3 && PDFUpdateRetryDelay(0) == 0 && PDFUpdateRetryDelay(1) == 2 &&
                PDFUpdateRetryDelay(2) == 4 && PDFUpdateRetryDelay(3) == 0 && PDFUpdateRetryDelay(1000) == 0,
                "retries back off 2 s then 4 s and stop after the third try");
        puts("Update release tests passed");
    }
    return 0;
}
