#import "LibraryListing.h"
#import "LibraryFavorites.h"
#import "AnnotationFiles.h"
#include <sys/stat.h>
#include <unistd.h>

static int failures;
static void Check(BOOL ok, const char *message) {
    printf("%s %s\n", ok ? "PASS" : "FAIL", message);
    if (!ok) failures++;
}

static void Seed(NSString *docs) {
    NSFileManager *fm = [NSFileManager defaultManager];
    for (NSString *rel in @[@"Course/Week", @"Course/.hidden", @"Inbox", @"Annotations"]) {
        [fm createDirectoryAtPath:[docs stringByAppendingPathComponent:rel] withIntermediateDirectories:YES attributes:nil error:NULL];
    }
    for (NSString *rel in @[@"Course/Week/Notes.PDF", @"Course/.hidden/Hidden.pdf", @"Inbox/Import.pdf", @"Course/NotPDF.txt"]) {
        [fm createFileAtPath:[docs stringByAppendingPathComponent:rel] contents:nil attributes:nil];
    }
    NSString *template = [docs stringByAppendingPathComponent:@".fixture.plist"];
    NSString *payload = [@"12345678 " stringByPaddingToLength:512*1024 withString:@"12345678 " startingAtIndex:0];
    [@{@"pages": @{@"0": @[payload]}, @"lastPage": @7} writeToFile:template atomically:YES];
    for (int i = 0; i < 400; i++) {
        NSString *name = [NSString stringWithFormat:@"Course/Lecture-%03d.pdf", i];
        NSString *path = [docs stringByAppendingPathComponent:name];
        [fm createFileAtPath:path contents:nil attributes:nil];
        if (i == 0) Check(truncate(path.fileSystemRepresentation, 512LL * 1024 * 1024) == 0, "large sparse PDF fixture");
        NSString *key = [PDFAnnotationKey(path, docs) stringByAppendingPathExtension:@"plist"];
        NSString *ann = [[docs stringByAppendingPathComponent:@"Annotations"] stringByAppendingPathComponent:key];
        if (link(template.fileSystemRepresentation, ann.fileSystemRepresentation) != 0) failures++;
    }
}

@interface CancelEarly : NSOperation { int _checks; }
@end
@implementation CancelEarly
- (BOOL)isCancelled { return ++_checks >= 12; }
@end

static void CheckStates(void) {
    PDFLibraryScope folder = PDFLibraryScopeForSearch(YES, NO, NO);
    PDFLibraryScope recursive = PDFLibraryScopeForSearch(YES, NO, YES);
    PDFLibraryScope favorites = PDFLibraryScopeForSearch(YES, YES, YES);
    Check(folder != recursive && recursive != favorites && favorites != folder,
          "root browsing, recursive search and Favorites have different scan scopes");
    Check(PDFLibraryScopeForSearch(NO, NO, YES) == folder &&
          PDFLibraryScopeForSearch(YES, YES, NO) == favorites,
          "typing in a nested folder or Favorites preserves the scan scope");
    Check(PDFLibraryStateForResults(YES, PDFLibraryScanComplete, folder, NO, 0) == PDFLibraryStateLoading &&
          PDFLibraryStateForResults(YES, PDFLibraryScanComplete, folder, NO, 1) == PDFLibraryStateRefreshing,
          "a pending scan distinguishes initial loading from refreshing visible results");
    Check(PDFLibraryStateForResults(NO, PDFLibraryScanComplete, folder, NO, 0) == PDFLibraryStateEmpty &&
          PDFLibraryStateForResults(NO, PDFLibraryScanComplete, favorites, NO, 0) == PDFLibraryStateNoFavorites &&
          PDFLibraryStateForResults(NO, PDFLibraryScanComplete, recursive, YES, 0) == PDFLibraryStateNoMatches &&
          PDFLibraryStateForResults(NO, PDFLibraryScanComplete, folder, NO, 1) == PDFLibraryStateContent,
          "a complete scan distinguishes empty folder, no favorites, no matches and content");
    Check(PDFLibraryStateForResults(NO, PDFLibraryScanPartial, recursive, YES, 0) == PDFLibraryStatePartial &&
          PDFLibraryStateForResults(NO, PDFLibraryScanPartial, recursive, YES, 1) == PDFLibraryStatePartial &&
          PDFLibraryStateForResults(NO, PDFLibraryScanFailed, folder, NO, 1) == PDFLibraryStateUnavailable &&
          PDFLibraryStateForResults(NO, PDFLibraryScanFailed, folder, NO, 0) == PDFLibraryStateUnavailable,
          "scan warning and failure supersede empty states even with retained rows");
}

static void CheckScanFailures(NSString *docs, NSString *folder, NSString *available) {
    NSString *missing = [docs stringByAppendingPathComponent:@"Missing"];
    PDFLibraryScanStatus status;
    Check(PDFScanLibrary(missing, docs, NO, nil, nil, &status).count == 0 && status == PDFLibraryScanFailed,
          "a missing folder is not a successful empty scan");
    Check(PDFScanLibrary(available, docs, NO, nil, nil, &status).count == 0 && status == PDFLibraryScanFailed,
          "a path that is no longer a folder fails to scan");
    NSSet *deletedFavorite = [NSSet setWithObject:[docs stringByAppendingPathComponent:@"Deleted.pdf"]];
    Check(PDFScanLibrary(docs, docs, NO, deletedFavorite, nil, &status).count == 0 && status == PDFLibraryScanComplete,
          "a deleted favorite does not turn the Favorites view into a scan error");
    Check(PDFScanLibrary(missing, missing, NO, [NSSet set], nil, &status).count == 0 && status == PDFLibraryScanFailed,
          "Favorites reports an unavailable library root");

    NSString *restricted = [folder stringByAppendingPathComponent:@"Restricted"];
    NSFileManager *fm = [NSFileManager defaultManager];
    Check([fm createDirectoryAtPath:restricted withIntermediateDirectories:NO attributes:nil error:NULL],
          "create empty folder fixture");
    Check(PDFScanLibrary(restricted, docs, NO, nil, nil, &status).count == 0 && status == PDFLibraryScanComplete,
          "an accessible empty folder succeeds");
    if (geteuid() != 0) {
        NSString *blocked = [restricted stringByAppendingPathComponent:@"Starred.pdf"];
        Check([fm createFileAtPath:blocked contents:nil attributes:nil], "create starred PDF in restricted folder fixture");
        NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
        PDFSetLibraryFavorite(blocked, YES, docs, defaults);
        PDFSetLibraryFavorite(available, YES, docs, defaults);
        Check(chmod(restricted.fileSystemRepresentation, 0000) == 0, "deny access to nested folder fixture");
        NSSet *favorites = PDFLibraryFavoritePaths(docs, defaults);
        Check([favorites containsObject:blocked], "inaccessible saved favorite reaches the Favorites scan");
        NSArray *starred = PDFScanLibrary(docs, docs, NO, favorites, nil, &status);
        Check(status == PDFLibraryScanPartial && [[starred valueForKey:@"fullPath"] isEqual:@[available]],
              "Favorites reports a partial scan and keeps accessible stars when a starred PDF is inaccessible");
        NSArray *direct = PDFScanLibrary(folder, docs, NO, nil, nil, &status);
        Check(direct.count > 0 && status == PDFLibraryScanComplete, "shallow scan does not open nested folders");
        NSArray *partial = PDFScanLibrary(folder, docs, YES, nil, nil, &status);
        Check(status == PDFLibraryScanPartial && [[partial valueForKey:@"fullPath"] containsObject:available],
              "recursive scan reports an unreadable nested folder and keeps accessible PDFs");
        Check(PDFScanLibrary(restricted, docs, NO, nil, nil, &status).count == 0 && status == PDFLibraryScanFailed,
              "opening an unreadable folder directly reports failure");
        Check(chmod(restricted.fileSystemRepresentation, 0700) == 0, "restore access for retry");
        starred = PDFScanLibrary(docs, docs, NO, favorites, nil, &status);
        Check(status == PDFLibraryScanComplete && [[starred valueForKey:@"fullPath"] containsObject:blocked],
              "Favorites retry recovers the inaccessible star");
        PDFSetLibraryFavorite(blocked, NO, docs, defaults);
        PDFSetLibraryFavorite(available, NO, docs, defaults);
        PDFScanLibrary(folder, docs, YES, nil, nil, &status);
        Check(status == PDFLibraryScanComplete, "retry succeeds after folder access is restored");
    }
    Check([fm removeItemAtPath:restricted error:NULL], "remove restricted folder fixture");
}

static void CheckRetainedSort(void) {
    PDFLibraryItem *small = [[PDFLibraryItem alloc] init];
    PDFLibraryItem *large = [[PDFLibraryItem alloc] init];
    small.fileSize = 1;
    large.fileSize = 2;
    NSArray *previous = @[small, large];
    NSMutableArray *fresh = [NSMutableArray array];
    NSMutableArray *retained = PDFLibraryItemsForSorting(fresh, previous, PDFLibraryScanFailed);
    [retained sortUsingDescriptors:@[[NSSortDescriptor sortDescriptorWithKey:@"fileSize" ascending:NO]]];
    Check([retained isEqual:@[large, small]] && previous.firstObject == small,
          "a failed scan supplies retained rows for re-sorting without mutating the successful snapshot");
    Check(PDFLibraryItemsForSorting(fresh, nil, PDFLibraryScanFailed) == fresh &&
          PDFLibraryItemsForSorting(fresh, previous, PDFLibraryScanPartial) == fresh &&
          PDFLibraryItemsForSorting(fresh, previous, PDFLibraryScanComplete) == fresh,
          "first failures, partial scans and complete scans use the current scan rows");
}

int main(int argc, const char *argv[]) { @autoreleasepool {
    if (argc != 3) return 2;
    NSString *docs = [[NSString stringWithUTF8String:argv[1]] stringByResolvingSymlinksInPath];
    NSString *mode = [NSString stringWithUTF8String:argv[2]];
    if ([mode isEqual:@"seed"]) {
        Seed(docs);
        return failures != 0;
    }
    NSString *folder = [docs stringByAppendingPathComponent:@"Course"];
    NSArray *items = PDFScanLibrary(folder, docs, NO, nil, nil, NULL);
    Check(items.count == 401, "crowded folder lists PDFs and immediate folders only");
    for (PDFLibraryItem *item in items) {
        if (item.detailsLoaded || item.relativeFolder.length) failures++;
        if ([item.name isEqual:@"Lecture-000"]) Check(item.fileSize == 512ULL * 1024 * 1024, "large PDF size without loading its contents");
    }
    if ([mode isEqual:@"scan"]) return failures != 0;
    items = PDFScanLibrary(docs, docs, YES, nil, nil, NULL);
    Check(items.count == 403, "recursive search excludes hidden and reserved trees");
    NSString *nested = [folder stringByAppendingPathComponent:@"Week/Notes.PDF"];
    items = PDFScanLibrary(docs, docs, NO, [NSSet setWithObject:nested], nil, NULL);
    PDFLibraryItem *favorite = items.firstObject;
    Check(items.count == 1 && [favorite.fullPath isEqual:nested] && [favorite.relativeFolder isEqual:@"Course/Week"], "favorites retain the relative folder");
    PDFLibraryScanStatus cancelledStatus;
    NSArray *partial = PDFScanLibrary(folder, docs, YES, nil, [[CancelEarly alloc] init], &cancelledStatus);
    Check(partial.count < 12, "superseded scan stops during enumeration");
    Check(cancelledStatus == PDFLibraryScanCancelled, "cancelled traversal is not a partial or failed scan");
    NSOperation *cancelled = [[NSOperation alloc] init];
    [cancelled cancel];
    Check(PDFScanLibrary(folder, docs, NO, nil, cancelled, NULL).count == 0, "cancelled scan does not start listing");

    NSString *pdf = [folder stringByAppendingPathComponent:@"Lecture-000.pdf"];
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSString *pref = [@"lastPage." stringByAppendingString:PDFAnnotationKey(pdf, docs)];
    [defaults removeObjectForKey:pref];
    NSInteger page = -1;
    Check(PDFReadLibraryAnnotationSummary(pdf, docs, defaults, &page) && page == 7, "visible row gets badge and sidecar page");
    [defaults setInteger:0 forKey:pref];
    Check(PDFReadLibraryAnnotationSummary(pdf, docs, defaults, &page) && page == 0, "live page preference overrides sidecar");
    [defaults removeObjectForKey:pref];
    Check(!PDFReadLibraryAnnotationSummary(nested, docs, defaults, &page) && page == 0, "missing sidecar yields no badge");
    NSString *linkedFolder = [docs stringByAppendingPathComponent:@"Week alias.pdf"];
    Check(symlink("Course/Week", linkedFolder.fileSystemRepresentation) == 0, "linked folder fixture");
    for (NSString *target in @[@"Annotations", @"Course/.hidden", @"..", @"nonexistent"]) {
        NSString *name = [@"alias-" stringByAppendingFormat:@"%@.pdf", target.lastPathComponent];
        Check(symlink(target.fileSystemRepresentation, [docs stringByAppendingPathComponent:name].fileSystemRepresentation) == 0, "unavailable or non-library link fixture");
    }
    BOOL foundFolder = NO;
    PDFLibraryScanStatus status;
    for (PDFLibraryItem *item in PDFScanLibrary(docs, docs, NO, nil, nil, &status)) {
        if ([item.fullPath isEqual:linkedFolder]) foundFolder = item.isDirectory && [item.name isEqual:@"Week alias.pdf"];
    }
    Check(foundFolder, "link to a folder appears as a navigable folder even with a PDF suffix");
    Check(status == PDFLibraryScanComplete, "hidden, reserved and dangling links do not count as scan errors");
    items = PDFScanLibrary(linkedFolder, docs, NO, nil, nil, NULL);
    PDFLibraryItem *throughLink = items.firstObject;
    Check(items.count == 1 && [throughLink.fullPath isEqual:nested], "children of a linked folder keep their document identity");
    Check(PDFScanLibrary(docs, docs, YES, nil, nil, NULL).count == 404, "recursive search lists the folder link without following it twice");
    [defaults setObject:@[@"Week alias.pdf/Notes.PDF", @"Course/Week/Notes.PDF"] forKey:@"library.favoritePDFPaths"];
    Check([PDFLibraryFavoritePaths(docs, defaults) isEqual:[NSSet setWithObject:nested]], "legacy alias and original stars identify one favorite");
    NSString *newPath = [throughLink.fullPath.stringByDeletingLastPathComponent stringByAppendingPathComponent:@"Renamed.pdf"];
    Check([[NSFileManager defaultManager] moveItemAtPath:throughLink.fullPath toPath:newPath error:NULL], "rename through the linked folder row");
    PDFRelocateLibraryFavorites(throughLink.fullPath, newPath, NO, docs, defaults);
    NSString *renamed = [folder stringByAppendingPathComponent:@"Week/Renamed.pdf"];
    Check([PDFLibraryFavoritePaths(docs, defaults) isEqual:[NSSet setWithObject:renamed]], "rename through folder link preserves the original star");
    PDFSetLibraryFavorite([linkedFolder stringByAppendingPathComponent:@"Renamed.pdf"], NO, docs, defaults);
    Check(!PDFLibraryFavoritePaths(docs, defaults).count, "unfavorite through link removes the original star");
    CheckStates();
    CheckScanFailures(docs, folder, pdf);
    CheckRetainedSort();
    return failures != 0;
}}
