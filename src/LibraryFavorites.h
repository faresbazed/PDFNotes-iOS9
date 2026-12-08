#import <Foundation/Foundation.h>

NSSet<NSString *> *PDFLibraryFavoritePaths(NSString *documents, NSUserDefaults *defaults);
// Resolve links only to visible items inside Documents.
NSDictionary *PDFVisibleLibraryTargetAttributes(NSString *path, NSString *documents, NSError **error);
void PDFSetLibraryFavorite(NSString *path, BOOL favorite, NSString *documents, NSUserDefaults *defaults);
// Pass nil as the destination after a successful deletion.
void PDFRelocateLibraryFavorites(NSString *from, NSString *to, BOOL directory, NSString *documents, NSUserDefaults *defaults);
NSString *PDFLibraryContinueReadingPath(NSString *documents, NSUserDefaults *defaults);
void PDFSetLibraryContinueReadingPath(NSString *path, NSString *documents, NSUserDefaults *defaults);
void PDFRelocateLibraryContinueReadingPath(NSString *from, NSString *to, BOOL directory, NSString *documents, NSUserDefaults *defaults);
