#import "ReleaseUpdates.h"

static NSArray<NSString *> *PDFVersionComponents(id value) {
    if (![value isKindOfClass:[NSString class]]) return nil;
    NSString *version = value;
    if ([version rangeOfString:@"^[vV]?[0-9]+(\\.[0-9]+)*\\z"
                       options:NSRegularExpressionSearch].location == NSNotFound) return nil;
    if ([version hasPrefix:@"v"] || [version hasPrefix:@"V"]) version = [version substringFromIndex:1];
    return [version componentsSeparatedByString:@"."];
}

BOOL PDFCompareReleaseVersions(id candidate, id installed, NSComparisonResult *order) {
    NSArray<NSString *> *latest = PDFVersionComponents(candidate);
    NSArray<NSString *> *current = PDFVersionComponents(installed);
    if (!latest || !current) return NO;

    for (NSUInteger i = 0; i < MAX(latest.count, current.count); i++) {
        NSString *a = i < latest.count ? [latest objectAtIndex:i] : @"0";
        NSString *b = i < current.count ? [current objectAtIndex:i] : @"0";
        NSComparisonResult component = [a compare:b options:NSNumericSearch];
        if (component != NSOrderedSame) {
            *order = component;
            return YES;
        }
    }
    *order = NSOrderedSame;
    return YES;
}

static NSURL *PDFGitHubURL(id value) {
    if (![value isKindOfClass:[NSString class]]) return nil;
    NSURL *url = [NSURL URLWithString:value];
    return [url.scheme.lowercaseString isEqualToString:@"https"] &&
           [url.host.lowercaseString isEqualToString:@"github.com"] ? url : nil;
}

NSURL *PDFReleaseDownloadURL(NSDictionary *release) {
    id assets = [release objectForKey:@"assets"];
    if ([assets isKindOfClass:[NSArray class]]) {
        for (id asset in assets) {
            if (![asset isKindOfClass:[NSDictionary class]]) continue;
            NSURL *url = PDFGitHubURL([asset objectForKey:@"browser_download_url"]);
            if ([url.pathExtension.lowercaseString isEqualToString:@"ipa"]) return url;
        }
    }
    return PDFGitHubURL([release objectForKey:@"html_url"]);
}
