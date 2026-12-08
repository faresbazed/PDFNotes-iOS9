#import "InkPresets.h"

static int failures;
static void Check(BOOL ok, const char *message) {
    printf("%s %s\n", ok ? "PASS" : "FAIL", message);
    if (!ok) failures++;
}

static PDFInkPreset *Preset(NSString *name, BOOL marker, CGFloat r, CGFloat g, CGFloat b, CGFloat width) {
    PDFInkPreset *p = [[PDFInkPreset alloc] init];
    p.name = name; p.marker = marker; p.red = r; p.green = g; p.blue = b; p.widthFraction = width;
    return p;
}

static PDFInkPreset *At(NSArray *presets, NSUInteger index) {
    return index < presets.count ? [presets objectAtIndex:index] : nil;
}

static BOOL Near(CGFloat a, CGFloat b) { return fabs((double)(a - b)) < 1e-5; }

int main(void) { @autoreleasepool {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSString *key = @"reader.inkPresets";
    NSArray *lastUsedKeys = @[ @"reader.tool", @"reader.penWidth", @"reader.markerWidth", @"reader.penR", @"reader.markerR" ];
    [defaults removeObjectForKey:key];
    for (NSString *k in lastUsedKeys) [defaults setObject:@0.5 forKey:k];

    Check(PDFInkPresets(defaults).count == 0, "no presets before any is saved");
    Check([PDFInkPresetSuggestedName(NO, defaults) isEqualToString:@"Pen 1"] &&
          [PDFInkPresetSuggestedName(YES, defaults) isEqualToString:@"Marker 1"], "first suggested names are Pen 1 and Marker 1");

    Check(PDFSaveInkPreset(Preset(@"  Fine   Red \n", NO, 0.88f, 0.16f, 0.18f, 0.002f), NO, defaults) == PDFInkPresetSaved,
          "a pen preset saves");
    Check(PDFSaveInkPreset(Preset(@"Wide Yellow", YES, 0.98f, 0.86f, 0.12f, 0.05f), NO, defaults) == PDFInkPresetSaved,
          "a marker preset saves");
    NSArray<PDFInkPreset *> *presets = PDFInkPresets(defaults);
    PDFInkPreset *pen = At(presets, 0), *marker = At(presets, 1);
    Check([pen.name isEqualToString:@"Fine Red"] && !pen.marker && Near(pen.red, 0.88f) && Near(pen.green, 0.16f) &&
          Near(pen.blue, 0.18f) && Near(pen.widthFraction, 0.002f),
          "a pen preset keeps its cleaned name, tool, color and thickness");
    Check([marker.name isEqualToString:@"Wide Yellow"] && marker.marker && Near(marker.red, 0.98f) &&
          Near(marker.widthFraction, 0.05f), "a marker preset keeps its tool, color and thickness in saved order");
    Check([PDFInkPresetMenuTitle(pen) isEqualToString:@"Fine Red (Pen)"] &&
          [PDFInkPresetMenuTitle(marker) isEqualToString:@"Wide Yellow (Marker)"], "menu titles name the tool");

    BOOL untouched = YES;
    for (NSString *k in lastUsedKeys) untouched = untouched && [[defaults objectForKey:k] isEqual:@0.5];
    Check(untouched, "saving presets leaves the last-used tool, color and thickness settings alone");

    Check(PDFSaveInkPreset(Preset(@"fine red", YES, 0, 0, 1, 0.02f), NO, defaults) == PDFInkPresetNameExists &&
          !At(PDFInkPresets(defaults), 0).marker, "a name already used, in any case, is refused without replace");
    Check(PDFSaveInkPreset(Preset(@"fine red", YES, 0, 0, 1, 0.02f), YES, defaults) == PDFInkPresetSaved,
          "replace overwrites the preset of the same name");
    presets = PDFInkPresets(defaults);
    Check(presets.count == 2 && [At(presets, 0).name isEqualToString:@"fine red"] && At(presets, 0).marker && Near(At(presets, 0).blue, 1) &&
          [At(presets, 1).name isEqualToString:@"Wide Yellow"], "a replaced preset keeps its position and the list its length");

    Check(PDFSaveInkPreset(Preset(@"   ", NO, 0, 0, 0, 0.004f), NO, defaults) == PDFInkPresetInvalidName &&
          PDFSaveInkPreset(Preset(nil, NO, 0, 0, 0, 0.004f), NO, defaults) == PDFInkPresetInvalidName &&
          PDFSaveInkPreset(Preset(@"A name that is far too long to fit", NO, 0, 0, 0, 0.004f), NO, defaults) == PDFInkPresetInvalidName &&
          PDFInkPresets(defaults).count == 2, "empty and overlong names are refused and nothing is stored");
    Check([PDFInkPresetCleanName(@"123456789012345678901234") length] == 24 && !PDFInkPresetCleanName(@"1234567890123456789012345"),
          "a name may be up to 24 characters");
    NSMutableString *emoji = [NSMutableString string];
    for (NSUInteger i = 0; i < PDFInkPresetMaxNameLength; i++) [emoji appendString:@"\U0001F58A"];
    Check(emoji.length == 48 && [PDFInkPresetCleanName(emoji) isEqualToString:emoji] &&
          !PDFInkPresetCleanName([emoji stringByAppendingString:@"\U0001F58A"]),
          "the name limit counts an emoji as one character");

    Check(PDFSaveInkPreset(Preset(@"Extreme", NO, -1, 2, 0.5f, 9), NO, defaults) == PDFInkPresetSaved, "out-of-range values save");
    PDFInkPreset *extreme = ((PDFInkPreset *)[PDFInkPresets(defaults) lastObject]);
    Check(Near(extreme.red, 0) && Near(extreme.green, 1) && Near(extreme.blue, 0.5f) &&
          Near(extreme.widthFraction, PDFInkMaxWidthFraction(NO)), "out-of-range color and thickness are clamped to the tool's range");
    Check(PDFSaveInkPreset(Preset(@"Thin Marker", YES, 0, 0, 0, 0.0001f), NO, defaults) == PDFInkPresetSaved &&
          Near(((PDFInkPreset *)[PDFInkPresets(defaults) lastObject]).widthFraction, PDFInkMinWidthFraction(YES)),
          "a marker thinner than the marker range is raised to its minimum");

    Check(PDFDeleteInkPreset(@"EXTREME", defaults) && PDFDeleteInkPreset(@"Thin Marker", defaults) &&
          PDFInkPresets(defaults).count == 2, "deleting removes only the named preset, in any case");
    Check(!PDFDeleteInkPreset(@"Missing", defaults) && !PDFDeleteInkPreset(nil, defaults) && PDFInkPresets(defaults).count == 2,
          "deleting an unknown name changes nothing");

    [defaults removeObjectForKey:key];
    for (NSUInteger i = 1; i <= PDFInkPresetMaxCount; i++) {
        PDFSaveInkPreset(Preset(PDFInkPresetSuggestedName(NO, defaults), NO, 0, 0, 0, 0.004f), NO, defaults);
    }
    Check(PDFInkPresets(defaults).count == PDFInkPresetMaxCount &&
          [((PDFInkPreset *)[PDFInkPresets(defaults) lastObject]).name isEqualToString:@"Pen 12"], "suggested names count up to the twelfth preset");
    Check(PDFSaveInkPreset(Preset(@"One More", NO, 0, 0, 0, 0.004f), NO, defaults) == PDFInkPresetListFull &&
          PDFInkPresets(defaults).count == PDFInkPresetMaxCount, "a thirteenth preset is refused");
    Check(PDFSaveInkPreset(Preset(@"Pen 3", YES, 1, 0, 0, 0.03f), YES, defaults) == PDFInkPresetSaved &&
          At(PDFInkPresets(defaults), 2).marker, "a full list still allows replacing a preset");
    PDFDeleteInkPreset(@"Pen 2", defaults);
    Check([PDFInkPresetSuggestedName(NO, defaults) isEqualToString:@"Pen 2"], "a freed name is suggested again");

    NSDictionary *good = @{ @"name": @"Good", @"tool": @"pen", @"r": @0.1, @"g": @0.2, @"b": @0.3, @"width": @0.004 };
    [defaults setObject:@[ @"text", @{ @"name": @"No Tool", @"r": @0, @"g": @0, @"b": @0, @"width": @0.004 },
                           @{ @"name": @"Bad Tool", @"tool": @"eraser", @"r": @0, @"g": @0, @"b": @0, @"width": @0.004 },
                           @{ @"name": @"Bad Color", @"tool": @"pen", @"r": @"red", @"g": @0, @"b": @0, @"width": @0.004 },
                           @{ @"name": @"", @"tool": @"pen", @"r": @0, @"g": @0, @"b": @0, @"width": @0.004 },
                           good, good ] forKey:key];
    presets = PDFInkPresets(defaults);
    Check(presets.count == 1 && [At(presets, 0).name isEqualToString:@"Good"] && Near(At(presets, 0).green, 0.2f),
          "malformed and repeated stored entries are skipped");
    [defaults setObject:@"not a list" forKey:key];
    Check(PDFInkPresets(defaults).count == 0 &&
          PDFSaveInkPreset(Preset(@"Fresh", NO, 0, 0, 0, 0.004f), NO, defaults) == PDFInkPresetSaved &&
          PDFInkPresets(defaults).count == 1, "a stored value of the wrong type reads as empty and can be saved over");

    [defaults removeObjectForKey:key];
    for (NSString *k in lastUsedKeys) [defaults removeObjectForKey:k];
    return failures ? 1 : 0;
}}
