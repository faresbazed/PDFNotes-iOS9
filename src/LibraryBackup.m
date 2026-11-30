#import "LibraryBackup.h"

NSURL *PDFCreateLibraryBackup(NSString *documents, NSFileCoordinator *coordinator, NSError **error) {
    NSFileManager *fm = [NSFileManager defaultManager];
    BOOL directory = NO;
    if (![fm fileExistsAtPath:documents isDirectory:&directory] || !directory) {
        if (error) *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileReadUnknownError
                                            userInfo:@{NSLocalizedDescriptionKey: @"The Documents folder could not be read."}];
        return nil;
    }

    NSString *name = [NSString stringWithFormat:@"PDF Notes Library %@.zip", [[NSUUID UUID] UUIDString]];
    NSURL *destination = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:name]];
    NSError *coordinationError = nil;
    __block NSError *snapshotError = nil;
    __block BOOL ready = NO;
    [coordinator coordinateReadingItemAtURL:[NSURL fileURLWithPath:documents isDirectory:YES]
                                    options:NSFileCoordinatorReadingForUploading error:&coordinationError
                                 byAccessor:^(NSURL *snapshot) {
        if (![[[fm attributesOfItemAtPath:snapshot.path error:&snapshotError] fileType] isEqual:NSFileTypeRegular]) return;
        // iOS unlinks its zipped snapshot when the accessor returns. Keep it without a second full copy.
        ready = [fm moveItemAtURL:snapshot toURL:destination error:&snapshotError];
    }];
    if (ready) return destination;
    if (error) *error = snapshotError ?: coordinationError ?: [NSError errorWithDomain:NSCocoaErrorDomain
            code:NSFileReadUnknownError userInfo:@{NSLocalizedDescriptionKey: @"The library ZIP could not be created."}];
    return nil;
}
