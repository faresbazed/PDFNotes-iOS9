#import <Foundation/Foundation.h>

BOOL PDFVerifyUpdateIPA(NSURL *ipa, NSDictionary *update);
BOOL PDFInstallUpdateIPA(NSURL *ipa, NSError **error);
