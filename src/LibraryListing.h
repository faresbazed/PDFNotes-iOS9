#import <Foundation/Foundation.h>

@interface PDFLibraryItem : NSObject {
    NSString *_name, *_fullPath, *_relativeFolder;
    NSDate *_modDate;
    unsigned long long _fileSize;
    BOOL _isDirectory, _detailsLoaded, _hasAnnotations;
    NSInteger _lastPage;
    NSUInteger _childCount;
}
@property (nonatomic, copy) NSString *name, *fullPath, *relativeFolder;
@property (nonatomic, strong) NSDate *modDate;
@property (nonatomic) unsigned long long fileSize;
@property (nonatomic) BOOL isDirectory;
// Filled on the main thread for displayed rows, never while enumerating a folder.
@property (nonatomic) BOOL detailsLoaded, hasAnnotations;
@property (nonatomic) NSInteger lastPage;
@property (nonatomic) NSUInteger childCount;
@end

typedef NS_ENUM(NSInteger, PDFLibraryScanStatus) {
    PDFLibraryScanComplete,
    PDFLibraryScanPartial,
    PDFLibraryScanFailed,
    PDFLibraryScanCancelled,
};

typedef NS_ENUM(NSInteger, PDFLibraryScope) {
    PDFLibraryScopeFolder,
    PDFLibraryScopeRecursive,
    PDFLibraryScopeFavorites,
};

typedef NS_ENUM(NSInteger, PDFLibraryState) {
    PDFLibraryStateContent,
    PDFLibraryStateLoading,
    PDFLibraryStateRefreshing,
    PDFLibraryStatePartial,
    PDFLibraryStateUnavailable,
    PDFLibraryStateNoMatches,
    PDFLibraryStateNoFavorites,
    PDFLibraryStateEmpty,
};

PDFLibraryScope PDFLibraryScopeForSearch(BOOL isRoot, BOOL favorites, BOOL hasQuery);
PDFLibraryState PDFLibraryStateForResults(BOOL scanning, PDFLibraryScanStatus status, PDFLibraryScope scope,
                                           BOOL hasQuery, NSUInteger visibleCount);
NSMutableArray<PDFLibraryItem *> *PDFLibraryItemsForSorting(NSMutableArray<PDFLibraryItem *> *items,
                                                            NSArray<PDFLibraryItem *> *lastCompleteItems,
                                                            PDFLibraryScanStatus status);

// A nil favorites set lists the directory; an empty set lists no favorites.
NSMutableArray<PDFLibraryItem *> *PDFScanLibrary(NSString *directory, NSString *documents, BOOL recursive,
                                                NSSet<NSString *> *favorites, NSOperation *operation,
                                                PDFLibraryScanStatus *status);
