// Run the reader's open method with controllable dispatch and a real annotation store.
#import "Models.h"
#include <assert.h>
#include <math.h>

static NSString *documents;
static BOOL openedPDF, loadedInk, published;
static NSInteger checkedSizes, trimPreparations, builtPages;
static void (^prepare)(void), (^publish)(void);
typedef int dispatch_queue_t, dispatch_once_t;
#define DISPATCH_QUEUE_SERIAL 0
static int dispatch_queue_create(const char *label, int attr) { return 1; }
static int dispatch_get_main_queue(void) { return 2; }
static void dispatch_once(int *once, void (^job)(void)) { if (!(*once)++) job(); }
static void dispatch_async(int queue, void (^job)(void)) {
    if (queue == 1) { assert(NSThread.isMainThread); prepare = job; }
    else { assert(queue == 2 && !NSThread.isMainThread); publish = job; }
}

@interface ProbeStore : AnnotationStore
@end
@implementation ProbeStore
+ (NSString *)documentsDirectory { return documents; }
- (instancetype)initWithPDFPath:(NSString *)path {
    self = [super initWithPDFPath:path];
    if (self) loadedInk = !NSThread.isMainThread;
    return self;
}
@end

@interface PDFCancelToken : NSObject
@property (atomic, getter=isCancelled) BOOL cancelled;
- (void)cancel;
@end
@implementation PDFCancelToken
- (void)cancel { self.cancelled = YES; }
@end

static PDFCancelToken *cancelOnFirstSize;

@interface PDFDoc : NSObject
@property (readonly) NSInteger pageCount;
@property BOOL hasCachedTrims;
- (instancetype)initWithPath:(NSString *)path;
+ (int)renderQueue;
@end
@implementation PDFDoc
+ (int)renderQueue { return 1; }
- (instancetype)initWithPath:(NSString *)path {
    self = [super init];
    if (self) {
        openedPDF = !NSThread.isMainThread;
        _pageCount = 4;
    }
    return self;
}
- (CGSize)pageSizeAtIndex:(NSInteger)index {
    assert(!NSThread.isMainThread);
    checkedSizes++;
    [cancelOnFirstSize cancel];
    return CGSizeMake(0, 0);
}
- (void)prepareTrimsWithCancelToken:(PDFCancelToken *)token progress:(void (^)(float))progress {
    assert(!NSThread.isMainThread);
    trimPreparations++;
}
#include "page-size-preparation.inc"
@end

@interface TestView : NSObject
@property BOOL hidden;
@property float progress;
@property (copy) NSString *text;
- (void)startAnimating;
- (void)stopAnimating;
@end
@implementation TestView
- (void)startAnimating {}
- (void)stopAnimating {}
@end

@interface TestReader : NSObject {
@public
    NSString *_pdfPath;
    TestView *_loadingOverlay, *_loadingLabel, *_spinner;
    TestView *_progressBar, *_overlayActionBtn;
    PDFCancelToken *_openToken, *_preparationToken;
    BOOL _autoTrim, _isClosing;
    PDFDoc *_doc;
    AnnotationStore *_store;
}
- (void)startOpeningDocument;
- (void)documentDidOpen;
- (void)beginPreparingDocument;
- (void)finishBuildingDocument;
@end
@implementation TestReader
#define AnnotationStore ProbeStore
#include "reader-open.inc"
#undef AnnotationStore
#include "reader-preparation.inc"
- (void)documentDidOpen { assert(NSThread.isMainThread); published = YES; }
- (void)finishBuildingDocument { assert(NSThread.isMainThread); builtPages++; }
@end

static void RunPreparation(void) {
    NSOperationQueue *queue = [NSOperationQueue new];
    assert(prepare);
    [queue addOperationWithBlock:prepare];
    [queue waitUntilAllOperationsAreFinished];
    prepare = nil;
}

int main(void) { @autoreleasepool {
    documents = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    TestReader *reader = [TestReader new];
    reader->_pdfPath = [documents stringByAppendingPathComponent:@"Reopen.pdf"];
    ProbeStore *seed = [[ProbeStore alloc] initWithPDFPath:reader->_pdfPath];
    Stroke *ink = [Stroke new];
    [ink addNormalizedPoint:CGPointMake(0.5, 0.5)];
    [seed addStroke:ink onPage:0];
    assert([seed flushSynchronously]);

    [reader startOpeningDocument];
    assert(!reader->_store && !openedPDF && !loadedInk && !published);
    reader->_openToken.cancelled = YES;
    RunPreparation();
    assert(!openedPDF && !publish);
    [reader startOpeningDocument];
    RunPreparation();
    assert(openedPDF && loadedInk && publish && !published);
    reader->_openToken.cancelled = YES;
    publish(); publish = nil;
    assert(!reader->_store && !published);
    [reader startOpeningDocument];
    RunPreparation();
    publish(); publish = nil;
    assert(published && reader->_doc && !reader->_openToken && [reader->_store strokesForPage:0].count == 1);
    puts("PASS: cold open returns before PDF/ink reads; Back suppresses queued and unpublished opens; reopened ink is installed on main");

    for (int mode = 0; mode < 3; mode++) {
        reader->_autoTrim = mode != 0;
        reader->_doc.hasCachedTrims = mode == 1;
        checkedSizes = 0;
        [reader beginPreparingDocument];
        assert(checkedSizes == 0 && builtPages == mode);
        RunPreparation();
        assert(checkedSizes == reader->_doc.pageCount && builtPages == mode && publish);
        publish(); publish = nil;
        assert(builtPages == mode + 1 && !reader->_preparationToken);
    }
    assert(trimPreparations == 1);

    reader->_autoTrim = NO;
    checkedSizes = 0;
    [reader beginPreparingDocument];
    cancelOnFirstSize = reader->_preparationToken;
    RunPreparation();
    cancelOnFirstSize = nil;
    assert(checkedSizes == 1 && !publish && builtPages == 3);

    [reader beginPreparingDocument];
    RunPreparation();
    [reader->_preparationToken cancel];
    publish(); publish = nil;
    assert(builtPages == 3);
    puts("PASS: cached, disabled and uncached trim prepare page sizes off main; cancellation stops scanning or suppresses publication");
    [[NSFileManager defaultManager] removeItemAtPath:documents error:NULL];
    return 0;
}}
