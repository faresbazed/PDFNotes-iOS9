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

    for (NSInteger theme = 0; theme < PDFAppThemeCount; theme++) {
        PDFSetCurrentAppTheme((PDFAppTheme)theme);
        printf("theme %ld\n", (long)theme);
        PDFRGBA surface = PDFColorToken(PDFColorSurface), background = PDFColorToken(PDFColorBackground);
        Check(Contrast(PDFColorTextPrimary, surface) >= 4.5 && Contrast(PDFColorTextPrimary, background) >= 4.5,
              "primary text is readable on library surfaces");
        Check(Contrast(PDFColorTextSecondary, surface) >= 4.5 && Contrast(PDFColorTextSecondary, background) >= 4.5,
              "secondary text is readable on library surfaces");
        Check(Contrast(PDFColorAccent, surface) >= 4.5 && Contrast(PDFColorAccent, background) >= 4.5,
              "accent text is readable on library surfaces");
        Check(Contrast(PDFColorAccent, PDFCompositeOver(PDFColorToken(PDFColorAccentFill), surface)) >= 4.5,
              "badge text is readable on its tinted fill");
        Check(Contrast(PDFColorOnAccent, PDFColorToken(PDFColorAccent)) >= 4.5,
              "captions are readable on the selected tool");
        Check(Contrast(PDFColorDanger, surface) >= 4.5, "danger color is readable on cards");

        // The rail is translucent, so check it over both a white page and the darkest reader backdrop.
        PDFRGBA overWhite = PDFCompositeOver(PDFColorToken(PDFColorChromeSurface), white);
        PDFRGBA overBlack = PDFCompositeOver(PDFColorToken(PDFColorChromeSurface), black);
        Check(Contrast(PDFColorChromeContent, overWhite) >= 4.5 && Contrast(PDFColorChromeContent, overBlack) >= 4.5,
              "rail icons and captions are readable over any page");
        PDFRGBA panel = PDFCompositeOver(PDFColorToken(PDFColorChromePanel), white);
        PDFRGBA panelOverBlack = PDFCompositeOver(PDFColorToken(PDFColorChromePanel), black);
        Check(Contrast(PDFColorChromeContentSecondary, panel) >= 4.5 &&
              Contrast(PDFColorChromeContentSecondary, panelOverBlack) >= 4.5,
              "secondary rail text is readable on panels");
        Check(Contrast(PDFColorChromeContent, PDFCompositeOver(PDFColorToken(PDFColorChromeFill), panel)) >= 4.5,
              "button text is readable on a quiet fill");
        Check(Contrast(PDFColorChromeBookmark, overWhite) >= 3.0 && Contrast(PDFColorChromeBookmark, overBlack) >= 3.0,
              "bookmark highlight stands out on the rail");

        BOOL inRange = YES;
        for (NSInteger role = 0; role < PDFColorRoleCount; role++) {
            PDFRGBA c = PDFColorToken((PDFColorRole)role);
            if (c.a <= 0 || c.a > 1 || c.r < 0 || c.r > 1 || c.g < 0 || c.g > 1 || c.b < 0 || c.b > 1) inRange = NO;
        }
        Check(inRange, "every color role has components in range");
    }
    PDFSetCurrentAppTheme((PDFAppTheme)99);
    Check(PDFCurrentAppTheme() == PDFAppThemePaper, "an unknown stored theme falls back to the light one");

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

    // iPad portrait and landscape heights minus the status bar and margins; 15 buttons, 3 separators.
    PDFRailMetrics portrait = PDFRailMetricsForHeight(980, 15, 3);
    Check(portrait.buttonLength == 52 && portrait.contentLength <= 980, "portrait rail buttons grow only to the cap");
    PDFRailMetrics landscape = PDFRailMetricsForHeight(724, 15, 3);
    Check(landscape.buttonLength >= PDFMinTouchTarget && landscape.contentLength <= 724,
          "every reader control fits in landscape at 44 pt or more");
    PDFRailMetrics shortRail = PDFRailMetricsForHeight(300, 15, 3);
    Check(shortRail.buttonLength == PDFMinTouchTarget && shortRail.contentLength > 300,
          "a short rail scrolls instead of shrinking controls");
    Check(portrait.railWidth >= PDFMinTouchTarget && landscape.railWidth == portrait.railWidth,
          "rail width is stable across rotation");
    PDFRailMetrics empty = PDFRailMetricsForHeight(748, 0, 0);
    Check(empty.buttonLength >= PDFMinTouchTarget && empty.contentLength == empty.inset * 2,
          "an empty rail has finite metrics");

    // Library width beside the sidebar in portrait and landscape.
    PDFGridMetrics gp = PDFGridMetricsForWidth(768 - PDFSidebarWidth), gl = PDFGridMetricsForWidth(1024 - PDFSidebarWidth);
    Check(gp.columns == 4 && gl.columns == 6, "the grid shows 4 covers across in portrait and 6 in landscape");
    Check(gp.cellWidth * gp.columns <= 768 - PDFSidebarWidth - 32 && gl.cellWidth * gl.columns <= 1024 - PDFSidebarWidth - 32,
          "grid cells fit between the side margins");
    PDFGridMetrics tiny = PDFGridMetricsForWidth(100);
    Check(tiny.columns == 1 && tiny.cellWidth > 0, "a very narrow grid keeps one column");

    if (failures) return 1;
    printf("Design token tests passed\n");
    return 0;
} }
