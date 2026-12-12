#import "PDFTheme.h"

NSString *const PDFAppThemeDidChangeNotification = @"PDFAppThemeDidChangeNotification";
static NSString *const kPrefAppTheme = @"app.theme";

void PDFLoadAppTheme(void) {
    PDFSetCurrentAppTheme((PDFAppTheme)[[NSUserDefaults standardUserDefaults] integerForKey:kPrefAppTheme]);
}

void PDFApplyAppTheme(PDFAppTheme theme) {
    PDFSetCurrentAppTheme(theme);
    [[NSUserDefaults standardUserDefaults] setInteger:PDFCurrentAppTheme() forKey:kPrefAppTheme];
    [[NSNotificationCenter defaultCenter] postNotificationName:PDFAppThemeDidChangeNotification object:nil];
}

BOOL PDFAppThemeIsDark(void) {
    return PDFCurrentAppTheme() == PDFAppThemeMidnight;
}

void PDFStyleNavigationBar(UINavigationBar *bar) {
    bar.barStyle = PDFAppThemeIsDark() ? UIBarStyleBlack : UIBarStyleDefault;
    bar.barTintColor = PDFColor(PDFColorSurface);
    bar.tintColor = PDFColor(PDFColorAccent);
    bar.titleTextAttributes = @{ NSForegroundColorAttributeName: PDFColor(PDFColorTextPrimary) };
}

UIColor *PDFColor(PDFColorRole role) {
    PDFRGBA c = PDFColorToken(role);
    return [UIColor colorWithRed:c.r green:c.g blue:c.b alpha:c.a];
}

static NSInteger PDFContentSizeStep(void) {
    static NSDictionary<NSString *, NSNumber *> *steps;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        steps = @{
            UIContentSizeCategoryExtraSmall: @(-3),
            UIContentSizeCategorySmall: @(-2),
            UIContentSizeCategoryMedium: @(-1),
            UIContentSizeCategoryLarge: @0,
            UIContentSizeCategoryExtraLarge: @1,
            UIContentSizeCategoryExtraExtraLarge: @2,
            UIContentSizeCategoryExtraExtraExtraLarge: @3,
        };
    });
    NSString *category = [UIApplication sharedApplication].preferredContentSizeCategory;
    NSNumber *step = category ? steps[category] : nil;
    if (step) return step.integerValue;
    // Accessibility sizes are capped: rows and controls here have bounded heights.
    NSArray<NSString *> *accessibility = @[
        UIContentSizeCategoryAccessibilityMedium, UIContentSizeCategoryAccessibilityLarge,
        UIContentSizeCategoryAccessibilityExtraLarge, UIContentSizeCategoryAccessibilityExtraExtraLarge,
        UIContentSizeCategoryAccessibilityExtraExtraExtraLarge,
    ];
    return (category && [accessibility containsObject:category]) ? 4 : 0;
}

UIFont *PDFFont(PDFTypeRole role) {
    CGFloat size = PDFTypePointSize(role, PDFContentSizeStep());
    if (role == PDFTypeDockCaption) return [UIFont systemFontOfSize:size weight:UIFontWeightMedium];
    return PDFTypeIsBold(role) ? [UIFont boldSystemFontOfSize:size] : [UIFont systemFontOfSize:size];
}

@implementation PDFHitButton

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    UIEdgeInsets o = _hitOutsets;
    CGRect area = UIEdgeInsetsInsetRect(self.bounds, UIEdgeInsetsMake(-o.top, -o.left, -o.bottom, -o.right));
    return CGRectContainsPoint(area, point);
}

@end
