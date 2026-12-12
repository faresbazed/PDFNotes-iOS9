#import <Foundation/Foundation.h>
#if defined(__APPLE__)
#import <CoreGraphics/CGBase.h>
#endif

// UIKit-free design tokens so contrast and layout rules are testable on the host.

typedef struct { CGFloat r, g, b, a; } PDFRGBA;

// The app-wide look, chosen in the library sidebar. Separate from the reader's page tint (PDFReadingTheme).
typedef NS_ENUM(NSInteger, PDFAppTheme) {
    PDFAppThemePaper = 0,   // light
    PDFAppThemeMidnight = 1, // dark
    PDFAppThemeCount
};

PDFAppTheme PDFCurrentAppTheme(void);
void PDFSetCurrentAppTheme(PDFAppTheme theme);

typedef NS_ENUM(NSInteger, PDFColorRole) {
    // Library, sidebar, page browser.
    PDFColorBackground,
    PDFColorSurface,
    PDFColorTextPrimary,
    PDFColorTextSecondary,
    PDFColorAccent,
    PDFColorAccentFill,
    PDFColorSeparator,
    PDFColorDanger,
    PDFColorOnAccent,        // text and icons on an accent-filled control
    PDFColorCanvas,          // behind the pages in the reader
    // Reader chrome: tool rail, panels, page pill.
    PDFColorChromeSurface,
    PDFColorChromePanel,
    PDFColorChromeBorder,
    PDFColorChromeContent,
    PDFColorChromeContentSecondary,
    PDFColorChromeBookmark,
    PDFColorChromeScrim,
    PDFColorChromeFill,      // quiet button fill on a panel
    PDFColorRoleCount
};

PDFRGBA PDFColorTokenForTheme(PDFColorRole role, PDFAppTheme theme);
// The color in the current theme.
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
    CGFloat buttonLength;   // along the rail
    CGFloat separatorSlot;
    CGFloat inset;
    CGFloat contentLength;
    CGFloat railWidth;
} PDFRailMetrics;

// The reader's tools run down the left edge. Buttons grow to fill the height up to a cap and never
// drop below the minimum touch target; when they cannot all fit, contentLength exceeds
// availableHeight and the rail scrolls.
PDFRailMetrics PDFRailMetricsForHeight(CGFloat availableHeight, NSUInteger buttons, NSUInteger separators);

// Library grid: as many columns as fit at the minimum cell width, sharing the row evenly.
typedef struct {
    NSUInteger columns;
    CGFloat cellWidth;
    CGFloat coverHeight;
} PDFGridMetrics;

PDFGridMetrics PDFGridMetricsForWidth(CGFloat availableWidth);
extern const CGFloat PDFSidebarWidth;
