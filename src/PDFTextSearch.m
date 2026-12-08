#import "PDFTextSearch.h"

const NSUInteger PDFSearchMaxHitsPerPage = 5;
const NSUInteger PDFSearchMaxResults = 200;

@implementation PDFSearchMatch
@synthesize pageIndex = _pageIndex, snippet = _snippet, matchRange = _matchRange;
@end

@implementation PDFSearchResults
@synthesize matches = _matches, pageCount = _pageCount, pagesScanned = _pagesScanned;
@synthesize pagesWithText = _pagesWithText, pagesOverLimit = _pagesOverLimit;
@synthesize stoppedAtResultLimit = _stoppedAtResultLimit;
@end

BOOL PDFSearchTextHasContent(NSString *pageText) {
    if (pageText.length == 0) return NO;
    NSCharacterSet *visible = [[NSCharacterSet whitespaceAndNewlineCharacterSet] invertedSet];
    return [pageText rangeOfCharacterFromSet:visible].location != NSNotFound;
}

// Collapses each whitespace run to one space without trimming the ends.
static NSString *CollapseWhitespace(NSString *text) {
    NSCharacterSet *space = [NSCharacterSet whitespaceAndNewlineCharacterSet];
    NSMutableString *out = [NSMutableString stringWithCapacity:text.length];
    BOOL pendingSpace = NO;
    for (NSUInteger i = 0; i < text.length; i++) {
        unichar c = [text characterAtIndex:i];
        if ([space characterIsMember:c]) {
            pendingSpace = YES;
            continue;
        }
        if (pendingSpace) [out appendString:@" "];
        pendingSpace = NO;
        [out appendFormat:@"%C", c];
    }
    if (pendingSpace) [out appendString:@" "];
    return out;
}

static PDFSearchMatch *MakeMatch(NSString *pageText, NSRange found, NSInteger pageIndex) {
    NSUInteger length = pageText.length;
    NSUInteger start = found.location > 32 ? found.location - 32 : 0;
    NSUInteger end = MIN(length, NSMaxRange(found) + 48);
    // Never cut through a surrogate pair or a combining sequence.
    NSRange whole = [pageText rangeOfComposedCharacterSequencesForRange:NSMakeRange(start, end - start)];
    start = whole.location;
    end = NSMaxRange(whole);

    NSCharacterSet *space = [NSCharacterSet whitespaceAndNewlineCharacterSet];
    NSString *before = CollapseWhitespace([pageText substringWithRange:NSMakeRange(start, found.location - start)]);
    NSString *hit = CollapseWhitespace([pageText substringWithRange:found]);
    NSString *after = CollapseWhitespace([pageText substringWithRange:NSMakeRange(NSMaxRange(found), end - NSMaxRange(found))]);
    while (before.length > 0 && [space characterIsMember:[before characterAtIndex:0]]) before = [before substringFromIndex:1];
    while (after.length > 0 && [space characterIsMember:[after characterAtIndex:after.length - 1]]) {
        after = [after substringToIndex:after.length - 1];
    }
    if (start > 0) before = [@"…" stringByAppendingString:before];
    if (end < length) after = [after stringByAppendingString:@"…"];

    PDFSearchMatch *m = [[PDFSearchMatch alloc] init];
    m.pageIndex = pageIndex;
    m.snippet = [NSString stringWithFormat:@"%@%@%@", before, hit, after];
    m.matchRange = NSMakeRange(before.length, hit.length);
    return m;
}

BOOL PDFSearchAppendPageMatches(NSString *pageText, NSString *query, NSInteger pageIndex,
                                NSUInteger maxHits, NSMutableArray<PDFSearchMatch *> *matches) {
    if (pageText.length == 0 || query.length == 0) return NO;
    NSRange searchRange = NSMakeRange(0, pageText.length);
    NSUInteger hits = 0;
    while (searchRange.location < pageText.length) {
        NSRange found = [pageText rangeOfString:query
                                        options:(NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch)
                                          range:searchRange];
        if (found.location == NSNotFound) break;
        if (hits >= maxHits) return YES;
        [matches addObject:MakeMatch(pageText, found, pageIndex)];
        hits++;
        searchRange.location = found.location + MAX((NSUInteger)1, found.length);
        searchRange.length = pageText.length - searchRange.location;
    }
    return NO;
}

PDFSearchOutcome PDFSearchOutcomeForResults(PDFSearchResults *results) {
    if (results.matches.count > 0) return PDFSearchOutcomeMatches;
    if (results.pagesScanned > 0 && results.pagesWithText == 0) return PDFSearchOutcomeNoTextLayer;
    return PDFSearchOutcomeNoMatches;
}

NSString *PDFSearchStatusText(PDFSearchResults *results, NSInteger currentIndex) {
    NSUInteger count = results.matches.count;
    if (count == 0) {
        return PDFSearchOutcomeForResults(results) == PDFSearchOutcomeNoTextLayer ? @"No text" : @"0 matches";
    }
    NSString *more = (results.pagesOverLimit > 0 || results.stoppedAtResultLimit) ? @"+" : @"";
    if (currentIndex < 0 || (NSUInteger)currentIndex >= count) {
        return [NSString stringWithFormat:@"%lu%@", (unsigned long)count, more];
    }
    return [NSString stringWithFormat:@"%ld / %lu%@", (long)(currentIndex + 1), (unsigned long)count, more];
}

static NSString *PageCountText(NSInteger n) {
    return n == 1 ? @"1 page" : [NSString stringWithFormat:@"%ld pages", (long)n];
}

NSString *PDFSearchNoticeText(PDFSearchResults *results) {
    NSInteger textless = results.pagesScanned - results.pagesWithText;
    switch (PDFSearchOutcomeForResults(results)) {
        case PDFSearchOutcomeNoTextLayer:
            return @"This PDF has no searchable text. It is probably scanned pages or images, "
                   @"and PDF Notes cannot read text from images. Use Pages or bookmarks to find your place.";
        case PDFSearchOutcomeNoMatches:
            if (textless > 0) {
                return [NSString stringWithFormat:@"No matches. %@ of %ld have no searchable text "
                        @"(scanned or image-only), so a match there cannot be found.",
                        PageCountText(textless), (long)results.pagesScanned];
            }
            return @"No matches. Check the spelling or try a shorter word.";
        case PDFSearchOutcomeMatches:
            break;
    }
    NSMutableArray *parts = [NSMutableArray array];
    if (results.stoppedAtResultLimit) {
        [parts addObject:[NSString stringWithFormat:@"Showing the first %lu matches. The search stopped at page %ld of %ld; "
                          @"use a longer phrase to narrow it.",
                          (unsigned long)results.matches.count, (long)results.pagesScanned, (long)results.pageCount]];
    }
    if (results.pagesOverLimit > 0) {
        [parts addObject:[NSString stringWithFormat:@"Only the first %lu matches on a page are listed; %@ %@ more.",
                          (unsigned long)PDFSearchMaxHitsPerPage, PageCountText(results.pagesOverLimit),
                          results.pagesOverLimit == 1 ? @"has" : @"have"]];
    }
    if (textless > 0) {
        [parts addObject:[NSString stringWithFormat:@"%@ %@ no searchable text and could not be searched.",
                          PageCountText(textless), textless == 1 ? @"has" : @"have"]];
    }
    return parts.count > 0 ? [parts componentsJoinedByString:@" "] : nil;
}
