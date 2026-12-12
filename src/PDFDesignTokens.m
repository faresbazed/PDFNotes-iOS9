#import "PDFDesignTokens.h"
#include <math.h>

const CGFloat PDFSpaceHalf = 4.0f;
const CGFloat PDFSpace1 = 8.0f;
const CGFloat PDFSpace2 = 16.0f;
const CGFloat PDFSpace3 = 24.0f;
const CGFloat PDFRadiusControl = 8.0f;
const CGFloat PDFRadiusPanel = 14.0f;
const CGFloat PDFMinTouchTarget = 44.0f;

const CGFloat PDFSidebarWidth = 200.0f;

static PDFAppTheme gAppTheme = PDFAppThemePaper;

PDFAppTheme PDFCurrentAppTheme(void) { return gAppTheme; }

void PDFSetCurrentAppTheme(PDFAppTheme theme) {
    gAppTheme = (theme >= 0 && theme < PDFAppThemeCount) ? theme : PDFAppThemePaper;
}

static PDFRGBA Hex(unsigned rgb, CGFloat alpha) {
    return (PDFRGBA){((rgb >> 16) & 0xFF) / 255.0f, ((rgb >> 8) & 0xFF) / 255.0f, (rgb & 0xFF) / 255.0f, alpha};
}

static PDFRGBA PaperColor(PDFColorRole role) {
    switch (role) {
        case PDFColorBackground:             return Hex(0xF6F0E6, 1.0f);
        case PDFColorSurface:                return Hex(0xFFFBF4, 1.0f);
        case PDFColorTextPrimary:            return Hex(0x2B2118, 1.0f);
        case PDFColorTextSecondary:          return Hex(0x6B5E50, 1.0f);
        case PDFColorAccent:                 return Hex(0xAD4521, 1.0f);
        case PDFColorAccentFill:             return Hex(0xAD4521, 0.12f);
        case PDFColorSeparator:              return Hex(0xE4D9C8, 1.0f);
        case PDFColorDanger:                 return Hex(0xB3261E, 1.0f);
        case PDFColorOnAccent:               return Hex(0xFFFFFF, 1.0f);
        case PDFColorCanvas:                 return Hex(0xE6DAC6, 1.0f);
        case PDFColorChromeSurface:          return Hex(0xFFFBF4, 0.96f);
        case PDFColorChromePanel:            return Hex(0xFFFBF4, 0.98f);
        case PDFColorChromeBorder:           return Hex(0x2B2118, 0.16f);
        case PDFColorChromeContent:          return Hex(0x2B2118, 1.0f);
        case PDFColorChromeContentSecondary: return Hex(0x6B5E50, 1.0f);
        case PDFColorChromeBookmark:         return Hex(0xAD4521, 1.0f);
        case PDFColorChromeScrim:            return Hex(0x1A1A1A, 0.86f);
        case PDFColorChromeFill:             return Hex(0x2B2118, 0.07f);
        case PDFColorRoleCount:              break;
    }
    return (PDFRGBA){0.0f, 0.0f, 0.0f, 1.0f};
}

static PDFRGBA MidnightColor(PDFColorRole role) {
    switch (role) {
        case PDFColorBackground:             return Hex(0x0F1420, 1.0f);
        case PDFColorSurface:                return Hex(0x1A2132, 1.0f);
        case PDFColorTextPrimary:            return Hex(0xEEF2F8, 1.0f);
        case PDFColorTextSecondary:          return Hex(0x9AA6BA, 1.0f);
        case PDFColorAccent:                 return Hex(0x3DD6B5, 1.0f);
        case PDFColorAccentFill:             return Hex(0x3DD6B5, 0.16f);
        case PDFColorSeparator:              return Hex(0x2A3347, 1.0f);
        case PDFColorDanger:                 return Hex(0xFF7A70, 1.0f);
        case PDFColorOnAccent:               return Hex(0x062019, 1.0f);
        case PDFColorCanvas:                 return Hex(0x080B12, 1.0f);
        case PDFColorChromeSurface:          return Hex(0x1A2132, 0.95f);
        case PDFColorChromePanel:            return Hex(0x1E2638, 0.97f);
        case PDFColorChromeBorder:           return Hex(0xFFFFFF, 0.16f);
        case PDFColorChromeContent:          return Hex(0xEEF2F8, 1.0f);
        case PDFColorChromeContentSecondary: return Hex(0xB4BECE, 1.0f);
        case PDFColorChromeBookmark:         return Hex(0xFFC738, 1.0f);
        case PDFColorChromeScrim:            return Hex(0x1A1A1A, 0.86f);
        case PDFColorChromeFill:             return Hex(0xFFFFFF, 0.12f);
        case PDFColorRoleCount:              break;
    }
    return (PDFRGBA){0.0f, 0.0f, 0.0f, 1.0f};
}

PDFRGBA PDFColorTokenForTheme(PDFColorRole role, PDFAppTheme theme) {
    return theme == PDFAppThemeMidnight ? MidnightColor(role) : PaperColor(role);
}

PDFRGBA PDFColorToken(PDFColorRole role) {
    return PDFColorTokenForTheme(role, gAppTheme);
}

PDFRGBA PDFCompositeOver(PDFRGBA top, PDFRGBA bottom) {
    CGFloat a = top.a;
    return (PDFRGBA){top.r * a + bottom.r * (1.0f - a),
                     top.g * a + bottom.g * (1.0f - a),
                     top.b * a + bottom.b * (1.0f - a), 1.0f};
}

static double Linear(CGFloat c) {
    return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4);
}

static double Luminance(PDFRGBA c) {
    return 0.2126 * Linear(c.r) + 0.7152 * Linear(c.g) + 0.0722 * Linear(c.b);
}

CGFloat PDFContrastRatio(PDFRGBA a, PDFRGBA b) {
    double la = Luminance(a), lb = Luminance(b);
    return (CGFloat)((MAX(la, lb) + 0.05) / (MIN(la, lb) + 0.05));
}

CGFloat PDFTypePointSize(PDFTypeRole role, NSInteger sizeStep) {
    CGFloat base = 15.0f;
    switch (role) {
        case PDFTypeTitle:       base = 16.0f; break;
        case PDFTypeBody:        base = 15.0f; break;
        case PDFTypeBodyStrong:  base = 15.0f; break;
        case PDFTypeMeta:        base = 13.0f; break;
        case PDFTypeBadge:       base = 12.0f; break;
        case PDFTypeControl:     base = 14.0f; break;
        // The tool rail has a fixed slot per caption, so it does not follow the text-size setting.
        case PDFTypeDockCaption: return 10.0f;
    }
    NSInteger step = MAX(-3, MIN(4, sizeStep));
    return MAX(11.0f, base + (CGFloat)step);
}

BOOL PDFTypeIsBold(PDFTypeRole role) {
    return role == PDFTypeTitle || role == PDFTypeBodyStrong || role == PDFTypeBadge || role == PDFTypeControl;
}

PDFRailMetrics PDFRailMetricsForHeight(CGFloat availableHeight, NSUInteger buttons, NSUInteger separators) {
    PDFRailMetrics m;
    m.separatorSlot = 7.0f;
    m.inset = 6.0f;
    m.railWidth = 56.0f;
    CGFloat fixed = m.inset * 2.0f + m.separatorSlot * (CGFloat)separators;
    CGFloat fit = buttons > 0 ? floor((availableHeight - fixed) / (CGFloat)buttons) : PDFMinTouchTarget;
    m.buttonLength = MAX(PDFMinTouchTarget, MIN(52.0f, fit));
    m.contentLength = fixed + m.buttonLength * (CGFloat)buttons;
    return m;
}

PDFGridMetrics PDFGridMetricsForWidth(CGFloat availableWidth) {
    const CGFloat minCell = 132.0f;
    PDFGridMetrics g;
    CGFloat usable = MAX(minCell, availableWidth - PDFSpace2 * 2.0f);
    g.columns = MAX((NSUInteger)1, (NSUInteger)floor(usable / minCell));
    g.cellWidth = floor(usable / (CGFloat)g.columns);
    g.coverHeight = 132.0f;
    return g;
}
