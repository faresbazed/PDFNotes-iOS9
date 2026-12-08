#import <Foundation/Foundation.h>

// UIKit-free search over extracted page text, so limits and messages are testable on the host.

extern const NSUInteger PDFSearchMaxHitsPerPage;   // 5
extern const NSUInteger PDFSearchMaxResults;       // 200

@interface PDFSearchMatch : NSObject {
    NSInteger _pageIndex;
    NSString *_snippet;
    NSRange _matchRange;
}
@property (nonatomic, assign) NSInteger pageIndex;
@property (nonatomic, copy) NSString *snippet;
// Where the matched text sits inside snippet.
@property (nonatomic, assign) NSRange matchRange;
@end

@interface PDFSearchResults : NSObject {
    NSArray *_matches;
    NSInteger _pageCount, _pagesScanned, _pagesWithText, _pagesOverLimit;
    BOOL _stoppedAtResultLimit;
}
@property (nonatomic, copy) NSArray<PDFSearchMatch *> *matches;
@property (nonatomic, assign) NSInteger pageCount;
@property (nonatomic, assign) NSInteger pagesScanned;
// Pages whose content stream yielded any non-whitespace text.
@property (nonatomic, assign) NSInteger pagesWithText;
// Pages with more matches than PDFSearchMaxHitsPerPage; the extra ones are not listed.
@property (nonatomic, assign) NSInteger pagesOverLimit;
// The scan ended early at PDFSearchMaxResults; later pages were not searched.
@property (nonatomic, assign) BOOL stoppedAtResultLimit;
@end

typedef NS_ENUM(NSInteger, PDFSearchOutcome) {
    PDFSearchOutcomeMatches,
    PDFSearchOutcomeNoMatches,
    PDFSearchOutcomeNoTextLayer,
};

// Appends up to maxHits matches found in pageText and returns YES when the page has more than were appended.
BOOL PDFSearchAppendPageMatches(NSString *pageText, NSString *query, NSInteger pageIndex,
                                NSUInteger maxHits, NSMutableArray<PDFSearchMatch *> *matches);
BOOL PDFSearchTextHasContent(NSString *pageText);

PDFSearchOutcome PDFSearchOutcomeForResults(PDFSearchResults *results);
// Short text for the search bar, e.g. "3 / 17" or "0 matches".
NSString *PDFSearchStatusText(PDFSearchResults *results, NSInteger currentIndex);
// Explanation shown above the list; nil when there is nothing to explain.
NSString *PDFSearchNoticeText(PDFSearchResults *results);
