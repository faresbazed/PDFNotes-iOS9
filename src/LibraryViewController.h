#import <UIKit/UIKit.h>

// Posted when a library screen finishes listing its folder, so the sidebar can refresh.
extern NSString *const PDFLibraryDidChangeNotification;

@interface LibraryViewController : UIViewController

@property (nonatomic, copy, readonly) NSString *directoryPath;

- (instancetype)initWithDirectory:(NSString *)directoryPath;
- (void)reloadFiles;
- (void)openFileAtPath:(NSString *)pdfPath;

@property (nonatomic, readonly) BOOL showingFavorites;
- (void)setShowingFavorites:(BOOL)showingFavorites;
- (void)continueReadingTapped;
- (void)showRecentFromView:(UIView *)view rect:(CGRect)rect;
// YES while the sidebar offers Favorites, Continue Reading and Recent, so the bar does not repeat them.
@property (nonatomic) BOOL sidebarProvidesNavigation;

@end
