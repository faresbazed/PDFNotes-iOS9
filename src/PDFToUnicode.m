#import "PDFToUnicode.h"
#include <ctype.h>

@interface PDFUnicodeRange : NSObject {
    uint64_t _first, _last;
    NSData *_base;
    NSArray *_values;
}
@property uint64_t first, last;
@property (nonatomic, strong) NSData *base;
@property (nonatomic, strong) NSArray *values;
- (NSComparisonResult)compare:(PDFUnicodeRange *)other;
@end

@implementation PDFUnicodeRange
@synthesize first = _first, last = _last, base = _base, values = _values;
- (NSComparisonResult)compare:(PDFUnicodeRange *)other {
    return _first < other.first ? NSOrderedAscending : _first > other.first ? NSOrderedDescending : NSOrderedSame;
}
@end

typedef struct {
    const uint8_t *bytes;
    NSUInteger length, offset;
} CMapLexer;

static NSString *NextToken(CMapLexer *lexer) {
    const uint8_t *bytes = lexer->bytes;
    NSUInteger i = lexer->offset, length = lexer->length;
    while (i < length) {
        if (isspace(bytes[i]) || bytes[i] == 0) { i++; continue; }
        if (bytes[i] != '%') break;
        while (i < length && bytes[i] != '\n' && bytes[i] != '\r') i++;
    }
    if (i == length) { lexer->offset = i; return nil; }
    NSUInteger start = i++;
    if (bytes[start] == '<' && i < length && bytes[i] != '<') {
        while (i < length && bytes[i++] != '>') {}
    } else if (bytes[start] == '<' && i < length) {
        i++;
    } else if (bytes[start] != '[' && bytes[start] != ']' && bytes[start] != '>') {
        while (i < length && bytes[i] && !isspace(bytes[i]) &&
               bytes[i] != '<' && bytes[i] != '>' && bytes[i] != '[' && bytes[i] != ']' && bytes[i] != '%') i++;
    }
    lexer->offset = i;
    return [[NSString alloc] initWithBytes:bytes + start length:i - start encoding:NSISOLatin1StringEncoding];
}

static NSData *HexBytes(NSString *token) {
    if (![token hasPrefix:@"<"] || ![token hasSuffix:@">"]) return nil;
    NSMutableData *data = [NSMutableData data];
    int high = -1;
    for (NSUInteger i = 1; i + 1 < token.length; i++) {
        unichar c = [token characterAtIndex:i];
        if (c <= 127 && isspace(c)) continue;
        int value;
        if (c >= '0' && c <= '9') value = c - '0';
        else if (c >= 'A' && c <= 'F') value = c - 'A' + 10;
        else if (c >= 'a' && c <= 'f') value = c - 'a' + 10;
        else return nil;
        if (high < 0) high = value;
        else {
            uint8_t byte = (uint8_t)((high << 4) | value);
            [data appendBytes:&byte length:1];
            high = -1;
        }
    }
    if (high >= 0) {
        uint8_t byte = (uint8_t)(high << 4);
        [data appendBytes:&byte length:1];
    }
    return data;
}

static uint64_t SourceCode(NSData *data) {
    if (data.length < 1 || data.length > 4) return 0;
    const uint8_t *bytes = data.bytes;
    uint32_t value = 0;
    for (NSUInteger i = 0; i < data.length; i++) value = (value << 8) | bytes[i];
    return ((uint64_t)data.length << 32) | value;
}

static PDFUnicodeRange *FindRange(NSArray *ranges, uint64_t code) {
    NSUInteger first = 0, end = ranges.count;
    while (first < end) {
        NSUInteger mid = first + (end - first) / 2;
        PDFUnicodeRange *range = [ranges objectAtIndex:mid];
        if (code < range.first) end = mid;
        else if (code > range.last) first = mid + 1;
        else return range;
    }
    return nil;
}

static NSString *Destination(PDFUnicodeRange *range, uint64_t code) {
    if (!range) return nil;
    uint64_t offset = code - range.first;
    NSData *data = range.base;
    if (range.values) {
        if (offset >= range.values.count) return nil;
        data = [range.values objectAtIndex:(NSUInteger)offset];
    } else if (offset && data.length > 0) {
        NSMutableData *adjusted = [data mutableCopy];
        uint8_t *bytes = adjusted.mutableBytes;
        for (NSUInteger i = adjusted.length; i > 0 && offset; i--) {
            offset += bytes[i - 1];
            bytes[i - 1] = (uint8_t)offset;
            offset >>= 8;
        }
        data = adjusted;
    }
    if (!data || data.length % 2) return nil;
    if (!data.length) return @"";
    return [[NSString alloc] initWithData:data encoding:NSUTF16BigEndianStringEncoding];
}

static unichar PDFDocCharacter(uint8_t byte) {
    static const unichar accents[] = {0x02D8, 0x02C7, 0x02C6, 0x02D9, 0x02DD, 0x02DB, 0x02DA, 0x02DC};
    static const unichar symbols[] = {
        0x2022, 0x2020, 0x2021, 0x2026, 0x2014, 0x2013, 0x0192, 0x2044,
        0x2039, 0x203A, 0x2212, 0x2030, 0x201E, 0x201C, 0x201D, 0x2018,
        0x2019, 0x201A, 0x2122, 0xFB01, 0xFB02, 0x0141, 0x0152, 0x0160,
        0x0178, 0x017D, 0x0131, 0x0142, 0x0153, 0x0161, 0x017E
    };
    if (byte >= 0x18 && byte <= 0x1F) return accents[byte - 0x18];
    if (byte >= 0x80 && byte <= 0x9E) return symbols[byte - 0x80];
    return byte == 0xA0 ? 0x20AC : byte;
}

@implementation PDFToUnicode
- (instancetype)initWithCMapData:(NSData *)data {
    if (!data.length || data.length > 4 * 1024 * 1024) return nil;
    self = [super init];
    if (!self) return nil;
    CMapLexer lexer = {data.bytes, data.length, 0};
    NSMutableArray *ranges = [NSMutableArray array], *spaces = [NSMutableArray array];
    NSString *token;
    while ((token = NextToken(&lexer))) {
        BOOL codeSpace = [token isEqualToString:@"begincodespacerange"];
        BOOL sequence = [token isEqualToString:@"beginbfrange"];
        if (!codeSpace && !sequence && ![token isEqualToString:@"beginbfchar"]) continue;
        NSString *end = codeSpace ? @"endcodespacerange" : sequence ? @"endbfrange" : @"endbfchar";
        while ((token = NextToken(&lexer)) && ![token isEqualToString:end]) {
            @autoreleasepool {
                uint64_t first = SourceCode(HexBytes(token));
                NSString *next = NextToken(&lexer);
                if (!next || [next isEqualToString:end]) break;
                uint64_t last = first;
                if (codeSpace || sequence) last = SourceCode(HexBytes(next));
                if (sequence) {
                    next = NextToken(&lexer);
                    if (!next || [next isEqualToString:end]) break;
                }
                PDFUnicodeRange *range = [PDFUnicodeRange new];
                range.first = first;
                range.last = last;
                if (!codeSpace) {
                    if (sequence && [next isEqualToString:@"["]) {
                        NSMutableArray *values = [NSMutableArray array];
                        while ((next = NextToken(&lexer)) && ![next isEqualToString:@"]"] && ![next isEqualToString:end])
                            [values addObject:HexBytes(next) ?: [NSData data]];
                        range.values = values;
                    } else {
                        range.base = HexBytes(next);
                    }
                }
                if (first && first <= last && (first >> 32) == (last >> 32) &&
                    (codeSpace || range.base || range.values)) [(codeSpace ? spaces : ranges) addObject:range];
                if ([next isEqualToString:end]) break;
            }
        }
    }
    if (!ranges.count) return nil;
    _ranges = [ranges sortedArrayUsingSelector:@selector(compare:)];
    _codeSpaces = [spaces sortedArrayUsingSelector:@selector(compare:)];
    return self;
}

- (NSString *)decodeBytes:(const uint8_t *)bytes length:(NSUInteger)length {
    NSMutableString *decoded = [NSMutableString string];
    for (NSUInteger i = 0; i < length;) {
        @autoreleasepool {
            uint32_t value = 0;
            NSUInteger consumed = 0;
            NSString *text = nil;
            for (NSUInteger width = 1; width <= MIN(4, length - i); width++) {
                value = (value << 8) | bytes[i + width - 1];
                uint64_t code = ((uint64_t)width << 32) | value;
                text = Destination(FindRange(_ranges, code), code);
                if (text || FindRange(_codeSpaces, code)) { consumed = width; break; }
            }
            if (text) [decoded appendString:text];
            else if (consumed > 1) [decoded appendString:@"\uFFFD"];
            else [decoded appendFormat:@"%C", PDFDocCharacter(bytes[i])];
            i += MAX(1, consumed);
        }
    }
    return decoded;
}
@end
