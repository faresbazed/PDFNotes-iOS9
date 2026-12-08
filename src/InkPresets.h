#import <Foundation/Foundation.h>
#if defined(__APPLE__)
#import <CoreGraphics/CGBase.h>
#endif

// UIKit-free named pen and marker presets, stored in NSUserDefaults so they are testable on the host.

extern const NSUInteger PDFInkPresetMaxCount;      // 12
extern const NSUInteger PDFInkPresetMaxNameLength; // 24

// Stroke width limits as a fraction of page width; the same range the style panel slider covers.
CGFloat PDFInkMinWidthFraction(BOOL marker);
CGFloat PDFInkMaxWidthFraction(BOOL marker);

@interface PDFInkPreset : NSObject {
    NSString *_name;
    BOOL _marker;
    CGFloat _red, _green, _blue, _widthFraction;
}
@property (nonatomic, copy) NSString *name;
@property (nonatomic, assign) BOOL marker;
@property (nonatomic, assign) CGFloat red, green, blue;
@property (nonatomic, assign) CGFloat widthFraction;
@end

typedef NS_ENUM(NSInteger, PDFInkPresetSaveResult) {
    PDFInkPresetSaved,
    PDFInkPresetInvalidName,
    PDFInkPresetNameExists,
    PDFInkPresetListFull,
};

// Trimmed with whitespace runs collapsed; nil when empty or longer than PDFInkPresetMaxNameLength.
NSString *PDFInkPresetCleanName(NSString *name);
// In saved order. Malformed, repeated and surplus stored entries are skipped; values are clamped.
NSArray<PDFInkPreset *> *PDFInkPresets(NSUserDefaults *defaults);
// Names match without regard to case. With replace, an existing preset of that name is overwritten in place.
PDFInkPresetSaveResult PDFSaveInkPreset(PDFInkPreset *preset, BOOL replace, NSUserDefaults *defaults);
BOOL PDFDeleteInkPreset(NSString *name, NSUserDefaults *defaults);
// First unused "Pen N" or "Marker N".
NSString *PDFInkPresetSuggestedName(BOOL marker, NSUserDefaults *defaults);
// "Name (Pen)" or "Name (Marker)".
NSString *PDFInkPresetMenuTitle(PDFInkPreset *preset);
