#import "UpdateInstaller.h"
#import "UpdateRelease.h"
#import <CommonCrypto/CommonDigest.h>

struct archive;
struct archive_entry;
extern struct archive *archive_read_new(void);
extern int archive_read_support_format_zip(struct archive *);
extern int archive_read_open_filename(struct archive *, const char *, size_t);
extern int archive_read_next_header(struct archive *, struct archive_entry **);
extern const char *archive_entry_pathname(struct archive_entry *);
extern int64_t archive_entry_size(struct archive_entry *);
extern ssize_t archive_read_data(struct archive *, void *, size_t);
extern int archive_read_finish(struct archive *);

@interface NSObject (PDFUpdateWorkspace)
+ (instancetype)defaultWorkspace;
- (BOOL)installApplication:(NSURL *)url withOptions:(NSDictionary *)options error:(NSError **)error;
- (BOOL)installApplication:(NSURL *)url withOptions:(NSDictionary *)options;
@end

static NSDictionary *UpdateBundleInfo(NSURL *ipa) {
    struct archive *archive = archive_read_new();
    if (!archive) return nil;
    NSDictionary *info = nil;
    if (archive_read_support_format_zip(archive) == 0 &&
        archive_read_open_filename(archive, ipa.fileSystemRepresentation, 10240) == 0) {
        struct archive_entry *entry;
        int status;
        while ((status = archive_read_next_header(archive, &entry)) == 0) {
            const char *name = archive_entry_pathname(entry);
            if (!name) break;
            NSString *path = [NSString stringWithUTF8String:name];
            if (!path || ([path hasPrefix:@"Payload/"] && ![path isEqual:@"Payload/"] &&
                          ![path hasPrefix:@"Payload/PDFNotes.app/"])) break;
            if (![path isEqual:@"Payload/PDFNotes.app/Info.plist"]) continue;
            int64_t size = archive_entry_size(entry);
            if (info || size < 1 || size > 128 * 1024) break;
            NSMutableData *bytes = [NSMutableData dataWithLength:(NSUInteger)size];
            if (archive_read_data(archive, bytes.mutableBytes, bytes.length) != size) break;
            id plist = [NSPropertyListSerialization propertyListWithData:bytes
                options:NSPropertyListImmutable format:NULL error:NULL];
            if (![plist isKindOfClass:[NSDictionary class]]) break;
            info = plist;
        }
        if (status != 1) info = nil;
    }
    archive_read_finish(archive);
    return info;
}

BOOL PDFVerifyUpdateIPA(NSURL *ipa, NSDictionary *update) {
    NSNumber *size = nil;
    if (![ipa getResourceValue:&size forKey:NSURLFileSizeKey error:NULL] || ![size isEqual:update[@"size"]]) return NO;
    NSData *data = [NSData dataWithContentsOfURL:ipa options:NSDataReadingMappedIfSafe error:NULL];
    if (data.length != size.unsignedIntegerValue) return NO;
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(data.bytes, (CC_LONG)data.length, digest);
    NSMutableString *hex = [NSMutableString stringWithCapacity:CC_SHA256_DIGEST_LENGTH * 2];
    for (NSUInteger i = 0; i < sizeof(digest); i++) [hex appendFormat:@"%02x", (unsigned int)digest[i]];
    if (![hex isEqual:update[@"sha256"]]) return NO;
    NSDictionary *info = UpdateBundleInfo(ipa);
    return [info[@"CFBundleIdentifier"] isEqual:[NSBundle mainBundle].bundleIdentifier] &&
        PDFUpdateVersionsMatch(info[@"CFBundleShortVersionString"], update[@"version"]);
}

BOOL PDFInstallUpdateIPA(NSURL *ipa, NSError **error) {
    Class workspaceClass = NSClassFromString(@"LSApplicationWorkspace");
    id workspace = [workspaceClass respondsToSelector:@selector(defaultWorkspace)] ? [workspaceClass defaultWorkspace] : nil;
    NSString *identifier = [NSBundle mainBundle].bundleIdentifier;
    if (!identifier || !workspace) return NO;

    NSURL *installCopy = [[ipa URLByDeletingLastPathComponent] URLByAppendingPathComponent:@"Install.ipa"];
    if (![[NSFileManager defaultManager] copyItemAtURL:ipa toURL:installCopy error:error]) return NO;
    NSDictionary *options = @{@"CFBundleIdentifier": identifier};
    @try {
        if ([workspace respondsToSelector:@selector(installApplication:withOptions:error:)]) {
            return [workspace installApplication:installCopy withOptions:options error:error];
        }
        if ([workspace respondsToSelector:@selector(installApplication:withOptions:)]) {
            return [workspace installApplication:installCopy withOptions:options];
        }
        return NO;
    } @catch (NSException *exception) {
        return NO;
    } @finally {
        [[NSFileManager defaultManager] removeItemAtURL:installCopy error:NULL];
    }
}
