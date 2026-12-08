#import "AnnotationFiles.h"
#import "LibraryFiles.h"
#import <objc/runtime.h>
#include <sys/stat.h>
#include <unistd.h>

static int failures;
static void Check(BOOL ok, const char *message) {
    printf("%s %s\n", ok ? "PASS" : "FAIL", message);
    if (!ok) failures++;
}
static void Write(NSString *path, NSString *value) {
    if (![value writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:NULL]) abort();
}
static NSString *Read(NSString *path) {
    return [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:NULL];
}

static NSString *renameDuringCopy;
static NSString *renamedFolder;
static NSString *stagingFolder;

@interface NSFileManager (DuplicateRenameFixture)
- (BOOL)copyThenRenameItemAtPath:(NSString *)source toPath:(NSString *)destination error:(NSError **)error;
@end

@implementation NSFileManager (DuplicateRenameFixture)
- (BOOL)copyThenRenameItemAtPath:(NSString *)source toPath:(NSString *)destination error:(NSError **)error {
    BOOL copied = [self copyThenRenameItemAtPath:source toPath:destination error:error];
    if (copied && [source isEqual:[renameDuringCopy stringByAppendingPathComponent:@"Notes.pdf"]]) {
        stagingFolder = [[destination stringByDeletingLastPathComponent] copy];
        if (![self moveItemAtPath:renameDuringCopy toPath:renamedFolder error:NULL] ||
            ![self createDirectoryAtPath:renameDuringCopy withIntermediateDirectories:NO attributes:nil error:NULL]) abort();
    }
    return copied;
}
@end

int main(void) { @autoreleasepool {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *root = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
    NSString *docs = [root stringByAppendingPathComponent:@"Documents"];
    for (NSString *dir in @[@"Annotations", @"Class", @"Inbox/Folder", @"Inbox/Folder.pdf"]) {
        if (![fm createDirectoryAtPath:[docs stringByAppendingPathComponent:dir] withIntermediateDirectories:YES
                            attributes:nil error:NULL]) abort();
    }

    NSString *source = [docs stringByAppendingPathComponent:@"Inbox/Lecture.PDF"];
    NSString *existing = [docs stringByAppendingPathComponent:@"Lecture.PDF"];
    NSString *numbered = [docs stringByAppendingPathComponent:@"Lecture-2.PDF"];
    NSArray *ignored = @[@"Inbox/Folder/Work.pdf", @"Inbox/Folder.pdf/More.pdf", @"Inbox/title.txt", @"Inbox/.hidden.pdf"];
    for (NSString *name in ignored) Write([docs stringByAppendingPathComponent:name], @"keep");
    Write(source, @"incoming"); Write(existing, @"original");

    if (geteuid() != 0) {
        if (chmod(docs.fileSystemRepresentation, 0555)) abort();
        NSError *error = nil;
        Check(!PDFImportDocument(source, docs, &error) && error && [Read(source) isEqual:@"incoming"] &&
              ![fm fileExistsAtPath:numbered], "a failed handoff leaves the source in Inbox and returns an error");
        Check([PDFImportInboxDocuments(docs) isEqual:@[@"Lecture.PDF"]] && [Read(source) isEqual:@"incoming"],
              "a failed sweep also leaves the source for retry and names it");
        if (chmod(docs.fileSystemRepresentation, 0755)) abort();
    }
    Check(PDFImportInboxDocuments(docs).count == 0, "a successful sweep reports no failures");
    Check(!PDFInboxImportFailureMessage(@[]) && !PDFInboxImportFailureMessage(nil) &&
          [PDFInboxImportFailureMessage(@[@"A.pdf"]) hasPrefix:@"“A.pdf” could not be added to the library. It is kept"] &&
          [PDFInboxImportFailureMessage((@[@"A.pdf", @"B.pdf", @"C.pdf"])) hasPrefix:@"“A.pdf”, “B.pdf”, “C.pdf” could not be added to the library. They are kept"] &&
          [PDFInboxImportFailureMessage((@[@"A.pdf", @"B.pdf", @"C.pdf", @"D.pdf", @"E.pdf"])) hasPrefix:@"“A.pdf”, “B.pdf”, “C.pdf” and 2 more could not"],
          "the Inbox failure message names up to three files and counts the rest");
    Check([Read(existing) isEqual:@"original"] && [Read(numbered) isEqual:@"incoming"] &&
          ![fm fileExistsAtPath:source], "sweep moves a PDF once without overwriting its namesake");
    for (NSString *name in ignored) {
        Check([Read([docs stringByAppendingPathComponent:name]) isEqual:@"keep"], name.UTF8String);
    }

    NSString *external = [root stringByAppendingPathComponent:@"Lecture.PDF"];
    Write(external, @"external");
    NSString *copied = PDFImportDocument(external, docs, NULL);
    Check([copied.lastPathComponent isEqual:@"Lecture-3.PDF"] && [Read(copied) isEqual:@"external"] &&
          [Read(external) isEqual:@"external"], "external handoff copies rather than moving its source");
    NSError *copyError = nil;
    Check(!PDFImportDocument(external, existing, &copyError) && copyError && [Read(external) isEqual:@"external"],
          "unusable destination does not return an external source as a successful import");
    Check([PDFImportDocument(copied, docs, NULL) isEqual:copied], "open-in-place document is not copied again");
    NSString *noExt = [docs stringByAppendingPathComponent:@"Inbox/Untitled"];
    Write(noExt, @"PDF without extension");
    Check([PDFImportDocument(noExt, docs, NULL).lastPathComponent isEqual:@"Untitled.pdf"] &&
          ![fm fileExistsAtPath:noExt], "explicit Inbox handoff keeps the PDF extension fallback");

    NSString *duplicateSource = [docs stringByAppendingPathComponent:@"Duplicate.pdf"];
    NSString *duplicateNotes = [docs stringByAppendingPathComponent:@"Annotations/Duplicate.pdf.plist"];
    NSString *duplicateCopy = [docs stringByAppendingPathComponent:@"Duplicate-Copy.pdf"];
    NSString *duplicateCopyNotes = [docs stringByAppendingPathComponent:@"Annotations/Duplicate-Copy.pdf.plist"];
    Write(duplicateSource, @"pdf");
    Write(duplicateNotes, @"notes");
    Write(duplicateCopyNotes, @"existing notes");
    NSArray *beforeDuplicate = [fm contentsOfDirectoryAtPath:docs error:NULL];
    NSError *duplicateError = nil;
    Check(!PDFDuplicateDocument(duplicateSource, @"Duplicate-Copy.pdf", docs, &duplicateError) && duplicateError &&
          ![fm fileExistsAtPath:duplicateCopy] && [Read(duplicateCopyNotes) isEqual:@"existing notes"] &&
          [[NSSet setWithArray:beforeDuplicate] isEqual:[NSSet setWithArray:[fm contentsOfDirectoryAtPath:docs error:NULL]]],
          "failed duplicate preserves the destination sidecar and cleans staging");
    [fm removeItemAtPath:duplicateCopyNotes error:NULL];
    Check(PDFDuplicateDocument(duplicateSource, @"Duplicate-Copy.pdf", docs, NULL) &&
          [Read(duplicateCopy) isEqual:@"pdf"] && [Read(duplicateCopyNotes) isEqual:@"notes"] &&
          [Read(duplicateSource) isEqual:@"pdf"] && PDFDuplicateDocument(duplicateSource, @"Duplicate-Copy.pdf", docs, NULL) &&
          [Read([docs stringByAppendingPathComponent:@"Duplicate-Copy-2.pdf"]) isEqual:@"pdf"],
          "duplicate publishes the full PDF and its sidecar without replacing a previous copy");
    NSString *longFolder = [docs stringByAppendingPathComponent:[@"x" stringByPaddingToLength:230 withString:@"x" startingAtIndex:0]];
    if (![fm createDirectoryAtPath:longFolder withIntermediateDirectories:NO attributes:nil error:NULL]) abort();
    NSString *longSource = [longFolder stringByAppendingPathComponent:@"A.pdf"];
    NSString *longCopy = [longFolder stringByAppendingPathComponent:@"A-Copy.pdf"];
    Write(longSource, @"long-key pdf");
    Write(PDFPriorAnnotationFile(longSource, docs), @"pre-migration notes");
    Check(PDFDuplicateDocument(longSource, @"A-Copy.pdf", docs, NULL) &&
          [Read(longCopy) isEqual:@"long-key pdf"] &&
          [Read(PDFAnnotationFile(longCopy, docs)) isEqual:@"pre-migration notes"],
          "duplicate reads a prior escaped sidecar and writes the bounded sidecar");

    renameDuringCopy = [docs stringByAppendingPathComponent:@"Source Folder"];
    renamedFolder = [docs stringByAppendingPathComponent:@"Renamed Folder"];
    if (![fm createDirectoryAtPath:renameDuringCopy withIntermediateDirectories:NO attributes:nil error:NULL]) abort();
    NSString *movingSource = [renameDuringCopy stringByAppendingPathComponent:@"Notes.pdf"];
    Write(movingSource, @"original");
    Method copyMethod = class_getInstanceMethod([NSFileManager class], @selector(copyItemAtPath:toPath:error:));
    Method renameMethod = class_getInstanceMethod([NSFileManager class], @selector(copyThenRenameItemAtPath:toPath:error:));
    method_exchangeImplementations(copyMethod, renameMethod);
    duplicateError = nil;
    BOOL copiedAfterRename = PDFDuplicateDocument(movingSource, @"Notes-Copy.pdf", docs, &duplicateError);
    method_exchangeImplementations(copyMethod, renameMethod);
    Check(stagingFolder && !copiedAfterRename && duplicateError &&
          ![fm fileExistsAtPath:stagingFolder] &&
          [[fm contentsOfDirectoryAtPath:renameDuringCopy error:NULL] count] == 0 &&
          [[fm contentsOfDirectoryAtPath:renamedFolder error:NULL] isEqual:@[@"Notes.pdf"]] &&
          [Read([renamedFolder stringByAppendingPathComponent:@"Notes.pdf"]) isEqual:@"original"],
          "duplicate aborts and cleans staging when its folder is renamed and replaced during the copy");

    NSString *folder = [docs stringByAppendingPathComponent:@"Class"];
    NSString *pdf = [folder stringByAppendingPathComponent:@"Notes.pdf"];
    NSString *sidecar = [docs stringByAppendingPathComponent:@"Annotations/Class%2FNotes.pdf.plist"];
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSString *lastPage = @"lastPage.Class%2FNotes.pdf";
    [defaults setInteger:9 forKey:lastPage];
    Write(sidecar, @"annotations");
    NSError *deleteError = nil;
    Check(!PDFDeleteLibraryItem(pdf, NO, docs, defaults, &deleteError) && deleteError &&
          [Read(sidecar) isEqual:@"annotations"] && [defaults integerForKey:lastPage] == 9,
          "a failed stale-row delete preserves sidecar and reading position");
    Write(pdf, @"page");
    if (geteuid() != 0) {
        if (chmod(folder.fileSystemRepresentation, 0555)) abort();
        Check(!PDFDeleteLibraryItem(pdf, NO, docs, defaults, NULL) && [Read(pdf) isEqual:@"page"] &&
              [Read(sidecar) isEqual:@"annotations"] && [defaults integerForKey:lastPage] == 9,
              "a PDF that cannot be deleted retains its annotations and reading position");
        if (chmod(folder.fileSystemRepresentation, 0755)) abort();
    }
    Check(PDFDeleteLibraryItem(pdf, NO, docs, defaults, NULL) && ![fm fileExistsAtPath:pdf] &&
          ![fm fileExistsAtPath:sidecar] && ![defaults objectForKey:lastPage], "successful delete cleans associated state");
    Write(pdf, @"page"); Write(sidecar, @"annotations"); [defaults setInteger:2 forKey:lastPage];
    NSString *other = [folder stringByAppendingPathComponent:@"Handout.pdf"];
    NSString *legacy = [docs stringByAppendingPathComponent:@"Annotations/Handout.pdf.plist"];
    NSString *link = [docs stringByAppendingPathComponent:@"Handout.pdf"];
    Write(other, @"other PDF"); Write(legacy, @"legacy notes");
    if (![fm createSymbolicLinkAtPath:link withDestinationPath:pdf error:NULL]) abort();
    Check(PDFDeleteLibraryItem(link, NO, docs, defaults, NULL) && ![fm fileExistsAtPath:link] &&
          [Read(pdf) isEqual:@"page"] && [Read(sidecar) isEqual:@"annotations"] &&
          [PDFLegacyAnnotationFile(other, docs) isEqual:legacy] && [Read(legacy) isEqual:@"legacy notes"],
          "deleting a link preserves its target's notes and another PDF's legacy notes");
    if (geteuid() != 0) {
        if (chmod(docs.fileSystemRepresentation, 0555)) abort();
        Check(!PDFDeleteLibraryItem(folder, YES, docs, defaults, NULL) && [Read(pdf) isEqual:@"page"] &&
              [Read(sidecar) isEqual:@"annotations"] && [defaults integerForKey:lastPage] == 2,
              "failure to remove a folder from its parent does not partially delete its contents");
        if (chmod(docs.fileSystemRepresentation, 0755)) abort();
    }
    Check(PDFDeleteLibraryItem(folder, YES, docs, defaults, NULL) && ![fm fileExistsAtPath:folder] &&
          ![fm fileExistsAtPath:sidecar] && ![defaults objectForKey:lastPage], "successful folder deletion cleans child state");
    [defaults removeObjectForKey:lastPage];
    [fm removeItemAtPath:root error:NULL];
    return failures ? 1 : 0;
}}
