#import "LibraryViewController.h"
#import "AppDelegate.h"
#import "AppUpdater.h"
#import "ReaderViewController.h"
#import "Models.h"
#import "PDFDoc.h"
#import "PDFIcons.h"
#import "LibraryNames.h"
#import "LibraryFiles.h"
#import "LibraryBackup.h"
#import "LibraryFavorites.h"
#import "LibraryListing.h"
#import "AnnotationFiles.h"
#import "PDFTheme.h"

typedef NS_ENUM(NSInteger, LibrarySortOrder) {
    LibrarySortByName = 0,
    LibrarySortByDate = 1,
    LibrarySortBySize = 2,
};

static NSString *const kPrefLibrarySortKey = @"library.sortOrder";

@interface PDFLibraryCell : UITableViewCell
@property (nonatomic, strong) UIImageView *coverView;
@property (nonatomic, strong) UILabel *titleLbl;
@property (nonatomic, strong) UILabel *metaLbl;
@property (nonatomic, strong) UILabel *badgeLbl;
@property (nonatomic, strong) PDFCancelToken *detailToken;
+ (CGFloat)rowHeight;
- (void)applyFonts;
@end

@implementation PDFLibraryCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        _coverView = [[UIImageView alloc] initWithFrame:CGRectMake(14.0f, 7.0f, 40.0f, 54.0f)];
        _coverView.contentMode = UIViewContentModeScaleAspectFit;
        _coverView.clipsToBounds = YES;
        _coverView.layer.cornerRadius = 4.0f;
        [self.contentView addSubview:_coverView];

        _titleLbl = [[UILabel alloc] initWithFrame:CGRectZero];
        _titleLbl.textColor = PDFColor(PDFColorTextPrimary);
        [self.contentView addSubview:_titleLbl];

        _metaLbl = [[UILabel alloc] initWithFrame:CGRectZero];
        _metaLbl.textColor = PDFColor(PDFColorTextSecondary);
        [self.contentView addSubview:_metaLbl];

        _badgeLbl = [[UILabel alloc] initWithFrame:CGRectZero];
        _badgeLbl.textColor = PDFColor(PDFColorAccent);
        _badgeLbl.backgroundColor = PDFColor(PDFColorAccentFill);
        _badgeLbl.textAlignment = NSTextAlignmentCenter;
        _badgeLbl.layer.cornerRadius = 6.0f;
        _badgeLbl.clipsToBounds = YES;
        _badgeLbl.hidden = YES;
        [self.contentView addSubview:_badgeLbl];
        [self applyFonts];
    }
    return self;
}

- (void)applyFonts {
    _titleLbl.font = PDFFont(PDFTypeTitle);
    _metaLbl.font = PDFFont(PDFTypeMeta);
    _badgeLbl.font = PDFFont(PDFTypeBadge);
}

- (void)prepareForReuse {
    [super prepareForReuse];
    [self applyFonts];
}

+ (CGFloat)rowHeight {
    CGFloat text = ceil(PDFFont(PDFTypeTitle).lineHeight) + PDFSpaceHalf + ceil(PDFFont(PDFTypeMeta).lineHeight);
    return MAX(68.0f, text + PDFSpace3);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize sz = self.contentView.bounds.size;
    _coverView.frame = CGRectMake(PDFSpace2, floorf((float)((sz.height - 52.0f) * 0.5f)), 40.0f, 52.0f);

    CGFloat rightEdge = sz.width - PDFSpace2;
    if (!_badgeLbl.hidden) {
        [_badgeLbl sizeToFit];
        CGFloat bw = _badgeLbl.bounds.size.width + PDFSpace2;
        CGFloat bh = ceil(_badgeLbl.font.lineHeight) + PDFSpace1;
        _badgeLbl.frame = CGRectMake(rightEdge - bw, floorf((float)((sz.height - bh) * 0.5f)), bw, bh);
        rightEdge = _badgeLbl.frame.origin.x - PDFSpace1;
    }

    CGFloat textX = CGRectGetMaxX(_coverView.frame) + PDFSpace2 - PDFSpaceHalf;
    CGFloat textW = MAX(80.0f, rightEdge - textX);
    CGFloat titleH = ceil(_titleLbl.font.lineHeight);
    CGFloat metaH = ceil(_metaLbl.font.lineHeight);
    CGFloat top = floorf((float)((sz.height - titleH - PDFSpaceHalf - metaH) * 0.5f));
    _titleLbl.frame = CGRectMake(textX, top, textW, titleH);
    _metaLbl.frame = CGRectMake(textX, top + titleH + PDFSpaceHalf, textW, metaH);
}

@end

@interface PDFLibraryStatusView : UIView
@property (nonatomic, strong) UILabel *messageLabel;
@property (nonatomic, strong) UIButton *actionButton;
@end

@implementation PDFLibraryStatusView

- (instancetype)init {
    self = [super initWithFrame:CGRectZero];
    if (self) {
        self.backgroundColor = PDFColor(PDFColorBackground);
        _messageLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _messageLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
        _messageLabel.textColor = PDFColor(PDFColorTextSecondary);
        _messageLabel.textAlignment = NSTextAlignmentCenter;
        _messageLabel.numberOfLines = 0;
        [self addSubview:_messageLabel];
        _actionButton = [UIButton buttonWithType:UIButtonTypeSystem];
        _actionButton.titleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
        [self addSubview:_actionButton];
    }
    return self;
}

- (CGSize)sizeThatFits:(CGSize)size {
    CGFloat width = MAX(1.0f, size.width - 32.0f);
    CGFloat height = ceil([_messageLabel sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)].height);
    return CGSizeMake(size.width, 24.0f + height + (_actionButton.hidden ? 0.0f : 44.0f));
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = MAX(1.0f, self.bounds.size.width - 32.0f);
    CGFloat height = ceil([_messageLabel sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)].height);
    _messageLabel.frame = CGRectMake(16.0f, 12.0f, width, height);
    _actionButton.frame = CGRectMake(16.0f, CGRectGetMaxY(_messageLabel.frame), width, 44.0f);
}

@end

@interface LibraryViewController () <UITableViewDataSource, UITableViewDelegate, UISearchBarDelegate>
@end

@implementation LibraryViewController {
    UITableView *_tableView;
    UISearchBar *_searchBar;
    UIRefreshControl *_refreshControl;
    PDFLibraryStatusView *_statusView;
    PDFLibraryState _libraryState;
    UIBarButtonItem *_addButton;
    UIBarButtonItem *_continueReadingButton;
    UIBarButtonItem *_recentButton;
    UIBarButtonItem *_selectButton;
    UIBarButtonItem *_selectAllButton;
    UIBarButtonItem *_favoriteSelectedButton;
    UIBarButtonItem *_unfavoriteSelectedButton;
    NSArray<UIBarButtonItem *> *_browseLeftItems;
    NSArray<UIBarButtonItem *> *_browseRightItems;
    BOOL _selecting;
    NSMutableSet<NSString *> *_selectedPaths;
    NSMutableSet<NSString *> *_reportedInboxFailures;

    NSArray<PDFLibraryItem *> *_allItems;
    NSArray<PDFLibraryItem *> *_lastCompleteItems;
    NSMutableArray<PDFLibraryItem *> *_filteredItems;
    LibrarySortOrder _sortOrder;
    NSString *_searchQuery;
    NSSet<NSString *> *_favoritePaths;
    BOOL _showingFavorites;

    NSCache *_coverCache;
    NSMutableDictionary<NSString *, NSNumber *> *_pageCountCache;
    NSOperationQueue *_scanQueue;
    NSBlockOperation *_scan;
    PDFLibraryScope _scanScope;
    PDFLibraryScanStatus _scanStatus;
    BOOL _visible;
    BOOL _duplicatingPDF;
}

- (instancetype)init {
    return [self initWithDirectory:[AnnotationStore documentsDirectory]];
}

- (instancetype)initWithDirectory:(NSString *)directoryPath {
    self = [super init];
    if (self) {
        _directoryPath = [(directoryPath ?: [AnnotationStore documentsDirectory]) copy];
        _filteredItems = [NSMutableArray array];
        _selectedPaths = [NSMutableSet set];
        _reportedInboxFailures = [NSMutableSet set];
        _coverCache = [[NSCache alloc] init];
        _coverCache.countLimit = 64;
        _coverCache.totalCostLimit = 4 * 1024 * 1024;
        _pageCountCache = [NSMutableDictionary dictionary];
        _scanQueue = [[NSOperationQueue alloc] init];
        _scanQueue.maxConcurrentOperationCount = 1;
        _scanQueue.qualityOfService = NSQualityOfServiceUtility;
        _sortOrder = (LibrarySortOrder)[[NSUserDefaults standardUserDefaults] integerForKey:kPrefLibrarySortKey];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (BOOL)isRootLibrary {
    NSString *docs = [AnnotationStore documentsDirectory];
    NSString *cur = [_directoryPath stringByResolvingSymlinksInPath] ?: [_directoryPath stringByStandardizingPath];
    return [cur isEqualToString:docs];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = PDFColor(PDFColorBackground);

    self.title = [self browseTitle];
    if ([self isRootLibrary]) {
        UIBarButtonItem *favoritesButton = [[UIBarButtonItem alloc] initWithTitle:@"Favorites"
                                                                           style:UIBarButtonItemStylePlain
                                                                          target:self
                                                                          action:@selector(toggleFavoritesView:)];
        _continueReadingButton = [[UIBarButtonItem alloc] initWithTitle:@"Continue Reading"
                                                                 style:UIBarButtonItemStylePlain
                                                                target:self
                                                                action:@selector(continueReadingTapped)];
        _recentButton = [[UIBarButtonItem alloc] initWithTitle:@"Recent"
                                                         style:UIBarButtonItemStylePlain
                                                        target:self
                                                        action:@selector(recentTapped:)];
        _recentButton.accessibilityLabel = @"Recent files";
        _browseLeftItems = @[ favoritesButton, _continueReadingButton, _recentButton ];
        self.navigationItem.leftBarButtonItems = _browseLeftItems;
    }

    _addButton = [[UIBarButtonItem alloc] initWithImage:PDFIconPlus()
                                                style:UIBarButtonItemStylePlain
                                               target:self
                                               action:@selector(addButtonTapped:)];
    UIBarButtonItem *sortBtn = [[UIBarButtonItem alloc] initWithImage:PDFIconSort()
                                                                style:UIBarButtonItemStylePlain
                                                               target:self
                                                               action:@selector(sortButtonTapped:)];
    UIBarButtonItem *toolsBtn = [[UIBarButtonItem alloc] initWithImage:PDFIconMore()
                                                                 style:UIBarButtonItemStylePlain
                                                                target:self
                                                                action:@selector(libraryToolsTapped:)];
    _addButton.accessibilityLabel = @"Create or import";
    sortBtn.accessibilityLabel = @"Sort library";
    toolsBtn.accessibilityLabel = @"Library tools";
    _selectButton = [[UIBarButtonItem alloc] initWithTitle:@"Select"
                                                     style:UIBarButtonItemStylePlain
                                                    target:self
                                                    action:@selector(beginSelecting)];
    _selectButton.accessibilityLabel = @"Select PDFs";
    _selectButton.enabled = NO;
    _browseRightItems = @[ _addButton, sortBtn, toolsBtn, _selectButton ];
    self.navigationItem.rightBarButtonItems = _browseRightItems;

    _selectAllButton = [[UIBarButtonItem alloc] initWithTitle:@"Select All"
                                                        style:UIBarButtonItemStylePlain
                                                       target:self
                                                       action:@selector(selectAllTapped)];
    _favoriteSelectedButton = [[UIBarButtonItem alloc] initWithTitle:@"Favorite"
                                                               style:UIBarButtonItemStylePlain
                                                              target:self
                                                              action:@selector(favoriteSelectedTapped)];
    _unfavoriteSelectedButton = [[UIBarButtonItem alloc] initWithTitle:@"Unfavorite"
                                                                 style:UIBarButtonItemStylePlain
                                                                target:self
                                                                action:@selector(unfavoriteSelectedTapped)];
    _favoriteSelectedButton.accessibilityLabel = @"Add selected PDFs to Favorites";
    _unfavoriteSelectedButton.accessibilityLabel = @"Remove selected PDFs from Favorites";

    _tableView = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStylePlain];
    _tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _tableView.dataSource = self;
    _tableView.delegate = self;
    _tableView.rowHeight = [PDFLibraryCell rowHeight];
    _tableView.tableFooterView = [[UIView alloc] initWithFrame:CGRectZero];
    [_tableView registerClass:[PDFLibraryCell class] forCellReuseIdentifier:@"LibCell"];
    [self.view addSubview:_tableView];

    _searchBar = [[UISearchBar alloc] initWithFrame:CGRectMake(0.0f, 0.0f, self.view.bounds.size.width, 44.0f)];
    _searchBar.placeholder = [self isRootLibrary] ? @"Search all PDFs & folders…" : @"Search in this folder…";
    _searchBar.searchBarStyle = UISearchBarStyleMinimal;
    _searchBar.delegate = self;
    _tableView.tableHeaderView = _searchBar;

    _refreshControl = [[UIRefreshControl alloc] init];
    [_refreshControl addTarget:self action:@selector(pullToRefreshTriggered) forControlEvents:UIControlEventValueChanged];
    [_tableView addSubview:_refreshControl];

    UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(handleRowLongPress:)];
    [_tableView addGestureRecognizer:lp];

    _statusView = [[PDFLibraryStatusView alloc] init];
    [_statusView.actionButton addTarget:self action:@selector(libraryStatusActionTapped) forControlEvents:UIControlEventTouchUpInside];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(appDidBecomeActive)
                                                 name:UIApplicationDidBecomeActiveNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(contentSizeCategoryDidChange)
                                                 name:UIContentSizeCategoryDidChangeNotification
                                               object:nil];
}

- (void)contentSizeCategoryDidChange {
    _tableView.rowHeight = [PDFLibraryCell rowHeight];
    for (PDFLibraryCell *cell in _tableView.visibleCells) {
        [cell applyFonts];
        [cell setNeedsLayout];
    }
    [_tableView reloadData];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    _visible = YES;
    [self.navigationController setNavigationBarHidden:NO animated:animated];
    [self sweepInboxIfNeeded];
    [self updateContinueReadingButton];
    [self reloadFiles];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self setSelecting:NO];
    _visible = NO;
    [_scan cancel];
    _scan = nil;
    for (PDFLibraryCell *cell in _tableView.visibleCells) [cell.detailToken cancel];
    [_refreshControl endRefreshing];
}

- (void)didReceiveMemoryWarning {
    [super didReceiveMemoryWarning];
    [_coverCache removeAllObjects];
}

- (void)appDidBecomeActive {
    if (!_visible) return;
    [self sweepInboxIfNeeded];
    [self updateContinueReadingButton];
    [self reloadFiles];
}

- (void)pullToRefreshTriggered {
    [self sweepInboxIfNeeded];
    [self updateContinueReadingButton];
    [self reloadFiles];
}

#pragma mark - Inbox Import & Directory Scanning

- (void)sweepInboxIfNeeded {
    if (![self isRootLibrary]) return;
    NSArray<NSString *> *failed = PDFImportInboxDocuments([AnnotationStore documentsDirectory]);
    // Report each stuck file once, not on every refresh; a file that later imports can be reported again.
    [_reportedInboxFailures intersectSet:[NSSet setWithArray:failed]];
    NSMutableArray<NSString *> *unreported = [NSMutableArray array];
    for (NSString *name in failed) {
        if (![_reportedInboxFailures containsObject:name]) [unreported addObject:name];
    }
    if (!unreported.count) return;
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        __strong typeof(self) sSelf = weakSelf;
        if (!sSelf || !sSelf->_visible || !sSelf.view.window || sSelf.presentedViewController) return;
        [sSelf->_reportedInboxFailures addObjectsFromArray:unreported];
        [sSelf showMessage:PDFInboxImportFailureMessage(unreported)
                     title:unreported.count == 1 ? @"Could Not Import PDF" : @"Could Not Import PDFs"];
    });
}

+ (void)sortItems:(NSMutableArray<PDFLibraryItem *> *)items order:(LibrarySortOrder)order {
    [items sortUsingComparator:^NSComparisonResult(PDFLibraryItem *a, PDFLibraryItem *b) {
        // Always keep folders grouped at the top
        if (a.isDirectory != b.isDirectory) {
            return a.isDirectory ? NSOrderedAscending : NSOrderedDescending;
        }
        if (order == LibrarySortByDate) {
            NSComparisonResult dr = [b.modDate compare:a.modDate];
            if (dr != NSOrderedSame) return dr;
        } else if (order == LibrarySortBySize && !a.isDirectory) {
            if (a.fileSize != b.fileSize) {
                return (b.fileSize > a.fileSize) ? NSOrderedAscending : NSOrderedDescending;
            }
        }
        return [a.name localizedStandardCompare:b.name];
    }];
}

- (void)reloadFiles {
    if (!_visible) return;
    [_scan cancel];
    NSBlockOperation *scan = [[NSBlockOperation alloc] init];
    _scan = scan;
    NSString *directory = _directoryPath;
    NSString *docs = [AnnotationStore documentsDirectory];
    PDFLibraryScope scope = PDFLibraryScopeForSearch([self isRootLibrary], _showingFavorites, _searchQuery.length > 0);
    if (scope != _scanScope) {
        _scanScope = scope;
        _scanStatus = PDFLibraryScanComplete;
        _allItems = nil;
        _lastCompleteItems = nil;
    }
    LibrarySortOrder order = _sortOrder;
    NSArray<PDFLibraryItem *> *lastCompleteItems = _lastCompleteItems;
    [self applyFilter];
    __weak NSBlockOperation *weakScan = scan;
    __weak typeof(self) weakSelf = self;
    [scan addExecutionBlock:^{
        @autoreleasepool {
            NSBlockOperation *job = weakScan;
            if (!job || job.cancelled) return;
            NSSet *favorites = PDFLibraryFavoritePaths(docs, [NSUserDefaults standardUserDefaults]);
            PDFLibraryScanStatus status;
            NSMutableArray *items = PDFScanLibrary(directory, docs, scope == PDFLibraryScopeRecursive,
                                                   scope == PDFLibraryScopeFavorites ? favorites : nil, job, &status);
            if (status == PDFLibraryScanCancelled || job.cancelled) return;
            items = PDFLibraryItemsForSorting(items, lastCompleteItems, status);
            [LibraryViewController sortItems:items order:order];
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(self) owner = weakSelf;
                if (!owner || owner->_scan != job) return;
                owner->_scan = nil;
                owner->_scanStatus = status;
                if (status == PDFLibraryScanComplete) owner->_lastCompleteItems = items;
                owner->_allItems = items;
                owner->_favoritePaths = favorites;
                [owner applyFilter];
                [owner->_refreshControl endRefreshing];
            });
        }
    }];
    [_scanQueue addOperation:scan];
}

- (void)applyFilter {
    NSString *q = _searchQuery;
    [_filteredItems removeAllObjects];

    for (PDFLibraryItem *item in _allItems) {
        if (_showingFavorites && ![_favoritePaths containsObject:item.fullPath]) continue;
        if (q.length > 0) {
            NSRange r1 = [item.name rangeOfString:q options:(NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch)];
            NSRange r2 = [item.relativeFolder rangeOfString:q options:(NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch)];
            if (r1.location == NSNotFound && r2.location == NSNotFound) continue;
        }
        [_filteredItems addObject:item];
    }

    _libraryState = PDFLibraryStateForResults(_scan != nil, _scanStatus, _scanScope, q.length > 0, _filteredItems.count);
    [self updateLibraryStatus];
    [_tableView reloadData];
    [self restoreSelection];
}

- (void)updateLibraryStatus {
    NSString *message = nil;
    NSString *action = nil;
    switch (_libraryState) {
        case PDFLibraryStateContent:
            break;
        case PDFLibraryStateLoading:
            message = @"Loading library…";
            break;
        case PDFLibraryStateRefreshing:
            message = @"Refreshing library…";
            break;
        case PDFLibraryStatePartial:
            message = _filteredItems.count ? @"Some items could not be listed. Showing available results."
                                           : @"Some items could not be listed. No results in the items available.";
            action = @"Retry";
            break;
        case PDFLibraryStateUnavailable:
            message = _filteredItems.count ? @"Could not refresh. Showing results from the last successful scan."
                                           : @"Could not read this location. Check that it is still available and try again.";
            action = @"Retry";
            break;
        case PDFLibraryStateNoMatches:
            message = _showingFavorites ? @"No favorites match your search." : @"No PDFs or folders match your search.";
            action = @"Clear Search";
            break;
        case PDFLibraryStateNoFavorites:
            message = @"No favorites yet. In the library, swipe left on a PDF or notebook and tap Favorite.";
            break;
        case PDFLibraryStateEmpty:
            message = [self isRootLibrary] ? @"Your library is empty. Create a notebook or learn how to import a PDF."
                                           : @"This folder is empty. Create a notebook or learn how to import a PDF.";
            action = @"Create or Import…";
            break;
    }
    _statusView.messageLabel.text = message;
    [_statusView.actionButton setTitle:action forState:UIControlStateNormal];
    _statusView.actionButton.hidden = action == nil;
    [_statusView setNeedsLayout];
}

- (void)libraryStatusActionTapped {
    switch (_libraryState) {
        case PDFLibraryStatePartial:
        case PDFLibraryStateUnavailable:
            [self reloadFiles];
            break;
        case PDFLibraryStateNoMatches:
            _searchBar.text = @"";
            [_searchBar resignFirstResponder];
            [self searchBar:_searchBar textDidChange:@""];
            break;
        case PDFLibraryStateEmpty:
            [self addButtonTapped:_addButton];
            break;
        default:
            break;
    }
}

#pragma mark - Search & Sort

- (void)toggleFavoritesView:(UIBarButtonItem *)sender {
    _showingFavorites = !_showingFavorites;
    sender.title = _showingFavorites ? @"All Items" : @"Favorites";
    self.title = [self browseTitle];
    _searchBar.placeholder = _showingFavorites ? @"Search favorites…" : @"Search all PDFs & folders…";
    [self reloadFiles];
}

- (void)searchBar:(UISearchBar *)searchBar textDidChange:(NSString *)searchText {
    _searchQuery = [searchText stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    PDFLibraryScope scope = PDFLibraryScopeForSearch([self isRootLibrary], _showingFavorites, _searchQuery.length > 0);
    if (scope != _scanScope) [self reloadFiles];
    else [self applyFilter];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar {
    [searchBar resignFirstResponder];
}

- (void)sortButtonTapped:(UIBarButtonItem *)sender {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Sort Library By"
                                                                message:nil
                                                         preferredStyle:UIAlertControllerStyleActionSheet];
    NSArray<NSString *> *titles = @[
        (_sortOrder == LibrarySortByName) ? @"✓ Name (A–Z)" : @"Name (A–Z)",
        (_sortOrder == LibrarySortByDate) ? @"✓ Date Modified (Newest)" : @"Date Modified (Newest)",
        (_sortOrder == LibrarySortBySize) ? @"✓ File Size (Largest)" : @"File Size (Largest)",
    ];
    for (NSInteger i = 0; i < 3; i++) {
        [ac addAction:[UIAlertAction actionWithTitle:titles[(NSUInteger)i] style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            self->_sortOrder = (LibrarySortOrder)i;
            [[NSUserDefaults standardUserDefaults] setInteger:i forKey:kPrefLibrarySortKey];
            [self reloadFiles];
        }]];
    }
    [ac addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    ac.popoverPresentationController.barButtonItem = sender;
    [self presentViewController:ac animated:YES completion:nil];
}

#pragma mark - Add Menu (New Notebook PDF & New Folder)

- (void)addButtonTapped:(UIBarButtonItem *)sender {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Create or Import"
                                                                message:nil
                                                         preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    [ac addAction:[UIAlertAction actionWithTitle:@"New Ruled Notebook…" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        [weakSelf promptCreateNotebookWithStyle:PDFNotebookTemplateRuled defaultTitle:@"Ruled Notes"];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"New Graph Grid Notebook…" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        [weakSelf promptCreateNotebookWithStyle:PDFNotebookTemplateGrid defaultTitle:@"Grid Notes"];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"New Dot Grid Notebook…" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        [weakSelf promptCreateNotebookWithStyle:PDFNotebookTemplateDotted defaultTitle:@"Dot Notes"];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"New Cornell Notes…" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        [weakSelf promptCreateNotebookWithStyle:PDFNotebookTemplateCornell defaultTitle:@"Cornell Notes"];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"New Blank Sketchbook…" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        [weakSelf promptCreateNotebookWithStyle:PDFNotebookTemplateBlank defaultTitle:@"Blank Pad"];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"New Folder…" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        [weakSelf promptCreateNewFolder];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"How to Import PDFs…" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        [weakSelf showImportHelpAlert];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];

    ac.popoverPresentationController.barButtonItem = sender;
    [self presentViewController:ac animated:YES completion:nil];
}

// Maintenance lives apart from creating and importing documents.
- (void)libraryToolsTapped:(UIBarButtonItem *)sender {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Library Tools"
                                                                message:nil
                                                         preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    [ac addAction:[UIAlertAction actionWithTitle:@"Back Up Library…" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        [weakSelf showBackupOptions:sender];
    }]];
    if ([self isRootLibrary]) {
        [ac addAction:[UIAlertAction actionWithTitle:@"Check for Updates…" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            AppDelegate *app = (AppDelegate *)[UIApplication sharedApplication].delegate;
            [app.updater checkFrom:weakSelf sender:sender];
        }]];
    }
    [ac addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];

    ac.popoverPresentationController.barButtonItem = sender;
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)promptCreateNotebookWithStyle:(PDFNotebookTemplate)style defaultTitle:(NSString *)defaultTitle {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"New Notebook PDF"
                                                                message:@"Enter a notebook title and number of pages:"
                                                         preferredStyle:UIAlertControllerStyleAlert];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"Notebook title";
        tf.text = defaultTitle;
        tf.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"Pages (1 – 200)";
        tf.text = @"20";
        tf.keyboardType = UIKeyboardTypeNumberPad;
    }];
    [ac addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    __weak UIAlertController *prompt = ac;
    [ac addAction:[UIAlertAction actionWithTitle:@"Create & Open" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        __strong typeof(self) sSelf = weakSelf;
        if (!sSelf) return;
        NSString *rawName = [sSelf sanitizeFilename:prompt.textFields[0].text];
        if (rawName.length == 0) rawName = defaultTitle;
        NSInteger pages = [prompt.textFields[1].text integerValue];
        if (pages <= 0) pages = 20;
        pages = MIN(200, pages);

        NSString *filename = [[rawName.pathExtension lowercaseString] isEqualToString:@"pdf"]
            ? rawName
            : [rawName stringByAppendingPathExtension:@"pdf"];
        NSString *directory = sSelf->_directoryPath;
        NSString *staging = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            BOOL generated = [PDFDoc createNotebookPDFAtPath:staging templateStyle:style pageCount:pages error:NULL];
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) controller = weakSelf;
                NSFileManager *fm = [NSFileManager defaultManager];
                NSString *dest = generated ? PDFUniqueDestination(directory, filename) : nil;
                BOOL saved = dest && [fm moveItemAtPath:staging toPath:dest error:NULL];
                if (!saved) [fm removeItemAtPath:staging error:NULL];
                if (!controller) return;
                UIViewController *presented = controller.presentedViewController;
                BOOL active = controller.navigationController.topViewController == controller && (!presented || presented == prompt);
                if (saved) {
                    [controller reloadFiles];
                    if (active) [controller openFileAtPath:dest];
                } else if (active) {
                    UIAlertController *error = [UIAlertController alertControllerWithTitle:@"Could Not Create Notebook"
                        message:@"Check that the destination folder exists and there is enough free space."
                        preferredStyle:UIAlertControllerStyleAlert];
                    [error addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
                    [controller presentViewController:error animated:YES completion:nil];
                }
            });
        });
    }]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)promptCreateNewFolder {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"New Folder"
                                                                message:@"Enter a name for the new folder:"
                                                         preferredStyle:UIAlertControllerStyleAlert];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"Folder name";
    }];
    [ac addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [ac addAction:[UIAlertAction actionWithTitle:@"Create" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        __strong typeof(self) sSelf = weakSelf;
        if (!sSelf) return;
        NSString *folderName = [sSelf sanitizeFilename:ac.textFields.firstObject.text];
        if (folderName.length == 0) return;
        if (PDFLibraryNameIsReserved(folderName)) {
            [sSelf showReservedNameAlert];
            return;
        }
        NSString *target = [sSelf->_directoryPath stringByAppendingPathComponent:folderName];
        NSError *error = nil;
        if (![[NSFileManager defaultManager] createDirectoryAtPath:target withIntermediateDirectories:NO attributes:nil error:&error]) {
            BOOL exists = [[NSFileManager defaultManager] fileExistsAtPath:target];
            [sSelf showMessage:exists ? @"An item with that name is already here. Choose a different name."
                                      : (error.localizedDescription ?: @"The folder could not be created.")
                         title:@"Could Not Create Folder"];
            return;
        }
        [sSelf reloadFiles];
    }]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)showReservedNameAlert {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Reserved Name"
                                                                message:@"Please choose a different name. Inbox and Annotations are reserved for the app."
                                                         preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)showImportHelpAlert {
    NSString *msg = @"1. Safari / Mail / Cloud Apps: Open any PDF, tap Share, and choose \"Copy to PDF Notes\".\n\n"
                    @"2. iTunes / Finder File Sharing: Connect your iPad over USB, select PDF Notes under File Sharing, and drag PDFs or folders in.\n\n"
                    @"3. Filza (Jailbroken iOS 9): Copy PDFs directly into the app's Documents directory or tap \"Open in PDF Notes\".";
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Importing PDFs on iOS 9"
                                                                message:msg
                                                         preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"Got It" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)showBackupOptions:(UIBarButtonItem *)sender {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Back Up Before Updating"
        message:@"Before using 3uTools, copy everything in PDF Notes’ Documents to your computer over USB, including the Annotations folder. Or share a library ZIP to a trusted destination off the iPad.\n\nCheck your copy before updating. If Documents is lost, unpack the backup and copy its contents back with the same names and folders."
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Share Library ZIP…" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [self shareLibraryBackup:sender];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Close" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)shareLibraryBackup:(UIBarButtonItem *)sender {
    NSFileCoordinator *coordinator = [[NSFileCoordinator alloc] initWithFilePresenter:nil];
    __block BOOL cancelled = NO;
    UIAlertController *progress = [UIAlertController alertControllerWithTitle:@"Preparing Library ZIP…"
        message:@"Keep PDF Notes open until you have shared the ZIP." preferredStyle:UIAlertControllerStyleAlert];
    [progress addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:^(UIAlertAction *action) {
        cancelled = YES;
        [coordinator cancel];
    }]];
    [self presentViewController:progress animated:YES completion:^{
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
            NSError *error = nil;
            NSURL *zip = PDFCreateLibraryBackup([AnnotationStore documentsDirectory], coordinator, &error);
            dispatch_async(dispatch_get_main_queue(), ^{
                if (cancelled || self.presentedViewController != progress || progress.isBeingDismissed) {
                    if (zip) [[NSFileManager defaultManager] removeItemAtURL:zip error:NULL];
                    return;
                }
                [progress dismissViewControllerAnimated:YES completion:^{
                    [self presentLibraryBackup:zip error:error sender:sender];
                }];
            });
        });
    }];
}

- (void)presentLibraryBackup:(NSURL *)zip error:(NSError *)error sender:(UIBarButtonItem *)sender {
    if (self.navigationController.topViewController != self || self.presentedViewController) {
        if (zip) [[NSFileManager defaultManager] removeItemAtURL:zip error:NULL];
        return;
    }
    if (!zip) {
        NSString *message = [NSString stringWithFormat:@"%@\n\nYou can still copy Documents to your computer over USB.", error.localizedDescription];
        UIAlertController *failed = [UIAlertController alertControllerWithTitle:@"No Backup Created"
            message:message preferredStyle:UIAlertControllerStyleAlert];
        [failed addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:failed animated:YES completion:nil];
        return;
    }
    UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[zip] applicationActivities:nil];
    share.popoverPresentationController.barButtonItem = sender;
    share.completionWithItemsHandler = ^(NSString *activity, BOOL completed, NSArray *items, NSError *shareError) {
        [[NSFileManager defaultManager] removeItemAtURL:zip error:NULL];
    };
    [self presentViewController:share animated:YES completion:nil];
}

- (NSString *)sanitizeFilename:(NSString *)input {
    NSString *trimmed = [input stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSCharacterSet *illegal = [NSCharacterSet characterSetWithCharactersInString:@"/\\:*"];
    return [[trimmed componentsSeparatedByCharactersInSet:illegal] componentsJoinedByString:@"-"];
}

#pragma mark - UITableView DataSource & Async Thumbnails

+ (NSString *)formatFileSize:(unsigned long long)bytes {
    if (bytes < 1024ULL) return [NSString stringWithFormat:@"%llu B", bytes];
    if (bytes < 1024ULL * 1024ULL) return [NSString stringWithFormat:@"%.1f KB", (double)bytes / 1024.0];
    return [NSString stringWithFormat:@"%.1f MB", (double)bytes / (1024.0 * 1024.0)];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)_filteredItems.count;
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section {
    if (_libraryState == PDFLibraryStateContent) return CGFLOAT_MIN;
    return [_statusView sizeThatFits:CGSizeMake(tableView.bounds.size.width, CGFLOAT_MAX)].height;
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    return _libraryState == PDFLibraryStateContent ? nil : _statusView;
}

- (void)updateDetailLabels:(PDFLibraryCell *)cell item:(PDFLibraryItem *)item {
    cell.badgeLbl.hidden = !item.hasAnnotations;
    cell.badgeLbl.text = item.hasAnnotations ? @"Annotated" : nil;
    if (item.isDirectory) {
        cell.metaLbl.text = item.detailsLoaded ? [NSString stringWithFormat:@"%lu item%@", (unsigned long)item.childCount,
                                                  item.childCount == 1 ? @"" : @"s"] : @"Folder";
    } else {
        NSMutableArray *parts = [NSMutableArray array];
        if (item.relativeFolder.length) [parts addObject:item.relativeFolder];
        NSNumber *count = _pageCountCache[item.fullPath];
        if (count.integerValue > 0) [parts addObject:[NSString stringWithFormat:@"%@ p.", count]];
        [parts addObject:[[self class] formatFileSize:item.fileSize]];
        if (item.lastPage > 0) [parts addObject:[NSString stringWithFormat:@"At p. %ld", (long)item.lastPage + 1]];
        cell.metaLbl.text = [parts componentsJoinedByString:@" · "];
    }
    [cell setNeedsLayout];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    PDFLibraryCell *cell = [tableView dequeueReusableCellWithIdentifier:@"LibCell" forIndexPath:indexPath];
    [cell.detailToken cancel];
    PDFLibraryItem *item = _filteredItems[(NSUInteger)indexPath.row];
    NSString *path = item.fullPath;
    BOOL folder = item.isDirectory;
    cell.titleLbl.text = !folder && [_favoritePaths containsObject:path]
        ? [@"★ " stringByAppendingString:item.name] : item.name;
    cell.accessoryType = folder ? UITableViewCellAccessoryDisclosureIndicator : UITableViewCellAccessoryNone;
    cell.coverView.backgroundColor = folder ? [UIColor clearColor] : [UIColor whiteColor];
    cell.coverView.layer.borderWidth = folder ? 0.0f : 0.8f;
    cell.coverView.layer.borderColor = PDFColor(PDFColorSeparator).CGColor;
    cell.coverView.tintColor = folder ? PDFColor(PDFColorAccent) : nil;
    cell.coverView.image = folder ? PDFIconFolder() : [_coverCache objectForKey:path];
    [self updateDetailLabels:cell item:item];

    BOOL needDetails = !item.detailsLoaded;
    BOOL needCover = !folder && !cell.coverView.image;
    if (!_visible || (!needDetails && !needCover)) return cell;
    PDFCancelToken *token = [[PDFCancelToken alloc] init];
    cell.detailToken = token;
    CGFloat side = 60.0f * [UIScreen mainScreen].scale;
    __weak PDFLibraryCell *weakCell = cell;
    __weak typeof(self) weakSelf = self;
    dispatch_async([PDFDoc utilityQueue], ^{
        @autoreleasepool {
            if (token.isCancelled) return;
            NSInteger lastPage = 0, pageCount = 0;
            NSUInteger children = 0;
            BOOL annotated = NO;
            if (needDetails) {
                @autoreleasepool {
                    if (folder) {
                        for (NSString *name in [[NSFileManager defaultManager] contentsOfDirectoryAtPath:path error:NULL]) {
                            if (![name hasPrefix:@"."]) children++;
                        }
                    } else {
                        annotated = PDFReadLibraryAnnotationSummary(path, [AnnotationStore documentsDirectory],
                                                                    [NSUserDefaults standardUserDefaults], &lastPage);
                    }
                }
            }
            if (token.isCancelled) return;
            UIImage *cover = needCover ? [PDFDoc libraryCoverAtPath:path maxPixelSide:side pageCount:&pageCount cancelToken:token] : nil;
            if (token.isCancelled) return;
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(self) owner = weakSelf;
                PDFLibraryCell *row = weakCell;
                if (!owner || row.detailToken != token || token.isCancelled) return;
                if (needDetails) {
                    item.detailsLoaded = YES;
                    item.hasAnnotations = annotated;
                    item.lastPage = lastPage;
                    item.childCount = children;
                }
                if (cover) {
                    [owner->_coverCache setObject:cover forKey:path cost:CGImageGetBytesPerRow(cover.CGImage) * CGImageGetHeight(cover.CGImage)];
                    row.coverView.image = cover;
                }
                if (pageCount > 0) owner->_pageCountCache[path] = @(pageCount);
                [owner updateDetailLabels:row item:item];
            });
        }
    });
    return cell;
}

- (void)tableView:(UITableView *)tableView didEndDisplayingCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)indexPath {
    [((PDFLibraryCell *)cell).detailToken cancel];
}

#pragma mark - Row Selection, Swipe Actions & Context Menu

- (NSIndexPath *)tableView:(UITableView *)tableView willSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    return _selecting && _filteredItems[(NSUInteger)indexPath.row].isDirectory ? nil : indexPath;
}

- (void)tableView:(UITableView *)tableView didDeselectRowAtIndexPath:(NSIndexPath *)indexPath {
    if (!_selecting) return;
    [_selectedPaths removeObject:_filteredItems[(NSUInteger)indexPath.row].fullPath];
    [self updateSelectionChrome];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    if (_selecting) {
        [_selectedPaths addObject:_filteredItems[(NSUInteger)indexPath.row].fullPath];
        [self updateSelectionChrome];
        return;
    }
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [_searchBar resignFirstResponder];

    PDFLibraryItem *item = _filteredItems[(NSUInteger)indexPath.row];
    if (item.isDirectory) {
        LibraryViewController *sub = [[LibraryViewController alloc] initWithDirectory:item.fullPath];
        [self.navigationController pushViewController:sub animated:YES];
    } else {
        [self openFileAtPath:item.fullPath];
    }
}

- (void)openFileAtPath:(NSString *)pdfPath {
    if (pdfPath.length == 0 || ![[NSFileManager defaultManager] fileExistsAtPath:pdfPath]) return;
    ReaderViewController *reader = [[ReaderViewController alloc] initWithPath:pdfPath];
    [self.navigationController pushViewController:reader animated:YES];
}

- (void)updateContinueReadingButton {
    if (!_continueReadingButton) return;
    _continueReadingButton.enabled = PDFLibraryContinueReadingPath([AnnotationStore documentsDirectory],
                                                                  [NSUserDefaults standardUserDefaults]) != nil;
    _recentButton.enabled = PDFLibraryHasStoredRecents([AnnotationStore documentsDirectory],
                                                       [NSUserDefaults standardUserDefaults]);
}

#pragma mark - Recent Files

- (void)recentTapped:(UIBarButtonItem *)sender {
    NSString *docs = [AnnotationStore documentsDirectory];
    NSArray<NSString *> *paths = PDFLibraryRecentPaths(docs, [NSUserDefaults standardUserDefaults]);
    if (!PDFLibraryHasStoredRecents(docs, [NSUserDefaults standardUserDefaults])) {
        _recentButton.enabled = NO;
        return;
    }
    [_searchBar resignFirstResponder];
    // Unavailable PDFs stay stored and return with the file, so the list must stay clearable.
    NSString *message = paths.count ? nil : @"None of your recent PDFs are in the library right now.";
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Recent Files"
                                                                message:message
                                                         preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    for (NSString *path in paths) {
        [ac addAction:[UIAlertAction actionWithTitle:PDFLibraryRecentTitle(path, docs) style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            [weakSelf openRecentFileAtPath:path];
        }]];
    }
    [ac addAction:[UIAlertAction actionWithTitle:@"Clear Recent List" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        PDFClearLibraryRecents([NSUserDefaults standardUserDefaults]);
        [weakSelf updateContinueReadingButton];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    ac.popoverPresentationController.barButtonItem = sender;
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)openRecentFileAtPath:(NSString *)path {
    NSString *docs = [AnnotationStore documentsDirectory];
    if ([[PDFVisibleLibraryTargetAttributes(path, docs, NULL) fileType] isEqualToString:NSFileTypeRegular]) {
        [self openFileAtPath:path];
        return;
    }
    [self updateContinueReadingButton];
    [self showMessage:@"This PDF is no longer in the library. It may have been moved, renamed or deleted outside PDF Notes."
                title:@"PDF Not Found"];
}

// A failed rename or move leaves the file and its ink where they were.
- (void)showMoveFailureForItem:(PDFLibraryItem *)item title:(NSString *)title {
    BOOL missing = ![[NSFileManager defaultManager] fileExistsAtPath:item.fullPath];
    NSString *name = item.fullPath.lastPathComponent;
    [self showMessage:missing ? [NSString stringWithFormat:@"“%@” is no longer in this folder. Pull down to refresh the library.", name]
                              : [NSString stringWithFormat:@"“%@” was left where it is, with its ink and notes. "
                                 "Free some storage if the iPad is nearly full, then try again.", name]
                title:title];
    [self reloadFiles];
}

- (void)showMessage:(NSString *)message title:(NSString *)title {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

#pragma mark - Sharing

// Shares the file as stored. Ink and notes live in a sidecar; the reader exports an annotated copy.
- (void)shareOriginalItem:(PDFLibraryItem *)item sourceRect:(CGRect)sourceRect {
    NSString *docs = [AnnotationStore documentsDirectory];
    if (![[PDFVisibleLibraryTargetAttributes(item.fullPath, docs, NULL) fileType] isEqualToString:NSFileTypeRegular]) {
        [self showMessage:@"This PDF could not be read. Pull down to refresh the library and try again."
                    title:@"Could Not Share"];
        return;
    }
    UIActivityViewController *share = [[UIActivityViewController alloc]
        initWithActivityItems:@[ [NSURL fileURLWithPath:item.fullPath] ] applicationActivities:nil];
    UIPopoverPresentationController *pop = share.popoverPresentationController;
    pop.sourceView = _tableView;
    pop.sourceRect = sourceRect;
    [self presentViewController:share animated:YES completion:nil];
}

#pragma mark - Multi-Select Favorites

- (NSString *)browseTitle {
    if (_showingFavorites) return @"Favorites";
    return [self isRootLibrary] ? @"PDF Notes" : [_directoryPath lastPathComponent];
}

- (void)beginSelecting {
    [self setSelecting:YES];
}

- (void)endSelecting {
    [self setSelecting:NO];
}

- (void)setSelecting:(BOOL)selecting {
    if (_selecting == selecting) return;
    [_searchBar resignFirstResponder];
    [_selectedPaths removeAllObjects];
    // Close any open swipe actions before the table changes editing style.
    [_tableView setEditing:NO animated:NO];
    _selecting = selecting;
    // Left on only while selecting: it would otherwise disable the row swipe actions.
    _tableView.allowsMultipleSelectionDuringEditing = selecting;
    [_tableView setEditing:selecting animated:YES];
    if (selecting) {
        UIBarButtonItem *done = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                                                                              target:self
                                                                              action:@selector(endSelecting)];
        self.navigationItem.leftBarButtonItems = @[ done, _selectAllButton ];
        self.navigationItem.rightBarButtonItems = @[ _favoriteSelectedButton, _unfavoriteSelectedButton ];
    } else {
        self.navigationItem.leftBarButtonItems = _browseLeftItems;
        self.navigationItem.rightBarButtonItems = _browseRightItems;
    }
    [self updateSelectionChrome];
}

- (NSUInteger)selectablePDFCount {
    NSUInteger count = 0;
    for (PDFLibraryItem *item in _filteredItems) {
        if (!item.isDirectory) count++;
    }
    return count;
}

- (void)updateSelectionChrome {
    NSUInteger selectable = [self selectablePDFCount];
    _selectButton.enabled = selectable > 0;
    if (!_selecting) {
        self.title = [self browseTitle];
        return;
    }
    NSUInteger selected = _selectedPaths.count, starred = 0;
    for (NSString *path in _selectedPaths) {
        if ([_favoritePaths containsObject:path]) starred++;
    }
    self.title = selected ? [NSString stringWithFormat:@"%lu Selected", (unsigned long)selected] : @"Select PDFs";
    _favoriteSelectedButton.enabled = selected > starred;
    _unfavoriteSelectedButton.enabled = starred > 0;
    _selectAllButton.enabled = selectable > 0;
    _selectAllButton.title = selectable > 0 && selected == selectable ? @"Deselect All" : @"Select All";
}

// A reload drops the table's selection; rows that are no longer listed leave the selection.
- (void)restoreSelection {
    if (_selecting) {
        NSMutableSet *listed = [NSMutableSet set];
        for (NSUInteger row = 0; row < _filteredItems.count; row++) {
            PDFLibraryItem *item = _filteredItems[row];
            if (item.isDirectory || ![_selectedPaths containsObject:item.fullPath]) continue;
            [listed addObject:item.fullPath];
            [_tableView selectRowAtIndexPath:[NSIndexPath indexPathForRow:(NSInteger)row inSection:0]
                                    animated:NO
                              scrollPosition:UITableViewScrollPositionNone];
        }
        [_selectedPaths setSet:listed];
    }
    [self updateSelectionChrome];
}

- (void)selectAllTapped {
    BOOL all = _selectedPaths.count < [self selectablePDFCount];
    [_selectedPaths removeAllObjects];
    for (NSUInteger row = 0; row < _filteredItems.count; row++) {
        PDFLibraryItem *item = _filteredItems[row];
        if (item.isDirectory) continue;
        NSIndexPath *ip = [NSIndexPath indexPathForRow:(NSInteger)row inSection:0];
        if (all) {
            [_selectedPaths addObject:item.fullPath];
            [_tableView selectRowAtIndexPath:ip animated:NO scrollPosition:UITableViewScrollPositionNone];
        } else {
            [_tableView deselectRowAtIndexPath:ip animated:NO];
        }
    }
    [self updateSelectionChrome];
}

- (void)favoriteSelectedTapped {
    [self setSelectedFavorite:YES];
}

- (void)unfavoriteSelectedTapped {
    [self setSelectedFavorite:NO];
}

// Only stars change; the PDFs and their annotations are not touched.
- (void)setSelectedFavorite:(BOOL)favorite {
    NSString *docs = [AnnotationStore documentsDirectory];
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    PDFSetLibraryFavorites(_selectedPaths.allObjects, favorite, docs, defaults);
    _favoritePaths = PDFLibraryFavoritePaths(docs, defaults);
    [self setSelecting:NO];
    [self applyFilter];
    if (_scan) [self reloadFiles];
}

- (void)continueReadingTapped {
    NSString *path = PDFLibraryContinueReadingPath([AnnotationStore documentsDirectory], [NSUserDefaults standardUserDefaults]);
    if (path) {
        [_searchBar resignFirstResponder];
        [self openFileAtPath:path];
    } else {
        _continueReadingButton.enabled = NO;
    }
}

- (void)relocateLibraryPreferencesFromPath:(NSString *)from toPath:(NSString *)to isDirectory:(BOOL)isDirectory {
    NSString *documents = [AnnotationStore documentsDirectory];
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    PDFRelocateLibraryFavorites(from, to, isDirectory, documents, defaults);
    PDFRelocateLibraryContinueReadingPath(from, to, isDirectory, documents, defaults);
    PDFRelocateLibraryRecents(from, to, isDirectory, documents, defaults);
    [self updateContinueReadingButton];
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    // Only PDFs can be starred, so folders get no selection circle.
    return !_selecting || !_filteredItems[(NSUInteger)indexPath.row].isDirectory;
}

- (void)toggleFavoriteItem:(PDFLibraryItem *)item {
    NSString *docs = [AnnotationStore documentsDirectory];
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    BOOL favorite = ![_favoritePaths containsObject:item.fullPath];
    PDFSetLibraryFavorite(item.fullPath, favorite, docs, defaults);
    _favoritePaths = PDFLibraryFavoritePaths(docs, defaults);
    [self applyFilter];
    if (_scan) [self reloadFiles];
}

- (NSArray<UITableViewRowAction *> *)tableView:(UITableView *)tableView editActionsForRowAtIndexPath:(NSIndexPath *)indexPath {
    PDFLibraryItem *item = _filteredItems[(NSUInteger)indexPath.row];
    __weak typeof(self) weakSelf = self;

    UITableViewRowAction *del = [UITableViewRowAction rowActionWithStyle:UITableViewRowActionStyleDestructive
                                                                   title:@"Delete"
                                                                 handler:^(UITableViewRowAction *action, NSIndexPath *ip) {
        [weakSelf confirmDeleteItem:item];
    }];

    UITableViewRowAction *ren = [UITableViewRowAction rowActionWithStyle:UITableViewRowActionStyleNormal
                                                                   title:@"Rename"
                                                                 handler:^(UITableViewRowAction *action, NSIndexPath *ip) {
        [tableView setEditing:NO animated:YES];
        [weakSelf promptRenameItem:item];
    }];
    ren.backgroundColor = PDFColor(PDFColorAccent);

    if (!item.isDirectory) {
        UITableViewRowAction *mov = [UITableViewRowAction rowActionWithStyle:UITableViewRowActionStyleNormal
                                                                       title:@"Move"
                                                                     handler:^(UITableViewRowAction *action, NSIndexPath *ip) {
            [tableView setEditing:NO animated:YES];
            [weakSelf promptMoveItem:item sourceRect:[tableView rectForRowAtIndexPath:ip]];
        }];
        mov.backgroundColor = [UIColor colorWithRed:0.52f green:0.54f blue:0.60f alpha:1.0f];
        NSString *title = [_favoritePaths containsObject:item.fullPath] ? @"Unfavorite" : @"Favorite";
        UITableViewRowAction *fav = [UITableViewRowAction rowActionWithStyle:UITableViewRowActionStyleNormal
                                                                       title:title
                                                                     handler:^(UITableViewRowAction *action, NSIndexPath *ip) {
            [tableView setEditing:NO animated:NO];
            [weakSelf toggleFavoriteItem:item];
        }];
        fav.backgroundColor = [UIColor colorWithRed:0.63f green:0.40f blue:0.05f alpha:1.0f];
        return @[ del, mov, ren, fav ];
    }
    return @[ del, ren ];
}

- (void)handleRowLongPress:(UILongPressGestureRecognizer *)gr {
    if (gr.state != UIGestureRecognizerStateBegan || _selecting) return;
    CGPoint pt = [gr locationInView:_tableView];
    NSIndexPath *ip = [_tableView indexPathForRowAtPoint:pt];
    if (!ip) return;

    PDFLibraryItem *item = _filteredItems[(NSUInteger)ip.row];
    CGRect rowRect = [_tableView rectForRowAtIndexPath:ip];

    UIAlertController *ac = [UIAlertController alertControllerWithTitle:item.name
                                                                message:nil
                                                         preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    [ac addAction:[UIAlertAction actionWithTitle:@"Rename…" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        [weakSelf promptRenameItem:item];
    }]];
    if (!item.isDirectory) {
        NSString *title = [_favoritePaths containsObject:item.fullPath] ? @"Remove from Favorites" : @"Add to Favorites";
        [ac addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            [weakSelf toggleFavoriteItem:item];
        }]];
        [ac addAction:[UIAlertAction actionWithTitle:@"Move to Folder…" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            [weakSelf promptMoveItem:item sourceRect:rowRect];
        }]];
        [ac addAction:[UIAlertAction actionWithTitle:@"Duplicate PDF" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            [weakSelf duplicatePDFItem:item];
        }]];
        [ac addAction:[UIAlertAction actionWithTitle:@"Share Original PDF…" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            [weakSelf shareOriginalItem:item sourceRect:rowRect];
        }]];
    }
    [ac addAction:[UIAlertAction actionWithTitle:@"Delete" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
        [weakSelf confirmDeleteItem:item];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];

    UIPopoverPresentationController *pop = ac.popoverPresentationController;
    if (pop) {
        pop.sourceView = _tableView;
        pop.sourceRect = rowRect;
    }
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)confirmDeleteItem:(PDFLibraryItem *)item {
    NSString *msg = item.isDirectory
        ? @"This folder, all PDFs inside it, and their annotations will be permanently deleted."
        : @"This PDF and its annotations will be permanently deleted.";
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"Delete \"%@\"?", item.name]
                                                                message:msg
                                                         preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [ac addAction:[UIAlertAction actionWithTitle:@"Delete" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        __strong typeof(self) sSelf = weakSelf;
        if (!sSelf) return;
        NSError *error = nil;
        if (![AnnotationStore deleteLibraryItemAtPath:item.fullPath isDirectory:item.isDirectory error:&error]) {
            UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Could Not Delete Item"
                                                                           message:error.localizedDescription
                                                                    preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
            [sSelf presentViewController:alert animated:YES completion:nil];
            return;
        }
        [sSelf->_coverCache removeObjectForKey:item.fullPath];
        [sSelf->_pageCountCache removeObjectForKey:item.fullPath];
        if (![[NSFileManager defaultManager] fileExistsAtPath:item.fullPath]) {
            [sSelf relocateLibraryPreferencesFromPath:item.fullPath toPath:nil isDirectory:item.isDirectory];
        }
        [sSelf reloadFiles];
    }]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)promptRenameItem:(PDFLibraryItem *)item {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Rename"
                                                                message:@"Annotations & bookmarks will stay attached automatically."
                                                         preferredStyle:UIAlertControllerStyleAlert];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.text = item.name;
        tf.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];
    [ac addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [ac addAction:[UIAlertAction actionWithTitle:@"Rename" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        __strong typeof(self) sSelf = weakSelf;
        if (!sSelf) return;
        NSString *clean = [sSelf sanitizeFilename:ac.textFields.firstObject.text];
        if (clean.length == 0) return;

        NSString *parent = [item.fullPath stringByDeletingLastPathComponent];
        NSString *newFilename = item.isDirectory
            ? clean
            : ([[clean.pathExtension lowercaseString] isEqualToString:@"pdf"] ? clean : [clean stringByAppendingPathExtension:@"pdf"]);
        if (PDFLibraryRenameNameIsReserved(newFilename, [sSelf isRootLibrary], item.relativeFolder)) {
            [sSelf showReservedNameAlert];
            return;
        }
        NSString *newPath = [parent stringByAppendingPathComponent:newFilename];
        if ([newPath isEqualToString:item.fullPath]) return;

        if ([[NSFileManager defaultManager] fileExistsAtPath:newPath]) {
            UIAlertController *exists = [UIAlertController alertControllerWithTitle:@"Name Already Exists"
                                                                            message:@"Please choose a different name."
                                                                     preferredStyle:UIAlertControllerStyleAlert];
            [exists addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
            [sSelf presentViewController:exists animated:YES completion:nil];
            return;
        }

        if ([AnnotationStore moveLibraryItemFromPath:item.fullPath toPath:newPath isDirectory:item.isDirectory]) {
            [sSelf relocateLibraryPreferencesFromPath:item.fullPath toPath:newPath isDirectory:item.isDirectory];
            [sSelf reloadFiles];
        } else {
            [sSelf showMoveFailureForItem:item title:@"Could Not Rename"];
        }
    }]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)collectFoldersUnder:(NSString *)dir relative:(NSString *)rel into:(NSMutableArray<NSDictionary *> *)outFolders {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray<NSString *> *names = [fm contentsOfDirectoryAtPath:dir error:NULL];
    NSString *docs = [AnnotationStore documentsDirectory];
    BOOL atRoot = [[dir stringByResolvingSymlinksInPath] isEqualToString:docs];

    for (NSString *n in names) {
        if ([n hasPrefix:@"."]) continue;
        if (atRoot && ([n isEqualToString:@"Inbox"] || [n isEqualToString:@"Annotations"])) continue;
        NSString *full = [dir stringByAppendingPathComponent:n];
        NSDictionary *attrs = [fm attributesOfItemAtPath:full error:NULL];
        BOOL link = [[attrs fileType] isEqualToString:NSFileTypeSymbolicLink];
        if (link) attrs = PDFVisibleLibraryTargetAttributes(full, docs, NULL);
        if ([[attrs fileType] isEqualToString:NSFileTypeDirectory]) {
            NSString *disp = rel.length > 0 ? [rel stringByAppendingPathComponent:n] : n;
            [outFolders addObject:@{ @"title": disp, @"path": full }];
            if (!link) [self collectFoldersUnder:full relative:disp into:outFolders];
        }
    }
}

- (void)promptMoveItem:(PDFLibraryItem *)item sourceRect:(CGRect)sourceRect {
    NSString *docs = [AnnotationStore documentsDirectory];
    NSMutableArray<NSDictionary *> *destinations = [NSMutableArray array];
    NSString *curParent = [[item.fullPath stringByDeletingLastPathComponent] stringByResolvingSymlinksInPath];

    if (![curParent isEqualToString:docs]) {
        [destinations addObject:@{ @"title": @"Library Root (Documents)", @"path": docs }];
    }
    [self collectFoldersUnder:docs relative:@"" into:destinations];

    NSMutableArray<NSDictionary *> *validDests = [NSMutableArray array];
    for (NSDictionary *d in destinations) {
        NSString *p = [d[@"path"] stringByResolvingSymlinksInPath];
        if (![p isEqualToString:curParent]) {
            [validDests addObject:d];
        }
    }

    if (validDests.count == 0) {
        UIAlertController *info = [UIAlertController alertControllerWithTitle:@"No Other Folders"
                                                                      message:@"Create a folder first using the + button at the top right."
                                                               preferredStyle:UIAlertControllerStyleAlert];
        [info addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:info animated:YES completion:nil];
        return;
    }

    UIAlertController *ac = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"Move \"%@\"", item.name]
                                                                message:@"Choose destination folder:"
                                                         preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    for (NSDictionary *dest in validDests) {
        [ac addAction:[UIAlertAction actionWithTitle:dest[@"title"] style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            __strong typeof(self) sSelf = weakSelf;
            if (!sSelf) return;
            NSString *targetDir = dest[@"path"];
            NSString *newPath = PDFUniqueDestination(targetDir, [item.fullPath lastPathComponent]);
            if ([AnnotationStore moveLibraryItemFromPath:item.fullPath toPath:newPath isDirectory:NO]) {
                [sSelf relocateLibraryPreferencesFromPath:item.fullPath toPath:newPath isDirectory:NO];
                [sSelf reloadFiles];
            } else {
                [sSelf showMoveFailureForItem:item title:@"Could Not Move"];
            }
        }]];
    }
    [ac addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];

    UIPopoverPresentationController *pop = ac.popoverPresentationController;
    if (pop) {
        pop.sourceView = _tableView;
        pop.sourceRect = sourceRect;
    }
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)duplicatePDFItem:(PDFLibraryItem *)item {
    if (_duplicatingPDF) return;
    _duplicatingPDF = YES;
    NSString *path = item.fullPath;
    NSString *copyName = [NSString stringWithFormat:@"%@-Copy.pdf", item.name];
    NSString *documents = [AnnotationStore documentsDirectory];
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        NSError *error = nil;
        BOOL copied = PDFDuplicateDocument(path, copyName, documents, &error);
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(self) owner = weakSelf;
            if (!owner) return;
            owner->_duplicatingPDF = NO;
            if (copied) {
                [owner reloadFiles];
            } else if (owner->_visible && !owner.presentedViewController) {
                UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Could Not Duplicate PDF"
                    message:error.localizedDescription preferredStyle:UIAlertControllerStyleAlert];
                [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
                [owner presentViewController:alert animated:YES completion:nil];
            }
        });
    });
}

@end
