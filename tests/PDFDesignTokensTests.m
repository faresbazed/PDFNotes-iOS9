#import "PDFDesignTokens.h"

static int failures;
static void Check(BOOL ok, const char *message) {
    printf("%s %s\n", ok ? "PASS" : "FAIL", message);
    if (!ok) failures++;
}

static CGFloat Contrast(PDFColorRole text, PDFRGBA background) {
    return PDFContrastRatio(PDFColorToken(text), background);
}

int main(void) { @autoreleasepool {
    PDFRGBA white = {1, 1, 1, 1}, black = {0, 0, 0, 1};
    Check(fabs(PDFContrastRatio(white, black) - 21.0) < 0.01 && fabs(PDFContrastRatio(white, white) - 1.0) < 0.001,
          "contrast ratio matches the WCAG endpoints and is symmetric");

    PDFRGBA surface = PDFColorToken(PDFColorSurface), background = PDFColorToken(PDFColorBackground);
    Check(Contrast(PDFColorTextPrimary, surface) >= 4.5 && Contrast(PDFColorTextPrimary, background) >= 4.5,
          "primary text is readable on library surfaces");
    Check(Contrast(PDFColorTextSecondary, surface) >= 4.5 && Contrast(PDFColorTextSecondary, background) >= 4.5,
          "secondary text is readable on library surfaces");
    Check(Contrast(PDFColorAccent, surface) >= 4.5 && Contrast(PDFColorAccent, background) >= 4.5,
          "accent text is readable on library surfaces");
    Check(Contrast(PDFColorAccent, PDFCompositeOver(PDFColorToken(PDFColorAccentFill), surface)) >= 4.5,
          "badge text is readable on its tinted fill");
    Check(PDFContrastRatio(white, PDFColorToken(PDFColorAccent)) >= 4.5,
          "white captions are readable on the selected tool");
    Check(Contrast(PDFColorDanger, surface) >= 4.5, "danger color is readable on white");

    // The dock is translucent, so check it over both a white page and the darkest reader backdrop.
    PDFRGBA overWhite = PDFCompositeOver(PDFColorToken(PDFColorChromeSurface), white);
    PDFRGBA overBlack = PDFCompositeOver(PDFColorToken(PDFColorChromeSurface), black);
    Check(Contrast(PDFColorChromeContent, overWhite) >= 4.5 && Contrast(PDFColorChromeContent, overBlack) >= 4.5,
          "dock icons and captions are readable over any page");
    PDFRGBA panel = PDFCompositeOver(PDFColorToken(PDFColorChromePanel), white);
    Check(Contrast(PDFColorChromeContentSecondary, panel) >= 4.5, "secondary dock text is readable on panels");
    Check(Contrast(PDFColorChromeBookmark, overWhite) >= 3.0, "bookmark highlight stands out on the dock");

    BOOL opaque = YES;
    for (NSInteger role = 0; role < PDFColorRoleCount; role++) {
        PDFRGBA c = PDFColorToken((PDFColorRole)role);
        if (c.a <= 0 || c.a > 1 || c.r < 0 || c.r > 1 || c.g < 0 || c.g > 1 || c.b < 0 || c.b > 1) opaque = NO;
    }
    Check(opaque, "every color role has components in range");

    Check(PDFTypePointSize(PDFTypeTitle, 0) == 16 && PDFTypePointSize(PDFTypeMeta, 0) == 13,
          "default text size uses the base type scale");
    Check(PDFTypePointSize(PDFTypeBadge, -3) >= 11 && PDFTypePointSize(PDFTypeMeta, -100) >= 11,
          "smallest text setting never drops below 11 pt");
    Check(PDFTypePointSize(PDFTypeTitle, 100) == PDFTypePointSize(PDFTypeTitle, 4) && PDFTypePointSize(PDFTypeTitle, 4) == 20,
          "largest text setting is capped");
    Check(PDFTypePointSize(PDFTypeDockCaption, 4) == PDFTypePointSize(PDFTypeDockCaption, -3),
          "dock captions keep one size so they fit their slot");
    Check(PDFTypeIsBold(PDFTypeTitle) && !PDFTypeIsBold(PDFTypeBody) && !PDFTypeIsBold(PDFTypeMeta),
          "titles are bold and body text is regular");

    // iPad portrait and landscape widths minus the 10 pt side margins; 15 buttons, 3 separators.
    PDFDockMetrics portrait = PDFDockMetricsForWidth(748, 15, 3);
    Check(portrait.buttonWidth >= PDFMinTouchTarget && portrait.buttonHeight >= PDFMinTouchTarget &&
          portrait.contentWidth <= 748, "every reader control fits in portrait at 44 pt or more");
    PDFDockMetrics landscape = PDFDockMetricsForWidth(1004, 15, 3);
    Check(landscape.buttonWidth == 52 && landscape.contentWidth <= 1004, "landscape buttons grow only to the cap");
    PDFDockMetrics narrow = PDFDockMetricsForWidth(300, 15, 3);
    Check(narrow.buttonWidth == PDFMinTouchTarget && narrow.contentWidth > 300,
          "a narrow dock scrolls instead of shrinking controls");
    Check(portrait.dockHeight >= portrait.buttonHeight && landscape.dockHeight == portrait.dockHeight,
          "dock height is stable across rotation");
    PDFDockMetrics empty = PDFDockMetricsForWidth(748, 0, 0);
    Check(empty.buttonWidth >= PDFMinTouchTarget && empty.contentWidth == empty.inset * 2,
          "an empty dock has finite metrics");

    if (failures) return 1;
    printf("Design token tests passed\n");
    return 0;
} }
