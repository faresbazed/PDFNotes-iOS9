#import <Foundation/Foundation.h>

BOOL PDFCompareReleaseVersions(id candidate, id installed, NSComparisonResult *order);
NSURL *PDFReleaseDownloadURL(NSDictionary *release);
