#import "PDFToUnicode.h"
#include <stdio.h>

int main(void) {
    @autoreleasepool {
        NSString *cmap = @"% Ignore beginbfchar in a comment\n"
                          "2 begincodespacerange <00> <7F> <8100> <82FF> endcodespacerange\n"
                          "2 beginbfchar <11> <00660069> <8101> <D83DDE00> endbfchar\n"
                          "3 beginbfrange <8102> <8104> <00FF> <8110> <8111> [<6F22> <5B57>] "
                          "<8200> <82FF> <0300> endbfrange";
        PDFToUnicode *map = [[PDFToUnicode alloc] initWithCMapData:[cmap dataUsingEncoding:NSASCIIStringEncoding]];
        const uint8_t encoded[] = {0x11, 0x81, 0x01, 0x81, 0x04, 0x81, 0x10, 0x81, 0x11, 0x81, 0x12, '?', 0x82, 0xFF};
        NSString *decoded = [map decodeBytes:encoded length:sizeof(encoded)];
        if (![decoded isEqualToString:@"fi😀ā漢字\uFFFD?\u03FF"]) {
            fprintf(stderr, "FAIL: ToUnicode mixed code widths, bfchar ligature/surrogate, bfrange carry/array and unmapped bytes: %s\n",
                    decoded.UTF8String);
            return 1;
        }
        if ([[PDFToUnicode alloc] initWithCMapData:[@"1 beginbfrange <03> <01> <0041> endbfrange" dataUsingEncoding:NSASCIIStringEncoding]]) {
            fprintf(stderr, "FAIL: rejected reversed ToUnicode range\n");
            return 1;
        }
        printf("PASS ToUnicode mixed widths, ligature, surrogate, ranges, and invalid map\n");
    }
    return 0;
}
