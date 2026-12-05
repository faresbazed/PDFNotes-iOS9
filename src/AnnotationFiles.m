#import "AnnotationFiles.h"
#include <errno.h>
#include <stdio.h>
#include <stdint.h>

static NSString *EscapeKey(NSString *relativePath) {
    return [[relativePath stringByReplacingOccurrencesOfString:@"%" withString:@"%25"]
            stringByReplacingOccurrencesOfString:@"/" withString:@"%2F"];
}

static NSString *RelativePath(NSString *path, NSString *documents) {
    NSString *resolved = [path stringByResolvingSymlinksInPath] ?: [path stringByStandardizingPath];
    NSString *prefix = [documents hasSuffix:@"/"] ? documents : [documents stringByAppendingString:@"/"];
    if (![resolved hasPrefix:prefix]) return nil;
    NSString *rel = [resolved substringFromIndex:prefix.length];
    return rel.length > 0 ? rel : nil;
}

NSString *PDFAnnotationKey(NSString *pdfPath, NSString *documents) {
    if (pdfPath.length == 0) return @"untitled.pdf";
    NSString *rel = RelativePath(pdfPath, documents);
    if (rel) return EscapeKey(rel);
    NSString *resolved = [pdfPath stringByResolvingSymlinksInPath] ?: [pdfPath stringByStandardizingPath];
    return EscapeKey([resolved lastPathComponent]);
}

static NSArray<NSString *> *PDFsInDirectory(NSString *directory, BOOL libraryRoot) {
    NSDirectoryEnumerator *enumerator = [[NSFileManager defaultManager] enumeratorAtPath:directory];
    if (!enumerator) return nil;
    NSMutableArray<NSString *> *pdfs = [NSMutableArray array];
    NSString *relative;
    while ((relative = [enumerator nextObject])) {
        NSString *first = [[relative pathComponents] firstObject];
        if (libraryRoot && ([first isEqualToString:@"Annotations"] || [first isEqualToString:@"Inbox"] ||
                            [[relative lastPathComponent] hasPrefix:@"."])) {
            [enumerator skipDescendents];
            continue;
        }
        NSDictionary *attributes = [enumerator fileAttributes];
        if ([[attributes objectForKey:NSFileType] isEqualToString:NSFileTypeRegular] &&
            [[relative.pathExtension lowercaseString] isEqualToString:@"pdf"]) [pdfs addObject:relative];
    }
    return pdfs;
}

static NSString *Sidecar(NSString *key, NSString *documents) {
    return [[documents stringByAppendingPathComponent:@"Annotations"] stringByAppendingPathComponent:[key stringByAppendingPathExtension:@"plist"]];
}

static NSString *BoundedKey(NSString *key) {
    NSData *bytes = [key dataUsingEncoding:NSUTF8StringEncoding];
    if (bytes.length <= 230) return key;
    const uint8_t *p = bytes.bytes;
    uint64_t forward = UINT64_C(14695981039346656037), reverse = forward;
    for (NSUInteger i = 0; i < bytes.length; i++) {
        forward = (forward ^ p[i]) * UINT64_C(1099511628211);
        reverse = (reverse ^ p[bytes.length - 1 - i]) * UINT64_C(1099511628211);
    }
    return [NSString stringWithFormat:@"%%L%016llx%016llx", (unsigned long long)forward, (unsigned long long)reverse];
}

NSString *PDFAnnotationFile(NSString *path, NSString *documents) {
    return Sidecar(BoundedKey(PDFAnnotationKey(path, documents)), documents);
}

static NSString *PriorSidecarForKey(NSString *key, NSString *documents) {
    NSUInteger length = [key lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
    return length > 230 && length <= 249 ? Sidecar(key, documents) : nil;
}

NSString *PDFPriorAnnotationFile(NSString *path, NSString *documents) {
    return PriorSidecarForKey(PDFAnnotationKey(path, documents), documents);
}

NSString *PDFAnnotationFileForReading(NSString *path, NSString *documents) {
    NSString *current = PDFAnnotationFile(path, documents);
    NSString *prior = PDFPriorAnnotationFile(path, documents);
    NSFileManager *fm = [NSFileManager defaultManager];
    if (prior && ![fm fileExistsAtPath:current] && [fm fileExistsAtPath:prior]) return prior;
    return current;
}

static BOOL MigrateLongSidecar(NSString *path, NSString *documents) {
    NSString *old = PDFPriorAnnotationFile(path, documents);
    NSFileManager *fm = [NSFileManager defaultManager];
    BOOL directory = NO;
    if (!old || ![fm fileExistsAtPath:old isDirectory:&directory]) return YES;
    if (directory) return NO;
    NSString *current = PDFAnnotationFile(path, documents);
    if ([fm fileExistsAtPath:current isDirectory:&directory]) return !directory && [fm removeItemAtPath:old error:NULL];
    return [fm moveItemAtPath:old toPath:current error:NULL];
}

BOOL PDFReadLibraryAnnotationSummary(NSString *pdfPath, NSString *documents, NSUserDefaults *defaults, NSInteger *lastPage) {
    NSString *key = PDFAnnotationKey(pdfPath, documents);
    NSString *plist = PDFAnnotationFileForReading(pdfPath, documents);
    NSDictionary *data = [NSDictionary dictionaryWithContentsOfFile:plist];
    if (lastPage) {
        id page = [defaults objectForKey:[@"lastPage." stringByAppendingString:key]] ?: [data objectForKey:@"lastPage"];
        *lastPage = [page respondsToSelector:@selector(integerValue)] ? [page integerValue] : 0;
    }
    if (!data) return [[NSFileManager defaultManager] fileExistsAtPath:plist];
    for (NSString *field in @[@"pages", @"notes", @"bookmarks"]) {
        id value = [data objectForKey:field];
        Class expected = [field isEqualToString:@"bookmarks"] ? [NSArray class] : [NSDictionary class];
        if ([value isKindOfClass:expected] && [value count] > 0) return YES;
    }
    return NO;
}

// v1/v2.0 keyed annotations by file name alone. That file belongs to a document only when it is
// the sole library PDF with that name; otherwise it is another document's (or an ambiguous) file.
NSString *PDFLegacyAnnotationFile(NSString *pdfPath, NSString *documents) {
    NSString *relative = pdfPath.length > 0 ? RelativePath(pdfPath, documents) : nil;
    if (!relative) return nil;
    NSString *name = [relative lastPathComponent];
    NSString *legacy = [[documents stringByAppendingPathComponent:@"Annotations"] stringByAppendingPathComponent:[name stringByAppendingPathExtension:@"plist"]];
    if ([legacy isEqualToString:PDFAnnotationFile(pdfPath, documents)] ||
        [legacy isEqualToString:PDFPriorAnnotationFile(pdfPath, documents)] ||
        ![[NSFileManager defaultManager] fileExistsAtPath:legacy]) return nil;
    BOOL listed = NO;
    for (NSString *other in PDFsInDirectory(documents, YES)) {
        if (![other isEqualToString:relative] && [EscapeKey(other) isEqualToString:name]) return nil;
        if (![[other lastPathComponent] isEqualToString:name]) continue;
        if (![other isEqualToString:relative]) return nil;
        listed = YES;
    }
    return listed ? legacy : nil;
}

void PDFDeleteAnnotations(NSString *itemPath, BOOL isDirectory, NSString *documents, NSUserDefaults *defaults) {
    NSFileManager *fm = [NSFileManager defaultManager];
    if (!isDirectory) {
        NSString *plistPath = PDFAnnotationFile(itemPath, documents);
        [fm removeItemAtPath:plistPath error:NULL];
        NSString *prior = PDFPriorAnnotationFile(itemPath, documents);
        if (prior) [fm removeItemAtPath:prior error:NULL];
        NSString *key = PDFAnnotationKey(itemPath, documents);
        [defaults removeObjectForKey:[NSString stringWithFormat:@"lastPage.%@", key]];
        return;
    }

    NSString *docs = documents;
    NSString *resolved = [itemPath stringByResolvingSymlinksInPath] ?: [itemPath stringByStandardizingPath];
    NSString *docsPrefix = [docs hasSuffix:@"/"] ? docs : [docs stringByAppendingString:@"/"];
    if (![resolved hasPrefix:docsPrefix]) return;

    NSString *relDir = [resolved substringFromIndex:docsPrefix.length];
    NSString *keyPrefix = [EscapeKey(relDir) stringByAppendingString:@"%2F"];
    NSString *annDir = [documents stringByAppendingPathComponent:@"Annotations"];
    NSArray<NSString *> *files = [fm contentsOfDirectoryAtPath:annDir error:NULL];
    for (NSString *f in files) {
        if ([f hasPrefix:keyPrefix]) {
            [fm removeItemAtPath:[annDir stringByAppendingPathComponent:f] error:NULL];
        }
    }
    NSString *defaultsPrefix = [@"lastPage." stringByAppendingString:keyPrefix];
    for (NSString *key in [defaults dictionaryRepresentation]) {
        if ([key hasPrefix:defaultsPrefix]) [defaults removeObjectForKey:key];
    }
}

BOOL PDFDeleteLibraryItem(NSString *path, BOOL directory, NSString *documents, NSUserDefaults *defaults, NSError **error) {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSDictionary *attributes = [fm attributesOfItemAtPath:path error:error];
    if (!attributes) return NO;
    // A link uses its target's annotation key; it owns no annotations of its own.
    if ([[attributes fileType] isEqualToString:NSFileTypeSymbolicLink]) {
        return [fm removeItemAtPath:path error:error];
    }
    if (directory) {
        // Detach the entire folder before a recursive purge can partially delete its contents.
        NSString *trash = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
        if (rename(path.fileSystemRepresentation, trash.fileSystemRepresentation) != 0) {
            int code = errno;
            if (error) *error = [NSError errorWithDomain:NSPOSIXErrorDomain code:code userInfo:@{NSFilePathErrorKey: path}];
            return NO;
        }
        for (NSString *relative in PDFsInDirectory(trash, NO)) {
            PDFDeleteAnnotations([path stringByAppendingPathComponent:relative], NO, documents, defaults);
        }
        PDFDeleteAnnotations(path, YES, documents, defaults);
        [fm removeItemAtPath:trash error:NULL]; // iOS can reclaim anything left in tmp.
        return YES;
    }
    if (![fm removeItemAtPath:path error:error]) return NO;
    PDFDeleteAnnotations(path, directory, documents, defaults);
    return YES;
}

void PDFMoveAnnotations(NSString *oldPath, NSString *newPath, BOOL isDirectory, NSString *documents, NSUserDefaults *defaults) {
    NSFileManager *fm = [NSFileManager defaultManager];
    if (!isDirectory) {
        NSString *oldPlist = PDFAnnotationFileForReading(oldPath, documents);
        NSString *newPlist = PDFAnnotationFile(newPath, documents);
        if (![oldPlist isEqualToString:newPlist] && [fm fileExistsAtPath:oldPlist]) {
            if (rename(oldPlist.fileSystemRepresentation, newPlist.fileSystemRepresentation) == 0) {
                NSString *prior = PDFPriorAnnotationFile(oldPath, documents);
                if (prior && ![prior isEqualToString:oldPlist]) [fm removeItemAtPath:prior error:NULL];
            }
        }
        NSString *oldDef = [NSString stringWithFormat:@"lastPage.%@", PDFAnnotationKey(oldPath, documents)];
        NSString *newDef = [NSString stringWithFormat:@"lastPage.%@", PDFAnnotationKey(newPath, documents)];
        id last = [defaults objectForKey:oldDef];
        if (last && ![oldDef isEqualToString:newDef]) {
            [defaults setObject:last forKey:newDef];
            [defaults removeObjectForKey:oldDef];
        }
        return;
    }

    NSString *docs = documents;
    NSString *docsPrefix = [docs hasSuffix:@"/"] ? docs : [docs stringByAppendingString:@"/"];
    NSString *oldRes = [oldPath stringByResolvingSymlinksInPath] ?: [oldPath stringByStandardizingPath];
    NSString *newRes = [newPath stringByResolvingSymlinksInPath] ?: [newPath stringByStandardizingPath];
    if (![oldRes hasPrefix:docsPrefix] || ![newRes hasPrefix:docsPrefix]) return;

    NSString *oldRel = [oldRes substringFromIndex:docsPrefix.length];
    NSString *newRel = [newRes substringFromIndex:docsPrefix.length];
    NSString *oldKeyPrefix = [EscapeKey(oldRel) stringByAppendingString:@"%2F"];
    NSString *newKeyPrefix = [EscapeKey(newRel) stringByAppendingString:@"%2F"];
    if ([oldKeyPrefix isEqualToString:newKeyPrefix]) return;

    for (NSString *relative in PDFsInDirectory(newPath, NO)) {
        PDFMoveAnnotations([oldPath stringByAppendingPathComponent:relative],
                           [newPath stringByAppendingPathComponent:relative], NO, documents, defaults);
    }
    NSString *annDir = [documents stringByAppendingPathComponent:@"Annotations"];
    NSArray<NSString *> *files = [fm contentsOfDirectoryAtPath:annDir error:NULL];
    for (NSString *f in files) {
        if ([f hasPrefix:oldKeyPrefix]) {
            NSString *suffix = [f substringFromIndex:oldKeyPrefix.length];
            NSString *src = [annDir stringByAppendingPathComponent:f];
            NSString *dst;
            if ([[f pathExtension] isEqualToString:@"plist"]) {
                NSString *destKey = [newKeyPrefix stringByAppendingString:[suffix stringByDeletingPathExtension]];
                dst = Sidecar(BoundedKey(destKey), documents);
            } else {
                dst = [annDir stringByAppendingPathComponent:[newKeyPrefix stringByAppendingString:suffix]];
            }
            rename(src.fileSystemRepresentation, dst.fileSystemRepresentation);
        }
    }
    NSString *oldDefaultsPrefix = [@"lastPage." stringByAppendingString:oldKeyPrefix];
    NSString *newDefaultsPrefix = [@"lastPage." stringByAppendingString:newKeyPrefix];
    NSDictionary *values = [defaults dictionaryRepresentation];
    for (NSString *key in values) {
        if ([key hasPrefix:oldDefaultsPrefix]) {
            NSString *dest = [newDefaultsPrefix stringByAppendingString:[key substringFromIndex:oldDefaultsPrefix.length]];
            [defaults setObject:[values objectForKey:key] forKey:dest];
            [defaults removeObjectForKey:key];
        }
    }
}

static BOOL StabilizeBasename(NSString *name, NSArray<NSString *> *pdfs, NSString *documents, NSUserDefaults *defaults) {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *legacy = Sidecar(name, documents);
    if (![fm fileExistsAtPath:legacy]) return YES;
    NSString *owner = nil;
    BOOL ambiguous = NO;
    for (NSString *relative in pdfs) {
        if ([EscapeKey(relative) isEqualToString:name]) return YES;
        if (![[relative lastPathComponent] isEqualToString:name]) continue;
        if ([relative isEqualToString:name]) return YES;
        ambiguous |= owner != nil;
        owner = [documents stringByAppendingPathComponent:relative];
    }
    NSString *primary = owner && !ambiguous ? PDFAnnotationFile(owner, documents) : nil;
    if (primary && [fm fileExistsAtPath:PDFAnnotationFileForReading(owner, documents)]) primary = nil;
    NSString *destination = primary ?: [[legacy stringByDeletingLastPathComponent]
        stringByAppendingPathComponent:[NSString stringWithFormat:@".unclaimed-%@.plist", [[NSUUID UUID] UUIDString]]];
    if (![fm moveItemAtPath:legacy toPath:destination error:NULL]) return NO;
    if (primary) {
        NSString *oldDefault = [@"lastPage." stringByAppendingString:name];
        NSString *newDefault = [@"lastPage." stringByAppendingString:PDFAnnotationKey(owner, documents)];
        id page = [defaults objectForKey:oldDefault];
        if (page && ![defaults objectForKey:newDefault]) [defaults setObject:page forKey:newDefault];
    }
    [defaults removeObjectForKey:[@"lastPage." stringByAppendingString:name]];
    return YES;
}

BOOL PDFMoveLibraryItem(NSString *oldPath, NSString *newPath, BOOL directory, NSString *documents, NSUserDefaults *defaults) {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSDictionary *attributes = [fm attributesOfItemAtPath:oldPath error:NULL];
    if (!attributes) return NO;
    if ([[attributes fileType] isEqualToString:NSFileTypeSymbolicLink])
        return [fm moveItemAtPath:oldPath toPath:newPath error:NULL];
    NSString *oldName = [oldPath lastPathComponent], *newName = [newPath lastPathComponent];
    if (!directory && ![oldName isEqualToString:newName] &&
        ([fm fileExistsAtPath:Sidecar(oldName, documents)] || [fm fileExistsAtPath:Sidecar(newName, documents)])) {
        NSArray *pdfs = PDFsInDirectory(documents, YES);
        if (!pdfs || !StabilizeBasename(oldName, pdfs, documents, defaults) ||
            !StabilizeBasename(newName, pdfs, documents, defaults)) return NO;
    }
    if (![fm moveItemAtPath:oldPath toPath:newPath error:NULL]) return NO;
    PDFMoveAnnotations(oldPath, newPath, directory, documents, defaults);
    return YES;
}

void PDFMigrateAnnotations(NSString *documents, NSUserDefaults *defaults) {
    NSString *flag = @"annotationKeysPercentEscapedV1";
    NSString *boundedFlag = @"annotationFilenamesBoundedV1";
    if ([defaults boolForKey:flag]) {
        if ([defaults boolForKey:boundedFlag]) return;
        NSArray *pdfs = PDFsInDirectory(documents, YES);
        if (!pdfs) return;
        BOOL success = YES;
        for (NSString *relative in pdfs)
            if (!MigrateLongSidecar([documents stringByAppendingPathComponent:relative], documents)) success = NO;
        if (success) [defaults setBool:YES forKey:boundedFlag];
        return;
    }
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *annDir = [documents stringByAppendingPathComponent:@"Annotations"];
    NSMutableDictionary *claimants = [NSMutableDictionary dictionary];
    NSMutableSet *currentKeys = [NSMutableSet set];
    NSArray<NSString *> *pdfs = PDFsInDirectory(documents, YES);
    if (!pdfs) return;
    for (NSString *relative in pdfs) {
        NSString *legacy = [relative stringByReplacingOccurrencesOfString:@"/" withString:@"__"];
        NSString *key = EscapeKey(relative);
        [currentKeys addObject:key];
        if (![legacy isEqualToString:key]) {
            NSMutableArray *keys = [claimants objectForKey:legacy];
            if (!keys) {
                keys = [NSMutableArray array];
                [claimants setObject:keys forKey:legacy];
            }
            [keys addObject:key];
        }
    }
    NSMutableDictionary *legacyData = [NSMutableDictionary dictionary];
    NSDictionary *oldDefaults = [defaults dictionaryRepresentation];
    BOOL success = YES;
    for (NSString *legacy in claimants) {
        NSString *path = [annDir stringByAppendingPathComponent:[legacy stringByAppendingPathExtension:@"plist"]];
        if ([fm fileExistsAtPath:path]) {
            NSData *data = [NSData dataWithContentsOfFile:path];
            if (data) [legacyData setObject:data forKey:legacy];
            else success = NO;
        }
    }
    NSMutableSet *migratedFiles = [NSMutableSet set];
    NSMutableSet *migratedDefaults = [NSMutableSet set];
    NSMutableSet *completed = [NSMutableSet set];
    NSMutableSet *pending = [NSMutableSet setWithArray:[claimants allKeys]];
    BOOL progress = YES;
    while (pending.count > 0 && progress) {
        progress = NO;
        for (NSString *legacy in [pending allObjects]) {
            BOOL ready = YES;
            for (NSString *key in [claimants objectForKey:legacy]) {
                if ([claimants objectForKey:key] && ![completed containsObject:key]) ready = NO;
            }
            if (!ready) continue;
            NSData *data = [legacyData objectForKey:legacy];
            NSString *oldDefault = [@"lastPage." stringByAppendingString:legacy];
            id page = [oldDefaults objectForKey:oldDefault];
            BOOL copied = YES;
            NSString *source = [annDir stringByAppendingPathComponent:[legacy stringByAppendingPathExtension:@"plist"]];
            if (!data && [fm fileExistsAtPath:source]) copied = NO;
            for (NSString *key in [claimants objectForKey:legacy]) {
                NSString *filenameKey = BoundedKey(key);
                BOOL keyIsLegacy = [claimants objectForKey:key] != nil;
                BOOL destinationIsLegacy = keyIsLegacy && [filenameKey isEqualToString:key];
                NSString *prior = keyIsLegacy ? nil : PriorSidecarForKey(key, documents);
                NSString *dest = Sidecar(filenameKey, documents);
                BOOL directory = NO;
                BOOL exists = [fm fileExistsAtPath:dest isDirectory:&directory];
                BOOL hasNewer = (exists && !destinationIsLegacy) || (prior && [fm fileExistsAtPath:prior]);
                if (data && (directory || (!hasNewer && ![data writeToFile:dest atomically:YES]))) {
                    copied = NO;
                }
            }
            if (copied) {
                for (NSString *key in [claimants objectForKey:legacy]) {
                    NSString *newDefault = [@"lastPage." stringByAppendingString:key];
                    if (page && ([claimants objectForKey:key] || ![defaults objectForKey:newDefault])) [defaults setObject:page forKey:newDefault];
                }
                if (data) [migratedFiles addObject:legacy];
                if (page) [migratedDefaults addObject:legacy];
                [completed addObject:legacy];
            } else {
                success = NO;
            }
            [pending removeObject:legacy];
            progress = YES;
        }
    }
    if (pending.count > 0) success = NO;
    for (NSString *legacy in migratedFiles) {
        if (![currentKeys containsObject:legacy]) {
            NSString *path = [annDir stringByAppendingPathComponent:[legacy stringByAppendingPathExtension:@"plist"]];
            if (![fm removeItemAtPath:path error:NULL]) success = NO;
        }
    }
    for (NSString *legacy in migratedDefaults) {
        if (![currentKeys containsObject:legacy]) [defaults removeObjectForKey:[@"lastPage." stringByAppendingString:legacy]];
    }
    if (success) {
        [defaults setBool:YES forKey:flag];
        PDFMigrateAnnotations(documents, defaults);
    }
}
