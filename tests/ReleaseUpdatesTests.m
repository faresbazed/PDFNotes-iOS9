#import <Foundation/Foundation.h>
#import "ReleaseUpdates.h"

static int failures;
static void Check(BOOL ok, NSString *message) {
    printf("%s: %s\n", ok ? "PASS" : "FAIL", message.UTF8String);
    if (!ok) failures++;
}

static void CheckVersion(NSString *tag, NSString *installed, NSComparisonResult expected) {
    NSComparisonResult order;
    Check(PDFCompareReleaseVersions(tag, installed, &order) && order == expected,
          [NSString stringWithFormat:@"%@ vs %@", tag, installed]);
}

int main(void) { @autoreleasepool {
    CheckVersion(@"v4.1", @"4.1", NSOrderedSame);
    CheckVersion(@"v4.10", @"4.9.9", NSOrderedDescending);
    CheckVersion(@"v4.1.1", @"4.1", NSOrderedDescending);
    CheckVersion(@"v4.2", @"4.10", NSOrderedAscending);
    CheckVersion(@"V4.1.0", @"4.1", NSOrderedSame);
    NSComparisonResult order;
    for (id tag in @[@"", @"latest", @"v4..1", @"v4.2-beta", [NSNull null], @4]) {
        Check(!PDFCompareReleaseVersions(tag, @"4.1", &order), @"ignore a malformed release tag");
    }
    Check(!PDFCompareReleaseVersions(@"v4.1", nil, &order), @"reject a missing installed version");

    NSString *page = @"https://github.com/faresbazed/PDFNotes-iOS9/releases/tag/v4.2";
    NSString *ipa = @"https://github.com/faresbazed/PDFNotes-iOS9/releases/download/v4.2/PDFNotes.IPA";
    NSArray *assets = @[[NSNull null],
                        @{@"browser_download_url": @"https://example.com/PDFNotes.ipa"},
                        @{@"browser_download_url": @"https://github.com/faresbazed/PDFNotes-iOS9/releases/download/v4.2/notes.txt"},
                        @{@"browser_download_url": ipa}];
    Check([[PDFReleaseDownloadURL(@{@"html_url": page, @"assets": assets}) absoluteString] isEqualToString:ipa],
          @"prefer a GitHub IPA asset");
    Check([[PDFReleaseDownloadURL(@{@"html_url": page, @"assets": @[]}) absoluteString] isEqualToString:page],
          @"fall back to the GitHub release page");
    Check(!PDFReleaseDownloadURL(@{@"html_url": @"http://github.com/"}), @"do not open non-HTTPS links");

    printf("Release updates: %d failures\n", failures);
    return failures ? 1 : 0;
}}
