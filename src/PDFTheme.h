#import <UIKit/UIKit.h>
#import "PDFDesignTokens.h"

extern NSString *const PDFAppThemeDidChangeNotification;

// Reads the saved theme; call once before any view is built.
void PDFLoadAppTheme(void);
// Saves the theme and posts PDFAppThemeDidChangeNotification.
void PDFApplyAppTheme(PDFAppTheme theme);
BOOL PDFAppThemeIsDark(void);
// Colors the bar to match the current theme.
void PDFStyleNavigationBar(UINavigationBar *bar);

UIColor *PDFColor(PDFColorRole role);
// Follows the system text-size setting; re-query after UIContentSizeCategoryDidChangeNotification.
UIFont *PDFFont(PDFTypeRole role);

// A button whose touch area extends past its visible bounds.
@interface PDFHitButton : UIButton
@property (nonatomic) UIEdgeInsets hitOutsets;
@end
