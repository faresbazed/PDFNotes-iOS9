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
        puts("Update release tests passed");
    }
    return 0;
}
