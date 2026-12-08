#import <UIKit/UIKit.h>

typedef NS_ENUM(NSInteger, StrokeKind) {
    StrokeKindPen    = 0,
    StrokeKindMarker = 1,
};

@interface Stroke : NSObject <NSCopying>

@property (nonatomic, assign) StrokeKind kind;
@property (nonatomic, strong) NSMutableArray<NSValue *> *points; // Full-page normalized [0..1] top-left coords
@property (nonatomic, strong) UIColor *color;
@property (nonatomic, assign) CGFloat widthFraction; // Fraction of full untrimmed page width

- (CGFloat)alpha;
- (CGRect)normalizedBounds;
- (void)invalidateBounds;
- (void)addNormalizedPoint:(CGPoint)pt;
- (NSDictionary *)toDictionary;
+ (instancetype)fromDictionary:(NSDictionary *)dict;
- (UIBezierPath *)pathWithPointMap:(CGPoint (^)(CGPoint))pointMap;

@end

@interface TextNote : NSObject <NSCopying>

@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, assign) CGPoint normalizedPosition; // Full-page normalized [0..1] top-left coords
@property (nonatomic, copy) NSString *text;
@property (nonatomic, strong) UIColor *color;
@property (nonatomic, assign) CGFloat fontSize;

- (NSDictionary *)toDictionary;
+ (instancetype)fromDictionary:(NSDictionary *)dict;

@end

enum { PDFEditAllPages = -1 };

@interface PDFAnnotationSnapshot : NSObject
- (NSArray<Stroke *> *)strokesForPage:(NSInteger)pageIndex;
- (NSArray<TextNote *> *)notesForPage:(NSInteger)pageIndex;
@end

// Posted on the main thread, with the store as object, when saveFailing changes.
extern NSString *const PDFAnnotationSaveStateDidChangeNotification;
// Seconds before the store retries by itself after `failures` failed saves in a row: 2, 4, 8, 16, then 30.
NSTimeInterval PDFAnnotationSaveRetryDelay(NSUInteger failures);

@interface AnnotationStore : NSObject

@property (nonatomic, copy, readonly) NSString *pdfPath;
@property (nonatomic, copy, readonly) NSString *annotationKey;
@property (nonatomic, assign) NSInteger lastPageIndex;

- (instancetype)initWithPDFPath:(NSString *)pdfPath;

// Strokes returned by the store are read-only; submit changes with the mutation methods.
- (NSArray<Stroke *> *)strokesForPage:(NSInteger)pageIndex;
- (PDFAnnotationSnapshot *)exportSnapshot;
- (BOOL)hasAnnotationsOnPage:(NSInteger)pageIndex;
- (BOOL)hasAnnotations;
- (NSUInteger)annotatedPageCount;
- (void)addStroke:(Stroke *)stroke onPage:(NSInteger)pageIndex;
- (void)replaceStrokes:(NSArray<Stroke *> *)strokes onPage:(NSInteger)pageIndex;
- (void)clearPage:(NSInteger)pageIndex;
- (void)clearAllAnnotations;

// Text Notes
- (NSArray<TextNote *> *)notesForPage:(NSInteger)pageIndex;
- (void)saveNote:(TextNote *)note onPage:(NSInteger)pageIndex;
- (void)deleteNoteWithID:(NSString *)noteID onPage:(NSInteger)pageIndex;
- (void)moveNoteWithID:(NSString *)noteID toNormalizedPosition:(CGPoint)pos onPage:(NSInteger)pageIndex recordUndo:(BOOL)recordUndo;

// Bookmarks
- (BOOL)isPageBookmarked:(NSInteger)pageIndex;
- (BOOL)toggleBookmarkForPage:(NSInteger)pageIndex;
- (NSIndexSet *)bookmarkedPages;
- (NSIndexSet *)annotatedPages;

// Multi-step Undo / Redo (covers Pen, Marker, Eraser, Clear Page, and Text Notes)
- (BOOL)canUndo;
- (BOOL)canRedo;
// Return a page index, PDFEditAllPages for a document edit, or NSNotFound.
- (NSInteger)undoReturningPage;
- (NSInteger)redoReturningPage;

// Persistence
- (void)markDirty;
- (BOOL)flushSynchronously;
// YES from a failed save until the next successful one. Unsaved edits stay in memory and are retried.
@property (nonatomic, readonly) BOOL saveFailing;
@property (nonatomic, readonly) NSError *lastSaveError;

// Library file management helpers
+ (NSString *)documentsDirectory;
+ (NSString *)annotationKeyForPDFPath:(NSString *)pdfPath;
+ (void)migrateLegacyAnnotationKeysIfNeeded;
+ (NSString *)annotationFilePathForPDFPath:(NSString *)pdfPath;
+ (BOOL)hasSavedAnnotationsForPDFPath:(NSString *)pdfPath;
+ (NSInteger)savedLastPageForPDFPath:(NSString *)pdfPath;
+ (BOOL)deleteLibraryItemAtPath:(NSString *)itemPath isDirectory:(BOOL)isDirectory error:(NSError **)error;
+ (BOOL)moveLibraryItemFromPath:(NSString *)oldPath toPath:(NSString *)newPath isDirectory:(BOOL)isDirectory;

@end

@interface PDFWeakTimerTarget : NSObject
+ (NSTimer *)scheduledTimerWithTimeInterval:(NSTimeInterval)ti
                                     target:(id)target
                                   selector:(SEL)selector
                                    repeats:(BOOL)repeats;
@end
