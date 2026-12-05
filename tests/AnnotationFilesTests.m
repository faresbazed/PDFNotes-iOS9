#import "AnnotationFiles.h"
#include <stdio.h>

static int failures;
static void Check(BOOL ok, const char *name) {
    printf("%s %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok) failures++;
}
static NSString *File(NSString *docs, NSString *key) {
    return [[docs stringByAppendingPathComponent:@"Annotations"] stringByAppendingPathComponent:[key stringByAppendingPathExtension:@"plist"]];
}
static void Write(NSString *path) {
    [@"fixture" writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:NULL];
}
int main(void) {
    @autoreleasepool {
        NSFileManager *fm = [NSFileManager defaultManager];
        NSString *docs = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
        [fm createDirectoryAtPath:[docs stringByAppendingPathComponent:@"Annotations"] withIntermediateDirectories:YES attributes:nil error:NULL];
        [fm createDirectoryAtPath:[docs stringByAppendingPathComponent:@"Course"] withIntermediateDirectories:YES attributes:nil error:NULL];
        NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
        [defaults removeObjectForKey:@"annotationKeysPercentEscapedV1"];
        NSString *nested = [docs stringByAppendingPathComponent:@"Course/Lecture.pdf"];
        NSString *root = [docs stringByAppendingPathComponent:@"Course__Lecture.pdf"];
        NSString *folder = [docs stringByAppendingPathComponent:@"Course"];
        NSString *renamed = [docs stringByAppendingPathComponent:@"Renamed"];
        NSString *nk = PDFAnnotationKey(nested, docs);
        NSString *rk = PDFAnnotationKey(root, docs);
        Check(![nk isEqual:rk], "distinct keys");
        Check([PDFAnnotationKey([docs stringByAppendingPathComponent:@"A%2FB/C.pdf"], docs) isEqual:@"A%252FB%2FC.pdf"], "percent escaped before slash");
        Write(File(docs, rk)); Write(File(docs, nk));
        [defaults setInteger:0 forKey:@"lastPage.Course%2FLecture.pdf"];
        [defaults setInteger:3 forKey:@"lastPage.Course__Lecture.pdf"];
        PDFDeleteAnnotations(folder, YES, docs, defaults);
        Check([fm fileExistsAtPath:File(docs, rk)] && ![fm fileExistsAtPath:File(docs, @"Course%2FLecture.pdf")], "folder delete preserves root");
        Check(![defaults objectForKey:@"lastPage.Course%2FLecture.pdf"] && [defaults integerForKey:@"lastPage.Course__Lecture.pdf"] == 3, "folder delete defaults isolated");
        Write(File(docs, rk)); Write(File(docs, nk));
        [defaults setInteger:0 forKey:@"lastPage.Course%2FLecture.pdf"];
        PDFMoveAnnotations(folder, renamed, YES, docs, defaults);
        Check([fm fileExistsAtPath:File(docs, rk)] && [fm fileExistsAtPath:File(docs, @"Renamed%2FLecture.pdf")], "folder rename preserves root");
        Check([defaults objectForKey:@"lastPage.Renamed%2FLecture.pdf"] && ![defaults objectForKey:@"lastPage.Course%2FLecture.pdf"] && [defaults integerForKey:@"lastPage.Course__Lecture.pdf"] == 3, "folder rename defaults isolated");
        Write(nested); Write(root);
        Write([docs stringByAppendingPathComponent:@"Course/Only.pdf"]);
        Write(File(docs, @"Course__Only.pdf"));
        Write([docs stringByAppendingPathComponent:@"Course/Existing.pdf"]);
        Write(File(docs, @"Course__Existing.pdf"));
        [@"new" writeToFile:File(docs, @"Course%2FExisting.pdf") atomically:YES encoding:NSUTF8StringEncoding error:NULL];
        [defaults setInteger:5 forKey:@"lastPage.Course__Only.pdf"];
        Write([docs stringByAppendingPathComponent:@"Root.pdf"]); Write(File(docs, @"Root.pdf"));
        [defaults setInteger:7 forKey:@"lastPage.Course__Lecture.pdf"];
        PDFMigrateAnnotations(docs, defaults);
        Check([fm fileExistsAtPath:File(docs, @"Course%2FLecture.pdf")] && [fm fileExistsAtPath:File(docs, rk)], "migration copies shared legacy to both claimants");
        Check([PDFAnnotationKey([docs stringByAppendingPathComponent:@"Root.pdf"], docs) isEqual:@"Root.pdf"] && [fm fileExistsAtPath:File(docs, @"Root.pdf")], "root-only key unchanged");
        Check([defaults integerForKey:@"lastPage.Course%2FLecture.pdf"] == 7 && [defaults integerForKey:@"lastPage.Course__Lecture.pdf"] == 7, "lastPage migration preserves shared root");
        Check([fm fileExistsAtPath:File(docs, @"Course%2FOnly.pdf")] && ![fm fileExistsAtPath:File(docs, @"Course__Only.pdf")] && [defaults integerForKey:@"lastPage.Course%2FOnly.pdf"] == 5 && ![defaults objectForKey:@"lastPage.Course__Only.pdf"], "unclaimed legacy keys removed");
        Check([[NSString stringWithContentsOfFile:File(docs, @"Course%2FExisting.pdf") encoding:NSUTF8StringEncoding error:NULL] isEqual:@"new"], "migration preserves existing destination");
        [fm removeItemAtPath:File(docs, @"Course%2FLecture.pdf") error:NULL];
        PDFMigrateAnnotations(docs, defaults);
        Check(![fm fileExistsAtPath:File(docs, @"Course%2FLecture.pdf")] && [defaults boolForKey:@"annotationKeysPercentEscapedV1"], "second migration is no-op");
        Check([PDFAnnotationKey(nil, docs) isEqual:@"untitled.pdf"], "empty path");
        PDFDeleteAnnotations(@"/outside", YES, docs, defaults);
        PDFMoveAnnotations(@"/outside", renamed, YES, docs, defaults);
        Check([fm fileExistsAtPath:File(docs, rk)], "outside paths ignored");
        [defaults removeObjectForKey:@"annotationKeysPercentEscapedV1"];
        Write([docs stringByAppendingPathComponent:@"Course%2FLecture.pdf"]);
        [@"nested" writeToFile:File(docs, @"Course__Lecture.pdf") atomically:YES encoding:NSUTF8StringEncoding error:NULL];
        [@"percent-root" writeToFile:File(docs, @"Course%2FLecture.pdf") atomically:YES encoding:NSUTF8StringEncoding error:NULL];
        [defaults setInteger:11 forKey:@"lastPage.Course__Lecture.pdf"];
        [defaults setInteger:22 forKey:@"lastPage.Course%2FLecture.pdf"];
        PDFMigrateAnnotations(docs, defaults);
        Check([[NSString stringWithContentsOfFile:File(docs, @"Course%2FLecture.pdf") encoding:NSUTF8StringEncoding error:NULL] isEqual:@"nested"] &&
              [[NSString stringWithContentsOfFile:File(docs, @"Course%252FLecture.pdf") encoding:NSUTF8StringEncoding error:NULL] isEqual:@"percent-root"], "migration disambiguates destination that is another legacy file");
        Check([defaults integerForKey:@"lastPage.Course%2FLecture.pdf"] == 11 &&
              [defaults integerForKey:@"lastPage.Course%252FLecture.pdf"] == 22, "migration disambiguates destination that is another legacy default");
        [defaults removeObjectForKey:@"annotationKeysPercentEscapedV1"];
        [fm removeItemAtPath:File(docs, @"Course%252FLecture.pdf") error:NULL];
        [fm createDirectoryAtPath:File(docs, @"Course%252FLecture.pdf") withIntermediateDirectories:NO attributes:nil error:NULL];
        [@"percent-root" writeToFile:File(docs, @"Course%2FLecture.pdf") atomically:YES encoding:NSUTF8StringEncoding error:NULL];
        [defaults setInteger:22 forKey:@"lastPage.Course%2FLecture.pdf"];
        [defaults removeObjectForKey:@"lastPage.Course%252FLecture.pdf"];
        PDFMigrateAnnotations(docs, defaults);
        Check([[NSString stringWithContentsOfFile:File(docs, @"Course%2FLecture.pdf") encoding:NSUTF8StringEncoding error:NULL] isEqual:@"percent-root"] &&
              [defaults integerForKey:@"lastPage.Course%2FLecture.pdf"] == 22 &&
              ![defaults boolForKey:@"annotationKeysPercentEscapedV1"], "failed migration preserves legacy destination and allows retry");
        [fm removeItemAtPath:File(docs, @"Course%252FLecture.pdf") error:NULL];
        PDFMigrateAnnotations(docs, defaults);
        Check([[NSString stringWithContentsOfFile:File(docs, @"Course%252FLecture.pdf") encoding:NSUTF8StringEncoding error:NULL] isEqual:@"percent-root"] &&
              [defaults integerForKey:@"lastPage.Course%252FLecture.pdf"] == 22 &&
              [defaults integerForKey:@"lastPage.Course%2FLecture.pdf"] == 11 &&
              [defaults boolForKey:@"annotationKeysPercentEscapedV1"], "migration retries after destination obstruction removed");
        [fm removeItemAtPath:docs error:NULL];
        for (NSString *key in @[@"annotationKeysPercentEscapedV1", @"lastPage.Course__Lecture.pdf", @"lastPage.Course%2FLecture.pdf", @"lastPage.Course%252FLecture.pdf", @"lastPage.Renamed%2FLecture.pdf", @"lastPage.Course%2FOnly.pdf"]) [defaults removeObjectForKey:key];
    }
    @autoreleasepool {
        NSFileManager *fm = [NSFileManager defaultManager];
        NSString *docs = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
        for (NSString *dir in @[@"Annotations", @"Course", @"Other"]) {
            [fm createDirectoryAtPath:[docs stringByAppendingPathComponent:dir] withIntermediateDirectories:YES attributes:nil error:NULL];
        }
        NSString *root = [docs stringByAppendingPathComponent:@"Lecture.pdf"];
        NSString *course = [docs stringByAppendingPathComponent:@"Course/Lecture.pdf"];
        NSString *other = [docs stringByAppendingPathComponent:@"Other/Lecture.pdf"];
        NSString *legacy = File(docs, @"Lecture.pdf");
        Write(course);
        Write(legacy);
        Check([PDFLegacyAnnotationFile(course, docs) isEqual:legacy], "moved document keeps its legacy basename annotations");
        Write(root);
        Check(PDFLegacyAnnotationFile(root, docs) == nil, "root document reads its own file, not a fallback");
        Check(PDFLegacyAnnotationFile(course, docs) == nil, "new subfolder document ignores root document's annotations");
        [fm removeItemAtPath:root error:NULL];
        Write(other);
        Check(PDFLegacyAnnotationFile(course, docs) == nil && PDFLegacyAnnotationFile(other, docs) == nil, "ambiguous legacy basename is not shared");
        [fm removeItemAtPath:docs error:NULL];
    }
    @autoreleasepool {
        NSFileManager *fm = [NSFileManager defaultManager];
        NSString *docs = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
        for (NSString *dir in @[@"Annotations", @"A", @"B"])
            [fm createDirectoryAtPath:[docs stringByAppendingPathComponent:dir] withIntermediateDirectories:YES attributes:nil error:NULL];
        NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
        [defaults setBool:YES forKey:@"annotationKeysPercentEscapedV1"];
        [defaults removeObjectForKey:@"annotationFilenamesBoundedV1"];
        NSString *a = [docs stringByAppendingPathComponent:@"A/Handout.pdf"];
        NSString *b = [docs stringByAppendingPathComponent:@"B/Handout.pdf"];
        NSString *renamed = [docs stringByAppendingPathComponent:@"A/Lesson.pdf"];
        Write(a);
        Write(File(docs, @"Handout.pdf"));
        Check(PDFMoveLibraryItem(a, renamed, NO, docs, defaults) &&
              [fm fileExistsAtPath:PDFAnnotationFile(renamed, docs)], "rename transfers uniquely owned filename-only annotations");
        Write(b);
        Check(PDFLegacyAnnotationFile(b, docs) == nil, "later same-name PDF cannot claim renamed document's legacy notes");
        Write(a);
        Write(File(docs, @"Handout.pdf"));
        Check(PDFMoveLibraryItem(a, [a stringByAppendingString:@".pdf"], NO, docs, defaults) &&
              PDFLegacyAnnotationFile(b, docs) == nil, "rename does not award an ambiguous basename file to the remaining PDF");

        NSString *parent = [docs stringByAppendingPathComponent:[@"x" stringByPaddingToLength:230 withString:@"x" startingAtIndex:0]];
        [fm createDirectoryAtPath:parent withIntermediateDirectories:NO attributes:nil error:NULL];
        NSString *near = [parent stringByAppendingPathComponent:@"PDF.pdf"];
        Write(near);
        NSString *old = File(docs, PDFAnnotationKey(near, docs));
        Write(old);
        PDFMigrateAnnotations(docs, defaults);
        Check(![fm fileExistsAtPath:old] && [fm fileExistsAtPath:PDFAnnotationFile(near, docs)],
              "migration moves previously valid long escaped filenames");
        NSString *restored = [parent stringByAppendingPathComponent:@"R.pdf"];
        Write(restored);
        NSString *restoredKey = PDFAnnotationKey(restored, docs);
        NSString *prior = File(docs, restoredKey);
        NSString *stale = File(docs, [restoredKey stringByReplacingOccurrencesOfString:@"%2F" withString:@"__"]);
        if (![@"newer" writeToFile:prior atomically:YES encoding:NSUTF8StringEncoding error:NULL] ||
            ![@"older" writeToFile:stale atomically:YES encoding:NSUTF8StringEncoding error:NULL]) abort();
        [defaults removeObjectForKey:@"annotationKeysPercentEscapedV1"];
        [defaults removeObjectForKey:@"annotationFilenamesBoundedV1"];
        PDFMigrateAnnotations(docs, defaults);
        Check([[NSString stringWithContentsOfFile:PDFAnnotationFile(restored, docs) encoding:NSUTF8StringEncoding error:NULL] isEqual:@"newer"],
              "restoring without defaults prefers the escaped sidecar over an older legacy copy");
        NSString *deep = [parent stringByAppendingPathComponent:@"Annotations/A much deeper folder"];
        [fm createDirectoryAtPath:deep withIntermediateDirectories:YES attributes:nil error:NULL];
        NSString *moved = [deep stringByAppendingPathComponent:@"Lesson.pdf"];
        Check([[PDFAnnotationKey(moved, docs) stringByAppendingPathExtension:@"plist"] lengthOfBytesUsingEncoding:NSUTF8StringEncoding] > 255 &&
              PDFMoveLibraryItem(renamed, moved, NO, docs, defaults) &&
              [fm fileExistsAtPath:PDFAnnotationFile(moved, docs)], "moving beyond the component limit preserves the sidecar");
        NSString *newParent = [docs stringByAppendingPathComponent:@"Short"];
        NSString *newMoved = [newParent stringByAppendingPathComponent:@"Annotations/A much deeper folder/Lesson.pdf"];
        NSString *hiddenName = [[@".z" stringByPaddingToLength:240 withString:@"z" startingAtIndex:0] stringByAppendingPathExtension:@"pdf"];
        NSString *hidden = [parent stringByAppendingPathComponent:hiddenName];
        NSString *newHidden = [newParent stringByAppendingPathComponent:hiddenName];
        Write(hidden); Write(PDFAnnotationFile(hidden, docs));
        Check(PDFMoveLibraryItem(parent, newParent, YES, docs, defaults) &&
              ![fm fileExistsAtPath:PDFAnnotationFile(moved, docs)] &&
              [fm fileExistsAtPath:PDFAnnotationFile(newMoved, docs)], "folder rename relocates bounded sidecars");
        Check([fm fileExistsAtPath:newHidden] && ![fm fileExistsAtPath:PDFAnnotationFile(hidden, docs)] &&
              [fm fileExistsAtPath:PDFAnnotationFile(newHidden, docs)], "folder rename relocates hidden notebooks' bounded sidecars");
        Write(PDFAnnotationFile(newHidden, docs));
        NSString *longPDF = [newParent stringByAppendingPathComponent:[[@"z" stringByPaddingToLength:240 withString:@"z" startingAtIndex:0] stringByAppendingPathExtension:@"pdf"]];
        Write(longPDF); Write(PDFAnnotationFile(longPDF, docs));
        Check(PDFDeleteLibraryItem(newParent, YES, docs, defaults, NULL) &&
              ![fm fileExistsAtPath:PDFAnnotationFile(longPDF, docs)], "folder deletion removes bounded sidecars");
        Check(![fm fileExistsAtPath:PDFAnnotationFile(newHidden, docs)], "folder deletion removes hidden notebooks' bounded sidecars");
        [fm removeItemAtPath:docs error:NULL];
        [defaults removeObjectForKey:@"annotationKeysPercentEscapedV1"];
        [defaults removeObjectForKey:@"annotationFilenamesBoundedV1"];
    }
    printf("%d failure(s)\n", failures);
    return failures ? 1 : 0;
}
