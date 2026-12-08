#import <Foundation/Foundation.h>
#if defined(__APPLE__)
#import <CoreGraphics/CGBase.h>
#endif

// UIKit-free design tokens so contrast and layout rules are testable on the host.

typedef struct { CGFloat r, g, b, a; } PDFRGBA;

typedef NS_ENUM(NSInteger, PDFColorRole) {
    // Light chrome: library, page browser.
    PDFColorBackground,
    PDFColorSurface,
    PDFColorTextPrimary,
    PDFColorTextSecondary,
    PDFColorAccent,
    PDFColorAccentFill,
    PDFColorSeparator,
    PDFColorDanger,
    // Dark chrome: reader dock, panels, page pill.
    PDFColorChromeSurface,
    PDFColorChromePanel,
    PDFColorChromeBorder,
    PDFColorChromeContent,
    PDFColorChromeContentSecondary,
    PDFColorChromeBookmark,
    PDFColorChromeScrim,
    PDFColorRoleCount
};

PDFRGBA PDFColorToken(PDFColorRole role);
PDFRGBA PDFCompositeOver(PDFRGBA top, PDFRGBA opaqueBottom);
// WCAG 2 contrast ratio between two opaque colors.
CGFloat PDFContrastRatio(PDFRGBA a, PDFRGBA b);

typedef NS_ENUM(NSInteger, PDFTypeRole) {
    PDFTypeTitle,
    PDFTypeBody,
    PDFTypeBodyStrong,
    PDFTypeMeta,
    PDFTypeBadge,
    PDFTypeControl,
    PDFTypeDockCaption,
};

// sizeStep: 0 is the system default text size; negative is smaller, positive larger.
CGFloat PDFTypePointSize(PDFTypeRole role, NSInteger sizeStep);
BOOL PDFTypeIsBold(PDFTypeRole role);

extern const CGFloat PDFSpaceHalf;   // 4
extern const CGFloat PDFSpace1;      // 8
extern const CGFloat PDFSpace2;      // 16
extern const CGFloat PDFSpace3;      // 24
extern const CGFloat PDFRadiusControl;
extern const CGFloat PDFRadiusPanel;
extern const CGFloat PDFMinTouchTarget;

typedef struct {
    CGFloat buttonWidth;
    CGFloat buttonHeight;
    CGFloat separatorSlot;
    CGFloat inset;
    CGFloat contentWidth;
    CGFloat dockHeight;
} PDFDockMetrics;

// Buttons grow to fill the width up to a cap and never drop below the minimum touch target;
// when they cannot all fit, contentWidth exceeds availableWidth and the dock scrolls.
PDFDockMetrics PDFDockMetricsForWidth(CGFloat availableWidth, NSUInteger buttons, NSUInteger separators);
