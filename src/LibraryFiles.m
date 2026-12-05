#import "LibraryFiles.h"
#import "AnnotationFiles.h"
#include <sys/stat.h>

NSString *PDFUniqueDestination(NSString *directory, NSString *filename) {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *base = [filename stringByDeletingPathExtension];
    NSString *ext = [filename pathExtension];
    if (base.length == 0) base = @"Document";
    NSString *candidate = [directory stringByAppendingPathComponent:filename];
    NSInteger n = 2;
    while ([fm fileExistsAtPath:candidate]) {
        NSString *name = [NSString stringWithFormat:@"%@-%ld", base, (long)n++];
        if (ext.length) name = [name stringByAppendingPathExtension:ext];
        candidate = [directory stringByAppendingPathComponent:name];
    }
    return candidate;
}

NSString *PDFImportDocument(NSString *sourcePath, NSString *documents, NSError **error) {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *source = [sourcePath stringByResolvingSymlinksInPath];
    NSDictionary *attributes = [fm attributesOfItemAtPath:source error:error];
    if (!attributes) return nil;
    if (![[attributes fileType] isEqualToString:NSFileTypeRegular]) {
        if (error) *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileReadUnknownError
                                            userInfo:@{NSLocalizedDescriptionKey: @"Choose a PDF file, not a folder."}];
        return nil;
    }

    documents = [documents stringByResolvingSymlinksInPath];
    NSString *inbox = [documents stringByAppendingPathComponent:@"Inbox"];
    BOOL inInbox = [source hasPrefix:[inbox stringByAppendingString:@"/"]];
    if (!inInbox && [source hasPrefix:[documents stringByAppendingString:@"/"]]) return source;

    NSString *name = [source lastPathComponent];
    if (!name.pathExtension.length) name = [name stringByAppendingPathExtension:@"pdf"];
    NSString *dest = PDFUniqueDestination(documents, name);
    if (inInbox) {
        // Inbox and the library share a volume. A failed move leaves the source for retry.
        return [fm moveItemAtPath:source toPath:dest error:error] ? dest : nil;
    }

    // Do not expose an incomplete external copy to the library.
    NSString *staging = [documents stringByAppendingPathComponent:[@"." stringByAppendingString:[[NSUUID UUID] UUIDString]]];
    BOOL imported = [fm copyItemAtPath:source toPath:staging error:error] &&
                    [fm moveItemAtPath:staging toPath:dest error:error];
    if (!imported) [fm removeItemAtPath:staging error:NULL];
    return imported ? dest : nil;
}

BOOL PDFDuplicateDocument(NSString *sourcePath, NSString *copyName, NSString *documents, NSError **error) {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *parent = [sourcePath stringByDeletingLastPathComponent];
    struct stat originalFolder;
    if (stat(parent.fileSystemRepresentation, &originalFolder) != 0) {
        if (error) *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileNoSuchFileError
                                           userInfo:@{NSFilePathErrorKey: parent}];
        return NO;
    }
    NSString *source = [sourcePath stringByResolvingSymlinksInPath];
    NSDictionary *attributes = [fm attributesOfItemAtPath:source error:error];
    if (!attributes) return NO;
    if (![[attributes fileType] isEqualToString:NSFileTypeRegular]) {
        if (error) *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileReadUnknownError
                                           userInfo:@{NSLocalizedDescriptionKey: @"The source is no longer a PDF file."}];
        return NO;
    }
    NSString *scratch = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
    if (![fm createDirectoryAtPath:scratch withIntermediateDirectories:NO attributes:nil error:error]) return NO;

    NSString *stagedPDF = [scratch stringByAppendingPathComponent:@"Document.pdf"];
    NSString *stagedSidecar = [scratch stringByAppendingPathComponent:@"Annotations.plist"];
    NSString *annotations = [documents stringByAppendingPathComponent:@"Annotations"];
    NSString *sourceSidecar = [annotations stringByAppendingPathComponent:[PDFAnnotationKey(source, documents) stringByAppendingPathExtension:@"plist"]];
    BOOL hasSidecar = [fm fileExistsAtPath:sourceSidecar];
    BOOL copied = (!hasSidecar || [fm copyItemAtPath:sourceSidecar toPath:stagedSidecar error:error]) &&
                  [fm copyItemAtPath:source toPath:stagedPDF error:error];
    struct stat currentFolder;
    if (copied && (stat(parent.fileSystemRepresentation, &currentFolder) != 0 ||
                   currentFolder.st_dev != originalFolder.st_dev || currentFolder.st_ino != originalFolder.st_ino)) {
        if (error) *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileNoSuchFileError
                                           userInfo:@{NSFilePathErrorKey: parent,
                                                      NSLocalizedDescriptionKey: @"The destination folder was moved or removed."}];
        copied = NO;
    }
    if (copied) {
        NSString *destination = PDFUniqueDestination(parent, copyName);
        NSString *destinationSidecar = [annotations stringByAppendingPathComponent:[PDFAnnotationKey(destination, documents) stringByAppendingPathExtension:@"plist"]];
        if ([fm fileExistsAtPath:destinationSidecar]) {
            if (error) *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileWriteFileExistsError
                                               userInfo:@{NSFilePathErrorKey: destinationSidecar}];
            copied = NO;
        } else {
            BOOL publishedSidecar = hasSidecar && [fm moveItemAtPath:stagedSidecar toPath:destinationSidecar error:error];
            copied = (!hasSidecar || publishedSidecar) && [fm moveItemAtPath:stagedPDF toPath:destination error:error];
            if (!copied && publishedSidecar) [fm removeItemAtPath:destinationSidecar error:NULL];
        }
    }
    [fm removeItemAtPath:scratch error:NULL];
    return copied;
}

void PDFImportInboxDocuments(NSString *documents) {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *inbox = [documents stringByAppendingPathComponent:@"Inbox"];
    for (NSString *name in [fm contentsOfDirectoryAtPath:inbox error:NULL]) {
        if ([name hasPrefix:@"."] || ![name.pathExtension.lowercaseString isEqualToString:@"pdf"]) continue;
        NSString *source = [inbox stringByAppendingPathComponent:name];
        if (![[[fm attributesOfItemAtPath:source error:NULL] fileType] isEqualToString:NSFileTypeRegular]) continue;
        PDFImportDocument(source, documents, NULL);
    }
}
