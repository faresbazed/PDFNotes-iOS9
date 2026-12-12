#import "Models.h"

static NSString *documents;
static NSCondition *gate;
static BOOL entered, releaseWriter, encodedOnMain;
static int failures;

@interface TempStore : AnnotationStore
@property NSUInteger snapshots;
@end
@interface AnnotationStore (TestAutosave)
- (NSOperation *)newWrite;
- (void)autosave;
@end
@implementation TempStore
+ (NSString *)documentsDirectory { return documents; }
- (NSOperation *)newWrite {
    self.snapshots++;
    return [super newWrite];
}
@end

@interface PausingStroke : Stroke
@end
@implementation PausingStroke
- (NSDictionary *)toDictionary {
    [gate lock];
    entered = YES;
    encodedOnMain |= NSThread.isMainThread;
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:4];
    while (!releaseWriter && !NSThread.isMainThread && [gate waitUntilDate:deadline]) {}
    [gate unlock];
    return [super toDictionary];
}
@end

// The app's Foundation reads binary plists everywhere; GNUstep's dictionaryWithContentsOfFile: does not.
static NSDictionary *ReadPlist(NSString *path) {
    NSData *data = [NSData dataWithContentsOfFile:path];
    return data ? [NSPropertyListSerialization propertyListWithData:data options:0 format:NULL error:NULL] : nil;
}

static void Check(BOOL ok, const char *name) {
    printf("%s %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok) failures++;
}

static Stroke *MakeStroke(Class type, int points) {
    Stroke *s = [[type alloc] init];
    for (int i = 0; i < points; i++) [s addNormalizedPoint:CGPointMake(i % 80 / 80., i % 100 / 100.)];
    return s;
}

static void TestExportSnapshot(void) {
    TempStore *store = [[TempStore alloc] initWithPDFPath:[documents stringByAppendingPathComponent:@"Export.pdf"]];
    [store addStroke:MakeStroke(Stroke.class, 4) onPage:0];
    Stroke *committed = [store strokesForPage:0].firstObject;
    TextNote *note = [TextNote new];
    note.text = @"Original";
    [store saveNote:note onPage:0];
    PDFAnnotationSnapshot *snapshot = [store exportSnapshot];
    [store clearPage:0];
    note.text = @"Edited";
    [store saveNote:note onPage:0];
    Check([snapshot strokesForPage:0].count == 1 && [snapshot strokesForPage:0].firstObject == committed &&
          [[snapshot notesForPage:0].firstObject.text isEqualToString:@"Original"] &&
          [snapshot notesForPage:0].firstObject != [store notesForPage:0].firstObject &&
          ![snapshot strokesForPage:1].count && ![snapshot notesForPage:1].count,
          "export snapshots preserve point-in-time membership without copying committed stroke geometry");
}

static void TestMalformedSidecar(void) {
    NSString *pdf = [documents stringByAppendingPathComponent:@"Malformed.pdf"];
    NSString *path = [TempStore annotationFilePathForPDFPath:pdf];
    NSDictionary *goodPoint = @{@"x": @"0.25", @"y": @0.5};
    NSDictionary *goodStroke = @{@"pts": @[@[@{}, @0.5], goodPoint], @"w": @{}};
    NSDictionary *badStroke = @{@"pts": @[@{@"x": @{}, @"y": @0.5}]};
    NSDictionary *sidecar = @{
        @"v": @2, @"lastPage": @{}, @"bookmarks": @[@{}, @"3", @1, @"invalid"],
        @"pages": @{@"2": @[badStroke, goodStroke], @"invalid": @[goodStroke]},
        @"notes": @{@"2": @[@{@"text": @"Keep", @"x": @{}, @"y": @0.5, @"size": @[]}], @"invalid": @[@{}]},
    };
    if (![sidecar writeToFile:path atomically:YES]) abort();
    TempStore *store = [[TempStore alloc] initWithPDFPath:pdf];
    Stroke *stroke = [store strokesForPage:2].firstObject;
    TextNote *note = [store notesForPage:2].firstObject;
    Check(store.lastPageIndex == 0 && [TempStore savedLastPageForPDFPath:pdf] == 0 &&
          store.bookmarkedPages.count == 2 && [store isPageBookmarked:1] && [store isPageBookmarked:3] &&
          [store strokesForPage:2].count == 1 && stroke.points.count == 1 &&
          ![store strokesForPage:0].count && ![store notesForPage:0].count &&
          [note.text isEqualToString:@"Keep"] && note.normalizedPosition.y == 0.5 && note.fontSize == 14,
          "mixed sidecar preserves valid marks and ignores malformed scalars, points and page keys");

    NSArray *legacy = @[@{@"p": @{}, @"pts": @[goodPoint]}, @{@"page": @"4", @"pts": @[goodPoint]}];
    if (![legacy writeToFile:path atomically:YES]) abort();
    store = [[TempStore alloc] initWithPDFPath:pdf];
    Check(![store strokesForPage:0].count && [store strokesForPage:4].count == 1,
          "legacy tagged strokes skip malformed pages without dropping valid strokes");
}

static void WaitForProtectedSaves(void) {
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:3];
    while ([UIApplication sharedApplication].testTaskCount && deadline.timeIntervalSinceNow > 0)
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    Check(![UIApplication sharedApplication].testTaskCount, "each background assertion ends after its write");
}

static void TestConcurrentEdits(void) {
    NSString *pdf = [documents stringByAppendingPathComponent:@"Ink.pdf"];
    TempStore *store = [[TempStore alloc] initWithPDFPath:pdf];
    NSString *path = [TempStore annotationFilePathForPDFPath:pdf];
    [store addStroke:MakeStroke(PausingStroke.class, 4) onPage:1];
    TextNote *note = [TextNote new];
    note.normalizedPosition = CGPointMake(0.25, 0.5);
    [store saveNote:note onPage:1];
    [store toggleBookmarkForPage:1];
    store.lastPageIndex = 1;

    // Let the real debounce run, but hold the worker inside stroke serialization.
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:3];
    BOOL started = NO;
    while (!started && deadline.timeIntervalSinceNow > 0) {
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
        [gate lock]; started = entered; [gate unlock];
    }
    Check(started && !encodedOnMain, "debounce runs point serialization off the calling thread");
    [store moveNoteWithID:note.identifier toNormalizedPosition:CGPointMake(0.75, 0.5) onPage:1 recordUndo:YES];
    [store toggleBookmarkForPage:1];
    [store addStroke:MakeStroke(Stroke.class, 3) onPage:1];
    store.lastPageIndex = 2;
    [store autosave];
    Check(store.snapshots == 1, "edits during a slow write do not queue additional snapshots");

    [gate lock]; releaseWriter = YES; [gate broadcast]; [gate unlock];
    // No main run loop here: inspect the first completed snapshot before the next debounce.
    deadline = [NSDate dateWithTimeIntervalSinceNow:3];
    while (![[NSFileManager defaultManager] fileExistsAtPath:path] && deadline.timeIntervalSinceNow > 0)
        [NSThread sleepForTimeInterval:0.005];
    NSDictionary *saved = ReadPlist(path);
    Check([saved[@"pages"][@"1"] count] == 1 && [saved[@"notes"][@"1"][0][@"x"] doubleValue] == 0.25 &&
          [saved[@"bookmarks"] isEqual:@[@1]] && [saved[@"lastPage"] integerValue] == 1,
          "in-flight snapshot retains its own strokes, note position, bookmarks and page");

    [[NSNotificationCenter defaultCenter] postNotificationName:UIApplicationDidEnterBackgroundNotification object:nil];
    WaitForProtectedSaves();
    TempStore *reopened = [[TempStore alloc] initWithPDFPath:pdf];
    Check([reopened strokesForPage:1].count == 2 && [reopened notesForPage:1][0].normalizedPosition.x == 0.75 &&
          ![reopened isPageBookmarked:1] && reopened.lastPageIndex == 2, "background save persists newer edits before suspension");
    [store clearPage:1];
    [[NSNotificationCenter defaultCenter] postNotificationName:UIApplicationWillResignActiveNotification object:nil];
    WaitForProtectedSaves();
    Check(![[NSFileManager defaultManager] fileExistsAtPath:path], "clear plus lifecycle flush removes the old sidecar");
}

static void TestWarmResume(void) {
    UIApplication *app = [UIApplication sharedApplication];
    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    NSString *pdf = [documents stringByAppendingPathComponent:@"Resume.pdf"];
    TempStore *store = [[TempStore alloc] initWithPDFPath:pdf];
    [gate lock]; entered = NO; releaseWriter = NO; encodedOnMain = NO; [gate unlock];
    [store addStroke:MakeStroke(PausingStroke.class, 5) onPage:2];
    [nc postNotificationName:UIApplicationWillResignActiveNotification object:nil];
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:1];
    BOOL started = NO;
    while (!started && deadline.timeIntervalSinceNow > 0) {
        [gate lock]; started = entered; [gate unlock];
        if (!started) [NSThread sleepForTimeInterval:0.001];
    }
    Check(started && !encodedOnMain && app.testTaskCount == 1,
          "resign returns with the writer held off the main thread under one assertion");
    [nc postNotificationName:UIApplicationDidEnterBackgroundNotification object:nil];
    Check(store.snapshots == 1 && app.testTaskCount == 1, "Home does not duplicate the protected resign snapshot");
    [nc postNotificationName:UIApplicationDidBecomeActiveNotification object:nil];
    [store addStroke:MakeStroke(Stroke.class, 4) onPage:2];
    [nc postNotificationName:UIApplicationDidEnterBackgroundNotification object:nil];
    Check(store.snapshots == 2 && app.testTaskCount == 2,
          "foreground editing and the next background callback return while the first write is blocked");
    [gate lock]; releaseWriter = YES; [gate broadcast]; [gate unlock];
    WaitForProtectedSaves();
    Check([[[[TempStore alloc] initWithPDFPath:pdf] strokesForPage:2] count] == 2,
          "relaunch after both protected writes restores the newest edits");

    [gate lock]; releaseWriter = NO; [gate unlock];
    [store addStroke:MakeStroke(Stroke.class, 3) onPage:2];
    [nc postNotificationName:UIApplicationWillResignActiveNotification object:nil];
    [app testExpireTasks];
    Check(app.testTaskCount == 0, "expiration ends the assertion without waiting for the held writer");
    [gate lock]; releaseWriter = YES; [gate broadcast]; [gate unlock];
    [nc postNotificationName:UIApplicationWillTerminateNotification object:nil];
    Check([[[[TempStore alloc] initWithPDFPath:pdf] strokesForPage:2] count] == 3,
          "termination drains the outstanding save after expiration");

    app.testDenyTasks = YES;
    [store addStroke:MakeStroke(Stroke.class, 3) onPage:2];
    [nc postNotificationName:UIApplicationDidEnterBackgroundNotification object:nil];
    app.testDenyTasks = NO;
    Check(app.testTaskCount == 0 && [[[[TempStore alloc] initWithPDFPath:pdf] strokesForPage:2] count] == 4,
          "denied background time falls back to durable synchronous saving");
}
static void TestRetry(void) {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *pdf = [documents stringByAppendingPathComponent:@"Retry.pdf"];
    TempStore *store = [[TempStore alloc] initWithPDFPath:pdf];
    NSString *path = [TempStore annotationFilePathForPDFPath:pdf];
    // A directory in place of the file reliably rejects the atomic write, even as root.
    if (![fm createDirectoryAtPath:path withIntermediateDirectories:NO attributes:nil error:NULL]) abort();
    [store addStroke:MakeStroke(Stroke.class, 3) onPage:0];
    [store autosave];
    Check(![store flushSynchronously], "failed autosave and close flush are not treated as saved");
    [fm removeItemAtPath:path error:NULL];
    Check([store flushSynchronously] && [[[[TempStore alloc] initWithPDFPath:pdf] strokesForPage:0] count] == 1,
          "retry persists previously failed edits without requiring another edit");
}

static NSUInteger saveStateChanges;
@interface SaveStateObserver : NSObject
@end
@implementation SaveStateObserver
- (void)changed:(NSNotification *)note { saveStateChanges++; }
@end

static void SpinUntil(BOOL (^done)(void), NSTimeInterval limit) {
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:limit];
    while (!done() && [deadline timeIntervalSinceNow] > 0) {
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
    }
}

static void TestSaveFailureFeedback(void) {
    Check(PDFAnnotationSaveRetryDelay(0) == 0 && PDFAnnotationSaveRetryDelay(1) == 2 && PDFAnnotationSaveRetryDelay(2) == 4 &&
          PDFAnnotationSaveRetryDelay(4) == 16 && PDFAnnotationSaveRetryDelay(5) == 30 && PDFAnnotationSaveRetryDelay(500) == 30,
          "save retries back off 2, 4, 8, 16 s and then stay at 30 s");

    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *pdf = [documents stringByAppendingPathComponent:@"Feedback.pdf"];
    TempStore *store = [[TempStore alloc] initWithPDFPath:pdf];
    NSString *path = [TempStore annotationFilePathForPDFPath:pdf];
    SaveStateObserver *observer = [[SaveStateObserver alloc] init];
    [[NSNotificationCenter defaultCenter] addObserver:observer selector:@selector(changed:)
                                                 name:PDFAnnotationSaveStateDidChangeNotification object:store];
    saveStateChanges = 0;
    Check(!store.saveFailing && !store.lastSaveError, "a new store is not failing");

    [store addStroke:MakeStroke(Stroke.class, 3) onPage:0];
    [store autosave];
    [store flushSynchronously];
    Check(!store.saveFailing && saveStateChanges == 0, "successful saves post no state change");

    if (![fm removeItemAtPath:path error:NULL] ||
        ![fm createDirectoryAtPath:path withIntermediateDirectories:NO attributes:nil error:NULL]) abort();
    [store addStroke:MakeStroke(Stroke.class, 3) onPage:0];
    [store autosave];
    SpinUntil(^BOOL{ return store.saveFailing; }, 4);
    Check(store.saveFailing && store.lastSaveError && saveStateChanges == 1,
          "a failed background save is reported once, with its error, without another edit");
    Check([store strokesForPage:0].count == 2, "the unsaved edits stay in memory");

    NSUInteger before = store.snapshots;
    SpinUntil(^BOOL{ return store.snapshots > before; }, 4);
    Check(store.snapshots == before + 1 && store.saveFailing && saveStateChanges == 1,
          "the store retries by itself after the first backoff and does not report the same failure twice");

    [fm removeItemAtPath:path error:NULL];
    SpinUntil(^BOOL{ return !store.saveFailing; }, 8);
    Check(!store.saveFailing && !store.lastSaveError && saveStateChanges == 2 &&
          [[[[TempStore alloc] initWithPDFPath:pdf] strokesForPage:0] count] == 2,
          "once the disk accepts writes the retry saves everything and clears the failure");

    if (![fm removeItemAtPath:path error:NULL] ||
        ![fm createDirectoryAtPath:path withIntermediateDirectories:NO attributes:nil error:NULL]) abort();
    [store addStroke:MakeStroke(Stroke.class, 3) onPage:0];
    Check(![store flushSynchronously] && store.saveFailing && store.lastSaveError && saveStateChanges == 3,
          "a failed explicit flush is reported too");
    before = store.snapshots;
    SpinUntil(^BOOL{ return store.snapshots > before; }, 1.5);
    Check(store.snapshots == before, "an explicit flush stops the store's own retries");
    [store markDirty];
    [fm removeItemAtPath:path error:NULL];
    SpinUntil(^BOOL{ return !store.saveFailing; }, 4);
    Check(!store.saveFailing && saveStateChanges == 4 &&
          [[[[TempStore alloc] initWithPDFPath:pdf] strokesForPage:0] count] == 3,
          "marking the store dirty after a failed flush restarts the retries, which then save and clear the failure");
    [[NSNotificationCenter defaultCenter] removeObserver:observer];
}

static void Benchmark(void) {
    NSString *pdf = [documents stringByAppendingPathComponent:@"Bench.pdf"];
    TempStore *store = [[TempStore alloc] initWithPDFPath:pdf];
    for (int i = 0; i < 300; i++) {
        @autoreleasepool { [store addStroke:MakeStroke(Stroke.class, 100) onPage:i / 30]; }
    }
    NSTimeInterval start = [NSDate timeIntervalSinceReferenceDate];
    [store autosave];
    printf("Main-thread autosave callback (300 strokes, 30,000 points): %.2f ms\n",
           ([NSDate timeIntervalSinceReferenceDate] - start) * 1000);
    BOOL ok = [store flushSynchronously];
    NSDictionary *root = ReadPlist([TempStore annotationFilePathForPDFPath:pdf]);
    Check(ok && [root[@"pages"] count] == 10 && [root[@"pages"][@"9"][29][@"pts"] count] == 100,
          "explicit flush drains the outstanding write before returning");
}

static void TestClearAllAnnotations(void) {
    NSString *pdf = [documents stringByAppendingPathComponent:@"Clear All.pdf"];
    NSData *original = [@"unchanged PDF bytes" dataUsingEncoding:NSUTF8StringEncoding];
    if (![original writeToFile:pdf atomically:YES]) abort();
    TempStore *store = [[TempStore alloc] initWithPDFPath:pdf];
    [store clearAllAnnotations];
    Check(!store.canUndo, "clear on an empty document adds no edit");
    Stroke *marker = MakeStroke(Stroke.class, 2);
    marker.kind = StrokeKindMarker;
    for (NSInteger i = 0; i < 60; ++i) [store addStroke:marker onPage:i];
    TextNote *note = [TextNote new];
    note.text = @"margin";
    [store saveNote:note onPage:60];
    [store toggleBookmarkForPage:3];
    store.lastPageIndex = 57;
    [store clearAllAnnotations];
    [store clearAllAnnotations];
    Check(!store.hasAnnotations && store.annotatedPages.count == 0 && [store flushSynchronously],
          "document clear includes offscreen ink and note-only pages");
    TempStore *reopened = [[TempStore alloc] initWithPDFPath:pdf];
    Check(!reopened.hasAnnotations && reopened.lastPageIndex == 57 && [reopened isPageBookmarked:3] &&
          [[NSData dataWithContentsOfFile:pdf] isEqual:original], "clear survives reopening without changing PDF, bookmarks or progress");
    Check([store undoReturningPage] == PDFEditAllPages && store.annotatedPageCount == 61 &&
          [store strokesForPage:59].firstObject.kind == StrokeKindMarker &&
          [[store notesForPage:60].firstObject.text isEqual:@"margin"], "one Undo restores more pages than the history limit");
    Check([store redoReturningPage] == PDFEditAllPages && !store.hasAnnotations, "one Redo clears every page again");
    [store addStroke:MakeStroke(Stroke.class, 3) onPage:10];
    Check([store undoReturningPage] == 10 && !store.hasAnnotations && [store undoReturningPage] == PDFEditAllPages &&
          store.annotatedPageCount == 61, "edits after a clear do not overwrite the saved document state");
}

static void TestOverlongSidecar(void) {
    NSString *part = [@"p" stringByPaddingToLength:130 withString:@"p" startingAtIndex:0];
    NSString *dir = [documents stringByAppendingPathComponent:part];
    NSString *pdf = [dir stringByAppendingPathComponent:[part stringByAppendingPathExtension:@"pdf"]];
    NSFileManager *fm = [NSFileManager defaultManager];
    if (![fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL] ||
        ![fm createFileAtPath:pdf contents:nil attributes:nil]) abort();
    TempStore *store = [[TempStore alloc] initWithPDFPath:pdf];
    [store addStroke:MakeStroke(Stroke.class, 2) onPage:0];
    Check([store flushSynchronously] && [[[[TempStore alloc] initWithPDFPath:pdf] strokesForPage:0] count] == 1,
          "an overlong key saves and reopens through a bounded sidecar");
    [store undoReturningPage];
    Check([store flushSynchronously] && ![fm fileExistsAtPath:[TempStore annotationFilePathForPDFPath:pdf]],
          "undoing every edit removes the empty bounded sidecar");

    NSDictionary *legacy = @{@"lastPage": @5, @"pages": @{@"0": @[[MakeStroke(Stroke.class, 2) toDictionary]]}};
    NSString *legacyPath = [[documents stringByAppendingPathComponent:@"Annotations"]
                            stringByAppendingPathComponent:[pdf.lastPathComponent stringByAppendingPathExtension:@"plist"]];
    if (![legacy writeToFile:legacyPath atomically:YES]) abort();
    NSString *key = [@"lastPage." stringByAppendingString:[TempStore annotationKeyForPDFPath:pdf]];
    [[NSUserDefaults standardUserDefaults] setInteger:8 forKey:key];
    TempStore *legacyStore = [[TempStore alloc] initWithPDFPath:pdf];
    Check([legacyStore strokesForPage:0].count == 1, "overlong primary loads the original legacy file");
    Check(legacyStore.lastPageIndex == 8 && [TempStore savedLastPageForPDFPath:pdf] == 8,
          "stale legacy ink cannot replace newer reading progress");
    [legacyStore clearPage:0];
    Check([legacyStore flushSynchronously] && [[[[TempStore alloc] initWithPDFPath:pdf] strokesForPage:0] count] == 0 &&
          [fm fileExistsAtPath:legacyPath], "bounded empty primary masks legacy ink across reopen");

    NSString *shortPDF = [dir stringByAppendingPathComponent:@"Short.pdf"];
    NSString *shortLegacy = [[legacyPath stringByDeletingLastPathComponent] stringByAppendingPathComponent:@"Short.pdf.plist"];
    if (![fm createFileAtPath:shortPDF contents:nil attributes:nil] || ![legacy writeToFile:shortLegacy atomically:YES]) abort();
    NSString *shortKey = [@"lastPage." stringByAppendingString:[TempStore annotationKeyForPDFPath:shortPDF]];
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:shortKey];
    TempStore *shortStore = [[TempStore alloc] initWithPDFPath:shortPDF];
    Check([shortStore strokesForPage:0].count == 1, "short primary also falls back to legacy ink");
    [shortStore clearPage:0];
    Check([shortStore flushSynchronously] && [[[[TempStore alloc] initWithPDFPath:shortPDF] strokesForPage:0] count] == 0 &&
          [fm fileExistsAtPath:shortLegacy], "clearing survives reopen without deleting a legacy file");
    Check([[TempStore alloc] initWithPDFPath:shortPDF].lastPageIndex == 5,
          "clearing without scrolling preserves the page inherited from a legacy file");
    shortStore.lastPageIndex = 9;
    Check([[TempStore alloc] initWithPDFPath:shortPDF].lastPageIndex == 9,
          "empty legacy override does not mask later reading progress");

    NSString *medium = [[@"m" stringByPaddingToLength:100 withString:@"m" startingAtIndex:0] stringByAppendingPathExtension:@"pdf"];
    NSString *priorPDF = [dir stringByAppendingPathComponent:medium];
    NSString *priorKey = [TempStore annotationKeyForPDFPath:priorPDF];
    NSString *priorPath = [[legacyPath stringByDeletingLastPathComponent] stringByAppendingPathComponent:[priorKey stringByAppendingPathExtension:@"plist"]];
    if (![fm createFileAtPath:priorPDF contents:nil attributes:nil] || ![legacy writeToFile:priorPath atomically:YES]) abort();
    TempStore *priorStore = [[TempStore alloc] initWithPDFPath:priorPDF];
    Check([priorStore strokesForPage:0].count == 1 && [TempStore savedLastPageForPDFPath:priorPDF] == 5,
          "older long-key sidecar ink and reading position can be read before migration");
    [priorStore addStroke:MakeStroke(Stroke.class, 2) onPage:0];
    Check([priorStore flushSynchronously], "older long-key sidecar can save to its bounded name");
    [priorStore clearPage:0];
    Check([priorStore flushSynchronously] && [[[[TempStore alloc] initWithPDFPath:priorPDF] strokesForPage:0] count] == 0,
          "clearing the bounded file does not resurrect the older long-key sidecar");
}

int main(void) { @autoreleasepool {
    documents = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    gate = [NSCondition new];
    TestExportSnapshot();
    TestMalformedSidecar();
    TestConcurrentEdits();
    TestWarmResume();
    TestRetry();
    TestSaveFailureFeedback();
    TestClearAllAnnotations();
    TestOverlongSidecar();
    Benchmark();
    [[NSFileManager defaultManager] removeItemAtPath:documents error:NULL];
    return failures ? 1 : 0;
}}
