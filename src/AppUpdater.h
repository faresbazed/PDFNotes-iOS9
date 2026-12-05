#import <UIKit/UIKit.h>

@interface PDFAppUpdater : NSObject
@property (nonatomic, readonly, getter=isInstalling) BOOL installing;
- (void)checkFrom:(UIViewController *)presenter sender:(UIBarButtonItem *)sender;
- (void)notificationSettingsRegistered:(UIUserNotificationSettings *)settings;
@end
