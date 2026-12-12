#import "PDFIcons.h"

// Each icon is a list of layers, "kind|path", drawn in order on a 22pt grid.
// kind: "fill", "stroke:<width>" or "clear:<width>" (a stroke that cuts through the layers below).
// path: M x y, L x y, Q cx cy x y, C c1x c1y c2x c2y x y, Z, O cx cy r (circle), R x y w h r (rounded rect).
static UIBezierPath *PDFIconPath(NSString *spec) {
    UIBezierPath *path = [UIBezierPath bezierPath];
    NSScanner *scanner = [NSScanner scannerWithString:spec];
    NSCharacterSet *commands = [NSCharacterSet uppercaseLetterCharacterSet];
    NSString *command = nil;
    while ([scanner scanCharactersFromSet:commands intoString:&command]) {
        // One letter per command; "Z" directly before the next command scans as one run.
        for (NSUInteger i = 0; i + 1 < command.length; i++) {
            if ([command characterAtIndex:i] == 'Z') [path closePath];
        }
        double v[6] = {0};
        NSUInteger count = 0;
        while (count < 6 && [scanner scanDouble:&v[count]]) count++;
        switch ([command characterAtIndex:command.length - 1]) {
            case 'M': [path moveToPoint:CGPointMake((CGFloat)v[0], (CGFloat)v[1])]; break;
            case 'L': [path addLineToPoint:CGPointMake((CGFloat)v[0], (CGFloat)v[1])]; break;
            case 'Q': [path addQuadCurveToPoint:CGPointMake((CGFloat)v[2], (CGFloat)v[3])
                                   controlPoint:CGPointMake((CGFloat)v[0], (CGFloat)v[1])]; break;
            case 'C': [path addCurveToPoint:CGPointMake((CGFloat)v[4], (CGFloat)v[5])
                              controlPoint1:CGPointMake((CGFloat)v[0], (CGFloat)v[1])
                              controlPoint2:CGPointMake((CGFloat)v[2], (CGFloat)v[3])]; break;
            case 'Z': [path closePath]; break;
            case 'O': [path appendPath:[UIBezierPath bezierPathWithOvalInRect:
                           CGRectMake((CGFloat)(v[0] - v[2]), (CGFloat)(v[1] - v[2]), (CGFloat)(v[2] * 2.0), (CGFloat)(v[2] * 2.0))]]; break;
            case 'R': [path appendPath:[UIBezierPath bezierPathWithRoundedRect:
                           CGRectMake((CGFloat)v[0], (CGFloat)v[1], (CGFloat)v[2], (CGFloat)v[3]) cornerRadius:(CGFloat)v[4]]]; break;
            default: break;
        }
    }
    return path;
}

// Main thread only, like the rest of UIKit drawing here.
static UIImage *PDFIcon(NSString *name, CGSize size, CGFloat scale, NSArray<NSString *> *layers) {
    static NSMutableDictionary<NSString *, UIImage *> *cache;
    if (!cache) cache = [NSMutableDictionary dictionary];
    UIImage *cached = cache[name];
    if (cached) return cached;

    UIGraphicsBeginImageContextWithOptions(size, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGContextScaleCTM(ctx, scale, scale);
    [[UIColor blackColor] set];
    for (NSString *layer in layers) {
        NSArray<NSString *> *parts = [layer componentsSeparatedByString:@"|"];
        NSArray<NSString *> *kind = [parts[0] componentsSeparatedByString:@":"];
        UIBezierPath *path = PDFIconPath(parts[1]);
        if ([kind[0] isEqualToString:@"fill"]) {
            [path fill];
            continue;
        }
        path.lineWidth = (CGFloat)[kind[1] doubleValue];
        path.lineCapStyle = kCGLineCapRound;
        path.lineJoinStyle = kCGLineJoinRound;
        [path strokeWithBlendMode:[kind[0] isEqualToString:@"clear"] ? kCGBlendModeClear : kCGBlendModeNormal alpha:1.0f];
    }
    UIImage *img = [UIGraphicsGetImageFromCurrentImageContext() imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    UIGraphicsEndImageContext();
    if (img) cache[name] = img;
    return img;
}

UIImage *PDFIconBack(void) {
    return PDFIcon(@"Back", CGSizeMake(22.0f, 22.0f), 1.0f, @[
        @"stroke:2.4|M13.5 4.5L7 11L13.5 17.5" ]);
}

UIImage *PDFIconChevron(void) {
    return PDFIcon(@"Chevron", CGSizeMake(14.0f, 20.0f), 1.0f, @[
        @"stroke:2.4|M4.5 4.5L10 10L4.5 15.5" ]);
}

UIImage *PDFIconRead(void) {
    return PDFIcon(@"Read", CGSizeMake(22.0f, 22.0f), 1.0f, @[
        @"fill|M10.2 5.8Q6.5 3.6 2.5 4.6L2.5 16.6Q6.5 15.8 10.2 18Z",
        @"fill|M11.8 5.8Q15.5 3.6 19.5 4.6L19.5 16.6Q15.5 15.8 11.8 18Z" ]);
}

UIImage *PDFIconPen(void) {
    return PDFIcon(@"Pen", CGSizeMake(22.0f, 22.0f), 1.0f, @[
        @"fill|M3.4 18.6L4.8 13.6L12.4 6L16 9.6L8.4 17.2Z",
        @"fill|M13.6 4.8L14.8 3.6Q15.6 2.9 16.4 3.6L18.4 5.6Q19.1 6.4 18.4 7.2L17.2 8.4Z" ]);
}

UIImage *PDFIconMarker(void) {
    return PDFIcon(@"Marker", CGSizeMake(22.0f, 22.0f), 1.0f, @[
        @"fill|M7.4 13.6L14.5 3.6L18.6 7.2L10.9 16.4Z",
        @"fill|M6.4 14.8L9.8 17.5L8.4 18.4L4 18.4Z",
        @"stroke:2|M3.5 20.4L15.5 20.4" ]);
}

UIImage *PDFIconEraser(void) {
    return PDFIcon(@"Eraser", CGSizeMake(22.0f, 22.0f), 1.0f, @[
        @"fill|M8 18L3.8 13.8Q3.2 13.2 3.8 12.6L12.2 4.2Q12.8 3.6 13.4 4.2L18.4 9.2Q19 9.8 18.4 10.4L10.8 18Z",
        @"clear:1.5|M7.4 9.6L13.2 15.4",
        @"stroke:1.9|M11.5 18.5L18.5 18.5" ]);
}

UIImage *PDFIconNote(void) {
    return PDFIcon(@"Note", CGSizeMake(22.0f, 22.0f), 1.0f, @[
        @"fill|R3.5 3.5 15 15 2.6",
        @"clear:1.6|M7 8L15 8M7 11.5L13.5 11.5M7 15L11 15" ]);
}

UIImage *PDFIconUndo(void) {
    return PDFIcon(@"Undo", CGSizeMake(22.0f, 22.0f), 1.0f, @[
        @"fill|M9.5 4.2L3.2 9.5L9.5 14.8Z",
        @"stroke:2.4|M8 9.5L13 9.5C18.6 9.5 18.6 17.6 13 17.6L10 17.6" ]);
}

UIImage *PDFIconRedo(void) {
    return PDFIcon(@"Redo", CGSizeMake(22.0f, 22.0f), 1.0f, @[
        @"fill|M12.5 4.2L18.8 9.5L12.5 14.8Z",
        @"stroke:2.4|M14 9.5L9 9.5C3.4 9.5 3.4 17.6 9 17.6L12 17.6" ]);
}

UIImage *PDFIconTrash(void) {
    return PDFIcon(@"Trash", CGSizeMake(22.0f, 22.0f), 1.0f, @[
        @"fill|R3.5 5 15 2.4 1",
        @"fill|R8.5 3 5 2.8 1",
        @"fill|M5.6 8.6L16.4 8.6L15.6 18Q15.5 19 14.5 19L7.5 19Q6.5 19 6.4 18Z",
        @"clear:1.4|M9.4 11L9.4 16.4M12.6 11L12.6 16.4" ]);
}

UIImage *PDFIconShare(void) {
    return PDFIcon(@"Share", CGSizeMake(22.0f, 22.0f), 1.0f, @[
        @"fill|R4.5 9 13 10 2",
        @"clear:5.2|M11 13L11 9",
        @"stroke:2.2|M11 13.5L11 3.6M7.6 6.8L11 3.4L14.4 6.8" ]);
}

UIImage *PDFIconGrid(void) {
    return PDFIcon(@"Grid", CGSizeMake(22.0f, 22.0f), 1.0f, @[
        @"fill|R3.5 3.5 6.6 6.6 1.6",
        @"fill|R11.9 3.5 6.6 6.6 1.6",
        @"fill|R3.5 11.9 6.6 6.6 1.6",
        @"fill|R11.9 11.9 6.6 6.6 1.6" ]);
}

UIImage *PDFIconSearch(void) {
    return PDFIcon(@"Search", CGSizeMake(22.0f, 22.0f), 1.0f, @[
        @"stroke:2.6|O9.4 9.4 5.2",
        @"stroke:3|M13.8 13.8L18 18" ]);
}

UIImage *PDFIconCrop(void) {
    return PDFIcon(@"Crop", CGSizeMake(22.0f, 22.0f), 1.0f, @[
        @"stroke:2.4|M6.5 3L6.5 15.5L19 15.5M3 6.5L15.5 6.5L15.5 19" ]);
}

UIImage *PDFIconTheme(void) {
    return PDFIcon(@"Theme", CGSizeMake(22.0f, 22.0f), 1.0f, @[
        @"fill|M9.8 3.4C5 5.4 3.6 11.6 7.2 15.4C10.6 19 16.6 18.4 19 14.2C13.6 15.4 8.8 10.4 9.8 3.4Z" ]);
}

UIImage *PDFIconPlus(void) {
    return PDFIcon(@"Plus", CGSizeMake(22.0f, 22.0f), 1.0f, @[
        @"stroke:2.6|M11 4.5L11 17.5M4.5 11L17.5 11" ]);
}

UIImage *PDFIconFolder(void) {
    return PDFIcon(@"Folder", CGSizeMake(24.0f, 24.0f), 1.0f, @[
        @"fill|M2.5 7Q2.5 5.5 4 5.5L9 5.5Q9.8 5.5 10.3 6.1L11.8 8L20 8Q21.5 8 21.5 9.5L21.5 17.5Q21.5 19 20 19L4 19Q2.5 19 2.5 17.5Z" ]);
}

UIImage *PDFIconFolderLarge(void) {
    return PDFIcon(@"FolderLarge", CGSizeMake(58.0f, 58.0f), 2.4f, @[
        @"fill|M2.5 7Q2.5 5.5 4 5.5L9 5.5Q9.8 5.5 10.3 6.1L11.8 8L20 8Q21.5 8 21.5 9.5L21.5 17.5Q21.5 19 20 19L4 19Q2.5 19 2.5 17.5Z" ]);
}

UIImage *PDFIconSort(void) {
    return PDFIcon(@"Sort", CGSizeMake(22.0f, 22.0f), 1.0f, @[
        @"stroke:2.4|M4 6.5L18 6.5M4 11.5L14 11.5M4 16.5L10 16.5" ]);
}

UIImage *PDFIconMore(void) {
    return PDFIcon(@"More", CGSizeMake(22.0f, 22.0f), 1.0f, @[
        @"fill|O5 11 1.9",
        @"fill|O11 11 1.9",
        @"fill|O17 11 1.9" ]);
}

UIImage *PDFIconStar(void) {
    return PDFIcon(@"Star", CGSizeMake(22.0f, 22.0f), 1.0f, @[
        @"fill|M11.00 3.40L13.12 8.69L18.80 9.07L14.42 12.71L15.82 18.23L11.00 15.20L6.18 18.23L7.58 12.71L3.20 9.07L8.88 8.69Z" ]);
}

UIImage *PDFIconClock(void) {
    return PDFIcon(@"Clock", CGSizeMake(22.0f, 22.0f), 1.0f, @[
        @"fill|O11 11 8.2",
        @"clear:1.8|M11 6.4L11 11L14.4 13" ]);
}

UIImage *PDFIconBookmark(BOOL filled) {
    if (filled) {
        return PDFIcon(@"BookmarkOn", CGSizeMake(22.0f, 22.0f), 1.0f, @[
        @"fill|M6 4L16 4L16 18.5L11 14.5L6 18.5Z",
        @"stroke:1.9|M6 4L16 4L16 18.5L11 14.5L6 18.5Z" ]);
    }
    return PDFIcon(@"BookmarkOff", CGSizeMake(22.0f, 22.0f), 1.0f, @[
        @"stroke:1.9|M6 4L16 4L16 18.5L11 14.5L6 18.5Z" ]);
}
