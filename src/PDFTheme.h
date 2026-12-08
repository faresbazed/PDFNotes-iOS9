#import <UIKit/UIKit.h>
#import "PDFDesignTokens.h"

UIColor *PDFColor(PDFColorRole role);
// Follows the system text-size setting; re-query after UIContentSizeCategoryDidChangeNotification.
UIFont *PDFFont(PDFTypeRole role);

// A button whose touch area extends past its visible bounds.
@interface PDFHitButton : UIButton
@property (nonatomic) UIEdgeInsets hitOutsets;
@end
