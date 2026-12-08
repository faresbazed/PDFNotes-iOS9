#import <Foundation/Foundation.h>

NSSet<NSString *> *PDFLibraryFavoritePaths(NSString *documents, NSUserDefaults *defaults);
// Resolve links only to visible items inside Documents.
NSDictionary *PDFVisibleLibraryTargetAttributes(NSString *path, NSString *documents, NSError **error);
void PDFSetLibraryFavorite(NSString *path, BOOL favorite, NSString *documents, NSUserDefaults *defaults);
// One write for a whole selection. Returns how many stars changed; invalid paths are skipped.
NSUInteger PDFSetLibraryFavorites(NSArray<NSString *> *paths, BOOL favorite, NSString *documents, NSUserDefaults *defaults);
// Pass nil as the destination after a successful deletion.
void PDFRelocateLibraryFavorites(NSString *from, NSString *to, BOOL directory, NSString *documents, NSUserDefaults *defaults);
NSString *PDFLibraryContinueReadingPath(NSString *documents, NSUserDefaults *defaults);
void PDFSetLibraryContinueReadingPath(NSString *path, NSString *documents, NSUserDefaults *defaults);
void PDFRelocateLibraryContinueReadingPath(NSString *from, NSString *to, BOOL directory, NSString *documents, NSUserDefaults *defaults);

extern const NSUInteger PDFLibraryMaxRecents;
// Most recent first; only PDFs that can be opened now. Unavailable entries stay stored.
NSArray<NSString *> *PDFLibraryRecentPaths(NSString *documents, NSUserDefaults *defaults);
// YES while anything is stored, including PDFs that are unavailable now, so the list can still be cleared.
BOOL PDFLibraryHasStoredRecents(NSString *documents, NSUserDefaults *defaults);
void PDFNoteLibraryRecent(NSString *path, NSString *documents, NSUserDefaults *defaults);
void PDFRelocateLibraryRecents(NSString *from, NSString *to, BOOL directory, NSString *documents, NSUserDefaults *defaults);
void PDFClearLibraryRecents(NSUserDefaults *defaults);
// "Folder/Name" without the extension, so same-named PDFs in different folders stay distinct.
NSString *PDFLibraryRecentTitle(NSString *path, NSString *documents);
