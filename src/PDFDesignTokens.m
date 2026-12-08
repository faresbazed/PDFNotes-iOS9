#import "PDFDesignTokens.h"
#include <math.h>

const CGFloat PDFSpaceHalf = 4.0f;
const CGFloat PDFSpace1 = 8.0f;
const CGFloat PDFSpace2 = 16.0f;
const CGFloat PDFSpace3 = 24.0f;
const CGFloat PDFRadiusControl = 8.0f;
const CGFloat PDFRadiusPanel = 14.0f;
const CGFloat PDFMinTouchTarget = 44.0f;

PDFRGBA PDFColorToken(PDFColorRole role) {
    switch (role) {
        case PDFColorBackground:             return (PDFRGBA){0.95f, 0.95f, 0.97f, 1.0f};
        case PDFColorSurface:                return (PDFRGBA){1.0f, 1.0f, 1.0f, 1.0f};
        case PDFColorTextPrimary:            return (PDFRGBA){0.10f, 0.10f, 0.10f, 1.0f};
        case PDFColorTextSecondary:          return (PDFRGBA){0.38f, 0.38f, 0.40f, 1.0f};
        case PDFColorAccent:                 return (PDFRGBA){0.06f, 0.38f, 0.82f, 1.0f};
        case PDFColorAccentFill:             return (PDFRGBA){0.06f, 0.38f, 0.82f, 0.12f};
        case PDFColorSeparator:              return (PDFRGBA){0.80f, 0.80f, 0.80f, 1.0f};
        case PDFColorDanger:                 return (PDFRGBA){0.80f, 0.16f, 0.14f, 1.0f};
        case PDFColorChromeSurface:          return (PDFRGBA){0.11f, 0.11f, 0.11f, 0.93f};
        case PDFColorChromePanel:            return (PDFRGBA){0.13f, 0.13f, 0.13f, 0.96f};
        case PDFColorChromeBorder:           return (PDFRGBA){1.0f, 1.0f, 1.0f, 0.16f};
        case PDFColorChromeContent:          return (PDFRGBA){0.92f, 0.92f, 0.92f, 1.0f};
        case PDFColorChromeContentSecondary: return (PDFRGBA){0.80f, 0.80f, 0.80f, 1.0f};
        case PDFColorChromeBookmark:         return (PDFRGBA){1.0f, 0.78f, 0.22f, 1.0f};
        case PDFColorChromeScrim:            return (PDFRGBA){0.10f, 0.10f, 0.10f, 0.86f};
        case PDFColorRoleCount:              break;
    }
    return (PDFRGBA){0.0f, 0.0f, 0.0f, 1.0f};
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
        // The dock has a fixed slot per caption, so it does not follow the text-size setting.
        case PDFTypeDockCaption: return 10.0f;
    }
    NSInteger step = MAX(-3, MIN(4, sizeStep));
    return MAX(11.0f, base + (CGFloat)step);
}

BOOL PDFTypeIsBold(PDFTypeRole role) {
    return role == PDFTypeTitle || role == PDFTypeBodyStrong || role == PDFTypeBadge || role == PDFTypeControl;
}

PDFDockMetrics PDFDockMetricsForWidth(CGFloat availableWidth, NSUInteger buttons, NSUInteger separators) {
    PDFDockMetrics m;
    m.separatorSlot = 7.0f;
    m.inset = 6.0f;
    m.buttonHeight = 50.0f;
    m.dockHeight = m.buttonHeight + 6.0f;
    CGFloat fixed = m.inset * 2.0f + m.separatorSlot * (CGFloat)separators;
    CGFloat fit = buttons > 0 ? floor((availableWidth - fixed) / (CGFloat)buttons) : PDFMinTouchTarget;
    m.buttonWidth = MAX(PDFMinTouchTarget, MIN(52.0f, fit));
    m.contentWidth = fixed + m.buttonWidth * (CGFloat)buttons;
    return m;
}
