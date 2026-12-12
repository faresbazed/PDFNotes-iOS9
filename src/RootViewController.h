#import <UIKit/UIKit.h>

@class LibraryViewController;

// Library sidebar beside the navigation stack. The sidebar slides away while a document is open
// and is not used on screens too narrow for it.
@interface PDFRootViewController : UIViewController

- (instancetype)initWithNavigationController:(UINavigationController *)nav library:(LibraryViewController *)library;

@end
