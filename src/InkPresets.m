#import "InkPresets.h"

static NSString *const PresetsKey = @"reader.inkPresets";
const NSUInteger PDFInkPresetMaxCount = 12;
const NSUInteger PDFInkPresetMaxNameLength = 24;

@implementation PDFInkPreset
@synthesize name = _name, marker = _marker, red = _red, green = _green, blue = _blue, widthFraction = _widthFraction;
@end

CGFloat PDFInkMinWidthFraction(BOOL marker) { return marker ? 0.010f : 0.0012f; }
CGFloat PDFInkMaxWidthFraction(BOOL marker) { return marker ? 0.080f : 0.0180f; }

static CGFloat Clamp(CGFloat value, CGFloat low, CGFloat high) {
    return value < low ? low : (value > high ? high : value);
}

NSString *PDFInkPresetCleanName(NSString *name) {
    if (![name isKindOfClass:[NSString class]]) return nil;
    NSMutableArray *words = [NSMutableArray array];
    for (NSString *word in [name componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]) {
        if (word.length) [words addObject:word];
    }
    NSString *clean = [words componentsJoinedByString:@" "];
    // Count what the user sees: an emoji or accented letter is one character, not its UTF-16 units.
    NSUInteger characters = 0;
    for (NSUInteger i = 0; i < clean.length; i += [clean rangeOfComposedCharacterSequenceAtIndex:i].length) {
        if (++characters > PDFInkPresetMaxNameLength) return nil;
    }
    return characters ? clean : nil;
}

static BOOL SameName(NSString *a, NSString *b) {
    return [a caseInsensitiveCompare:b] == NSOrderedSame;
}

static NSInteger IndexOfName(NSArray<PDFInkPreset *> *presets, NSString *name) {
    for (NSUInteger i = 0; i < presets.count; i++) {
        if (SameName([[presets objectAtIndex:i] name], name)) return (NSInteger)i;
    }
    return -1;
}

static PDFInkPreset *PresetFromEntry(id entry) {
    if (![entry isKindOfClass:[NSDictionary class]]) return nil;
    NSString *name = PDFInkPresetCleanName([entry objectForKey:@"name"]);
    NSString *tool = [entry objectForKey:@"tool"];
    if (!name || ![tool isKindOfClass:[NSString class]]) return nil;
    BOOL marker = [tool isEqualToString:@"marker"];
    if (!marker && ![tool isEqualToString:@"pen"]) return nil;
    for (NSString *key in @[ @"r", @"g", @"b", @"width" ]) {
        if (![[entry objectForKey:key] isKindOfClass:[NSNumber class]]) return nil;
    }
    PDFInkPreset *preset = [[PDFInkPreset alloc] init];
    preset.name = name;
    preset.marker = marker;
    preset.red = Clamp([[entry objectForKey:@"r"] doubleValue], 0.0f, 1.0f);
    preset.green = Clamp([[entry objectForKey:@"g"] doubleValue], 0.0f, 1.0f);
    preset.blue = Clamp([[entry objectForKey:@"b"] doubleValue], 0.0f, 1.0f);
    preset.widthFraction = Clamp([[entry objectForKey:@"width"] doubleValue],
                                 PDFInkMinWidthFraction(marker), PDFInkMaxWidthFraction(marker));
    return preset;
}

static NSMutableArray<PDFInkPreset *> *LoadPresets(NSUserDefaults *defaults) {
    NSMutableArray *presets = [NSMutableArray array];
    id stored = [defaults objectForKey:PresetsKey];
    if (![stored isKindOfClass:[NSArray class]]) return presets;
    for (id entry in stored) {
        PDFInkPreset *preset = PresetFromEntry(entry);
        if (!preset || IndexOfName(presets, preset.name) >= 0) continue;
        [presets addObject:preset];
        if (presets.count == PDFInkPresetMaxCount) break;
    }
    return presets;
}

static void StorePresets(NSArray<PDFInkPreset *> *presets, NSUserDefaults *defaults) {
    NSMutableArray *entries = [NSMutableArray array];
    for (PDFInkPreset *preset in presets) {
        [entries addObject:@{ @"name": preset.name,
                              @"tool": preset.marker ? @"marker" : @"pen",
                              @"r": @((double)preset.red), @"g": @((double)preset.green), @"b": @((double)preset.blue),
                              @"width": @((double)preset.widthFraction) }];
    }
    [defaults setObject:entries forKey:PresetsKey];
}

NSArray<PDFInkPreset *> *PDFInkPresets(NSUserDefaults *defaults) {
    return LoadPresets(defaults);
}

PDFInkPresetSaveResult PDFSaveInkPreset(PDFInkPreset *preset, BOOL replace, NSUserDefaults *defaults) {
    NSString *name = PDFInkPresetCleanName(preset.name);
    if (!name) return PDFInkPresetInvalidName;
    PDFInkPreset *saved = [[PDFInkPreset alloc] init];
    saved.name = name;
    saved.marker = preset.marker;
    saved.red = Clamp(preset.red, 0.0f, 1.0f);
    saved.green = Clamp(preset.green, 0.0f, 1.0f);
    saved.blue = Clamp(preset.blue, 0.0f, 1.0f);
    saved.widthFraction = Clamp(preset.widthFraction,
                                PDFInkMinWidthFraction(preset.marker), PDFInkMaxWidthFraction(preset.marker));

    NSMutableArray<PDFInkPreset *> *presets = LoadPresets(defaults);
    NSInteger existing = IndexOfName(presets, name);
    if (existing >= 0) {
        if (!replace) return PDFInkPresetNameExists;
        [presets replaceObjectAtIndex:(NSUInteger)existing withObject:saved];
    } else {
        if (presets.count >= PDFInkPresetMaxCount) return PDFInkPresetListFull;
        [presets addObject:saved];
    }
    StorePresets(presets, defaults);
    return PDFInkPresetSaved;
}

BOOL PDFDeleteInkPreset(NSString *name, NSUserDefaults *defaults) {
    NSMutableArray<PDFInkPreset *> *presets = LoadPresets(defaults);
    NSInteger existing = name ? IndexOfName(presets, name) : -1;
    if (existing < 0) return NO;
    [presets removeObjectAtIndex:(NSUInteger)existing];
    StorePresets(presets, defaults);
    return YES;
}

NSString *PDFInkPresetSuggestedName(BOOL marker, NSUserDefaults *defaults) {
    NSArray<PDFInkPreset *> *presets = LoadPresets(defaults);
    for (NSUInteger n = 1; ; n++) {
        NSString *name = [NSString stringWithFormat:@"%@ %lu", marker ? @"Marker" : @"Pen", (unsigned long)n];
        if (IndexOfName(presets, name) < 0) return name;
    }
}

NSString *PDFInkPresetMenuTitle(PDFInkPreset *preset) {
    return [NSString stringWithFormat:@"%@ (%@)", preset.name, preset.marker ? @"Marker" : @"Pen"];
}
