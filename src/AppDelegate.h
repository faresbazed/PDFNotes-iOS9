#import <UIKit/UIKit.h>

@class LibraryViewController;
@class PDFAppUpdater;

@interface AppDelegate : UIResponder <UIApplicationDelegate>

@property (nonatomic, strong) UIWindow *window;
@property (nonatomic, strong) UINavigationController *nav;
@property (nonatomic, strong) LibraryViewController *library;
@property (nonatomic, strong) PDFAppUpdater *updater;

@end
