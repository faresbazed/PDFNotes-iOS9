#import "PDFTextSearch.h"

static int failures;
static void Check(BOOL ok, const char *message) {
    printf("%s %s\n", ok ? "PASS" : "FAIL", message);
    if (!ok) failures++;
}

static PDFSearchResults *Results(NSArray *matches, NSInteger pages, NSInteger scanned, NSInteger withText,
                                 NSInteger overLimit, BOOL stopped) {
    PDFSearchResults *r = [[PDFSearchResults alloc] init];
    r.matches = matches;
    r.pageCount = pages;
    r.pagesScanned = scanned;
    r.pagesWithText = withText;
    r.pagesOverLimit = overLimit;
    r.stoppedAtResultLimit = stopped;
    return r;
}

static BOOL MatchIsHighlighted(PDFSearchMatch *m, NSString *expected) {
    return NSMaxRange(m.matchRange) <= m.snippet.length &&
        [[m.snippet substringWithRange:m.matchRange] isEqualToString:expected];
}

int main(void) { @autoreleasepool {
    // Queries here match exactly: case and accent folding is Foundation's own, and GNUstep's
    // rangeOfString: finds nothing when both folding options are combined and folding is needed.
    NSMutableArray *matches = [NSMutableArray array];
    BOOL more = PDFSearchAppendPageMatches(@"The quick brown fox", @"quick", 3, 5, matches);
    PDFSearchMatch *m = matches.count == 1 ? [matches objectAtIndex:0] : nil;
    Check(!more && m.pageIndex == 3 && [m.snippet isEqualToString:@"The quick brown fox"] && MatchIsHighlighted(m, @"quick"),
          "a match keeps its page, an untruncated snippet and the range of the matched text");

    [matches removeAllObjects];
    PDFSearchAppendPageMatches(@"Un café  noir\n\nle matin", @"café  noir", 0, 5, matches);
    m = matches.count == 1 ? [matches objectAtIndex:0] : nil;
    Check([m.snippet isEqualToString:@"Un café noir le matin"] && MatchIsHighlighted(m, @"café noir"),
          "whitespace runs collapse inside and around the match without shifting the highlight");

    NSMutableString *longText = [NSMutableString string];
    for (int i = 0; i < 20; i++) [longText appendString:@"alpha beta gamma delta "];
    [longText appendString:@"NEEDLE"];
    for (int i = 0; i < 20; i++) [longText appendString:@" epsilon zeta eta theta"];
    [matches removeAllObjects];
    PDFSearchAppendPageMatches(longText, @"NEEDLE", 0, 5, matches);
    m = matches.count == 1 ? [matches objectAtIndex:0] : nil;
    Check([m.snippet hasPrefix:@"…"] && [m.snippet hasSuffix:@"…"] && m.snippet.length <= 32 + 6 + 48 + 2 &&
          MatchIsHighlighted(m, @"NEEDLE"), "long pages give a bounded snippet with ellipses on both cut sides");

    [matches removeAllObjects];
    more = PDFSearchAppendPageMatches(@"a a a a a", @"a", 0, 5, matches);
    Check(!more && matches.count == 5, "exactly five matches on a page are all listed without a limit notice");
    [matches removeAllObjects];
    more = PDFSearchAppendPageMatches(@"a a a a a a", @"a", 0, 5, matches);
    Check(more && matches.count == 5, "a sixth match on a page is reported as over the limit, not silently dropped");

    [matches removeAllObjects];
    more = PDFSearchAppendPageMatches(@"aaaa", @"aa", 0, 5, matches);
    Check(!more && matches.count == 2, "overlapping text is counted as separate, non-overlapping matches");

    NSString *emoji = [NSString stringWithFormat:@"%@x%@", @"\U0001F600", @"\U0001F600"];
    NSMutableString *edge = [NSMutableString string];
    for (int i = 0; i < 20; i++) [edge appendString:emoji];
    [edge appendString:@"hit"];
    for (int i = 0; i < 30; i++) [edge appendString:emoji];
    [matches removeAllObjects];
    PDFSearchAppendPageMatches(edge, @"hit", 0, 5, matches);
    m = matches.count == 1 ? [matches objectAtIndex:0] : nil;
    BOOL wholePairs = m != nil;
    for (NSUInteger i = 0; i < m.snippet.length; i++) {
        unichar c = [m.snippet characterAtIndex:i];
        if (c >= 0xD800 && c <= 0xDBFF) {
            if (i + 1 >= m.snippet.length || [m.snippet characterAtIndex:i + 1] < 0xDC00) wholePairs = NO;
            i++;
        } else if (c >= 0xDC00 && c <= 0xDFFF) {
            wholePairs = NO;
        }
    }
    Check(wholePairs && MatchIsHighlighted(m, @"hit"), "snippet edges never split a surrogate pair");

    [matches removeAllObjects];
    Check(!PDFSearchAppendPageMatches(@"", @"a", 0, 5, matches) && !PDFSearchAppendPageMatches(@"abc", @"", 0, 5, matches) &&
          !PDFSearchAppendPageMatches(nil, @"a", 0, 5, matches) && matches.count == 0,
          "empty text or an empty query finds nothing");
    Check(!PDFSearchTextHasContent(@"") && !PDFSearchTextHasContent(@" \n\t ") && !PDFSearchTextHasContent(nil) &&
          PDFSearchTextHasContent(@" x "), "whitespace-only pages do not count as having text");

    PDFSearchMatch *one = [[PDFSearchMatch alloc] init];
    NSArray *three = [NSArray arrayWithObjects:one, one, one, nil];

    PDFSearchResults *scanned = Results([NSArray array], 12, 12, 0, 0, NO);
    Check(PDFSearchOutcomeForResults(scanned) == PDFSearchOutcomeNoTextLayer &&
          [PDFSearchStatusText(scanned, -1) isEqualToString:@"No text"] &&
          [PDFSearchNoticeText(scanned) rangeOfString:@"no searchable text"].location != NSNotFound,
          "a PDF without any text layer says so instead of reporting zero matches");

    PDFSearchResults *none = Results([NSArray array], 12, 12, 12, 0, NO);
    Check(PDFSearchOutcomeForResults(none) == PDFSearchOutcomeNoMatches &&
          [PDFSearchStatusText(none, -1) isEqualToString:@"0 matches"] &&
          [PDFSearchNoticeText(none) rangeOfString:@"searchable text"].location == NSNotFound,
          "no matches in a text PDF does not blame the text layer");

    PDFSearchResults *mixed = Results([NSArray array], 12, 12, 9, 0, NO);
    Check(PDFSearchOutcomeForResults(mixed) == PDFSearchOutcomeNoMatches &&
          [PDFSearchNoticeText(mixed) rangeOfString:@"3 pages of 12"].location != NSNotFound,
          "no matches in a partly scanned PDF names how many pages could not be searched");

    PDFSearchResults *plain = Results(three, 12, 12, 12, 0, NO);
    Check(PDFSearchNoticeText(plain) == nil && [PDFSearchStatusText(plain, 1) isEqualToString:@"2 / 3"] &&
          [PDFSearchStatusText(plain, -1) isEqualToString:@"3"] && [PDFSearchStatusText(plain, 9) isEqualToString:@"3"],
          "complete results need no notice and show position / total");

    PDFSearchResults *limited = Results(three, 12, 12, 12, 2, NO);
    NSString *notice = PDFSearchNoticeText(limited);
    Check([notice rangeOfString:@"first 5 matches on a page"].location != NSNotFound &&
          [notice rangeOfString:@"2 pages have more"].location != NSNotFound &&
          [PDFSearchStatusText(limited, 0) isEqualToString:@"1 / 3+"],
          "the per-page limit is stated with the number of affected pages and a + on the total");
    Check([PDFSearchNoticeText(Results(three, 12, 12, 12, 1, NO)) rangeOfString:@"1 page has more"].location != NSNotFound,
          "one affected page reads in the singular");

    PDFSearchResults *stopped = Results(three, 300, 41, 41, 0, YES);
    notice = PDFSearchNoticeText(stopped);
    Check([notice rangeOfString:@"first 3 matches"].location != NSNotFound &&
          [notice rangeOfString:@"page 41 of 300"].location != NSNotFound &&
          [PDFSearchStatusText(stopped, 0) isEqualToString:@"1 / 3+"],
          "an early stop at the result limit says where the search stopped");

    PDFSearchResults *partial = Results(three, 12, 12, 11, 0, NO);
    Check([PDFSearchNoticeText(partial) rangeOfString:@"1 page has no searchable text"].location != NSNotFound,
          "matches in a partly scanned PDF still flag the unsearchable pages");

    PDFSearchResults *empty = Results([NSArray array], 0, 0, 0, 0, NO);
    Check(PDFSearchOutcomeForResults(empty) == PDFSearchOutcomeNoMatches, "nothing scanned is not a missing text layer");
    Check(PDFSearchMaxHitsPerPage == 5 && PDFSearchMaxResults >= PDFSearchMaxHitsPerPage, "limits are the documented ones");

    if (failures) return 1;
    printf("Text search tests passed\n");
    return 0;
} }
