#import "LibraryFavorites.h"
#import "LibraryListing.h"

static int failures;
static void Check(BOOL ok, const char *message) {
    printf("%s %s\n", ok ? "PASS" : "FAIL", message);
    if (!ok) failures++;
}

int main(void) { @autoreleasepool {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults removeObjectForKey:@"library.favoritePDFPaths"];
    NSString *docs = @"/Documents";
    NSString *root = @"/Documents/Notes.pdf";
    NSString *folder = @"/Documents/Math";
    NSString *nested = @"/Documents/Math/Week 1/Notes.pdf";
    NSString *sibling = @"/Documents/Maths/Notes.pdf";
    NSString *notebook = @"/Documents/Math/Graph%2FGrid.PDF";
    NSString *moved = @"/Documents/Math/Week 1/Review.pdf";
    Check(PDFLibraryFavoritePaths(docs, defaults).count == 0, "no initial favorites");
    for (NSString *path in @[root, nested, sibling, notebook, root]) PDFSetLibraryFavorite(path, YES, docs, defaults);
    NSSet *expected = [NSSet setWithArray:@[root, nested, sibling, notebook]];
    Check([PDFLibraryFavoritePaths(docs, defaults) isEqualToSet:expected], "same names in different folders and percent signs stay distinct");
    NSSet *relocated = PDFLibraryFavoritePaths(@"/new/sandbox/Documents", defaults);
    Check(relocated.count == 4 && [relocated containsObject:@"/new/sandbox/Documents/Math/Graph%2FGrid.PDF"], "stored paths survive sandbox relocation");

    PDFRelocateLibraryFavorites(root, moved, NO, docs, defaults);
    NSSet *paths = PDFLibraryFavoritePaths(docs, defaults);
    Check(paths.count == 4 && ![paths containsObject:root] && [paths containsObject:moved], "document move preserves star only at destination");
    Check(![paths containsObject:@"/Documents/Math/Week 1/Review-Copy.pdf"], "copy has an independent favorite state");
    PDFRelocateLibraryFavorites(folder, @"/Documents/Physics", YES, docs, defaults);
    expected = [NSSet setWithArray:@[@"/Documents/Physics/Week 1/Review.pdf", @"/Documents/Physics/Week 1/Notes.pdf", @"/Documents/Physics/Graph%2FGrid.PDF", sibling]];
    Check([PDFLibraryFavoritePaths(docs, defaults) isEqualToSet:expected], "folder rename moves descendants but not prefix siblings");
    PDFRelocateLibraryFavorites(@"/Documents/Physics/Graph%2FGrid.PDF", nil, NO, docs, defaults);
    Check(PDFLibraryFavoritePaths(docs, defaults).count == 3 && ![PDFLibraryFavoritePaths(docs, defaults) containsObject:@"/Documents/Physics/Graph%2FGrid.PDF"], "deleted PDF does not leave its star for a replacement");
    PDFRelocateLibraryFavorites(@"/Documents/Physics", nil, YES, docs, defaults);
    Check([PDFLibraryFavoritePaths(docs, defaults) isEqualToSet:[NSSet setWithObject:sibling]], "folder deletion clears only descendants");
    PDFSetLibraryFavorite(sibling, NO, docs, defaults);
    for (NSString *path in @[@"/DocumentsElsewhere/A.pdf", @"/Documents/../A.pdf", @"/Documents/.Hidden/A.pdf", @"/Documents/Inbox/A.pdf", @"/Documents/Annotations/A.pdf", @"/Documents/Notes.txt"]) {
        PDFSetLibraryFavorite(path, YES, docs, defaults);
    }
    Check(PDFLibraryFavoritePaths(docs, defaults).count == 0, "unfavorite removes star; invalid paths are not added");
    PDFSetLibraryFavorite(root, YES, docs, defaults);
    PDFRelocateLibraryFavorites(root, @"/Documents/.Private.pdf", NO, docs, defaults);
    Check(!PDFLibraryFavoritePaths(docs, defaults).count, "renaming a favorite to a hidden filename clears its old star");

    NSFileManager *fm = [NSFileManager defaultManager];
    docs = [[NSTemporaryDirectory() stringByResolvingSymlinksInPath] stringByAppendingPathComponent:[NSUUID UUID].UUIDString];
    folder = [docs stringByAppendingPathComponent:@"Courses"];
    [fm createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:NULL];
    root = [docs stringByAppendingPathComponent:@"Root.pdf"];
    nested = [folder stringByAppendingPathComponent:@"Graph Notebook.pdf"];
    NSString *gone = [docs stringByAppendingPathComponent:@"Removed.pdf"];
    NSString *replaced = [docs stringByAppendingPathComponent:@"Now A Folder.pdf"];
    [fm createDirectoryAtPath:replaced withIntermediateDirectories:NO attributes:nil error:NULL];
    for (NSString *path in @[root, nested, [folder stringByAppendingPathComponent:@"Unstarred.pdf"]]) {
        [fm createFileAtPath:path contents:[NSData data] attributes:nil];
    }
    for (NSString *path in @[root, nested, gone, replaced]) PDFSetLibraryFavorite(path, YES, docs, defaults);
    paths = PDFLibraryFavoritePaths(docs, defaults);
    NSSet *available = [NSSet setWithArray:[PDFScanLibrary(docs, docs, NO, paths, nil, NULL) valueForKey:@"fullPath"]];
    Check([available isEqualToSet:[NSSet setWithArray:@[root, nested]]], "Favorites view includes nested and root favorites, not ordinary PDFs, missing files or directories");

    [defaults removeObjectForKey:@"library.continueReadingPath"];
    Check(!PDFLibraryContinueReadingPath(docs, defaults), "Continue Reading is unavailable before any document is opened");
    PDFSetLibraryContinueReadingPath(root, docs, defaults);
    PDFSetLibraryContinueReadingPath(nested, docs, defaults);
    Check([PDFLibraryContinueReadingPath(docs, defaults) isEqualToString:nested] &&
          [[defaults stringForKey:@"library.continueReadingPath"] isEqualToString:@"Courses/Graph Notebook.pdf"],
          "Continue Reading stores only the last document, relative to Documents");
    NSString *hidden = [docs stringByAppendingPathComponent:@".Hidden.pdf"];
    [fm createFileAtPath:hidden contents:[NSData data] attributes:nil];
    NSString *link = [docs stringByAppendingPathComponent:@"Link.pdf"];
    [fm createSymbolicLinkAtPath:link withDestinationPath:hidden error:NULL];
    for (NSString *path in @[gone, replaced, hidden, link]) PDFSetLibraryContinueReadingPath(path, docs, defaults);
    Check([PDFLibraryContinueReadingPath(docs, defaults) isEqualToString:nested],
          "Continue Reading rejects missing files, folders, hidden files and links to hidden files");
    NSString *renamedFolder = [docs stringByAppendingPathComponent:@"Classes"];
    Check([fm moveItemAtPath:folder toPath:renamedFolder error:NULL], "rename Continue Reading fixture folder");
    PDFRelocateLibraryContinueReadingPath(folder, renamedFolder, YES, docs, defaults);
    NSString *renamedPDF = [renamedFolder stringByAppendingPathComponent:nested.lastPathComponent];
    Check([PDFLibraryContinueReadingPath(docs, defaults) isEqualToString:renamedPDF], "Continue Reading follows a containing folder rename");
    moved = [docs stringByAppendingPathComponent:@"Moved.pdf"];
    Check([fm moveItemAtPath:renamedPDF toPath:moved error:NULL], "move Continue Reading fixture PDF");
    PDFRelocateLibraryContinueReadingPath(renamedPDF, moved, NO, docs, defaults);
    Check([PDFLibraryContinueReadingPath(docs, defaults) isEqualToString:moved], "Continue Reading follows a PDF move");
    Check([fm removeItemAtPath:moved error:NULL], "delete Continue Reading fixture PDF");
    Check(!PDFLibraryContinueReadingPath(docs, defaults), "Continue Reading is unavailable when the saved PDF is missing");
    PDFRelocateLibraryContinueReadingPath(moved, nil, NO, docs, defaults);
    [fm createFileAtPath:moved contents:[NSData data] attributes:nil];
    Check(!PDFLibraryContinueReadingPath(docs, defaults), "deleting a PDF in the library clears Continue Reading for its replacement");

    // Multi-select favorites
    [defaults removeObjectForKey:@"library.favoritePDFPaths"];
    NSString *plain = [renamedFolder stringByAppendingPathComponent:@"Unstarred.pdf"];
    PDFSetLibraryFavorite(root, YES, docs, defaults);
    NSArray *selection = @[root, plain, moved, renamedFolder, [docs stringByAppendingPathComponent:@"Notes.txt"], plain];
    Check(PDFSetLibraryFavorites(selection, YES, docs, defaults) == 2 &&
          [PDFLibraryFavoritePaths(docs, defaults) isEqualToSet:[NSSet setWithArray:@[root, plain, moved]]],
          "favoriting a selection stars only the unstarred PDFs and skips folders, non-PDFs and repeats");
    id before = [defaults objectForKey:@"library.favoritePDFPaths"];
    Check(PDFSetLibraryFavorites(selection, YES, docs, defaults) == 0 &&
          [before isEqual:[defaults objectForKey:@"library.favoritePDFPaths"]],
          "favoriting an already starred selection changes nothing");
    Check(PDFSetLibraryFavorites(@[plain, moved], NO, docs, defaults) == 2 &&
          [PDFLibraryFavoritePaths(docs, defaults) isEqualToSet:[NSSet setWithObject:root]],
          "unfavoriting a selection leaves stars outside the selection");
    Check([fm fileExistsAtPath:plain] && [fm fileExistsAtPath:moved] && [fm fileExistsAtPath:root],
          "changing stars for a selection leaves the files in place");
    Check(PDFSetLibraryFavorites(@[], NO, docs, defaults) == 0 && PDFSetLibraryFavorites(nil, YES, docs, defaults) == 0,
          "an empty selection changes nothing");

    // Recent files
    [defaults removeObjectForKey:@"library.recentPDFPaths"];
    Check(PDFLibraryRecentPaths(docs, defaults).count == 0 && !PDFLibraryHasStoredRecents(docs, defaults),
          "no recent files before any document is opened");
    PDFNoteLibraryRecent(root, docs, defaults);
    PDFNoteLibraryRecent(plain, docs, defaults);
    PDFNoteLibraryRecent(moved, docs, defaults);
    PDFNoteLibraryRecent(root, docs, defaults);
    NSArray *recent = @[root, moved, plain];
    Check([PDFLibraryRecentPaths(docs, defaults) isEqualToArray:recent] &&
          [[defaults stringArrayForKey:@"library.recentPDFPaths"] isEqualToArray:@[@"Root.pdf", @"Moved.pdf", @"Classes/Unstarred.pdf"]],
          "recent files are newest first, listed once, and stored relative to Documents");
    for (NSString *path in @[gone, replaced, hidden, link, renamedFolder, @"/elsewhere/A.pdf"]) PDFNoteLibraryRecent(path, docs, defaults);
    Check([PDFLibraryRecentPaths(docs, defaults) isEqualToArray:recent],
          "recent files reject missing files, folders, hidden files, links to hidden files and outside paths");
    Check([PDFLibraryRecentTitle(plain, docs) isEqualToString:@"Classes/Unstarred"] &&
          [PDFLibraryRecentTitle(root, docs) isEqualToString:@"Root"],
          "a recent file is titled by its folder and name without the extension");

    NSString *backFolder = [docs stringByAppendingPathComponent:@"Courses"];
    Check([fm moveItemAtPath:renamedFolder toPath:backFolder error:NULL], "rename recent fixture folder");
    Check([PDFLibraryRecentPaths(docs, defaults) isEqualToArray:(@[root, moved])] &&
          [defaults stringArrayForKey:@"library.recentPDFPaths"].count == 3,
          "a recent file that is unavailable is not listed but stays stored");
    PDFRelocateLibraryRecents(renamedFolder, backFolder, YES, docs, defaults);
    plain = [backFolder stringByAppendingPathComponent:@"Unstarred.pdf"];
    Check([PDFLibraryRecentPaths(docs, defaults) isEqualToArray:(@[root, moved, plain])],
          "recent files follow a containing folder rename and keep their order");
    NSString *renamed = [docs stringByAppendingPathComponent:@"Renamed.pdf"];
    Check([fm moveItemAtPath:moved toPath:renamed error:NULL], "rename recent fixture PDF");
    PDFRelocateLibraryRecents(moved, renamed, NO, docs, defaults);
    Check([PDFLibraryRecentPaths(docs, defaults) isEqualToArray:(@[root, renamed, plain])], "recent files follow a PDF rename");
    PDFRelocateLibraryRecents(renamed, [docs stringByAppendingPathComponent:@".Private.pdf"], NO, docs, defaults);
    Check([PDFLibraryRecentPaths(docs, defaults) isEqualToArray:(@[root, plain])], "renaming to a hidden filename drops the recent entry");
    PDFRelocateLibraryRecents(root, nil, NO, docs, defaults);
    Check([PDFLibraryRecentPaths(docs, defaults) isEqualToArray:@[plain]] &&
          [[defaults stringArrayForKey:@"library.recentPDFPaths"] isEqualToArray:@[@"Courses/Unstarred.pdf"]],
          "deleting a PDF in the library removes it from recent files for its replacement");
    PDFRelocateLibraryRecents(backFolder, nil, YES, docs, defaults);
    Check(PDFLibraryRecentPaths(docs, defaults).count == 0 && !PDFLibraryHasStoredRecents(docs, defaults),
          "deleting a folder removes the recent files inside it");
    [defaults setObject:@[@"Not Here.pdf"] forKey:@"library.recentPDFPaths"];
    Check(PDFLibraryRecentPaths(docs, defaults).count == 0 && PDFLibraryHasStoredRecents(docs, defaults),
          "a list holding only unavailable PDFs still counts as stored, so it can be cleared");

    NSMutableArray *many = [NSMutableArray array];
    for (NSUInteger i = 0; i < PDFLibraryMaxRecents + 3; i++) {
        NSString *path = [docs stringByAppendingPathComponent:[NSString stringWithFormat:@"Doc %lu.pdf", (unsigned long)i]];
        [fm createFileAtPath:path contents:[NSData data] attributes:nil];
        PDFNoteLibraryRecent(path, docs, defaults);
        [many insertObject:path atIndex:0];
    }
    NSArray *kept = [many subarrayWithRange:NSMakeRange(0, PDFLibraryMaxRecents)];
    Check([PDFLibraryRecentPaths(docs, defaults) isEqualToArray:kept] &&
          [defaults stringArrayForKey:@"library.recentPDFPaths"].count == PDFLibraryMaxRecents,
          "recent files keep only the newest ten");
    [defaults setObject:@[@"../Outside.pdf", @"Doc 1.pdf", @"Inbox/A.pdf", @"Doc 1.pdf", @"Doc 2.txt"] forKey:@"library.recentPDFPaths"];
    Check([PDFLibraryRecentPaths(docs, defaults) isEqualToArray:@[[docs stringByAppendingPathComponent:@"Doc 1.pdf"]]],
          "stored recent entries that are invalid or repeated are ignored");
    PDFClearLibraryRecents(defaults);
    Check(PDFLibraryRecentPaths(docs, defaults).count == 0 && !PDFLibraryHasStoredRecents(docs, defaults) &&
          ![defaults objectForKey:@"library.recentPDFPaths"],
          "clearing recent files removes the stored list");
    Check([fm fileExistsAtPath:[docs stringByAppendingPathComponent:@"Doc 1.pdf"]], "clearing recent files leaves the PDFs in place");

    [fm removeItemAtPath:docs error:NULL];
    [defaults removeObjectForKey:@"library.favoritePDFPaths"];
    return failures ? 1 : 0;
}}
