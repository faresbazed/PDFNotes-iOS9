#import "LibraryFavorites.h"

static NSString *const FavoritesKey = @"library.favoritePDFPaths";
static NSString *const ContinueReadingKey = @"library.continueReadingPath";
static NSString *const RecentsKey = @"library.recentPDFPaths";
const NSUInteger PDFLibraryMaxRecents = 10;

static BOOL VisibleRelativePath(NSString *relative) {
    if (!relative.length) return NO;
    NSArray<NSString *> *parts = [relative componentsSeparatedByString:@"/"];
    if ([parts.firstObject isEqualToString:@"Inbox"] || [parts.firstObject isEqualToString:@"Annotations"]) return NO;
    for (NSString *part in parts) {
        if (!part.length || [part hasPrefix:@"."]) return NO;
    }
    return YES;
}

static NSString *RelativePath(NSString *path, NSString *documents) {
    NSString *prefix = [documents stringByAppendingString:@"/"];
    return [path hasPrefix:prefix] ? [path substringFromIndex:prefix.length] : nil;
}

static NSString *RelativeEntry(NSString *path, NSString *documents, NSMutableDictionary *parents) {
    if (!VisibleRelativePath(RelativePath(path, documents))) return nil;
    // Resolve the parent only: a link entry can be renamed/deleted without changing its target.
    NSString *folder = path.stringByDeletingLastPathComponent;
    NSString *parent = [parents objectForKey:folder];
    if (!parent) {
        parent = [folder stringByResolvingSymlinksInPath];
        if (!parent) return nil;
        [parents setObject:parent forKey:folder];
    }
    NSString *relative = RelativePath([parent stringByAppendingPathComponent:path.lastPathComponent], documents);
    return VisibleRelativePath(relative) ? relative : nil;
}

static NSMutableSet<NSString *> *SavedPaths(NSString *documents, NSUserDefaults *defaults) {
    NSMutableSet *paths = [NSMutableSet set];
    NSMutableDictionary *parents = [NSMutableDictionary dictionary];
    for (NSString *relative in [defaults stringArrayForKey:FavoritesKey]) {
        if (!VisibleRelativePath(relative) || ![relative.pathExtension.lowercaseString isEqualToString:@"pdf"]) continue;
        NSString *entry = RelativeEntry([documents stringByAppendingPathComponent:relative], documents, parents);
        if (entry) [paths addObject:entry];
    }
    return paths;
}

NSSet<NSString *> *PDFLibraryFavoritePaths(NSString *documents, NSUserDefaults *defaults) {
    NSMutableSet *paths = [NSMutableSet set];
    for (NSString *relative in SavedPaths(documents, defaults)) {
        [paths addObject:[documents stringByAppendingPathComponent:relative]];
    }
    return paths;
}

NSDictionary *PDFVisibleLibraryTargetAttributes(NSString *path, NSString *documents, NSError **error) {
    NSString *resolved = [path stringByResolvingSymlinksInPath];
    NSString *relative = RelativePath(resolved, documents);
    if (!relative || !VisibleRelativePath(relative)) return nil;
    return [[NSFileManager defaultManager] attributesOfItemAtPath:resolved error:error];
}

void PDFSetLibraryFavorite(NSString *path, BOOL favorite, NSString *documents, NSUserDefaults *defaults) {
    NSString *relative = RelativeEntry(path, documents, nil);
    if (!relative || ![relative.pathExtension.lowercaseString isEqualToString:@"pdf"]) return;
    NSMutableSet *paths = SavedPaths(documents, defaults);
    if (favorite) [paths addObject:relative];
    else [paths removeObject:relative];
    [defaults setObject:paths.allObjects forKey:FavoritesKey];
}

NSUInteger PDFSetLibraryFavorites(NSArray<NSString *> *paths, BOOL favorite, NSString *documents, NSUserDefaults *defaults) {
    NSMutableSet *saved = SavedPaths(documents, defaults);
    NSMutableDictionary *parents = [NSMutableDictionary dictionary];
    NSUInteger changed = 0;
    for (NSString *path in paths) {
        NSString *relative = RelativeEntry(path, documents, parents);
        if (!relative || ![relative.pathExtension.lowercaseString isEqualToString:@"pdf"]) continue;
        if ([saved containsObject:relative] == favorite) continue;
        if (favorite) [saved addObject:relative];
        else [saved removeObject:relative];
        changed++;
    }
    if (changed) [defaults setObject:saved.allObjects forKey:FavoritesKey];
    return changed;
}

void PDFRelocateLibraryFavorites(NSString *from, NSString *to, BOOL directory, NSString *documents, NSUserDefaults *defaults) {
    NSString *old = RelativeEntry(from, documents, nil);
    NSString *dest = to ? RelativeEntry(to, documents, nil) : nil;
    if (!old.length) return;
    NSSet *saved = SavedPaths(documents, defaults);
    NSMutableSet *paths = [NSMutableSet setWithSet:saved];
    NSString *prefix = [old stringByAppendingString:@"/"];
    for (NSString *relative in saved) {
        if (!(directory ? [relative hasPrefix:prefix] : [relative isEqualToString:old])) continue;
        [paths removeObject:relative];
        if (dest) [paths addObject:[dest stringByAppendingString:[relative substringFromIndex:old.length]]];
    }
    if (![paths isEqualToSet:saved]) [defaults setObject:paths.allObjects forKey:FavoritesKey];
}

static NSString *ContinueReadingEntry(NSString *documents, NSUserDefaults *defaults) {
    NSString *relative = [defaults stringForKey:ContinueReadingKey];
    if (!VisibleRelativePath(relative) || ![relative.pathExtension.lowercaseString isEqualToString:@"pdf"]) return nil;
    return RelativeEntry([documents stringByAppendingPathComponent:relative], documents, nil);
}

NSString *PDFLibraryContinueReadingPath(NSString *documents, NSUserDefaults *defaults) {
    NSString *relative = ContinueReadingEntry(documents, defaults);
    if (!relative) return nil;
    NSString *path = [documents stringByAppendingPathComponent:relative];
    NSDictionary *attrs = PDFVisibleLibraryTargetAttributes(path, documents, NULL);
    return [[attrs fileType] isEqualToString:NSFileTypeRegular] ? path : nil;
}

void PDFSetLibraryContinueReadingPath(NSString *path, NSString *documents, NSUserDefaults *defaults) {
    NSString *relative = RelativeEntry(path, documents, nil);
    if ([relative.pathExtension.lowercaseString isEqualToString:@"pdf"] &&
        [[PDFVisibleLibraryTargetAttributes(path, documents, NULL) fileType] isEqualToString:NSFileTypeRegular]) {
        [defaults setObject:relative forKey:ContinueReadingKey];
    }
}

void PDFRelocateLibraryContinueReadingPath(NSString *from, NSString *to, BOOL directory, NSString *documents, NSUserDefaults *defaults) {
    NSString *saved = ContinueReadingEntry(documents, defaults);
    NSString *old = RelativeEntry(from, documents, nil);
    if (!saved || !old) return;
    NSString *prefix = [old stringByAppendingString:@"/"];
    if (!(directory ? [saved hasPrefix:prefix] : [saved isEqualToString:old])) return;
    [defaults removeObjectForKey:ContinueReadingKey];
    if (to) {
        PDFSetLibraryContinueReadingPath([to stringByAppendingString:[saved substringFromIndex:old.length]], documents, defaults);
    }
}

static BOOL OpenablePDF(NSString *path, NSString *documents) {
    return [[PDFVisibleLibraryTargetAttributes(path, documents, NULL) fileType] isEqualToString:NSFileTypeRegular];
}

static NSMutableArray<NSString *> *SavedRecents(NSString *documents, NSUserDefaults *defaults) {
    NSMutableArray *recents = [NSMutableArray array];
    NSMutableDictionary *parents = [NSMutableDictionary dictionary];
    for (NSString *relative in [defaults stringArrayForKey:RecentsKey]) {
        if (!VisibleRelativePath(relative) || ![relative.pathExtension.lowercaseString isEqualToString:@"pdf"]) continue;
        NSString *entry = RelativeEntry([documents stringByAppendingPathComponent:relative], documents, parents);
        if (entry && ![recents containsObject:entry]) [recents addObject:entry];
        if (recents.count == PDFLibraryMaxRecents) break;
    }
    return recents;
}

NSArray<NSString *> *PDFLibraryRecentPaths(NSString *documents, NSUserDefaults *defaults) {
    NSMutableArray *paths = [NSMutableArray array];
    for (NSString *relative in SavedRecents(documents, defaults)) {
        NSString *path = [documents stringByAppendingPathComponent:relative];
        if (OpenablePDF(path, documents)) [paths addObject:path];
    }
    return paths;
}

BOOL PDFLibraryHasStoredRecents(NSString *documents, NSUserDefaults *defaults) {
    return SavedRecents(documents, defaults).count > 0;
}

void PDFNoteLibraryRecent(NSString *path, NSString *documents, NSUserDefaults *defaults) {
    NSString *relative = RelativeEntry(path, documents, nil);
    if (![relative.pathExtension.lowercaseString isEqualToString:@"pdf"] || !OpenablePDF(path, documents)) return;
    NSMutableArray *recents = SavedRecents(documents, defaults);
    [recents removeObject:relative];
    [recents insertObject:relative atIndex:0];
    if (recents.count > PDFLibraryMaxRecents) {
        [recents removeObjectsInRange:NSMakeRange(PDFLibraryMaxRecents, recents.count - PDFLibraryMaxRecents)];
    }
    [defaults setObject:recents forKey:RecentsKey];
}

void PDFRelocateLibraryRecents(NSString *from, NSString *to, BOOL directory, NSString *documents, NSUserDefaults *defaults) {
    NSString *old = RelativeEntry(from, documents, nil);
    NSString *dest = to ? RelativeEntry(to, documents, nil) : nil;
    if (!old.length) return;
    NSArray *saved = SavedRecents(documents, defaults);
    NSMutableArray *recents = [NSMutableArray array];
    NSString *prefix = [old stringByAppendingString:@"/"];
    for (NSString *relative in saved) {
        NSString *entry = relative;
        if (directory ? [relative hasPrefix:prefix] : [relative isEqualToString:old]) {
            entry = dest ? [dest stringByAppendingString:[relative substringFromIndex:old.length]] : nil;
            if (entry && (!VisibleRelativePath(entry) || ![entry.pathExtension.lowercaseString isEqualToString:@"pdf"])) entry = nil;
        }
        if (entry && ![recents containsObject:entry]) [recents addObject:entry];
    }
    if (![recents isEqualToArray:saved]) [defaults setObject:recents forKey:RecentsKey];
}

void PDFClearLibraryRecents(NSUserDefaults *defaults) {
    [defaults removeObjectForKey:RecentsKey];
}

NSString *PDFLibraryRecentTitle(NSString *path, NSString *documents) {
    NSString *relative = RelativePath(path, documents) ?: path.lastPathComponent;
    return relative.stringByDeletingPathExtension;
}
