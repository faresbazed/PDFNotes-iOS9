#import <Foundation/Foundation.h>
#include <stdint.h>

@interface PDFToUnicode : NSObject {
    NSArray *_ranges;
    NSArray *_codeSpaces;
}
- (instancetype)initWithCMapData:(NSData *)data;
- (NSString *)decodeBytes:(const uint8_t *)bytes length:(NSUInteger)length;
@end
