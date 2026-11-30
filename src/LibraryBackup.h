#import <Foundation/Foundation.h>

// Writes a ZIP to a new file outside Documents. The caller owns the temporary file.
NSURL *PDFCreateLibraryBackup(NSString *documents, NSFileCoordinator *coordinator, NSError **error);
