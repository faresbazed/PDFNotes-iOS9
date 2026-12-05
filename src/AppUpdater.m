#import "AppUpdater.h"
#import "UpdateInstaller.h"
#import "UpdateRelease.h"
#import <Security/Security.h>

static BOOL PDFUpdateTrustIsValid(SecTrustResultType result) {
    return result == kSecTrustResultProceed || result == kSecTrustResultUnspecified;
}

static BOOL PDFUpdateEvaluateTrust(SecTrustRef trust, NSArray<NSString *> *rootNames) {
    SecTrustResultType result;
    if (SecTrustEvaluate(trust, &result) != errSecSuccess) return NO;
    if (PDFUpdateTrustIsValid(result)) return YES;
    if (result != kSecTrustResultRecoverableTrustFailure) return NO;

    NSMutableArray *roots = [NSMutableArray array];
    for (NSString *name in rootNames) {
        NSURL *url = [[NSBundle mainBundle] URLForResource:name withExtension:@"der"];
        NSData *der = url ? [NSData dataWithContentsOfURL:url] : nil;
        if (!der) continue;
        id certificate = CFBridgingRelease(SecCertificateCreateWithData(NULL, (__bridge CFDataRef)der));
        if (certificate) [roots addObject:certificate];
    }
    // Keep URLSession's original SSL policy, including its hostname check.
    return roots.count && SecTrustSetAnchorCertificates(trust, (__bridge CFArrayRef)roots) == errSecSuccess &&
        SecTrustSetAnchorCertificatesOnly(trust, NO) == errSecSuccess &&
        SecTrustEvaluate(trust, &result) == errSecSuccess && PDFUpdateTrustIsValid(result);
}

@interface PDFAppUpdater () <NSURLSessionDownloadDelegate>
@end

@implementation PDFAppUpdater {
    __weak UIViewController *_presenter;
    __weak UIBarButtonItem *_sender;
    NSURLSession *_session;
    UIAlertController *_progress;
    NSDictionary *_update;
    NSURL *_ipa;
    BOOL _awaitingNotificationSettings;
    BOOL _installing;
}

- (BOOL)isInstalling {
    return _installing;
}

- (BOOL)canPresent {
    return _presenter.viewIfLoaded.window && _presenter.navigationController.topViewController == _presenter &&
        !_presenter.presentedViewController;
}

- (BOOL)progressIsVisible {
    return _progress && _presenter.presentedViewController == _progress && !_progress.isBeingDismissed;
}

- (void)removeStagedIPA {
    if (_ipa) {
        [[NSFileManager defaultManager] removeItemAtURL:[_ipa URLByDeletingLastPathComponent] error:NULL];
        _ipa = nil;
    }
}

- (void)reset {
    [_session invalidateAndCancel];
    _session = nil;
    _progress = nil;
    _update = nil;
    [self removeStagedIPA];
}

- (void)showTitle:(NSString *)title message:(NSString *)message {
    if (![self canPresent]) return;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message
                                                           preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [_presenter presentViewController:alert animated:YES completion:nil];
}

- (void)finishCheckWithTitle:(NSString *)title message:(NSString *)message {
    BOOL visible = [self progressIsVisible];
    [self reset];
    if (visible) {
        [_presenter dismissViewControllerAnimated:YES completion:^{
            [self showTitle:title message:message];
        }];
    }
}

- (void)checkFrom:(UIViewController *)presenter sender:(UIBarButtonItem *)sender {
    if (_installing || [self progressIsVisible]) return;
    [self reset];
    _presenter = presenter;
    _sender = sender;
    _progress = [UIAlertController alertControllerWithTitle:@"Checking for Updates…" message:@"Connecting to GitHub."
                                             preferredStyle:UIAlertControllerStyleAlert];
    __weak typeof(self) weakSelf = self;
    [_progress addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:^(UIAlertAction *action) {
        [weakSelf reset];
    }]];
    NSURLSessionConfiguration *config = [NSURLSessionConfiguration ephemeralSessionConfiguration];
    config.requestCachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
    config.timeoutIntervalForResource = 180;
    NSURLSession *session = [NSURLSession sessionWithConfiguration:config delegate:self delegateQueue:[NSOperationQueue mainQueue]];
    _session = session;
    [_presenter presentViewController:_progress animated:YES completion:^{
        if (session != self->_session) return;
        [[session dataTaskWithURL:[NSURL URLWithString:PDFUpdateReleaseEndpoint]
                 completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
            [self receivedRelease:data response:(NSHTTPURLResponse *)response error:error fromSession:session];
        }] resume];
    }];
}

- (void)receivedRelease:(NSData *)data response:(NSHTTPURLResponse *)response error:(NSError *)error
             fromSession:(NSURLSession *)session {
    if (session != _session) return;
    if (![self progressIsVisible]) { [self reset]; return; }
    if (error || response.statusCode != 200 || !data.length ||
        ![response.URL.absoluteString isEqual:PDFUpdateReleaseEndpoint]) {
        [self finishCheckWithTitle:@"Could Not Check for Updates"
                          message:@"PDF Notes couldn't reach the release on GitHub. Check your connection and try again."];
        return;
    }
    id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
    NSString *installed = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
    NSDictionary *update = nil;
    switch (PDFParseUpdateRelease(json, installed, &update)) {
        case PDFUpdateReleaseCurrent:
            [self finishCheckWithTitle:@"No Update Available" message:@"This copy is up to date."];
            return;
        case PDFUpdateReleaseMissingIPA:
            [self finishCheckWithTitle:@"No Update Package" message:@"The latest release has no PDFNotes.ipa attached."];
            return;
        case PDFUpdateReleaseInvalid:
            [self finishCheckWithTitle:@"Could Not Check for Updates" message:@"The GitHub release information could not be verified."];
            return;
        case PDFUpdateReleaseAvailable:
            break;
    }
    _update = update;
    _progress.title = @"Downloading Update…";
    _progress.message = @"0%";
    [[session downloadTaskWithURL:update[@"url"]] resume];
}

- (void)URLSession:(NSURLSession *)session didReceiveChallenge:(NSURLAuthenticationChallenge *)challenge
 completionHandler:(void (^)(NSURLSessionAuthChallengeDisposition, NSURLCredential *))completionHandler {
    NSURLProtectionSpace *space = challenge.protectionSpace;
    NSArray *rootNames = PDFUpdateTrustRootNames(space.host);
    if (![space.authenticationMethod isEqualToString:NSURLAuthenticationMethodServerTrust] || !rootNames.count) {
        completionHandler(NSURLSessionAuthChallengePerformDefaultHandling, nil);
        return;
    }
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        SecTrustRef trust = space.serverTrust;
        if (trust && PDFUpdateEvaluateTrust(trust, rootNames)) {
            completionHandler(NSURLSessionAuthChallengeUseCredential, [NSURLCredential credentialForTrust:trust]);
        } else {
            completionHandler(NSURLSessionAuthChallengeCancelAuthenticationChallenge, nil);
        }
    });
}

- (void)URLSession:(NSURLSession *)session downloadTask:(NSURLSessionDownloadTask *)downloadTask
      didWriteData:(int64_t)bytesWritten totalBytesWritten:(int64_t)written totalBytesExpectedToWrite:(int64_t)expected {
    if (session != _session) return;
    if (![self progressIsVisible]) { [self reset]; return; }
    int64_t size = [_update[@"size"] longLongValue];
    if (written > size) { [downloadTask cancel]; return; }
    _progress.message = [NSString stringWithFormat:@"%lld%%", (long long)(100 * written / size)];
}

- (void)URLSession:(NSURLSession *)session downloadTask:(NSURLSessionDownloadTask *)downloadTask
didFinishDownloadingToURL:(NSURL *)location {
    if (session != _session || ![self progressIsVisible] ||
        [(NSHTTPURLResponse *)downloadTask.response statusCode] != 200) return;
    NSFileManager *fm = [NSFileManager defaultManager];
    NSURL *directory = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:[NSUUID UUID].UUIDString]
                                   isDirectory:YES];
    if (![fm createDirectoryAtURL:directory withIntermediateDirectories:NO attributes:nil error:NULL]) return;
    _ipa = [directory URLByAppendingPathComponent:@"PDFNotes.ipa"];
    if (![fm moveItemAtURL:location toURL:_ipa error:NULL]) [self removeStagedIPA];
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    if (session != _session || ![task isKindOfClass:[NSURLSessionDownloadTask class]]) return;
    if (![self progressIsVisible]) { [self reset]; return; }
    if (error || !_ipa) {
        [self finishCheckWithTitle:@"Download Failed" message:@"The update could not be downloaded. Try again later."];
        return;
    }
    NSURL *ipa = _ipa;
    NSDictionary *update = _update;
    _progress.title = @"Verifying Update…";
    _progress.message = nil;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        BOOL verified = PDFVerifyUpdateIPA(ipa, update);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (session != self->_session) return;
            if (![self progressIsVisible]) { [self reset]; return; }
            if (!verified) {
                [self finishCheckWithTitle:@"Update Not Verified"
                                  message:@"The downloaded file did not match the PDF Notes release. Nothing was installed."];
                return;
            }
            self->_progress = nil;
            [self->_presenter dismissViewControllerAnimated:YES completion:^{
                [self confirmInstall];
            }];
        });
    });
}

- (void)confirmInstall {
    if (![self canPresent]) { [self reset]; return; }
    NSString *message = [NSString stringWithFormat:
        @"PDF Notes %@ is ready. This installs over the current app without deleting your library. Back up first. "
         "iOS may close PDF Notes during installation; tap its icon or the reopen notification afterward.", _update[@"version"]];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Install Update?" message:message
                                                           preferredStyle:UIAlertControllerStyleAlert];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:^(UIAlertAction *action) {
        [weakSelf reset];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Install" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [weakSelf requestInstall];
    }]];
    [_presenter presentViewController:alert animated:YES completion:nil];
}

- (void)requestInstall {
    _installing = YES;
    if (_presenter.presentedViewController) {
        [_presenter dismissViewControllerAnimated:YES completion:^{ [self beginInstall]; }];
    } else {
        [self beginInstall];
    }
}

- (void)beginInstall {
    if (![self canPresent]) {
        _installing = NO;
        [self reset];
        return;
    }
    _progress = [UIAlertController alertControllerWithTitle:@"Installing Update…" message:@"Keep PDF Notes open until iOS finishes."
                                            preferredStyle:UIAlertControllerStyleAlert];
    [_presenter presentViewController:_progress animated:YES completion:^{ [self prepareInstall]; }];
}

- (void)prepareInstall {
    UIApplication *app = [UIApplication sharedApplication];
    if (app.currentUserNotificationSettings.types & UIUserNotificationTypeAlert) {
        [self installWithNotification:YES];
    } else {
        _awaitingNotificationSettings = YES;
        [app registerUserNotificationSettings:[UIUserNotificationSettings settingsForTypes:UIUserNotificationTypeAlert categories:nil]];
    }
}

- (void)notificationSettingsRegistered:(UIUserNotificationSettings *)settings {
    if (!_awaitingNotificationSettings) return;
    _awaitingNotificationSettings = NO;
    [self installWithNotification:(settings.types & UIUserNotificationTypeAlert) != 0];
}

- (void)installWithNotification:(BOOL)notify {
    UIApplication *app = [UIApplication sharedApplication];
    UILocalNotification *reopen = nil;
    if (notify) {
        reopen = [[UILocalNotification alloc] init];
        reopen.fireDate = [NSDate dateWithTimeIntervalSinceNow:30];
        reopen.alertBody = @"After the update finishes, tap to reopen PDF Notes.";
        [app scheduleLocalNotification:reopen];
    }
    NSURL *ipa = _ipa;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSError *error = nil;
        BOOL installed = PDFInstallUpdateIPA(ipa, &error);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!installed && reopen) [app cancelLocalNotification:reopen];
            [self->_presenter dismissViewControllerAnimated:YES completion:^{
                self->_installing = NO;
                self->_progress = nil;
                if (installed) {
                    [self reset];
                    [self showTitle:@"Update Installed" message:@"If this copy is still open, close and reopen PDF Notes from the Home Screen."];
                } else {
                    [self showInstallerFallback:error];
                }
            }];
        });
    });
}

- (void)showInstallerFallback:(NSError *)error {
    if (![self canPresent]) { [self reset]; return; }
    NSString *reason = error.localizedDescription ?: @"The device did not allow PDF Notes to install the update.";
    NSString *message = [reason stringByAppendingString:
        @"\n\nYou can share the verified IPA to Filza or your computer and install it over PDF Notes. Do not uninstall first."];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Could Not Install In App" message:message
                                                           preferredStyle:UIAlertControllerStyleAlert];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"Share IPA…" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [weakSelf shareIPA];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Close" style:UIAlertActionStyleCancel handler:^(UIAlertAction *action) {
        [weakSelf reset];
    }]];
    [_presenter presentViewController:alert animated:YES completion:nil];
}

- (void)shareIPA {
    UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[_ipa] applicationActivities:nil];
    share.popoverPresentationController.barButtonItem = _sender;
    __weak typeof(self) weakSelf = self;
    share.completionWithItemsHandler = ^(NSString *type, BOOL completed, NSArray *items, NSError *error) {
        [weakSelf reset];
    };
    [_presenter presentViewController:share animated:YES completion:nil];
}

@end
