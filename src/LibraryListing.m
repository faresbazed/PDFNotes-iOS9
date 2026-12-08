#import "LibraryListing.h"
#import "LibraryFavorites.h"
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <unistd.h>

@implementation PDFLibraryItem
@synthesize name = _name, fullPath = _fullPath, relativeFolder = _relativeFolder, modDate = _modDate;
@synthesize fileSize = _fileSize, isDirectory = _isDirectory, detailsLoaded = _detailsLoaded;
@synthesize hasAnnotations = _hasAnnotations, lastPage = _lastPage, childCount = _childCount;
@end

PDFLibraryScope PDFLibraryScopeForSearch(BOOL isRoot, BOOL favorites, BOOL hasQuery) {
    if (favorites) return PDFLibraryScopeFavorites;
    return isRoot && hasQuery ? PDFLibraryScopeRecursive : PDFLibraryScopeFolder;
}

PDFLibraryState PDFLibraryStateForResults(BOOL scanning, PDFLibraryScanStatus status, PDFLibraryScope scope,
                                           BOOL hasQuery, NSUInteger visibleCount) {
    if (scanning) return visibleCount ? PDFLibraryStateRefreshing : PDFLibraryStateLoading;
    if (status == PDFLibraryScanFailed) return PDFLibraryStateUnavailable;
    if (status == PDFLibraryScanPartial) return PDFLibraryStatePartial;
    if (visibleCount) return PDFLibraryStateContent;
    if (hasQuery) return PDFLibraryStateNoMatches;
    return scope == PDFLibraryScopeFavorites ? PDFLibraryStateNoFavorites : PDFLibraryStateEmpty;
}

NSMutableArray<PDFLibraryItem *> *PDFLibraryItemsForSorting(NSMutableArray<PDFLibraryItem *> *items,
                                                            NSArray<PDFLibraryItem *> *lastCompleteItems,
                                                            PDFLibraryScanStatus status) {
    if (status == PDFLibraryScanFailed && lastCompleteItems) return [NSMutableArray arrayWithArray:lastCompleteItems];
    return items;
}

static PDFLibraryItem *Item(NSString *path, NSString *relative, NSDictionary *attrs, BOOL directory) {
    PDFLibraryItem *item = [[PDFLibraryItem alloc] init];
    item.name = directory ? path.lastPathComponent : path.lastPathComponent.stringByDeletingPathExtension;
    item.fullPath = path;
    item.relativeFolder = relative.stringByDeletingLastPathComponent;
    item.isDirectory = directory;
    item.fileSize = [attrs fileSize];
    item.modDate = [attrs fileModificationDate] ?: [NSDate distantPast];
    return item;
}

static DIR *OpenDirectory(NSString *path) {
    int fd = open(path.fileSystemRepresentation, O_RDONLY | O_DIRECTORY | O_NOFOLLOW);
    if (fd < 0) return NULL;
    DIR *dir = fdopendir(fd);
    if (!dir) close(fd);
    return dir;
}

static BOOL LibraryEntryIsMissing(NSError *error) {
    if ([error.domain isEqualToString:NSCocoaErrorDomain] &&
        (error.code == NSFileNoSuchFileError || error.code == NSFileReadNoSuchFileError)) return YES;
    NSError *posix = [error.domain isEqualToString:NSPOSIXErrorDomain] ? error : [error.userInfo objectForKey:NSUnderlyingErrorKey];
    return [posix.domain isEqualToString:NSPOSIXErrorDomain] && (posix.code == ENOENT || posix.code == ENOTDIR);
}

static void ScanDirectory(NSString *path, NSString *relativeFolder, NSString *documents, BOOL recursive,
                          NSOperation *operation, NSMutableArray *items, PDFLibraryScanStatus *status) {
    BOOL top = relativeFolder.length == 0;
    DIR *dir = OpenDirectory(path);
    if (!dir) {
        *status = top ? PDFLibraryScanFailed : PDFLibraryScanPartial;
        return;
    }
    NSFileManager *fm = [NSFileManager defaultManager];
    BOOL libraryRoot = [path isEqualToString:documents];
    while (![operation isCancelled]) {
        errno = 0;
        struct dirent *entry = readdir(dir);
        if (!entry) {
            if (errno) *status = PDFLibraryScanPartial;
            break;
        }
        if (entry->d_name[0] == '.') continue;
        @autoreleasepool {
            NSString *name = [NSString stringWithUTF8String:entry->d_name];
            if (!name.length) {
                *status = PDFLibraryScanPartial;
                continue;
            }
            if (libraryRoot && ([name isEqualToString:@"Inbox"] || [name isEqualToString:@"Annotations"])) continue;
            NSString *child = [path stringByAppendingPathComponent:name];
            NSString *relative = [relativeFolder stringByAppendingPathComponent:name];
            NSError *error = nil;
            NSDictionary *attrs = [fm attributesOfItemAtPath:child error:&error];
            if (!attrs) {
                if (!LibraryEntryIsMissing(error)) *status = PDFLibraryScanPartial;
                continue;
            }
            BOOL isDir = [[attrs fileType] isEqualToString:NSFileTypeDirectory];
            BOOL descend = isDir && recursive;
            if ([[attrs fileType] isEqualToString:NSFileTypeSymbolicLink]) {
                attrs = PDFVisibleLibraryTargetAttributes(child, documents, NULL);
                isDir = [[attrs fileType] isEqualToString:NSFileTypeDirectory];
                if (!isDir && ![[attrs fileType] isEqualToString:NSFileTypeRegular]) continue;
            }
            if (!isDir && ![name.pathExtension.lowercaseString isEqualToString:@"pdf"]) continue;
            [items addObject:Item(child, relative, attrs, isDir)];
            if (descend && ![operation isCancelled]) ScanDirectory(child, relative, documents, YES, operation, items, status);
        }
    }
    closedir(dir);
}

NSMutableArray<PDFLibraryItem *> *PDFScanLibrary(NSString *directory, NSString *documents, BOOL recursive,
                                                NSSet<NSString *> *favorites, NSOperation *operation,
                                                PDFLibraryScanStatus *status) {
    NSMutableArray *items = [NSMutableArray array];
    PDFLibraryScanStatus outcome = PDFLibraryScanComplete;
    if (![operation isCancelled]) {
        if (favorites) {
            DIR *root = OpenDirectory([documents stringByResolvingSymlinksInPath]);
            if (!root) {
                outcome = PDFLibraryScanFailed;
            } else {
                closedir(root);
                for (NSString *path in favorites) {
                    if ([operation isCancelled]) break;
                    @autoreleasepool {
                        NSError *error = nil;
                        NSDictionary *attrs = PDFVisibleLibraryTargetAttributes(path, documents, &error);
                        if (error && !LibraryEntryIsMissing(error)) outcome = PDFLibraryScanPartial;
                        if ([[attrs fileType] isEqualToString:NSFileTypeRegular]) {
                            [items addObject:Item(path, [path substringFromIndex:documents.length + 1], attrs, NO)];
                        }
                    }
                }
            }
        } else {
            ScanDirectory([directory stringByResolvingSymlinksInPath], @"", documents, recursive, operation, items, &outcome);
        }
    }
    if (status) *status = [operation isCancelled] ? PDFLibraryScanCancelled : outcome;
    return items;
}
