#import "LibraryBackup.h"

#ifdef GNUSTEP
// GNUstep doesn't implement the zipped snapshot. Supply its documented lifetime
// and check that production code asks for the entire Documents directory.
@interface TestCoordinator : NSFileCoordinator
@end
@implementation TestCoordinator
- (void)coordinateReadingItemAtURL:(NSURL *)url options:(NSFileCoordinatorReadingOptions)options
                             error:(NSError **)error byAccessor:(void (^)(NSURL *))accessor {
    if (options != NSFileCoordinatorReadingForUploading || ![url.lastPathComponent isEqual:@"Documents"]) abort();
    NSURL *snapshot = [url.URLByDeletingLastPathComponent URLByAppendingPathComponent:@"snapshot.zip"];
    accessor(snapshot);
    [[NSFileManager defaultManager] removeItemAtURL:snapshot error:NULL];
}
@end
#endif

int main(int argc, char **argv) { @autoreleasepool {
    if (argc != 2) return 1;
    NSString *root = [NSString stringWithUTF8String:argv[1]];
    NSString *documents = [root stringByAppendingPathComponent:@"Documents"];
#ifdef GNUSTEP
    NSFileCoordinator *coordinator = [[TestCoordinator alloc] init];
#else
    NSFileCoordinator *coordinator = [[NSFileCoordinator alloc] initWithFilePresenter:nil];
#endif
    NSError *error = nil;
    if (PDFCreateLibraryBackup([root stringByAppendingPathComponent:@"missing"], coordinator, &error) || !error) return 1;
    error = nil;
    NSURL *zip = PDFCreateLibraryBackup(documents, coordinator, &error);
    if (!zip || [zip.path hasPrefix:[documents stringByAppendingString:@"/"]]) {
        NSLog(@"Backup failed: %@", error);
        return 1;
    }
    [coordinator cancel];
    error = nil;
    if (PDFCreateLibraryBackup(documents, coordinator, &error) || !error) return 1;
    NSURL *saved = [NSURL fileURLWithPath:[root stringByAppendingPathComponent:@"saved.zip"]];
    return [[NSFileManager defaultManager] moveItemAtURL:zip toURL:saved error:NULL] ? 0 : 1;
}}
