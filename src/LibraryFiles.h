#import <Foundation/Foundation.h>

NSString *PDFUniqueDestination(NSString *directory, NSString *filename);
NSString *PDFImportDocument(NSString *sourcePath, NSString *documents, NSError **error);
BOOL PDFDuplicateDocument(NSString *sourcePath, NSString *copyName, NSString *documents, NSError **error);
// Returns the names of Inbox PDFs that could not be moved into the library; each stays in Inbox for the next sweep.
NSArray<NSString *> *PDFImportInboxDocuments(NSString *documents);
// Names up to three of the failed files, counts the rest, and says they are kept for another try.
NSString *PDFInboxImportFailureMessage(NSArray<NSString *> *names);
