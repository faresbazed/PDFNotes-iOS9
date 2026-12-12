#import "AppDelegate.h"
#import "AppUpdater.h"
#import "LibraryViewController.h"
#import "LibraryFiles.h"
#import "Models.h"
#import "PDFTheme.h"
#import "RootViewController.h"

@implementation AppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    [AnnotationStore migrateLegacyAnnotationKeysIfNeeded];
    PDFLoadAppTheme();
    self.updater = [[PDFAppUpdater alloc] init];
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.library = [[LibraryViewController alloc] init];
    self.nav = [[UINavigationController alloc] initWithRootViewController:self.library];
    self.window.tintColor = PDFColor(PDFColorAccent);
    self.window.rootViewController = [[PDFRootViewController alloc] initWithNavigationController:self.nav library:self.library];
    [self.window makeKeyAndVisible];

    NSURL *launchURL = launchOptions[UIApplicationLaunchOptionsURLKey];
    if ([launchURL isKindOfClass:[NSURL class]]) {
        [self handleIncomingURL:launchURL];
    }
    return YES;
}

// iOS 9.0+ external file handoff
- (BOOL)application:(UIApplication *)app openURL:(NSURL *)url options:(NSDictionary<NSString *,id> *)options {
    return [self handleIncomingURL:url];
}

// Legacy iOS fallback
- (BOOL)application:(UIApplication *)application openURL:(NSURL *)url sourceApplication:(NSString *)sourceApplication annotation:(id)annotation {
    return [self handleIncomingURL:url];
}

- (void)application:(UIApplication *)application didRegisterUserNotificationSettings:(UIUserNotificationSettings *)settings {
    [self.updater notificationSettingsRegistered:settings];
}

- (BOOL)handleIncomingURL:(NSURL *)url {
    if (self.updater.isInstalling || !url || !url.isFileURL) return NO;
    if (![[NSFileManager defaultManager] fileExistsAtPath:url.path]) return NO;
    NSError *error = nil;
    NSString *finalPath = PDFImportDocument(url.path, [AnnotationStore documentsDirectory], &error);
    if (!finalPath) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Could Not Import PDF"
                                                                       message:[(error.localizedDescription ?: @"The file could not be copied into the library.")
                                                                                   stringByAppendingString:@"\n\nThe original file was not changed. Free some storage if the iPad is nearly full, then open it in PDF Notes again."]
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        UIViewController *presenter = self.nav;
        while (presenter.presentedViewController) presenter = presenter.presentedViewController;
        [presenter presentViewController:alert animated:YES completion:nil];
        return NO;
    }

    if (self.nav.presentedViewController) {
        [self.nav dismissViewControllerAnimated:NO completion:nil];
    }
    [self.nav popToRootViewControllerAnimated:NO];
    [self.library reloadFiles];
    [self.library openFileAtPath:finalPath];
    return YES;
}

@end
