#import "ReaderViewController.h"
#import "Models.h"
#import "PDFDoc.h"
#import "PDFIcons.h"
#import "PageView.h"
#import "NavigationSheetController.h"
#import "ReaderNavigation.h"
#import "LibraryFavorites.h"
#import "InkPresets.h"
#import "PDFTheme.h"
#import <math.h>

static const CGFloat kRailLeft = 10.0f;
static const CGFloat kRailEdge = 28.0f;
static const CGFloat kChromeTop = 28.0f;
static const NSInteger kDockCaptionTag = 7001;
static const CGFloat kSearchResultRowHeight = 56.0f;

static const CGFloat kStylePanelHeight = 256.0f;
static NSString *const kPrefToolKey         = @"reader.tool";
static NSString *const kPrefAutoTrimKey     = @"reader.autoTrim";
static NSString *const kPrefThemeKey        = @"reader.theme";
static NSString *const kPrefSnapLineKey     = @"reader.snapLine";
static NSString *const kPrefKeepAwakeKey    = @"reader.keepAwake";
static NSString *const kPrefPenWidthKey     = @"reader.penWidth";
static NSString *const kPrefMarkerWidthKey  = @"reader.markerWidth";
static NSString *const kPrefPenColorRKey    = @"reader.penR";
static NSString *const kPrefPenColorGKey    = @"reader.penG";
static NSString *const kPrefPenColorBKey    = @"reader.penB";
static NSString *const kPrefMarkerColorRKey = @"reader.markerR";
static NSString *const kPrefMarkerColorGKey = @"reader.markerG";
static NSString *const kPrefMarkerColorBKey = @"reader.markerB";

static UIImage *PDFRainbowTrackImage(CGSize size) {
    UIGraphicsBeginImageContextWithOptions(size, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (ctx) {
        UIBezierPath *clip = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, size.width, size.height)
                                                        cornerRadius:size.height * 0.5f];
        [clip addClip];
        int steps = 48;
        CGFloat stepW = size.width / (CGFloat)steps;
        for (int i = 0; i < steps; i++) {
            CGFloat hue = (CGFloat)i / (CGFloat)steps;
            [[UIColor colorWithHue:hue saturation:0.90f brightness:0.92f alpha:1.0f] setFill];
            CGContextFillRect(ctx, CGRectMake((CGFloat)i * stepW, 0.0f, stepW + 1.0f, size.height));
        }
    }
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return [img resizableImageWithCapInsets:UIEdgeInsetsMake(0, 4, 0, 4)];
}

@interface PDFStrokePreviewView : UIView
@property (nonatomic, strong) UIColor *strokeColor;
@property (nonatomic, assign) CGFloat lineWidthPts;
@property (nonatomic, assign) CGFloat strokeAlpha;
@end

@implementation PDFStrokePreviewView

- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) return;
    UIBezierPath *bg = [UIBezierPath bezierPathWithRoundedRect:rect cornerRadius:6.0f];
    [[UIColor colorWithWhite:0.96f alpha:1.0f] setFill];
    [bg fill];

    CGContextSaveGState(ctx);
    UIBezierPath *wave = [UIBezierPath bezierPath];
    wave.lineCapStyle = kCGLineCapRound;
    wave.lineWidth = MAX(1.2f, MIN(rect.size.height - 6.0f, _lineWidthPts));
    CGFloat midY = rect.size.height * 0.5f;
    [wave moveToPoint:CGPointMake(14.0f, midY + 3.0f)];
    [wave addCurveToPoint:CGPointMake(rect.size.width - 14.0f, midY - 2.0f)
            controlPoint1:CGPointMake(rect.size.width * 0.35f, midY - 9.0f)
            controlPoint2:CGPointMake(rect.size.width * 0.65f, midY + 9.0f)];
    CGContextSetAlpha(ctx, _strokeAlpha > 0.0f ? _strokeAlpha : 1.0f);
    [(_strokeColor ?: [UIColor blackColor]) setStroke];
    [wave stroke];
    CGContextRestoreGState(ctx);
}

@end

@interface ReaderViewController () <UIScrollViewDelegate, PageViewDelegate, UIGestureRecognizerDelegate, UISearchBarDelegate,
                                    UITableViewDataSource, UITableViewDelegate>
@end

@implementation ReaderViewController {
    NSString *_pdfPath;
    PDFDoc *_doc;
    AnnotationStore *_store;

    // Virtualized page geometry & active views (keeps RAM tiny on 1GB iPad 3!)
    NSMutableArray<NSValue *> *_pageFrames;
    NSMutableDictionary<NSNumber *, PageView *> *_loadedPages;
    CGSize _lastLayoutSize;
    PDFReadingAnchor _restoredAnchor;
    CGRect _restoredViewport;
    BOOL _pagesReady;
    BOOL _didRestoreInitialPage;
    BOOL _isClosing;
    BOOL _readerVisible;
    BOOL _keptScreenAwake;
    NSInteger _displayedPageIndex;

    // Preferences & tool state
    ReaderTool _tool;
    BOOL _autoTrim;
    PDFReadingTheme _theme;
    BOOL _snapLines;
    BOOL _keepAwake;
    UIColor *_penColor;
    UIColor *_markerColor;
    CGFloat _penWidthFraction;
    CGFloat _markerWidthFraction;

    // Main scroll hierarchy
    UIScrollView *_scrollView;
    UIView *_contentView;
    UITapGestureRecognizer *_undoTap;

    // Floating dock & buttons
    UIView *_dockContainer;
    UIScrollView *_dockScroll;
    UIButton *_backBtn;
    UIButton *_gridBtn;
    UIButton *_readBtn;
    UIButton *_penBtn;
    UIButton *_markerBtn;
    UIButton *_eraserBtn;
    UIButton *_noteBtn;
    UIButton *_colorBtn;
    UIView *_colorInnerDisc;
    UIButton *_undoBtn;
    UIButton *_redoBtn;
    UIButton *_trashBtn;
    UIButton *_bookmarkBtn;
    UIButton *_searchBtn;
    UIButton *_optionsBtn;
    UIButton *_shareBtn;

    UIButton *_edgeTab;
    PDFHitButton *_pagePillBtn;
    PDFHitButton *_saveWarningBtn;
    NSArray<UIView *> *_dockItems;
    UIButton *_searchCloseBtn;
    BOOL _dockHidden;
    NSTimer *_hideTimer;

    // Style popover panel
    UIView *_stylePanel;
    BOOL _panelOpen;
    NSMutableArray<UIButton *> *_swatchButtons;
    UISlider *_hueSlider;
    UISlider *_widthSlider;
    UILabel *_widthTitleLabel;
    PDFStrokePreviewView *_strokePreview;
    UISwitch *_snapSwitch;
    UIButton *_presetsBtn;

    // In-PDF Search bar
    UIView *_searchContainer;
    UISearchBar *_searchBar;
    UIButton *_searchStatusBtn;
    UIView *_searchResultsPanel;
    UILabel *_searchNoticeLabel;
    UITableView *_searchResultsTable;
    PDFSearchResults *_searchResults;
    UIButton *_searchPrevBtn;
    UIButton *_searchNextBtn;
    PDFCancelToken *_searchToken;
    NSArray<PDFSearchMatch *> *_searchMatches;
    NSInteger _currentMatchIndex;
    NSMutableArray<NSNumber *> *_jumpHistory;

    // Loading / Error / Export overlay (NEVER blocks Back button!)
    UIView *_loadingOverlay;
    UIActivityIndicatorView *_spinner;
    UILabel *_loadingLabel;
    UIProgressView *_progressBar;
    UIButton *_overlayActionBtn;

    PDFCancelToken *_preparationToken;
    PDFCancelToken *_openToken;
    PDFCancelToken *_exportCancelToken;
}

- (instancetype)initWithPath:(NSString *)pdfPath {
    self = [super init];
    if (self) {
        _pdfPath = [pdfPath copy];
        _pageFrames = [NSMutableArray array];
        _displayedPageIndex = NSNotFound;
        _loadedPages = [NSMutableDictionary dictionary];
        _swatchButtons = [NSMutableArray array];
        _jumpHistory = [NSMutableArray array];
        _currentMatchIndex = -1;
        [self loadUserPreferences];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    _isClosing = YES;
    [_openToken cancel];
    [_hideTimer invalidate];
    [_preparationToken cancel];
    [_searchToken cancel];
    [_exportCancelToken cancel];
}

- (UIStatusBarStyle)preferredStatusBarStyle {
    // Sepia and Night darken the backdrop in either app theme.
    return PDFAppThemeIsDark() || _theme != PDFReadingThemePaper ? UIStatusBarStyleLightContent : UIStatusBarStyleDefault;
}

- (BOOL)prefersStatusBarHidden {
    return NO;
}

#pragma mark - User Preferences

- (void)loadUserPreferences {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    _keepAwake = [ud boolForKey:kPrefKeepAwakeKey];
    if ([ud objectForKey:kPrefAutoTrimKey] != nil) {
        _autoTrim = [ud boolForKey:kPrefAutoTrimKey];
    } else {
        _autoTrim = YES;
    }
    if ([ud objectForKey:kPrefSnapLineKey] != nil) {
        _snapLines = [ud boolForKey:kPrefSnapLineKey];
    } else {
        _snapLines = YES;
    }

    NSInteger savedTheme = [ud integerForKey:kPrefThemeKey];
    _theme = (savedTheme >= PDFReadingThemePaper && savedTheme <= PDFReadingThemeNight) ? (PDFReadingTheme)savedTheme : PDFReadingThemePaper;

    NSInteger savedTool = [ud integerForKey:kPrefToolKey];
    _tool = (savedTool >= ReaderToolScroll && savedTool <= ReaderToolNote) ? (ReaderTool)savedTool : ReaderToolScroll;

    float pw = [ud floatForKey:kPrefPenWidthKey];
    _penWidthFraction = (pw >= 0.001f && pw <= 0.05f) ? pw : 0.004f;

    float mw = [ud floatForKey:kPrefMarkerWidthKey];
    _markerWidthFraction = (mw >= 0.008f && mw <= 0.12f) ? mw : 0.030f;

    if ([ud objectForKey:kPrefPenColorRKey] != nil) {
        _penColor = [UIColor colorWithRed:[ud floatForKey:kPrefPenColorRKey]
                                    green:[ud floatForKey:kPrefPenColorGKey]
                                     blue:[ud floatForKey:kPrefPenColorBKey]
                                    alpha:1.0f];
    } else {
        _penColor = [UIColor colorWithRed:0.08f green:0.08f blue:0.10f alpha:1.0f];
    }

    if ([ud objectForKey:kPrefMarkerColorRKey] != nil) {
        _markerColor = [UIColor colorWithRed:[ud floatForKey:kPrefMarkerColorRKey]
                                       green:[ud floatForKey:kPrefMarkerColorGKey]
                                        blue:[ud floatForKey:kPrefMarkerColorBKey]
                                       alpha:1.0f];
    } else {
        _markerColor = [UIColor colorWithRed:0.98f green:0.86f blue:0.12f alpha:1.0f];
    }
}

- (void)saveUserPreferences {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud setInteger:_tool forKey:kPrefToolKey];
    [ud setBool:_autoTrim forKey:kPrefAutoTrimKey];
    [ud setInteger:_theme forKey:kPrefThemeKey];
    [ud setBool:_snapLines forKey:kPrefSnapLineKey];
    [ud setFloat:(float)_penWidthFraction forKey:kPrefPenWidthKey];
    [ud setFloat:(float)_markerWidthFraction forKey:kPrefMarkerWidthKey];

    CGFloat r = 0, g = 0, b = 0, a = 1;
    if ([_penColor getRed:&r green:&g blue:&b alpha:&a]) {
        [ud setFloat:(float)r forKey:kPrefPenColorRKey];
        [ud setFloat:(float)g forKey:kPrefPenColorGKey];
        [ud setFloat:(float)b forKey:kPrefPenColorBKey];
    }
    if ([_markerColor getRed:&r green:&g blue:&b alpha:&a]) {
        [ud setFloat:(float)r forKey:kPrefMarkerColorRKey];
        [ud setFloat:(float)g forKey:kPrefMarkerColorGKey];
        [ud setFloat:(float)b forKey:kPrefMarkerColorBKey];
    }
}

- (UIColor *)activeDrawColor {
    return (_tool == ReaderToolMarker) ? _markerColor : _penColor;
}

- (void)setActiveDrawColor:(UIColor *)color {
    if (!color) return;
    if (_tool == ReaderToolMarker) {
        _markerColor = color;
    } else {
        _penColor = color;
    }
    [self saveUserPreferences];
    [self syncStyleUIAndLoadedPages];
}

#pragma mark - View Setup & Lifecycle

- (void)viewDidLoad {
    [super viewDidLoad];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(saveStateChanged:)
                                                 name:PDFAnnotationSaveStateDidChangeNotification object:nil];
    self.automaticallyAdjustsScrollViewInsets = NO;
    [self updateCanvasBackground];

    _scrollView = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    _scrollView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _scrollView.delegate = self;
    _scrollView.minimumZoomScale = 1.0f;
    _scrollView.maximumZoomScale = 4.0f;
    _scrollView.bouncesZoom = YES;
    _scrollView.alwaysBounceVertical = YES;
    _scrollView.showsHorizontalScrollIndicator = NO;
    _scrollView.indicatorStyle = UIScrollViewIndicatorStyleWhite;
    _scrollView.decelerationRate = UIScrollViewDecelerationRateNormal;
    [self.view addSubview:_scrollView];

    _contentView = [[UIView alloc] initWithFrame:CGRectZero];
    _contentView.backgroundColor = [UIColor clearColor];
    [_scrollView addSubview:_contentView];

    _undoTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleUndoTap:)];
    _undoTap.numberOfTouchesRequired = 2;
    _undoTap.delegate = self;
    _undoTap.enabled = NO;
    [_scrollView addGestureRecognizer:_undoTap];

    UITapGestureRecognizer *doubleTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleReadDoubleTap:)];
    doubleTap.numberOfTapsRequired = 2;
    doubleTap.delegate = self;
    [doubleTap requireGestureRecognizerToFail:_undoTap];
    [_scrollView addGestureRecognizer:doubleTap];

    UITapGestureRecognizer *singleTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleReadSingleTap:)];
    singleTap.numberOfTapsRequired = 1;
    singleTap.delegate = self;
    [singleTap requireGestureRecognizerToFail:_undoTap];
    [singleTap requireGestureRecognizerToFail:doubleTap];
    [_scrollView addGestureRecognizer:singleTap];

    [self setupLoadingOverlay];
    [self setupDockAndHUD];
    [self setupStylePanel];
    [self setupSearchBar];
}

- (void)startOpeningDocument {
    _loadingOverlay.hidden = NO;
    _loadingLabel.text = @"Opening PDF and annotations…";
    [_spinner startAnimating];
    NSString *path = _pdfPath;
    PDFCancelToken *token = [[PDFCancelToken alloc] init];
    _openToken = token;
    static dispatch_queue_t openQueue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ openQueue = dispatch_queue_create("com.pdfnotes.open", DISPATCH_QUEUE_SERIAL); });
    __weak typeof(self) weakSelf = self;
    dispatch_async(openQueue, ^{
        @autoreleasepool {
            if (token.isCancelled) return;
            PDFDoc *doc = [[PDFDoc alloc] initWithPath:path];
            if (token.isCancelled) return;
            AnnotationStore *store = [[AnnotationStore alloc] initWithPDFPath:path];
            if (token.isCancelled) return;
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(self) reader = weakSelf;
                if (!reader || token.isCancelled || reader->_openToken != token) return;
                reader->_openToken = nil;
                reader->_store = store;
                reader->_doc = doc;
                [reader documentDidOpen];
            });
        }
    });
}

- (void)documentDidOpen {
    [_spinner stopAnimating];
    if (!_doc) {
        [self showFatalError:@"Could not open this PDF file."];
        return;
    }
    if (_doc.isLocked) {
        [self promptForPDFPasswordWithRetryMessage:nil];
        return;
    }
    if (_doc.pageCount <= 0) {
        [self showFatalError:@"This PDF contains no readable pages."];
        return;
    }

    [self beginPreparingDocument];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    _readerVisible = YES;
    [self updateIdleTimer];
    _isClosing = NO;
    if (!_store && !_openToken) [self startOpeningDocument];
    // Leaving the screen stops the store's own retries; start them again.
    if (_store.saveFailing) [_store markDirty];
    [self.navigationController setNavigationBarHidden:YES animated:animated];
    [self setNeedsStatusBarAppearanceUpdate];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    _readerVisible = NO;
    [self updateIdleTimer];
    [_hideTimer invalidate];
    _hideTimer = nil;
    [_store flushSynchronously];

    if (self.isMovingFromParentViewController || self.isBeingDismissed) {
        _isClosing = YES;
        [_openToken cancel];
        _openToken = nil;
        [_preparationToken cancel];
        [_searchToken cancel];
        [_exportCancelToken cancel];
        [self.navigationController setNavigationBarHidden:NO animated:animated];
    }
}

- (void)updateIdleTimer {
    UIApplication *app = [UIApplication sharedApplication];
    if (_readerVisible && _keepAwake) {
        if (!app.idleTimerDisabled) {
            app.idleTimerDisabled = YES;
            _keptScreenAwake = YES;
        }
    } else if (_keptScreenAwake) {
        app.idleTimerDisabled = NO;
        _keptScreenAwake = NO;
    }
}

- (void)didReceiveMemoryWarning {
    [super didReceiveMemoryWarning];
    // Evict all offscreen pages immediately to prevent iOS 9 Jetsam kills on 1GB iPad 3!
    CGRect visible = [self currentViewportInContentCoords];
    NSArray<NSNumber *> *keys = [_loadedPages allKeys];
    for (NSNumber *k in keys) {
        NSInteger idx = [k integerValue];
        if (idx >= 0 && (NSUInteger)idx < _pageFrames.count) {
            CGRect pf = [_pageFrames[(NSUInteger)idx] CGRectValue];
            if (!CGRectIntersectsRect(pf, CGRectInset(visible, 0.0f, -80.0f))) {
                PageView *pv = _loadedPages[k];
                [pv releaseContent];
                [pv removeFromSuperview];
                [_loadedPages removeObjectForKey:k];
            }
        }
    }
    PDFDoc *doc = _doc;
    dispatch_async([PDFDoc renderQueue], ^{ [doc purgeDocumentCaches]; });
}

- (void)updateCanvasBackground {
    if (_theme == PDFReadingThemeSepia) {
        self.view.backgroundColor = [UIColor colorWithRed:0.24f green:0.21f blue:0.18f alpha:1.0f];
    } else if (_theme == PDFReadingThemeNight) {
        self.view.backgroundColor = [UIColor colorWithRed:0.06f green:0.06f blue:0.08f alpha:1.0f];
    } else {
        self.view.backgroundColor = PDFColor(PDFColorCanvas);
    }
    [self setNeedsStatusBarAppearanceUpdate];
}

#pragma mark - Password Unlock & Preparation

- (void)promptForPDFPasswordWithRetryMessage:(NSString *)retryMsg {
    [_loadingOverlay setHidden:NO];
    [_spinner stopAnimating];
    _progressBar.hidden = YES;
    _loadingLabel.text = retryMsg ?: @"This PDF is password-protected.";
    _overlayActionBtn.hidden = NO;
    [_overlayActionBtn setTitle:@"Enter Password" forState:UIControlStateNormal];

    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Password Required"
                                                                message:(retryMsg ?: @"Enter the password to unlock this PDF.")
                                                         preferredStyle:UIAlertControllerStyleAlert];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.secureTextEntry = YES;
        tf.placeholder = @"Password";
    }];
    __weak typeof(self) weakSelf = self;
    [ac addAction:[UIAlertAction actionWithTitle:@"Back" style:UIAlertActionStyleCancel handler:^(UIAlertAction *action) {
        [weakSelf backTapped];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"Unlock" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        __strong typeof(self) sSelf = weakSelf;
        if (!sSelf) return;
        NSString *pwd = ac.textFields.firstObject.text ?: @"";
        if ([sSelf->_doc unlockWithPassword:pwd] && sSelf->_doc.pageCount > 0) {
            sSelf->_overlayActionBtn.hidden = YES;
            [sSelf beginPreparingDocument];
        } else {
            [sSelf promptForPDFPasswordWithRetryMessage:@"Incorrect password. Please try again."];
        }
    }]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)showFatalError:(NSString *)message {
    _loadingOverlay.hidden = NO;
    [_spinner stopAnimating];
    _progressBar.hidden = YES;
    _loadingLabel.text = message;
    _overlayActionBtn.hidden = NO;
    [_overlayActionBtn setTitle:@"Back to Library" forState:UIControlStateNormal];
}

- (void)overlayActionTapped {
    if (_exportCancelToken) {
        [_exportCancelToken cancel];
        return;
    }
    if (_doc && _doc.isLocked) {
        [self promptForPDFPasswordWithRetryMessage:nil];
        return;
    }
    [self backTapped];
}

- (void)beginPreparingDocument {
    BOOL needsTrim = _autoTrim && ![_doc hasCachedTrims];
    _loadingOverlay.hidden = NO;
    [_spinner startAnimating];
    _progressBar.hidden = !needsTrim;
    _progressBar.progress = 0.0f;
    _overlayActionBtn.hidden = YES;
    _loadingLabel.text = needsTrim ? [NSString stringWithFormat:@"Optimizing margins (0 / %ld)…", (long)_doc.pageCount]
                                   : @"Preparing page layout…";

    [_preparationToken cancel];
    PDFCancelToken *token = [[PDFCancelToken alloc] init];
    _preparationToken = token;
    PDFDoc *doc = _doc;
    NSInteger total = doc.pageCount;

    __weak typeof(self) weakSelf = self;
    dispatch_async([PDFDoc renderQueue], ^{
        if (token.isCancelled) return;
        if (needsTrim) {
            [doc prepareTrimsWithCancelToken:token progress:^(float progress) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    __strong typeof(self) sSelf = weakSelf;
                    if (!sSelf || sSelf->_isClosing || token.isCancelled) return;
                    sSelf->_progressBar.progress = progress;
                    NSInteger done = (NSInteger)roundf(progress * (float)total);
                    sSelf->_loadingLabel.text = [NSString stringWithFormat:@"Optimizing margins (%ld / %ld)…", (long)done, (long)total];
                });
            }];
        }
        [doc preparePageSizesWithCancelToken:token];
        if (token.isCancelled) return;

        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(self) sSelf = weakSelf;
            if (!sSelf || sSelf->_isClosing || token.isCancelled || sSelf->_preparationToken != token) return;
            sSelf->_preparationToken = nil;
            [sSelf->_spinner stopAnimating];
            sSelf->_loadingOverlay.hidden = YES;
            [sSelf finishBuildingDocument];
        });
    });
}

- (void)finishBuildingDocument {
    // Re-entered after enabling Auto-Trim mid-read: keep the reader's place.
    BOOL rebuilding = _didRestoreInitialPage;
    NSInteger savedPage = _store.lastPageIndex;
    _pagesReady = YES;
    _lastLayoutSize = self.view.bounds.size;
    [self layoutPagesPreservingAnchor:rebuilding];

    if (rebuilding) {
        for (PageView *pv in [_loadedPages allValues]) {
            [pv reloadAnnotationsFromStore];
        }
    } else {
        _didRestoreInitialPage = YES;
        PDFSetLibraryContinueReadingPath(_pdfPath, [AnnotationStore documentsDirectory], [NSUserDefaults standardUserDefaults]);
        PDFNoteLibraryRecent(_pdfPath, [AnnotationStore documentsDirectory], [NSUserDefaults standardUserDefaults]);
        if (savedPage > 0 && savedPage < _doc.pageCount) {
            [self jumpToPage:savedPage animated:NO];
        }
    }

    [self updateVisiblePagesForceRender:YES];
    [self applyCurrentToolConfiguration];
    [self updateUndoRedoButtons];
    [self resetHideTimer];
}

#pragma mark - UI Construction (Dock, Style Panel, Search, Overlay)

- (UIButton *)makeDockButton:(UIImage *)icon caption:(NSString *)caption label:(NSString *)label
                        hint:(NSString *)hint action:(SEL)action {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.frame = CGRectMake(0, 0, 50.0f, PDFMinTouchTarget);
    if (icon) [b setImage:icon forState:UIControlStateNormal];
    // The icon sits in the top of the button; the caption takes the bottom 13 pt.
    b.imageEdgeInsets = UIEdgeInsetsMake(0.0f, 0.0f, 13.0f, 0.0f);
    b.tintColor = PDFColor(PDFColorChromeContent);
    b.layer.cornerRadius = PDFRadiusControl;
    b.accessibilityLabel = label;
    b.accessibilityHint = hint;
    [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];

    UILabel *text = [[UILabel alloc] initWithFrame:CGRectMake(1.0f, b.bounds.size.height - 14.0f, b.bounds.size.width - 2.0f, 13.0f)];
    text.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
    text.tag = kDockCaptionTag;
    text.text = caption;
    text.font = PDFFont(PDFTypeDockCaption);
    text.textColor = PDFColor(PDFColorChromeContent);
    text.textAlignment = NSTextAlignmentCenter;
    text.adjustsFontSizeToFitWidth = YES;
    text.minimumScaleFactor = 0.8f;
    text.isAccessibilityElement = NO;
    [b addSubview:text];
    return b;
}

- (void)setDockButton:(UIButton *)button contentColor:(UIColor *)color {
    button.tintColor = color;
    ((UILabel *)[button viewWithTag:kDockCaptionTag]).textColor = color;
}

- (UIView *)makeDockSeparator {
    UIView *sep = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 28.0f, 1.0f)];
    sep.backgroundColor = PDFColor(PDFColorChromeBorder);
    return sep;
}

- (void)setupLoadingOverlay {
    // Added below the tool rail so its Library button stays tappable while loading.
    _loadingOverlay = [[UIView alloc] initWithFrame:self.view.bounds];
    _loadingOverlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _loadingOverlay.backgroundColor = PDFColor(PDFColorChromeScrim);
    _loadingOverlay.hidden = YES;
    [self.view addSubview:_loadingOverlay];

    _spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhiteLarge];
    [_loadingOverlay addSubview:_spinner];

    _loadingLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    _loadingLabel.textColor = [UIColor whiteColor];
    _loadingLabel.font = PDFFont(PDFTypeBody);
    _loadingLabel.textAlignment = NSTextAlignmentCenter;
    _loadingLabel.numberOfLines = 3;
    [_loadingOverlay addSubview:_loadingLabel];

    _progressBar = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleBar];
    _progressBar.progressTintColor = PDFColor(PDFColorAccent);
    _progressBar.trackTintColor = [UIColor colorWithWhite:1.0f alpha:0.20f];
    _progressBar.hidden = YES;
    [_loadingOverlay addSubview:_progressBar];

    _overlayActionBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [_overlayActionBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    _overlayActionBtn.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.18f];
    _overlayActionBtn.titleLabel.font = PDFFont(PDFTypeControl);
    _overlayActionBtn.layer.cornerRadius = PDFRadiusControl;
    _overlayActionBtn.hidden = YES;
    [_overlayActionBtn addTarget:self action:@selector(overlayActionTapped) forControlEvents:UIControlEventTouchUpInside];
    [_loadingOverlay addSubview:_overlayActionBtn];
}

- (void)setupDockAndHUD {
    _dockContainer = [[UIView alloc] initWithFrame:CGRectMake(kRailLeft, kRailEdge, 56.0f, 640.0f)];
    _dockContainer.backgroundColor = PDFColor(PDFColorChromeSurface);
    _dockContainer.layer.cornerRadius = PDFRadiusPanel;
    _dockContainer.layer.borderWidth = 0.5f;
    _dockContainer.layer.borderColor = PDFColor(PDFColorChromeBorder).CGColor;
    _dockContainer.layer.shadowColor = [UIColor blackColor].CGColor;
    _dockContainer.layer.shadowOpacity = PDFAppThemeIsDark() ? 0.35f : 0.16f;
    _dockContainer.layer.shadowOffset = CGSizeMake(0.0f, 4.0f);
    _dockContainer.layer.shadowRadius = 10.0f;
    [self.view addSubview:_dockContainer];

    _dockScroll = [[UIScrollView alloc] initWithFrame:_dockContainer.bounds];
    _dockScroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _dockScroll.showsHorizontalScrollIndicator = NO;
    _dockScroll.showsVerticalScrollIndicator = NO;
    _dockScroll.bounces = YES;
    [_dockContainer addSubview:_dockScroll];

    _backBtn     = [self makeDockButton:PDFIconBack() caption:@"Library" label:@"Back to library" hint:nil action:@selector(backTapped)];
    _gridBtn     = [self makeDockButton:PDFIconGrid() caption:@"Pages" label:@"Pages, outline and saved pages" hint:nil action:@selector(gridTapped)];
    _readBtn     = [self makeDockButton:PDFIconRead() caption:@"Read" label:@"Read mode"
                                   hint:@"Scroll and zoom without drawing." action:@selector(readToolTapped)];
    _penBtn      = [self makeDockButton:PDFIconPen() caption:@"Pen" label:@"Pen"
                                   hint:@"Double tap again to change color and width." action:@selector(penToolTapped)];
    _markerBtn   = [self makeDockButton:PDFIconMarker() caption:@"Marker" label:@"Marker"
                                   hint:@"Double tap again to change color and width." action:@selector(markerToolTapped)];
    _eraserBtn   = [self makeDockButton:PDFIconEraser() caption:@"Eraser" label:@"Eraser" hint:nil action:@selector(eraserToolTapped)];
    _noteBtn     = [self makeDockButton:PDFIconNote() caption:@"Note" label:@"Sticky note"
                                   hint:@"Tap the page to place a note." action:@selector(noteToolTapped)];

    _colorBtn    = [self makeDockButton:nil caption:@"Style" label:@"Ink color and width" hint:nil action:@selector(colorButtonTapped)];
    _colorInnerDisc = [[UIView alloc] initWithFrame:CGRectMake(14.0f, 5.0f, 22.0f, 22.0f)];
    _colorInnerDisc.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
    _colorInnerDisc.userInteractionEnabled = NO;
    _colorInnerDisc.layer.cornerRadius = 11.0f;
    _colorInnerDisc.layer.borderWidth = 2.0f;
    _colorInnerDisc.layer.borderColor = PDFColor(PDFColorChromeContent).CGColor;
    [_colorBtn addSubview:_colorInnerDisc];

    _undoBtn     = [self makeDockButton:PDFIconUndo() caption:@"Undo" label:@"Undo" hint:nil action:@selector(undoTapped)];
    _redoBtn     = [self makeDockButton:PDFIconRedo() caption:@"Redo" label:@"Redo" hint:nil action:@selector(redoTapped)];
    _trashBtn    = [self makeDockButton:PDFIconTrash() caption:@"Clear" label:@"Clear this page"
                                   hint:@"Asks before removing this page's strokes and notes." action:@selector(trashTapped)];
    _bookmarkBtn = [self makeDockButton:PDFIconBookmark(NO) caption:@"Mark" label:@"Bookmark this page" hint:nil action:@selector(bookmarkTapped)];
    [_bookmarkBtn setImage:PDFIconBookmark(YES) forState:UIControlStateSelected];
    _bookmarkBtn.accessibilityValue = @"Off";
    _searchBtn   = [self makeDockButton:PDFIconSearch() caption:@"Search" label:@"Search in document" hint:nil action:@selector(searchButtonTapped)];
    _optionsBtn  = [self makeDockButton:PDFIconCrop() caption:@"Options" label:@"Reader options"
                                   hint:@"Go to page, theme, margins and screen settings." action:@selector(optionsTapped)];
    _shareBtn    = [self makeDockButton:PDFIconShare() caption:@"Share" label:@"Share or export" hint:nil action:@selector(shareTapped)];

    // Order: navigate | tools | history | document.
    _dockItems = @[
        _backBtn, _gridBtn, [self makeDockSeparator],
        _readBtn, _penBtn, _markerBtn, _eraserBtn, _noteBtn, _colorBtn, [self makeDockSeparator],
        _undoBtn, _redoBtn, _trashBtn, [self makeDockSeparator],
        _bookmarkBtn, _searchBtn, _optionsBtn, _shareBtn
    ];
    for (UIView *v in _dockItems) [_dockScroll addSubview:v];
    [self layoutRailItemsForHeight:_dockContainer.bounds.size.height];

    // Case-friendly left edge pull tab when the rail is hidden
    _edgeTab = [UIButton buttonWithType:UIButtonTypeCustom];
    _edgeTab.frame = CGRectMake(0.0f, 120.0f, 44.0f, 72.0f);
    _edgeTab.backgroundColor = PDFColor(PDFColorChromeScrim);
    _edgeTab.accessibilityLabel = @"Show toolbar";
    _edgeTab.tintColor = [UIColor whiteColor];
    [_edgeTab setImage:PDFIconChevron() forState:UIControlStateNormal];
    _edgeTab.layer.cornerRadius = 10.0f;
    _edgeTab.layer.borderWidth = 0.5f;
    _edgeTab.layer.borderColor = PDFColor(PDFColorChromeBorder).CGColor;
    _edgeTab.hidden = YES;
    [_edgeTab addTarget:self action:@selector(edgeTabTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_edgeTab];

    // Interactive bottom page pill (tapping opens Page Grid / TOC / Bookmarks!)
    _pagePillBtn = [PDFHitButton buttonWithType:UIButtonTypeCustom];
    _pagePillBtn.hitOutsets = UIEdgeInsetsMake(6.0f, 0.0f, 6.0f, 0.0f);
    _pagePillBtn.backgroundColor = PDFColor(PDFColorChromeSurface);
    [_pagePillBtn setTitleColor:PDFColor(PDFColorChromeContent) forState:UIControlStateNormal];
    _pagePillBtn.titleLabel.font = PDFFont(PDFTypeControl);
    _pagePillBtn.layer.cornerRadius = 16.0f;
    _pagePillBtn.layer.borderWidth = 0.5f;
    _pagePillBtn.layer.borderColor = PDFColor(PDFColorChromeBorder).CGColor;
    _pagePillBtn.accessibilityHint = @"Opens pages, outline and saved pages.";
    [_pagePillBtn addTarget:self action:@selector(gridTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_pagePillBtn];

    // Stays on screen for as long as the annotation file cannot be written.
    _saveWarningBtn = [PDFHitButton buttonWithType:UIButtonTypeCustom];
    _saveWarningBtn.hitOutsets = UIEdgeInsetsMake(6.0f, 0.0f, 6.0f, 0.0f);
    _saveWarningBtn.backgroundColor = PDFColor(PDFColorDanger);
    [_saveWarningBtn setTitle:@"Changes not saved · Tap to retry" forState:UIControlStateNormal];
    [_saveWarningBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    _saveWarningBtn.titleLabel.font = PDFFont(PDFTypeControl);
    _saveWarningBtn.layer.cornerRadius = 16.0f;
    _saveWarningBtn.accessibilityLabel = @"Changes not saved";
    _saveWarningBtn.accessibilityHint = @"Tries to save your ink and notes again.";
    _saveWarningBtn.hidden = YES;
    [_saveWarningBtn addTarget:self action:@selector(saveWarningTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_saveWarningBtn];
}

- (void)setupStylePanel {
    _stylePanel = [[UIView alloc] initWithFrame:CGRectMake(0, 78.0f, 308.0f, kStylePanelHeight)];
    _stylePanel.backgroundColor = PDFColor(PDFColorChromePanel);
    _stylePanel.layer.cornerRadius = PDFRadiusPanel;
    _stylePanel.layer.borderWidth = 0.5f;
    _stylePanel.layer.borderColor = PDFColor(PDFColorChromeBorder).CGColor;
    _stylePanel.layer.shadowColor = [UIColor blackColor].CGColor;
    _stylePanel.layer.shadowOpacity = PDFAppThemeIsDark() ? 0.40f : 0.18f;
    _stylePanel.layer.shadowOffset = CGSizeMake(0.0f, 6.0f);
    _stylePanel.layer.shadowRadius = 14.0f;
    _stylePanel.hidden = YES;
    _stylePanel.alpha = 0.0f;
    [self.view addSubview:_stylePanel];

    NSArray<UIColor *> *presets = @[
        [UIColor colorWithRed:0.08f green:0.08f blue:0.10f alpha:1.0f], // Ink Black
        [UIColor colorWithRed:0.12f green:0.24f blue:0.52f alpha:1.0f], // Navy
        [UIColor colorWithRed:0.12f green:0.45f blue:0.96f alpha:1.0f], // Royal Blue
        [UIColor colorWithRed:0.88f green:0.16f blue:0.18f alpha:1.0f], // Crimson
        [UIColor colorWithRed:0.12f green:0.66f blue:0.32f alpha:1.0f], // Emerald
        [UIColor colorWithRed:0.96f green:0.52f blue:0.10f alpha:1.0f], // Orange
        [UIColor colorWithRed:0.58f green:0.24f blue:0.86f alpha:1.0f], // Violet
        [UIColor colorWithRed:0.98f green:0.86f blue:0.12f alpha:1.0f], // Highlighter Yellow
        [UIColor colorWithRed:0.98f green:0.98f blue:0.98f alpha:1.0f], // White
    ];

    CGFloat sx = 14.0f;
    for (NSUInteger i = 0; i < presets.count; i++) {
        UIButton *sw = [UIButton buttonWithType:UIButtonTypeCustom];
        sw.frame = CGRectMake(sx, 14.0f, 26.0f, 26.0f);
        sw.backgroundColor = presets[i];
        sw.tag = (NSInteger)i;
        sw.layer.cornerRadius = 13.0f;
        sw.layer.borderWidth = 1.5f;
        sw.layer.borderColor = PDFColor(PDFColorChromeBorder).CGColor;
        [sw addTarget:self action:@selector(presetSwatchTapped:) forControlEvents:UIControlEventTouchUpInside];
        [_stylePanel addSubview:sw];
        [_swatchButtons addObject:sw];
        sx += 31.5f;
    }

    UILabel *hueLabel = [[UILabel alloc] initWithFrame:CGRectMake(14.0f, 48.0f, 90.0f, 16.0f)];
    hueLabel.text = @"Custom Hue";
    hueLabel.font = [UIFont systemFontOfSize:11.5f];
    hueLabel.textColor = PDFColor(PDFColorChromeContentSecondary);
    [_stylePanel addSubview:hueLabel];

    _hueSlider = [[UISlider alloc] initWithFrame:CGRectMake(14.0f, 65.0f, 280.0f, 24.0f)];
    _hueSlider.minimumValue = 0.0f;
    _hueSlider.maximumValue = 1.0f;
    UIImage *rainbow = PDFRainbowTrackImage(CGSizeMake(260.0f, 8.0f));
    [_hueSlider setMinimumTrackImage:rainbow forState:UIControlStateNormal];
    [_hueSlider setMaximumTrackImage:rainbow forState:UIControlStateNormal];
    [_hueSlider addTarget:self action:@selector(hueSliderChanged:) forControlEvents:UIControlEventValueChanged];
    [_stylePanel addSubview:_hueSlider];

    _widthTitleLabel = [[UILabel alloc] initWithFrame:CGRectMake(14.0f, 94.0f, 160.0f, 16.0f)];
    _widthTitleLabel.text = @"Thickness";
    _widthTitleLabel.font = [UIFont systemFontOfSize:11.5f];
    _widthTitleLabel.textColor = PDFColor(PDFColorChromeContentSecondary);
    [_stylePanel addSubview:_widthTitleLabel];

    _widthSlider = [[UISlider alloc] initWithFrame:CGRectMake(14.0f, 112.0f, 182.0f, 26.0f)];
    _widthSlider.minimumValue = 0.0f;
    _widthSlider.maximumValue = 1.0f;
    _widthSlider.minimumTrackTintColor = PDFColor(PDFColorAccent);
    [_widthSlider addTarget:self action:@selector(widthSliderChanged:) forControlEvents:UIControlEventValueChanged];
    [_stylePanel addSubview:_widthSlider];

    _strokePreview = [[PDFStrokePreviewView alloc] initWithFrame:CGRectMake(204.0f, 106.0f, 90.0f, 34.0f)];
    _strokePreview.backgroundColor = [UIColor clearColor];
    [_stylePanel addSubview:_strokePreview];

    UILabel *snapLabel = [[UILabel alloc] initWithFrame:CGRectMake(14.0f, 156.0f, 210.0f, 36.0f)];
    snapLabel.text = @"Hold to Snap Straight Line\n(Pause finger 0.4s at end of stroke)";
    snapLabel.numberOfLines = 2;
    snapLabel.font = [UIFont systemFontOfSize:11.5f];
    snapLabel.textColor = PDFColor(PDFColorChromeContentSecondary);
    [_stylePanel addSubview:snapLabel];

    _snapSwitch = [[UISwitch alloc] initWithFrame:CGRectZero];
    _snapSwitch.on = _snapLines;
    _snapSwitch.onTintColor = PDFColor(PDFColorAccent);
    [_snapSwitch addTarget:self action:@selector(snapSwitchChanged:) forControlEvents:UIControlEventValueChanged];
    CGRect sf = _snapSwitch.frame;
    sf.origin = CGPointMake(294.0f - sf.size.width, 159.0f);
    _snapSwitch.frame = sf;
    [_stylePanel addSubview:_snapSwitch];

    _presetsBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    _presetsBtn.frame = CGRectMake(14.0f, 202.0f, 280.0f, 44.0f);
    _presetsBtn.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [_presetsBtn setTitle:@"Presets…" forState:UIControlStateNormal];
    _presetsBtn.titleLabel.font = PDFFont(PDFTypeControl);
    _presetsBtn.tintColor = PDFColor(PDFColorChromeContent);
    _presetsBtn.backgroundColor = PDFColor(PDFColorChromeFill);
    _presetsBtn.layer.cornerRadius = 8.0f;
    _presetsBtn.accessibilityLabel = @"Pen and marker presets";
    _presetsBtn.accessibilityHint = @"Applies, saves or deletes a named pen or marker style.";
    [_presetsBtn addTarget:self action:@selector(presetsTapped) forControlEvents:UIControlEventTouchUpInside];
    [_stylePanel addSubview:_presetsBtn];
}

- (void)setupSearchBar {
    _searchContainer = [[UIView alloc] initWithFrame:CGRectMake(12.0f, 78.0f, 460.0f, 44.0f)];
    _searchContainer.backgroundColor = PDFColor(PDFColorChromePanel);
    _searchContainer.layer.cornerRadius = PDFRadiusPanel;
    _searchContainer.layer.borderWidth = 0.5f;
    _searchContainer.layer.borderColor = PDFColor(PDFColorChromeBorder).CGColor;
    _searchContainer.hidden = YES;
    [self.view addSubview:_searchContainer];

    _searchBar = [[UISearchBar alloc] initWithFrame:CGRectMake(4.0f, 4.0f, 250.0f, 36.0f)];
    _searchBar.searchBarStyle = UISearchBarStyleMinimal;
    _searchBar.barStyle = PDFAppThemeIsDark() ? UIBarStyleBlack : UIBarStyleDefault;
    _searchBar.keyboardAppearance = PDFAppThemeIsDark() ? UIKeyboardAppearanceDark : UIKeyboardAppearanceDefault;
    _searchBar.tintColor = PDFColor(PDFColorAccent);
    _searchBar.placeholder = @"Find text in PDF…";
    _searchBar.delegate = self;
    [_searchContainer addSubview:_searchBar];

    // The status doubles as the toggle for the results list.
    _searchStatusBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    _searchStatusBtn.frame = CGRectMake(258.0f, 0.0f, 92.0f, 44.0f);
    _searchStatusBtn.titleLabel.font = PDFFont(PDFTypeMeta);
    _searchStatusBtn.titleLabel.adjustsFontSizeToFitWidth = YES;
    _searchStatusBtn.titleLabel.minimumScaleFactor = 0.75f;
    [_searchStatusBtn setTitleColor:PDFColor(PDFColorChromeContentSecondary) forState:UIControlStateNormal];
    _searchStatusBtn.contentHorizontalAlignment = UIControlContentHorizontalAlignmentRight;
    _searchStatusBtn.accessibilityHint = @"Shows or hides the list of results.";
    [_searchStatusBtn addTarget:self action:@selector(searchStatusTapped) forControlEvents:UIControlEventTouchUpInside];
    [_searchContainer addSubview:_searchStatusBtn];

    _searchPrevBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [_searchPrevBtn setTitle:@"◀" forState:UIControlStateNormal];
    [_searchPrevBtn setTitleColor:PDFColor(PDFColorChromeContent) forState:UIControlStateNormal];
    _searchPrevBtn.accessibilityLabel = @"Previous match";
    _searchPrevBtn.frame = CGRectMake(354.0f, 4.0f, 34.0f, 36.0f);
    [_searchPrevBtn addTarget:self action:@selector(searchPrevTapped) forControlEvents:UIControlEventTouchUpInside];
    [_searchContainer addSubview:_searchPrevBtn];

    _searchNextBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [_searchNextBtn setTitle:@"▶" forState:UIControlStateNormal];
    [_searchNextBtn setTitleColor:PDFColor(PDFColorChromeContent) forState:UIControlStateNormal];
    _searchNextBtn.accessibilityLabel = @"Next match";
    _searchNextBtn.frame = CGRectMake(388.0f, 4.0f, 34.0f, 36.0f);
    [_searchNextBtn addTarget:self action:@selector(searchNextTapped) forControlEvents:UIControlEventTouchUpInside];
    [_searchContainer addSubview:_searchNextBtn];

    UIButton *closeSearch = [UIButton buttonWithType:UIButtonTypeSystem];
    _searchCloseBtn = closeSearch;
    closeSearch.accessibilityLabel = @"Close search";
    [closeSearch setTitle:@"✕" forState:UIControlStateNormal];
    [closeSearch setTitleColor:PDFColor(PDFColorChromeContentSecondary) forState:UIControlStateNormal];
    closeSearch.titleLabel.font = [UIFont boldSystemFontOfSize:15.0f];
    closeSearch.frame = CGRectMake(424.0f, 4.0f, 32.0f, 36.0f);
    [closeSearch addTarget:self action:@selector(closeSearchTapped) forControlEvents:UIControlEventTouchUpInside];
    [_searchContainer addSubview:closeSearch];

    _searchResultsPanel = [[UIView alloc] initWithFrame:CGRectZero];
    _searchResultsPanel.backgroundColor = PDFColor(PDFColorChromePanel);
    _searchResultsPanel.layer.cornerRadius = PDFRadiusPanel;
    _searchResultsPanel.layer.borderWidth = 0.5f;
    _searchResultsPanel.layer.borderColor = PDFColor(PDFColorChromeBorder).CGColor;
    _searchResultsPanel.clipsToBounds = YES;
    _searchResultsPanel.hidden = YES;
    [self.view addSubview:_searchResultsPanel];

    _searchNoticeLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    _searchNoticeLabel.font = PDFFont(PDFTypeMeta);
    _searchNoticeLabel.textColor = PDFColor(PDFColorChromeContent);
    _searchNoticeLabel.numberOfLines = 0;
    [_searchResultsPanel addSubview:_searchNoticeLabel];

    _searchResultsTable = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _searchResultsTable.dataSource = self;
    _searchResultsTable.delegate = self;
    _searchResultsTable.backgroundColor = [UIColor clearColor];
    _searchResultsTable.separatorColor = PDFColor(PDFColorChromeBorder);
    _searchResultsTable.indicatorStyle = PDFAppThemeIsDark() ? UIScrollViewIndicatorStyleWhite : UIScrollViewIndicatorStyleBlack;
    _searchResultsTable.rowHeight = kSearchResultRowHeight;
    _searchResultsTable.tableFooterView = [[UIView alloc] initWithFrame:CGRectZero];
    [_searchResultsPanel addSubview:_searchResultsTable];
}

#pragma mark - Responsive Layout & Rotation Preservation

- (PDFRailMetrics)layoutRailItemsForHeight:(CGFloat)availableHeight {
    NSUInteger separators = 0;
    for (UIView *v in _dockItems) if (![v isKindOfClass:[UIButton class]]) separators++;
    PDFRailMetrics m = PDFRailMetricsForHeight(availableHeight, _dockItems.count - separators, separators);
    CGFloat buttonW = m.railWidth - 6.0f;
    CGFloat x = floorf((float)((m.railWidth - buttonW) * 0.5f));
    CGFloat y = m.inset;
    for (UIView *v in _dockItems) {
        if ([v isKindOfClass:[UIButton class]]) {
            v.frame = CGRectMake(x, y, buttonW, m.buttonLength);
            y += m.buttonLength;
        } else {
            v.frame = CGRectMake(floorf((float)((m.railWidth - 28.0f) * 0.5f)), y + 3.0f, 28.0f, 1.0f);
            y += m.separatorSlot;
        }
    }
    _dockScroll.contentSize = CGSizeMake(m.railWidth, m.contentLength);
    return m;
}

- (void)layoutHUDChrome {
    CGSize boundsSz = self.view.bounds.size;
    // The rail is centered on the left edge and scrolls when the screen is too short for every tool.
    CGFloat maxRailH = MAX(200.0f, boundsSz.height - kRailEdge * 2.0f);
    PDFRailMetrics rail = [self layoutRailItemsForHeight:maxRailH];
    CGFloat railH = MIN(rail.contentLength, maxRailH);
    CGFloat railY = MAX(kRailEdge, floorf((float)((boundsSz.height - railH) * 0.5f)));
    _dockContainer.frame = CGRectMake(kRailLeft, railY, rail.railWidth, railH);
    _dockContainer.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:_dockContainer.bounds cornerRadius:PDFRadiusPanel].CGPath;

    _edgeTab.frame = CGRectMake(-6.0f, floorf((float)(boundsSz.height * 0.42f)), 44.0f, 72.0f);

    // Style panel opens beside the rail, level with the Style button.
    CGFloat railRight = CGRectGetMaxX(_dockContainer.frame) + 8.0f;
    CGRect colorInView = [_dockScroll convertRect:_colorBtn.frame toView:self.view];
    // A phone has no room beside the rail, so the panel and the search bar lie over it at full width.
    CGFloat chromeLeft = (boundsSz.width - railRight - 10.0f >= 308.0f) ? railRight : 10.0f;
    CGFloat panelW = MIN(308.0f, boundsSz.width - chromeLeft - 10.0f);
    CGFloat panelY = CGRectGetMidY(colorInView) - kStylePanelHeight * 0.5f;
    panelY = MAX(kChromeTop, MIN(boundsSz.height - kStylePanelHeight - 10.0f, panelY));
    if (chromeLeft < railRight) {
        // Over the rail the panel goes below or above the Style button so the button can still close it.
        CGFloat below = CGRectGetMaxY(colorInView) + 8.0f;
        CGFloat above = CGRectGetMinY(colorInView) - 8.0f - kStylePanelHeight;
        if (below + kStylePanelHeight <= boundsSz.height - 10.0f) panelY = below;
        else if (above >= kChromeTop) panelY = above;
    }
    _stylePanel.frame = CGRectMake(chromeLeft, floorf((float)panelY), panelW, kStylePanelHeight);
    _stylePanel.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:_stylePanel.bounds cornerRadius:PDFRadiusPanel].CGPath;

    // Search bar container
    CGFloat searchW = MIN(490.0f, boundsSz.width - chromeLeft - 10.0f);
    CGFloat searchX = MAX(chromeLeft, floorf((float)((boundsSz.width - searchW) * 0.5f)));
    _searchContainer.frame = CGRectMake(searchX, kChromeTop, searchW, 44.0f);
    CGFloat controlsW = 226.0f;
    _searchBar.frame = CGRectMake(4.0f, 4.0f, MAX(110.0f, searchW - controlsW - 8.0f), 36.0f);
    _searchPrevBtn.frame = CGRectMake(searchW - 136.0f, 0.0f, PDFMinTouchTarget, 44.0f);
    // On a narrow reader the field keeps its minimum width and the status shrinks instead of sliding under the arrows.
    CGFloat statusX = CGRectGetMaxX(_searchBar.frame) + 2.0f;
    CGFloat statusW = MAX(0.0f, MIN(88.0f, CGRectGetMinX(_searchPrevBtn.frame) - statusX - 2.0f));
    _searchStatusBtn.frame = CGRectMake(statusX, 0.0f, statusW, 44.0f);
    _searchNextBtn.frame = CGRectMake(searchW - 92.0f, 0.0f, PDFMinTouchTarget, 44.0f);
    _searchCloseBtn.frame = CGRectMake(searchW - 48.0f, 0.0f, PDFMinTouchTarget, 44.0f);
    [self layoutSearchResultsPanel];

    // Loading overlay subviews
    CGFloat cx = boundsSz.width * 0.5f;
    CGFloat cy = boundsSz.height * 0.5f;
    _spinner.center = CGPointMake(cx, cy - 30.0f);
    _loadingLabel.frame = CGRectMake(32.0f, cy + 4.0f, boundsSz.width - 64.0f, 60.0f);
    _progressBar.frame = CGRectMake(cx - 120.0f, cy + 68.0f, 240.0f, 4.0f);
    _overlayActionBtn.frame = CGRectMake(cx - 85.0f, cy + 84.0f, 170.0f, PDFMinTouchTarget);

    [self updatePagePillFrame];
}

- (void)updatePagePillFrame {
    [_pagePillBtn sizeToFit];
    CGFloat w = MAX(86.0f, _pagePillBtn.bounds.size.width + 28.0f);
    CGFloat h = 32.0f;
    CGSize boundsSz = self.view.bounds.size;
    _pagePillBtn.frame = CGRectMake(floorf((float)((boundsSz.width - w) * 0.5f)),
                                    boundsSz.height - h - 12.0f,
                                    w,
                                    h);
    [_saveWarningBtn sizeToFit];
    CGFloat warningW = MIN(boundsSz.width - 20.0f, _saveWarningBtn.bounds.size.width + 28.0f);
    _saveWarningBtn.frame = CGRectMake(floorf((float)((boundsSz.width - warningW) * 0.5f)),
                                       CGRectGetMinY(_pagePillBtn.frame) - h - 10.0f, warningW, h);
}

#pragma mark - Save Failure Feedback

- (void)saveStateChanged:(NSNotification *)note {
    if (note.object != _store) return;
    BOOL failing = _store.saveFailing;
    _saveWarningBtn.hidden = !failing;
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,
                                    failing ? @"Changes not saved. PDF Notes will keep trying." : @"Changes saved.");
}

- (NSString *)saveFailureMessage {
    NSString *reason = _store.lastSaveError.localizedDescription;
    NSString *advice = @"Your ink and notes are still in memory, and PDF Notes keeps trying to save them. "
                        "Keep this document open and free some storage, or export an annotated copy.";
    return reason.length ? [NSString stringWithFormat:@"%@\n\n%@", reason, advice] : advice;
}

// A flush cancels the store's own retries. While the reader stays open, a failed one starts them again.
- (BOOL)flushStoreKeepingRetries {
    if ([_store flushSynchronously]) return YES;
    [_store markDirty];
    return NO;
}

- (void)saveWarningTapped {
    if ([self flushStoreKeepingRetries]) return;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Changes Not Saved"
                                                                   message:[self saveFailureMessage]
                                                            preferredStyle:UIAlertControllerStyleAlert];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"Try Again" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [weakSelf saveWarningTapped];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Export a Copy…" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [weakSelf shareTapped];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Close" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self layoutHUDChrome];

    if (_pagesReady && !CGSizeEqualToSize(self.view.bounds.size, _lastLayoutSize)) {
        _lastLayoutSize = self.view.bounds.size;
        [self layoutPagesPreservingAnchor:YES];
        [self updateVisiblePagesForceRender:YES];
    }
}

- (void)viewWillTransitionToSize:(CGSize)size withTransitionCoordinator:(id<UIViewControllerTransitionCoordinator>)coordinator {
    [super viewWillTransitionToSize:size withTransitionCoordinator:coordinator];

    // Capture exact reading anchor BEFORE zoomScale changes!
    PDFReadingAnchor anchor = [self readingAnchor];

    [coordinator animateAlongsideTransition:^(id<UIViewControllerTransitionCoordinatorContext> context) {
        if (self->_pagesReady) {
            self->_lastLayoutSize = size;
            [self->_scrollView setZoomScale:1.0f animated:NO];
            [self rebuildPageFramesForContainerSize:size];
            [self restoreReadingAnchor:anchor forContainerSize:size];
        }
        [self layoutHUDChrome];
    } completion:^(id<UIViewControllerTransitionCoordinatorContext> context) {
        if (self->_pagesReady) {
            [self updateVisiblePagesForceRender:YES];
        }
    }];
}

- (PDFReadingAnchor)readingAnchor {
    if (!_pagesReady || !_pageFrames.count) return (PDFReadingAnchor){ NSNotFound, 0, 0 };
    CGRect viewport = [self currentViewportInContentCoords];
    // A slide can fit in only one orientation. Don't reclassify it until the reader moves.
    if (CGRectEqualToRect(viewport, _restoredViewport)) return _restoredAnchor;
    NSInteger page = [self currentCenteredPageIndex];
    CGRect frame = [_pageFrames[(NSUInteger)page] CGRectValue];
    PDFReadingReference reference = PDFReadingReferenceForViewport(viewport.origin.y, viewport.size.height, [self documentBounds],
                                                                 frame.origin.y, frame.size.height);
    CGFloat y = CGRectGetMidY(viewport);
    if (reference == PDFReadingTopLine) {
        y = viewport.origin.y;
        page = (NSInteger)MIN([self firstPageEndingAtOrAfterY:y], _pageFrames.count - 1);
        frame = [_pageFrames[(NSUInteger)page] CGRectValue];
    }
    return (PDFReadingAnchor){ page, (y - frame.origin.y) / MAX(1, frame.size.height), reference };
}

- (void)restoreReadingAnchor:(PDFReadingAnchor)anchor forContainerSize:(CGSize)containerSize {
    if ((NSUInteger)anchor.page >= _pageFrames.count) {
        _scrollView.contentOffset = CGPointMake(0, -_scrollView.contentInset.top);
        return;
    }
    CGRect frame = [_pageFrames[(NSUInteger)anchor.page] CGRectValue];
    CGFloat y = PDFRestoreReadingOffset(anchor, frame.origin.y, frame.size.height, containerSize.height, [self documentBounds]);
    _scrollView.contentOffset = CGPointMake(0, y);
    _restoredAnchor = anchor;
    _restoredViewport = (CGRect){_scrollView.contentOffset, containerSize};
}

- (void)rebuildPageFramesForContainerSize:(CGSize)containerSize {
    [_pageFrames removeAllObjects];
    NSInteger count = _doc.pageCount;
    if (count <= 0 || containerSize.width < 20.0f) return;

    CGFloat sidePad = (containerSize.width >= 600.0f) ? 18.0f : 8.0f;
    // On iPad the page starts right of the tool rail so ink near its left edge is never under the rail.
    CGFloat leftPad = (containerSize.width >= 600.0f) ? kRailLeft + PDFRailMetricsForHeight(0.0f, 0, 0).railWidth + PDFSpace1 : sidePad;
    CGFloat pageW = MAX(60.0f, containerSize.width - leftPad - sidePad);
    CGFloat y = 0.0f;
    CGFloat gap = 14.0f;

    for (NSInteger i = 0; i < count; i++) {
        CGSize fullSz = [_doc pageSizeAtIndex:i];
        CGRect trim = [_doc trimAtIndex:i autoTrim:_autoTrim];
        CGFloat effW = MAX(1.0f, fullSz.width * trim.size.width);
        CGFloat effH = MAX(1.0f, fullSz.height * trim.size.height);
        CGFloat pageH = MAX(40.0f, floorf((float)((effH / effW) * pageW)));

        CGRect frame = CGRectMake(leftPad, y, pageW, pageH);
        [_pageFrames addObject:[NSValue valueWithCGRect:frame]];

        PageView *loaded = _loadedPages[@(i)];
        if (loaded) {
            loaded.trim = trim;
            loaded.theme = _theme;
            loaded.frame = frame;
        }
        y += pageH + (i == count - 1 ? 0 : gap);
    }

    _contentView.frame = CGRectMake(0.0f, 0.0f, containerSize.width, y);
    _scrollView.contentSize = CGSizeMake(containerSize.width, y);
    [self updatePageInsetsForSize:containerSize];
}

- (void)layoutPagesPreservingAnchor:(BOOL)preserveAnchor {
    PDFReadingAnchor anchor = preserveAnchor ? [self readingAnchor] : (PDFReadingAnchor){ NSNotFound, 0, 0 };

    [_scrollView setZoomScale:1.0f animated:NO];
    CGSize sz = self.view.bounds.size;
    [self rebuildPageFramesForContainerSize:sz];

    [self restoreReadingAnchor:anchor forContainerSize:sz];
}

#pragma mark - Virtualized Page Window & Scroll/Zoom Delegates

- (PDFDocumentBounds)documentBounds {
    CGFloat scale = MAX(_scrollView.zoomScale, 0.01f);
    return (PDFDocumentBounds){ -_scrollView.contentInset.top / scale,
        _contentView.bounds.size.height + _scrollView.contentInset.bottom / scale };
}

- (CGRect)currentViewportInContentCoords {
    CGFloat scale = MAX(_scrollView.zoomScale, 0.01f);
    CGRect vis;
    vis.origin.x = _scrollView.contentOffset.x / scale;
    vis.origin.y = _scrollView.contentOffset.y / scale;
    vis.size.width = _scrollView.bounds.size.width / scale;
    vis.size.height = _scrollView.bounds.size.height / scale;
    return vis;
}

- (NSUInteger)firstPageEndingAtOrAfterY:(CGFloat)y {
    NSUInteger lo = 0, hi = _pageFrames.count;
    while (lo < hi) {
        NSUInteger mid = lo + (hi - lo) / 2;
        if (CGRectGetMaxY([_pageFrames[mid] CGRectValue]) < y) lo = mid + 1;
        else hi = mid;
    }
    return lo;
}

- (NSInteger)currentCenteredPageIndex {
    if (_pageFrames.count == 0) return 0;
    CGRect vis = [self currentViewportInContentCoords];
    CGFloat midY = CGRectGetMidY(vis);

    NSUInteger i = [self firstPageEndingAtOrAfterY:midY];
    if (i == _pageFrames.count) return (NSInteger)i - 1;
    CGRect pf = [_pageFrames[i] CGRectValue];
    if (i > 0 && midY < CGRectGetMinY(pf)) {
        CGRect prev = [_pageFrames[i - 1] CGRectValue];
        if (fabs((double)(CGRectGetMidY(prev) - midY)) <=
            fabs((double)(CGRectGetMidY(pf) - midY))) return (NSInteger)i - 1;
    }
    return (NSInteger)i;
}

- (PageView *)ensurePageViewLoadedAtIndex:(NSInteger)index {
    if (index < 0 || (NSUInteger)index >= _pageFrames.count) return nil;
    PageView *pv = _loadedPages[@(index)];
    if (!pv) {
        CGRect trim = [_doc trimAtIndex:index autoTrim:_autoTrim];
        pv = [[PageView alloc] initWithDoc:_doc store:_store index:index trim:trim theme:_theme];
        pv.delegate = self;
        pv.frame = [_pageFrames[(NSUInteger)index] CGRectValue];
        pv.tool = _tool;
        pv.drawColor = [self activeDrawColor];
        pv.penWidthFraction = _penWidthFraction;
        pv.markerWidthFraction = _markerWidthFraction;
        pv.snapStraightLines = _snapLines;
        [_contentView addSubview:pv];
        _loadedPages[@(index)] = pv;
    }
    return pv;
}

- (void)renderPagesInRect:(CGRect)window excludingRect:(CGRect)excluded forceRender:(BOOL)forceRender {
    CGFloat zoom = _scrollView.zoomScale;
    NSUInteger first = [self firstPageEndingAtOrAfterY:CGRectGetMinY(window)];
    for (NSUInteger i = first; i < _pageFrames.count; i++) {
        CGRect pf = [_pageFrames[i] CGRectValue];
        if (CGRectGetMinY(pf) > CGRectGetMaxY(window)) break;
        if (CGRectIntersectsRect(pf, window) && !CGRectIntersectsRect(pf, excluded)) {
            PageView *pv = [self ensurePageViewLoadedAtIndex:(NSInteger)i];
            // Mid-pinch the scale changes every frame; resolution catches up when the pinch ends.
            if (forceRender || ![pv hasLoadedBitmap] || (!_scrollView.zooming && [pv needsRenderAtZoomScale:zoom])) {
                [pv renderContentWithZoomScale:zoom];
            }
        }
    }
}

- (void)updateVisiblePagesForceRender:(BOOL)forceRender {
    if (!_pagesReady || _pageFrames.count == 0) return;

    CGRect vis = [self currentViewportInContentCoords];
    CGFloat vh = MAX(vis.size.height, 300.0f);
    CGRect keepWindow = CGRectInset(vis, 0.0f, -vh * 1.25f);
    // A complex offscreen PDF can occupy the serial render queue for seconds, so
    // prefetches that have not started yield to a visible page that needs drawing.
    CGFloat zoom = _scrollView.zoomScale;
    for (NSNumber *key in _loadedPages) {
        PageView *pv = _loadedPages[key];
        if (!CGRectIntersectsRect(pv.frame, vis)) continue;
        if ([pv hasLoadedBitmap] && (_scrollView.zooming || ![pv needsRenderAtZoomScale:zoom])) continue;
        for (PageView *other in [_loadedPages allValues]) {
            if (!CGRectIntersectsRect(other.frame, vis)) [other cancelQueuedRender];
        }
        break;
    }
    [self renderPagesInRect:vis excludingRect:CGRectNull forceRender:forceRender];
    if (!_scrollView.dragging && !_scrollView.decelerating && !_scrollView.zooming) {
        CGRect prefetch = CGRectInset(vis, 0.0f, -vh * 0.65f);
        [self renderPagesInRect:prefetch excludingRect:vis forceRender:forceRender];
    }
    for (NSNumber *key in [_loadedPages allKeys]) {
        PageView *pv = _loadedPages[key];
        if (!CGRectIntersectsRect(pv.frame, keepWindow)) {
            [pv releaseContent];
            [pv removeFromSuperview];
            [_loadedPages removeObjectForKey:key];
        }
    }

    NSInteger curPage = [self currentCenteredPageIndex];
    if (_displayedPageIndex == curPage) return;
    _displayedPageIndex = curPage;
    _store.lastPageIndex = curPage;

    NSString *pillTitle = [NSString stringWithFormat:@"%ld / %ld", (long)(curPage + 1), (long)_doc.pageCount];
    [_pagePillBtn setTitle:pillTitle forState:UIControlStateNormal];
    _pagePillBtn.accessibilityLabel = [NSString stringWithFormat:@"Page %ld of %ld", (long)(curPage + 1), (long)_doc.pageCount];
    [self updatePagePillFrame];
    [self updateBookmarkButtonForPage:curPage];
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    [self updateVisiblePagesForceRender:NO];
}

- (void)scrollViewDidEndDragging:(UIScrollView *)scrollView willDecelerate:(BOOL)decelerate {
    if (!decelerate) [self updateVisiblePagesForceRender:NO];
}

- (void)scrollViewDidEndDecelerating:(UIScrollView *)scrollView {
    [self updateVisiblePagesForceRender:NO];
}

- (void)scrollViewWillBeginDragging:(UIScrollView *)scrollView {
    // Cancel any uncommitted touch on loaded pages so 2-finger pan NEVER leaves dots or erases!
    for (PageView *pv in [_loadedPages allValues]) {
        [pv cancelActiveTouchIfNeeded];
    }
    if (_panelOpen) [self setStylePanelOpen:NO animated:YES];
    [self resetHideTimer];
}

- (void)scrollViewWillBeginZooming:(UIScrollView *)scrollView withView:(UIView *)view {
    for (PageView *pv in [_loadedPages allValues]) {
        [pv cancelActiveTouchIfNeeded];
    }
    if (_panelOpen) [self setStylePanelOpen:NO animated:YES];
}

- (UIView *)viewForZoomingInScrollView:(UIScrollView *)scrollView {
    return _contentView;
}

- (void)scrollViewDidZoom:(UIScrollView *)scrollView {
    [self updatePageInsetsForSize:scrollView.bounds.size];
}

- (void)updatePageInsetsForSize:(CGSize)size {
    if (!_pageFrames.count) return;
    CGFloat scale = _scrollView.zoomScale;
    CGFloat x = MAX(0, (size.width - _scrollView.contentSize.width) * 0.5f);
    CGFloat top = PDFPageEdgePadding([_pageFrames.firstObject CGRectValue].size.height, scale, size.height, kChromeTop);
    CGFloat bottom = PDFPageEdgePadding([_pageFrames.lastObject CGRectValue].size.height, scale, size.height, 62);
    _scrollView.contentInset = UIEdgeInsetsMake(top, x, bottom, x);
}

- (void)scrollViewDidEndZooming:(UIScrollView *)scrollView withView:(UIView *)view atScale:(CGFloat)scale {
    [self updateVisiblePagesForceRender:YES];
}

- (void)jumpToPage:(NSInteger)pageIndex animated:(BOOL)animated {
    if (!_pagesReady || pageIndex < 0 || (NSUInteger)pageIndex >= _pageFrames.count) return;
    _restoredViewport = CGRectNull;
    if (_scrollView.zoomScale != 1.0f) {
        [_scrollView setZoomScale:1.0f animated:NO];
        [self updatePageInsetsForSize:_scrollView.bounds.size];
    }
    CGRect pf = [_pageFrames[(NSUInteger)pageIndex] CGRectValue];
    // A page opened from search starts below the search bar so its match banner stays visible.
    CGFloat topMargin = _searchContainer.hidden ? kChromeTop : CGRectGetMaxY(_searchContainer.frame) + PDFSpace1;
    CGFloat targetY = PDFPageJumpOffset(pf.origin.y, pf.size.height, _scrollView.bounds.size.height,
                                        [self documentBounds], topMargin);
    [_scrollView setContentOffset:CGPointMake(0.0f, targetY) animated:animated];
    if (!animated) {
        [self updateVisiblePagesForceRender:NO];
    }
}

#pragma mark - Read Mode Tap & Double-Tap Gestures

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldReceiveTouch:(UITouch *)touch {
    if (gestureRecognizer != _undoTap && _tool != ReaderToolScroll) return NO;
    UIView *hit = touch.view;
    while (hit && hit != self.view) {
        if (hit == _dockContainer || hit == _stylePanel || hit == _searchContainer || hit == _searchResultsPanel ||
            hit == _pagePillBtn || hit == _saveWarningBtn || hit == _edgeTab ||
            [NSStringFromClass([hit class]) isEqualToString:@"PDFNoteBadgeView"]) {
            return NO;
        }
        hit = hit.superview;
    }
    return YES;
}

- (void)handleUndoTap:(UITapGestureRecognizer *)gr {
    if (!_pagesReady || ![_store canUndo]) return;
    for (PageView *pv in _loadedPages.allValues) [pv cancelActiveTouchIfNeeded];
    [self undoTapped];
}

- (void)handleReadSingleTap:(UITapGestureRecognizer *)gr {
    if (_tool != ReaderToolScroll || !_pagesReady) return;
    [self setDockHidden:!_dockHidden animated:YES];
}

- (void)handleReadDoubleTap:(UITapGestureRecognizer *)gr {
    if (_tool != ReaderToolScroll || !_pagesReady) return;
    if (_scrollView.zoomScale > 1.15f) {
        [_scrollView setZoomScale:1.0f animated:YES];
    } else {
        CGPoint pt = [gr locationInView:_contentView];
        CGFloat targetScale = 2.2f;
        CGFloat w = _scrollView.bounds.size.width / targetScale;
        CGFloat h = _scrollView.bounds.size.height / targetScale;
        CGRect zoomRect = CGRectMake(pt.x - w * 0.5f, pt.y - h * 0.5f, w, h);
        [_scrollView zoomToRect:zoomRect animated:YES];
    }
}

#pragma mark - Dock Visibility & Auto-Hide Timer (Leak-Free)

- (void)resetHideTimer {
    [_hideTimer invalidate];
    _hideTimer = nil;
    if (_isClosing || _dockHidden || _panelOpen || !_searchContainer.hidden) return;
    // Only auto-hide after 8s in Read mode; keep toolbar steady while actively annotating!
    // VoiceOver users cannot rely on the timed tap-to-show gesture, so the dock stays put.
    if (_tool == ReaderToolScroll && !UIAccessibilityIsVoiceOverRunning()) {
        _hideTimer = [PDFWeakTimerTarget scheduledTimerWithTimeInterval:8.0
                                                                 target:self
                                                               selector:@selector(autoHideTimerFired:)
                                                                repeats:NO];
    }
}

- (void)autoHideTimerFired:(NSTimer *)timer {
    _hideTimer = nil;
    if (_isClosing || _panelOpen || !_searchContainer.hidden || _tool != ReaderToolScroll) return;
    if (UIAccessibilityIsVoiceOverRunning()) return;
    [self setDockHidden:YES animated:YES];
}

- (void)setDockHidden:(BOOL)hidden animated:(BOOL)animated {
    _dockHidden = hidden;
    [_hideTimer invalidate];
    _hideTimer = nil;

    if (hidden && _panelOpen) {
        [self setStylePanelOpen:NO animated:NO];
    }

    if (!hidden) {
        _dockContainer.hidden = NO;
        _edgeTab.hidden = YES;
    }

    void (^changes)(void) = ^{
        self->_dockContainer.alpha = hidden ? 0.0f : 1.0f;
        self->_pagePillBtn.alpha = hidden ? 0.45f : 1.0f;
    };
    void (^done)(BOOL) = ^(BOOL finished) {
        if (self->_dockHidden) {
            self->_dockContainer.hidden = YES;
            self->_edgeTab.hidden = NO;
        } else {
            [self resetHideTimer];
        }
    };

    if (animated) {
        [UIView animateWithDuration:0.22 animations:changes completion:done];
    } else {
        changes();
        done(YES);
    }
}

- (void)edgeTabTapped {
    [self setDockHidden:NO animated:YES];
}

#pragma mark - Tool Switching & Style Panel

- (void)readToolTapped   { [self selectTool:ReaderToolScroll]; }
- (void)penToolTapped    { if (_tool == ReaderToolPen) [self colorButtonTapped]; else [self selectTool:ReaderToolPen]; }
- (void)markerToolTapped { if (_tool == ReaderToolMarker) [self colorButtonTapped]; else [self selectTool:ReaderToolMarker]; }
- (void)eraserToolTapped { [self selectTool:ReaderToolEraser]; }
- (void)noteToolTapped   { [self selectTool:ReaderToolNote]; }

- (void)selectTool:(ReaderTool)tool {
    _tool = tool;
    [self saveUserPreferences];
    if (tool == ReaderToolScroll || tool == ReaderToolEraser) {
        [self setStylePanelOpen:NO animated:YES];
    }
    [self applyCurrentToolConfiguration];
    [self resetHideTimer];
}

- (void)applyCurrentToolConfiguration {
    BOOL isScroll = (_tool == ReaderToolScroll);
    _scrollView.panGestureRecognizer.minimumNumberOfTouches = isScroll ? 1 : 2;
    _scrollView.delaysContentTouches = isScroll;

    NSArray<UIButton *> *toolButtons = @[ _readBtn, _penBtn, _markerBtn, _eraserBtn, _noteBtn ];
    NSArray<NSNumber *> *toolValues  = @[ @(ReaderToolScroll), @(ReaderToolPen), @(ReaderToolMarker), @(ReaderToolEraser), @(ReaderToolNote) ];
    for (NSUInteger i = 0; i < toolButtons.count; i++) {
        UIButton *b = toolButtons[i];
        BOOL active = ([toolValues[i] integerValue] == _tool);
        b.backgroundColor = active ? PDFColor(PDFColorAccent) : [UIColor clearColor];
        [self setDockButton:b contentColor:PDFColor(active ? PDFColorOnAccent : PDFColorChromeContent)];
        b.accessibilityTraits = UIAccessibilityTraitButton | (active ? UIAccessibilityTraitSelected : 0);
    }

    [self syncStyleUIAndLoadedPages];
}

- (void)syncStyleUIAndLoadedPages {
    UIColor *activeColor = [self activeDrawColor];
    _colorInnerDisc.backgroundColor = activeColor;

    CGFloat h = 0.0f, s = 0.0f, b = 0.0f, a = 1.0f;
    if ([activeColor getHue:&h saturation:&s brightness:&b alpha:&a] && s > 0.05f) {
        _hueSlider.value = (float)h;
    }

    BOOL isMarker = (_tool == ReaderToolMarker);
    CGFloat minF = PDFInkMinWidthFraction(isMarker);
    CGFloat maxF = PDFInkMaxWidthFraction(isMarker);
    CGFloat curF = isMarker ? _markerWidthFraction : _penWidthFraction;
    _widthSlider.value = (float)MAX(0.0f, MIN(1.0f, (curF - minF) / (maxF - minF)));
    _widthTitleLabel.text = isMarker ? @"Marker Width" : @"Pen Width";

    _strokePreview.strokeColor = activeColor;
    _strokePreview.strokeAlpha = isMarker ? 0.42f : 1.0f;
    _strokePreview.lineWidthPts = curF * 580.0f;
    [_strokePreview setNeedsDisplay];

    for (UIButton *sw in _swatchButtons) {
        CGFloat r1=0, g1=0, b1=0, r2=0, g2=0, b2=0;
        [sw.backgroundColor getRed:&r1 green:&g1 blue:&b1 alpha:NULL];
        [activeColor getRed:&r2 green:&g2 blue:&b2 alpha:NULL];
        BOOL match = (fabs(r1 - r2) < 0.03 && fabs(g1 - g2) < 0.03 && fabs(b1 - b2) < 0.03);
        sw.layer.borderWidth = match ? 3.0f : 1.2f;
        sw.layer.borderColor = PDFColor(match ? PDFColorChromeContent : PDFColorChromeBorder).CGColor;
    }

    for (PageView *pv in [_loadedPages allValues]) {
        pv.tool = _tool;
        pv.drawColor = activeColor;
        pv.penWidthFraction = _penWidthFraction;
        pv.markerWidthFraction = _markerWidthFraction;
        pv.snapStraightLines = _snapLines;
    }
}

- (void)colorButtonTapped {
    if (_tool != ReaderToolPen && _tool != ReaderToolMarker) {
        _tool = ReaderToolPen;
        [self applyCurrentToolConfiguration];
    }
    [self setStylePanelOpen:!_panelOpen animated:YES];
}

- (void)setStylePanelOpen:(BOOL)open animated:(BOOL)animated {
    _panelOpen = open;
    if (open) {
        // The results list sits where the style panel opens; the search status reopens it.
        _searchResultsPanel.hidden = YES;
        [self layoutHUDChrome];
        [self syncStyleUIAndLoadedPages];
        _stylePanel.hidden = NO;
        [_hideTimer invalidate];
        _hideTimer = nil;
    }

    void (^anim)(void) = ^{
        self->_stylePanel.alpha = open ? 1.0f : 0.0f;
    };
    void (^done)(BOOL) = ^(BOOL finished) {
        if (!self->_panelOpen) {
            self->_stylePanel.hidden = YES;
            [self resetHideTimer];
        }
    };

    if (animated) {
        [UIView animateWithDuration:0.18 animations:anim completion:done];
    } else {
        anim();
        done(YES);
    }
}

- (void)presetSwatchTapped:(UIButton *)sender {
    [self setActiveDrawColor:sender.backgroundColor];
}

- (void)hueSliderChanged:(UISlider *)slider {
    UIColor *c = [UIColor colorWithHue:slider.value saturation:0.90f brightness:0.92f alpha:1.0f];
    [self setActiveDrawColor:c];
}

- (void)widthSliderChanged:(UISlider *)slider {
    BOOL isMarker = (_tool == ReaderToolMarker);
    CGFloat minF = PDFInkMinWidthFraction(isMarker);
    CGFloat maxF = PDFInkMaxWidthFraction(isMarker);
    CGFloat frac = minF + slider.value * (maxF - minF);
    if (isMarker) {
        _markerWidthFraction = frac;
    } else {
        _penWidthFraction = frac;
    }
    [self saveUserPreferences];
    [self syncStyleUIAndLoadedPages];
}

#pragma mark - Pen & Marker Presets

- (void)presentFromPresetsButton:(UIAlertController *)sheet {
    UIPopoverPresentationController *pop = sheet.popoverPresentationController;
    pop.sourceView = _stylePanel;
    pop.sourceRect = _presetsBtn.frame;
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)presetsTapped {
    NSArray<PDFInkPreset *> *presets = PDFInkPresets([NSUserDefaults standardUserDefaults]);
    NSString *message = presets.count ? nil : @"No presets yet. Set a tool, color and thickness, then save them under a name.";
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Pen & Marker Presets"
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    for (PDFInkPreset *preset in presets) {
        [sheet addAction:[UIAlertAction actionWithTitle:PDFInkPresetMenuTitle(preset) style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            [weakSelf applyInkPreset:preset];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"Save Current as Preset…" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        [weakSelf promptSaveInkPreset];
    }]];
    if (presets.count) {
        [sheet addAction:[UIAlertAction actionWithTitle:@"Delete a Preset…" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
            [weakSelf promptDeleteInkPreset];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [self presentFromPresetsButton:sheet];
}

// The applied style becomes the last-used one for its tool, exactly as if it had been set by hand.
- (void)applyInkPreset:(PDFInkPreset *)preset {
    UIColor *color = [UIColor colorWithRed:preset.red green:preset.green blue:preset.blue alpha:1.0f];
    if (preset.marker) {
        _tool = ReaderToolMarker;
        _markerColor = color;
        _markerWidthFraction = preset.widthFraction;
    } else {
        _tool = ReaderToolPen;
        _penColor = color;
        _penWidthFraction = preset.widthFraction;
    }
    [self saveUserPreferences];
    [self applyCurrentToolConfiguration];
}

- (PDFInkPreset *)currentInkPresetNamed:(NSString *)name {
    BOOL marker = (_tool == ReaderToolMarker);
    CGFloat r = 0, g = 0, b = 0, a = 1;
    if (![[self activeDrawColor] getRed:&r green:&g blue:&b alpha:&a]) return nil;
    PDFInkPreset *preset = [[PDFInkPreset alloc] init];
    preset.name = name;
    preset.marker = marker;
    preset.red = r;
    preset.green = g;
    preset.blue = b;
    preset.widthFraction = marker ? _markerWidthFraction : _penWidthFraction;
    return preset;
}

- (void)showPresetMessage:(NSString *)message title:(NSString *)title {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)promptSaveInkPreset {
    BOOL marker = (_tool == ReaderToolMarker);
    NSString *message = [NSString stringWithFormat:@"Saves the current %@ color and thickness. Up to %lu characters.",
                         marker ? @"marker" : @"pen", (unsigned long)PDFInkPresetMaxNameLength];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Save Preset" message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    NSString *suggested = PDFInkPresetSuggestedName(marker, [NSUserDefaults standardUserDefaults]);
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.text = suggested;
        field.placeholder = @"Preset name";
        field.autocapitalizationType = UITextAutocapitalizationTypeWords;
        field.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];
    __weak typeof(self) weakSelf = self;
    __weak UIAlertController *weakAlert = alert;
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Save" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        [weakSelf saveInkPresetNamed:weakAlert.textFields.firstObject.text replace:NO];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)saveInkPresetNamed:(NSString *)name replace:(BOOL)replace {
    PDFInkPreset *preset = [self currentInkPresetNamed:name];
    if (!preset) {
        [self showPresetMessage:@"The current color could not be read. Pick a color and try again." title:@"Preset Not Saved"];
        return;
    }
    __weak typeof(self) weakSelf = self;
    switch (PDFSaveInkPreset(preset, replace, [NSUserDefaults standardUserDefaults])) {
        case PDFInkPresetSaved:
            break;
        case PDFInkPresetInvalidName:
            [self showPresetMessage:[NSString stringWithFormat:@"Enter a name of 1 to %lu characters.",
                                     (unsigned long)PDFInkPresetMaxNameLength]
                              title:@"Preset Not Saved"];
            break;
        case PDFInkPresetListFull:
            [self showPresetMessage:[NSString stringWithFormat:@"You already have %lu presets. Delete one, or save under an existing name to replace it.",
                                     (unsigned long)PDFInkPresetMaxCount]
                              title:@"Preset Not Saved"];
            break;
        case PDFInkPresetNameExists: {
            NSString *clean = PDFInkPresetCleanName(name);
            UIAlertController *confirm = [UIAlertController
                alertControllerWithTitle:@"Replace Preset?"
                                 message:[NSString stringWithFormat:@"A preset named “%@” already exists.", clean]
                          preferredStyle:UIAlertControllerStyleAlert];
            [confirm addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
            [confirm addAction:[UIAlertAction actionWithTitle:@"Replace" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
                [weakSelf saveInkPresetNamed:clean replace:YES];
            }]];
            [self presentViewController:confirm animated:YES completion:nil];
            break;
        }
    }
}

- (void)promptDeleteInkPreset {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Delete a Preset"
                                                                   message:@"Ink already drawn with a preset is not affected."
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    for (PDFInkPreset *preset in PDFInkPresets([NSUserDefaults standardUserDefaults])) {
        NSString *name = preset.name;
        [sheet addAction:[UIAlertAction actionWithTitle:PDFInkPresetMenuTitle(preset) style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
            PDFDeleteInkPreset(name, [NSUserDefaults standardUserDefaults]);
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [self presentFromPresetsButton:sheet];
}

- (void)snapSwitchChanged:(UISwitch *)sw {
    _snapLines = sw.isOn;
    [self saveUserPreferences];
    [self syncStyleUIAndLoadedPages];
}

#pragma mark - Undo, Redo, Clear Page & Bookmarks

- (void)updateUndoRedoButtons {
    BOOL u = [_store canUndo];
    BOOL r = [_store canRedo];
    _undoBtn.enabled = u;
    _undoTap.enabled = u;
    _undoBtn.alpha = u ? 1.0f : 0.35f;
    _redoBtn.enabled = r;
    _redoBtn.alpha = r ? 1.0f : 0.35f;
}

- (void)undoTapped {
    [self refreshAfterEditOnPage:[_store undoReturningPage]];
}

- (void)redoTapped {
    [self refreshAfterEditOnPage:[_store redoReturningPage]];
}

- (void)refreshAfterEditOnPage:(NSInteger)affectedPage {
    if (affectedPage == NSNotFound) return;
    [self updateUndoRedoButtons];
    if (affectedPage == PDFEditAllPages) {
        for (PageView *pv in _loadedPages.allValues) {
            [pv cancelActiveTouchIfNeeded];
            [pv reloadAnnotationsFromStore];
        }
        return;
    }
    PageView *pv = _loadedPages[@(affectedPage)];
    [pv reloadAnnotationsFromStore];

    CGRect vis = [self currentViewportInContentCoords];
    if (affectedPage >= 0 && (NSUInteger)affectedPage < _pageFrames.count) {
        CGRect pf = [_pageFrames[(NSUInteger)affectedPage] CGRectValue];
        if (!CGRectIntersectsRect(pf, vis)) {
            [self jumpToPage:affectedPage animated:YES];
        }
    }
}

- (void)trashTapped {
    if (!_pagesReady) return;
    // Always target the currently centered visible page (NEVER an old offscreen page!)
    NSInteger targetPage = [self currentCenteredPageIndex];
    if (![_store hasAnnotationsOnPage:targetPage]) {
        UIAlertController *info = [UIAlertController alertControllerWithTitle:@"Page Is Clean"
                                                                      message:[NSString stringWithFormat:@"Page %ld has no strokes or notes to clear.", (long)(targetPage + 1)]
                                                               preferredStyle:UIAlertControllerStyleAlert];
        [info addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:info animated:YES completion:nil];
        return;
    }

    UIAlertController *ac = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"Clear Page %ld?", (long)(targetPage + 1)]
                                                                message:@"All strokes and text notes on this page will be removed (you can Undo this)."
                                                         preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    [ac addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"Clear Page %ld", (long)(targetPage + 1)]
                                           style:UIAlertActionStyleDestructive
                                         handler:^(UIAlertAction *action) {
        __strong typeof(self) sSelf = weakSelf;
        if (!sSelf) return;
        [sSelf->_store clearPage:targetPage];
        [sSelf->_loadedPages[@(targetPage)] reloadAnnotationsFromStore];
        [sSelf updateUndoRedoButtons];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];

    UIPopoverPresentationController *pop = ac.popoverPresentationController;
    if (pop) {
        pop.sourceView = _trashBtn;
        pop.sourceRect = _trashBtn.bounds;
    }
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)updateBookmarkButtonForPage:(NSInteger)pageIndex {
    BOOL bm = [_store isPageBookmarked:pageIndex];
    if (_bookmarkBtn.selected == bm) return;
    _bookmarkBtn.selected = bm;
    _bookmarkBtn.accessibilityValue = bm ? @"On" : @"Off";
    [self setDockButton:_bookmarkBtn contentColor:PDFColor(bm ? PDFColorChromeBookmark : PDFColorChromeContent)];
}

- (void)confirmClearAllAnnotations {
    NSString *message = [NSString stringWithFormat:@"Remove all handwriting, highlights, and text notes added in PDF Notes from “%@”? The original PDF and bookmarks stay unchanged. You can Undo this in one step.", _pdfPath.lastPathComponent];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Clear All Annotations?"
                                                                   message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Clear All" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        [self->_store clearAllAnnotations];
        [self refreshAfterEditOnPage:PDFEditAllPages];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)bookmarkTapped {
    if (!_pagesReady) return;
    NSInteger curPage = [self currentCenteredPageIndex];
    [_store toggleBookmarkForPage:curPage];
    [self updateBookmarkButtonForPage:curPage];
}

#pragma mark - Navigation Grid, Reader Options & In-PDF Search

- (void)backTapped {
    if (_store && ![self flushStoreKeepingRetries]) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Annotations Not Saved"
                                                                       message:[[self saveFailureMessage] stringByAppendingString:@"\n\nIf you leave now, unsaved changes may be lost."]
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"Keep Editing" style:UIAlertActionStyleCancel handler:nil]];
        __weak typeof(self) weakSelf = self;
        [alert addAction:[UIAlertAction actionWithTitle:@"Leave Anyway" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
            [weakSelf closeReader];
        }]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }
    [self closeReader];
}

- (void)closeReader {
    _isClosing = YES;
    [_hideTimer invalidate];
    _hideTimer = nil;
    [_preparationToken cancel];
    [_searchToken cancel];
    [_exportCancelToken cancel];
    [self.navigationController popViewControllerAnimated:YES];
}

- (void)gridTapped {
    if (!_pagesReady) return;
    if (_panelOpen) [self setStylePanelOpen:NO animated:NO];

    NSInteger curPage = [self currentCenteredPageIndex];
    NavigationSheetController *sheet = [[NavigationSheetController alloc] initWithDoc:_doc store:_store currentPage:curPage];
    __weak typeof(self) weakSelf = self;
    sheet.onSelectPage = ^(NSInteger selectedPage) {
        [weakSelf navigateToPage:selectedPage];
    };

    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:sheet];
    nav.modalPresentationStyle = (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad)
        ? UIModalPresentationFormSheet
        : UIModalPresentationFullScreen;
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)navigateToPage:(NSInteger)pageIndex {
    if (!_pagesReady) return;
    PDFRecordPageJump(_jumpHistory, [self currentCenteredPageIndex], pageIndex, _pageFrames.count);
    [self jumpToPage:pageIndex animated:NO];
}

- (void)optionsTapped {
    if (!_pagesReady) return;
    if (_panelOpen) [self setStylePanelOpen:NO animated:NO];

    NSString *trimTitle = _autoTrim ? @"✓ Auto-Trim White Margins (On)" : @"Auto-Trim White Margins (Off)";
    NSString *awakeTitle = _keepAwake ? @"✓ Keep Screen Awake (On)" : @"Keep Screen Awake (Off)";
    NSString *paperTitle = (_theme == PDFReadingThemePaper) ? @"✓ Theme: Crisp Paper" : @"Theme: Crisp Paper";
    NSString *sepiaTitle = (_theme == PDFReadingThemeSepia) ? @"✓ Theme: Warm Sepia" : @"Theme: Warm Sepia";
    NSString *nightTitle = (_theme == PDFReadingThemeNight) ? @"✓ Theme: Night Dark" : @"Theme: Night Dark";

    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Reader Options"
                                                                message:nil
                                                         preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    NSUInteger backIndex = PDFJumpBackIndex(_jumpHistory, [self currentCenteredPageIndex]);
    if (backIndex != NSNotFound) {
        NSInteger page = [_jumpHistory[backIndex] integerValue];
        NSArray *remaining = [_jumpHistory subarrayWithRange:NSMakeRange(0, backIndex)];
        NSString *title = [NSString stringWithFormat:@"Jump Back to Page %ld", (long)(page + 1)];
        [ac addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            __strong typeof(self) sSelf = weakSelf;
            if (!sSelf) return;
            [sSelf->_jumpHistory setArray:remaining];
            [sSelf jumpToPage:page animated:NO];
        }]];
    }
    // Order: navigation, page appearance, device behavior, then the destructive action.
    [ac addAction:[UIAlertAction actionWithTitle:@"Go to Page…" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        [weakSelf promptGoToPage];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:paperTitle style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        [weakSelf applyTheme:PDFReadingThemePaper];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:sepiaTitle style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        [weakSelf applyTheme:PDFReadingThemeSepia];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:nightTitle style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        [weakSelf applyTheme:PDFReadingThemeNight];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:trimTitle style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        [weakSelf toggleAutoTrim];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:awakeTitle style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        [weakSelf toggleKeepAwake];
    }]];
    UIAlertAction *clearAll = [UIAlertAction actionWithTitle:@"Clear All Annotations…" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
        [weakSelf confirmClearAllAnnotations];
    }];
    clearAll.enabled = [_store hasAnnotations];
    [ac addAction:clearAll];
    [ac addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];

    UIPopoverPresentationController *pop = ac.popoverPresentationController;
    if (pop) {
        pop.sourceView = _optionsBtn;
        pop.sourceRect = _optionsBtn.bounds;
    }
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)toggleKeepAwake {
    _keepAwake = !_keepAwake;
    [[NSUserDefaults standardUserDefaults] setBool:_keepAwake forKey:kPrefKeepAwakeKey];
    [self updateIdleTimer];
}

- (void)toggleAutoTrim {
    _autoTrim = !_autoTrim;
    [self saveUserPreferences];

    if (_autoTrim && ![_doc hasCachedTrims]) {
        [self beginPreparingDocument];
        return;
    }
    [self layoutPagesPreservingAnchor:YES];
    for (PageView *pv in [_loadedPages allValues]) {
        [pv reloadAnnotationsFromStore];
    }
    [self updateVisiblePagesForceRender:YES];
}

- (void)applyTheme:(PDFReadingTheme)theme {
    if (_theme == theme) return;
    _theme = theme;
    [self saveUserPreferences];
    [self updateCanvasBackground];
    for (PageView *pv in [_loadedPages allValues]) {
        pv.theme = theme;
        [pv reloadAnnotationsFromStore];
    }
    [self updateVisiblePagesForceRender:YES];
}

- (void)promptGoToPage {
    NSInteger cur = [self currentCenteredPageIndex];
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Go to Page"
                                                                message:[NSString stringWithFormat:@"Enter page (1 – %ld):", (long)_doc.pageCount]
                                                         preferredStyle:UIAlertControllerStyleAlert];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.keyboardType = UIKeyboardTypeNumberPad;
        tf.placeholder = [NSString stringWithFormat:@"%ld", (long)(cur + 1)];
    }];
    [ac addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [ac addAction:[UIAlertAction actionWithTitle:@"Go" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        __strong typeof(self) sSelf = weakSelf;
        if (!sSelf) return;
        NSInteger p = [ac.textFields.firstObject.text integerValue];
        if (p >= 1 && p <= sSelf->_doc.pageCount) {
            [sSelf navigateToPage:(p - 1)];
        }
    }]];
    [self presentViewController:ac animated:YES completion:nil];
}

#pragma mark - In-PDF Text Search

- (void)searchButtonTapped {
    if (!_pagesReady) return;
    if (_panelOpen) [self setStylePanelOpen:NO animated:NO];

    BOOL show = _searchContainer.hidden;
    _searchContainer.hidden = !show;
    if (show) {
        [_hideTimer invalidate];
        _hideTimer = nil;
        [self layoutHUDChrome];
        [_searchBar becomeFirstResponder];
    } else {
        [self cancelRunningSearch];
        [_searchBar resignFirstResponder];
        _searchResultsPanel.hidden = YES;
        [self resetHideTimer];
    }
}

// A cancelled scan must not leave "Scanning…" behind for the next time the bar opens.
- (void)cancelRunningSearch {
    if (!_searchToken) return;
    [_searchToken cancel];
    _searchToken = nil;
    [self setSearchStatus:@""];
}

- (void)closeSearchTapped {
    [self cancelRunningSearch];
    [_searchBar resignFirstResponder];
    _searchContainer.hidden = YES;
    _searchResultsPanel.hidden = YES;
    [self resetHideTimer];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar {
    [searchBar resignFirstResponder];
    [self performPDFSearch:searchBar.text];
}

- (void)setSearchStatus:(NSString *)text {
    [_searchStatusBtn setTitle:text forState:UIControlStateNormal];
    _searchStatusBtn.accessibilityLabel = text.length > 0 ? [@"Search results: " stringByAppendingString:text] : nil;
    _searchStatusBtn.enabled = _searchResults != nil;
}

- (void)performPDFSearch:(NSString *)query {
    [_searchToken cancel];
    _searchToken = nil;
    _searchResults = nil;
    _searchMatches = @[];
    _currentMatchIndex = -1;
    [_searchResultsTable reloadData];
    _searchResultsPanel.hidden = YES;

    NSString *trimmed = [query stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) {
        [self setSearchStatus:@""];
        return;
    }

    [self setSearchStatus:@"Scanning…"];
    PDFCancelToken *token = [[PDFCancelToken alloc] init];
    _searchToken = token;
    PDFDoc *doc = _doc;

    __weak typeof(self) weakSelf = self;
    dispatch_async([PDFDoc utilityQueue], ^{
        PDFSearchResults *results = [doc searchForQuery:trimmed cancelToken:token progress:^(NSInteger scanned, NSInteger total) {
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(self) sSelf = weakSelf;
                if (!sSelf || sSelf->_searchToken != token || token.isCancelled) return;
                [sSelf setSearchStatus:[NSString stringWithFormat:@"%ld/%ld…", (long)scanned, (long)total]];
            });
        }];

        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(self) sSelf = weakSelf;
            if (!sSelf || sSelf->_searchToken != token || token.isCancelled || !results) return;
            sSelf->_searchToken = nil;
            [sSelf showSearchResults:results];
        });
    });
}

- (void)showSearchResults:(PDFSearchResults *)results {
    _searchResults = results;
    _searchMatches = results.matches ?: @[];
    _currentMatchIndex = -1;
    _searchNoticeLabel.text = PDFSearchNoticeText(results);
    [_searchResultsTable reloadData];
    [_searchResultsTable setContentOffset:CGPointZero animated:NO];
    [self setSearchStatus:PDFSearchStatusText(results, _currentMatchIndex)];
    if (_panelOpen) [self setStylePanelOpen:NO animated:NO];
    _searchResultsPanel.hidden = NO;
    [self layoutSearchResultsPanel];
    if (_searchMatches.count > 0) {
        // As before, the first match is shown right away; the list stays open to pick another.
        _currentMatchIndex = 0;
        [self navigateToCurrentSearchMatch];
    }
    UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification,
                                    _searchMatches.count > 0 ? _searchResultsTable : _searchNoticeLabel);
}

- (void)layoutSearchResultsPanel {
    if (_searchResultsPanel.hidden) return;
    CGRect bar = _searchContainer.frame;
    CGFloat w = bar.size.width;
    CGFloat y = CGRectGetMaxY(bar) + PDFSpaceHalf;
    CGFloat available = MAX(kSearchResultRowHeight, self.view.bounds.size.height - y - 60.0f);

    CGFloat noticeH = 0.0f;
    if (_searchNoticeLabel.text.length > 0) {
        CGSize fit = [_searchNoticeLabel sizeThatFits:CGSizeMake(w - PDFSpace2 * 2.0f, CGFLOAT_MAX)];
        noticeH = MIN(ceil(fit.height) + PDFSpace1 * 2.0f, available);
    }
    _searchNoticeLabel.frame = CGRectMake(PDFSpace2, PDFSpace1, w - PDFSpace2 * 2.0f, MAX(0.0f, noticeH - PDFSpace1 * 2.0f));

    CGFloat rows = (CGFloat)_searchMatches.count * kSearchResultRowHeight;
    CGFloat tableH = MAX(0.0f, MIN(rows, MIN(kSearchResultRowHeight * 6.0f, available - noticeH)));
    _searchResultsTable.frame = CGRectMake(0.0f, noticeH, w, tableH);
    _searchResultsTable.hidden = _searchMatches.count == 0;
    _searchResultsPanel.frame = CGRectMake(bar.origin.x, y, w, noticeH + tableH);
}

- (void)searchStatusTapped {
    if (!_searchResults) return;
    [_searchBar resignFirstResponder];
    BOOL show = _searchResultsPanel.hidden;
    if (show && _panelOpen) [self setStylePanelOpen:NO animated:NO];
    _searchResultsPanel.hidden = !show;
    [self layoutSearchResultsPanel];
    [self scrollSearchResultsToCurrentMatch];
}

- (void)scrollSearchResultsToCurrentMatch {
    if (_searchResultsPanel.hidden || _currentMatchIndex < 0 || (NSUInteger)_currentMatchIndex >= _searchMatches.count) return;
    NSIndexPath *ip = [NSIndexPath indexPathForRow:_currentMatchIndex inSection:0];
    [_searchResultsTable selectRowAtIndexPath:ip animated:NO scrollPosition:UITableViewScrollPositionNone];
    [_searchResultsTable scrollToRowAtIndexPath:ip atScrollPosition:UITableViewScrollPositionNone animated:YES];
}

- (void)searchPrevTapped {
    if (_searchMatches.count == 0) return;
    NSInteger count = (NSInteger)_searchMatches.count;
    _currentMatchIndex = _currentMatchIndex < 0 ? count - 1 : (_currentMatchIndex - 1 + count) % count;
    [self navigateToCurrentSearchMatch];
}

- (void)searchNextTapped {
    if (_searchMatches.count == 0) return;
    _currentMatchIndex = (_currentMatchIndex + 1) % (NSInteger)_searchMatches.count;
    [self navigateToCurrentSearchMatch];
}

- (void)navigateToCurrentSearchMatch {
    if (_currentMatchIndex < 0 || (NSUInteger)_currentMatchIndex >= _searchMatches.count) return;
    PDFSearchMatch *m = _searchMatches[(NSUInteger)_currentMatchIndex];
    [self setSearchStatus:PDFSearchStatusText(_searchResults, _currentMatchIndex)];
    [self scrollSearchResultsToCurrentMatch];
    [self navigateToPage:m.pageIndex];
    PageView *pv = [self ensurePageViewLoadedAtIndex:m.pageIndex];
    [pv pulseHighlightBanner:m.snippet];
}

#pragma mark - Search Results List

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)_searchMatches.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"SearchResult"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"SearchResult"];
        cell.backgroundColor = [UIColor clearColor];
        cell.textLabel.textColor = PDFColor(PDFColorChromeContent);
        cell.detailTextLabel.textColor = PDFColor(PDFColorChromeContentSecondary);
        cell.detailTextLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        UIView *selected = [[UIView alloc] initWithFrame:CGRectZero];
        selected.backgroundColor = PDFColor(PDFColorChromeFill);
        cell.selectedBackgroundView = selected;
    }
    PDFSearchMatch *m = _searchMatches[(NSUInteger)indexPath.row];
    cell.textLabel.font = PDFFont(PDFTypeBodyStrong);
    cell.textLabel.text = [NSString stringWithFormat:@"Page %ld", (long)(m.pageIndex + 1)];

    NSString *snippet = m.snippet ?: @"";
    NSMutableAttributedString *text = [[NSMutableAttributedString alloc]
        initWithString:snippet attributes:@{ NSFontAttributeName: PDFFont(PDFTypeMeta) }];
    if (NSMaxRange(m.matchRange) <= snippet.length && m.matchRange.length > 0) {
        [text addAttributes:@{ NSFontAttributeName: [UIFont boldSystemFontOfSize:PDFFont(PDFTypeMeta).pointSize],
                               NSForegroundColorAttributeName: PDFColor(PDFColorChromeContent) }
                      range:m.matchRange];
    }
    cell.detailTextLabel.attributedText = text;
    cell.accessibilityLabel = [NSString stringWithFormat:@"Page %ld. %@", (long)(m.pageIndex + 1), snippet];
    cell.accessibilityHint = @"Goes to this match.";
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    if ((NSUInteger)indexPath.row >= _searchMatches.count) return;
    _currentMatchIndex = indexPath.row;
    // The list covers part of the page, so it closes on selection; the status reopens it.
    _searchResultsPanel.hidden = YES;
    [self navigateToCurrentSearchMatch];
}

#pragma mark - PageViewDelegate & Text Notes Editor

- (void)pageViewDidInteract:(PageView *)pageView {
    [self resetHideTimer];
}

- (void)pageViewDidBeginDrawing:(PageView *)pageView {
    if (_panelOpen) {
        [self setStylePanelOpen:NO animated:YES];
    }
}

- (void)pageViewDidChangeAnnotations:(PageView *)pageView {
    [self updateUndoRedoButtons];
}

- (void)pageView:(PageView *)pageView didTapCreateNoteAtNormalizedPoint:(CGPoint)normPt {
    TextNote *note = [[TextNote alloc] init];
    note.normalizedPosition = normPt;
    [self presentNoteEditorForNote:note onPageView:pageView isNew:YES];
}

- (void)pageView:(PageView *)pageView didTapEditNote:(TextNote *)note {
    [self presentNoteEditorForNote:[note copy] onPageView:pageView isNew:NO];
}

- (void)presentNoteEditorForNote:(TextNote *)note onPageView:(PageView *)pageView isNew:(BOOL)isNew {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:(isNew ? @"New Sticky Note" : @"Edit Sticky Note")
                                                                message:[NSString stringWithFormat:@"Page %ld — Drag note cards anytime to reposition.", (long)(pageView.pageIndex + 1)]
                                                         preferredStyle:UIAlertControllerStyleAlert];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.text = note.text;
        tf.placeholder = @"Write note…";
        tf.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];

    __weak typeof(self) weakSelf = self;
    [ac addAction:[UIAlertAction actionWithTitle:@"Save" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        __strong typeof(self) sSelf = weakSelf;
        if (!sSelf) return;
        NSString *txt = [ac.textFields.firstObject.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (txt.length == 0) {
            if (!isNew) {
                [sSelf->_store deleteNoteWithID:note.identifier onPage:pageView.pageIndex];
                [pageView reloadAnnotationsFromStore];
                [sSelf updateUndoRedoButtons];
            }
            return;
        }
        note.text = txt;
        [sSelf->_store saveNote:note onPage:pageView.pageIndex];
        [pageView reloadAnnotationsFromStore];
        [sSelf updateUndoRedoButtons];
    }]];

    if (!isNew) {
        [ac addAction:[UIAlertAction actionWithTitle:@"Switch Note Color" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            __strong typeof(self) sSelf = weakSelf;
            if (!sSelf) return;
            NSString *txt = [ac.textFields.firstObject.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (txt.length > 0) note.text = txt;
            NSArray<UIColor *> *notePalette = @[
                [UIColor colorWithRed:0.98f green:0.84f blue:0.25f alpha:1.0f], // Yellow
                [UIColor colorWithRed:0.58f green:0.88f blue:0.98f alpha:1.0f], // Sky Blue
                [UIColor colorWithRed:0.65f green:0.94f blue:0.68f alpha:1.0f], // Mint Green
                [UIColor colorWithRed:0.99f green:0.68f blue:0.74f alpha:1.0f], // Rose Pink
            ];
            CGFloat r1=0, g1=0, b1=0;
            [note.color getRed:&r1 green:&g1 blue:&b1 alpha:NULL];
            NSUInteger nextIdx = 0;
            for (NSUInteger i = 0; i < notePalette.count; i++) {
                CGFloat r2=0, g2=0, b2=0;
                [notePalette[i] getRed:&r2 green:&g2 blue:&b2 alpha:NULL];
                if (fabs(r1-r2) < 0.08 && fabs(g1-g2) < 0.08) {
                    nextIdx = (i + 1) % notePalette.count;
                    break;
                }
            }
            note.color = notePalette[nextIdx];
            [sSelf->_store saveNote:note onPage:pageView.pageIndex];
            [pageView reloadAnnotationsFromStore];
            [sSelf updateUndoRedoButtons];
        }]];

        [ac addAction:[UIAlertAction actionWithTitle:@"Delete Note" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
            __strong typeof(self) sSelf = weakSelf;
            if (!sSelf) return;
            [sSelf->_store deleteNoteWithID:note.identifier onPage:pageView.pageIndex];
            [pageView reloadAnnotationsFromStore];
            [sSelf updateUndoRedoButtons];
        }]];
    }

    [ac addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

#pragma mark - Streaming Vector PDF Export & Share

- (void)shareTapped {
    if (!_pagesReady || _exportCancelToken) return;
    if (_panelOpen) [self setStylePanelOpen:NO animated:NO];
    [self flushStoreKeepingRetries];

    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Export & Share PDF"
                                                                message:@"Annotated exports keep crisp vector text and blend highlights cleanly."
                                                         preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    [ac addAction:[UIAlertAction actionWithTitle:@"Share Annotated PDF…" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        [weakSelf runVectorExportAndSaveToLibrary:NO];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"Save Annotated Copy to Library" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        [weakSelf runVectorExportAndSaveToLibrary:YES];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"Share Original Unmodified PDF…" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        [weakSelf presentShareSheetForFileURL:[NSURL fileURLWithPath:self->_pdfPath]];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];

    UIPopoverPresentationController *pop = ac.popoverPresentationController;
    if (pop) {
        pop.sourceView = _shareBtn;
        pop.sourceRect = _shareBtn.bounds;
    }
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)runVectorExportAndSaveToLibrary:(BOOL)saveToLibrary {
    NSString *baseName = [[_pdfPath lastPathComponent] stringByDeletingPathExtension];
    if (baseName.length == 0) baseName = @"Document";

    NSString *destPath = nil;
    if (saveToLibrary) {
        NSString *dir = [_pdfPath stringByDeletingLastPathComponent];
        NSString *candidate = [dir stringByAppendingPathComponent:[NSString stringWithFormat:@"%@-Annotated.pdf", baseName]];
        NSInteger n = 2;
        while ([[NSFileManager defaultManager] fileExistsAtPath:candidate]) {
            candidate = [dir stringByAppendingPathComponent:[NSString stringWithFormat:@"%@-Annotated-%ld.pdf", baseName, (long)n++]];
        }
        destPath = candidate;
    } else {
        destPath = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"%@-Annotated.pdf", baseName]];
    }

    _searchResultsPanel.hidden = YES;
    _loadingOverlay.hidden = NO;
    [_spinner startAnimating];
    _progressBar.hidden = NO;
    _progressBar.progress = 0.0f;
    _loadingLabel.text = @"Exporting vector PDF…";
    _overlayActionBtn.hidden = NO;
    [_overlayActionBtn setTitle:@"Cancel Export" forState:UIControlStateNormal];

    PDFCancelToken *token = [[PDFCancelToken alloc] init];
    _exportCancelToken = token;
    PDFDoc *doc = _doc;
    PDFAnnotationSnapshot *snapshot = [_store exportSnapshot];

    __weak typeof(self) weakSelf = self;
    dispatch_async([PDFDoc utilityQueue], ^{
        NSError *err = nil;
        BOOL ok = [doc exportAnnotatedPDFToPath:destPath snapshot:snapshot cancelToken:token progress:^(float progress) {
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(self) sSelf = weakSelf;
                if (!sSelf || sSelf->_exportCancelToken != token) return;
                sSelf->_progressBar.progress = progress;
            });
        } error:&err];

        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(self) sSelf = weakSelf;
            if (!sSelf || sSelf->_isClosing) return;
            sSelf->_exportCancelToken = nil;
            [sSelf->_spinner stopAnimating];
            sSelf->_loadingOverlay.hidden = YES;
            sSelf->_overlayActionBtn.hidden = YES;

            if (!ok) {
                if (!token.isCancelled) {
                    UIAlertController *errAlert = [UIAlertController alertControllerWithTitle:@"Export Failed"
                                                                                      message:(err.localizedDescription ?: @"Could not export PDF.")
                                                                               preferredStyle:UIAlertControllerStyleAlert];
                    [errAlert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
                    [sSelf presentViewController:errAlert animated:YES completion:nil];
                }
                return;
            }

            if (saveToLibrary) {
                UIAlertController *done = [UIAlertController alertControllerWithTitle:@"Saved to Library"
                                                                              message:[NSString stringWithFormat:@"Saved \"%@\".", [destPath lastPathComponent]]
                                                                       preferredStyle:UIAlertControllerStyleAlert];
                [done addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
                [sSelf presentViewController:done animated:YES completion:nil];
            } else {
                [sSelf presentShareSheetForFileURL:[NSURL fileURLWithPath:destPath]];
            }
        });
    });
}

- (void)presentShareSheetForFileURL:(NSURL *)fileURL {
    if (!fileURL) return;
    UIActivityViewController *avc = [[UIActivityViewController alloc] initWithActivityItems:@[ fileURL ] applicationActivities:nil];
    UIPopoverPresentationController *pop = avc.popoverPresentationController;
    if (pop) {
        pop.sourceView = _shareBtn;
        pop.sourceRect = _shareBtn.bounds;
    }
    [self presentViewController:avc animated:YES completion:nil];
}

@end
