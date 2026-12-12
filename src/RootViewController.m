#import "RootViewController.h"
#import "LibraryViewController.h"
#import "LibraryFavorites.h"
#import "Models.h"
#import "PDFIcons.h"
#import "PDFTheme.h"

typedef NS_ENUM(NSInteger, PDFSidebarRow) {
    PDFSidebarRowLibrary,
    PDFSidebarRowFavorites,
    PDFSidebarRowContinue,
    PDFSidebarRowRecent,
    PDFSidebarRowCount
};

static const CGFloat kSidebarMinScreenWidth = 700.0f;
static const CGFloat kSidebarFooterHeight = 84.0f;
static const CGFloat kSidebarHeaderHeight = 52.0f;

@interface PDFRootViewController () <UITableViewDataSource, UITableViewDelegate, UINavigationControllerDelegate>
@end

@implementation PDFRootViewController {
    UINavigationController *_nav;
    LibraryViewController *_library;
    UIView *_sidebar;
    UIView *_sidebarEdge;
    UILabel *_titleLabel;
    UITableView *_table;
    UILabel *_themeLabel;
    UISegmentedControl *_themeControl;
    NSArray<NSString *> *_folders;
    BOOL _libraryOnTop;
    BOOL _sidebarShown;
}

- (instancetype)initWithNavigationController:(UINavigationController *)nav library:(LibraryViewController *)library {
    self = [super init];
    if (self) {
        _nav = nav;
        _library = library;
        _folders = @[];
        _libraryOnTop = YES;
        nav.delegate = self;
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (UIViewController *)childViewControllerForStatusBarStyle { return _nav; }
- (UIViewController *)childViewControllerForStatusBarHidden { return _nav; }

- (void)viewDidLoad {
    [super viewDidLoad];

    [self addChildViewController:_nav];
    _nav.view.frame = self.view.bounds;
    [self.view addSubview:_nav.view];
    [_nav didMoveToParentViewController:self];

    _sidebar = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, PDFSidebarWidth, self.view.bounds.size.height)];
    [self.view addSubview:_sidebar];

    _sidebarEdge = [[UIView alloc] initWithFrame:CGRectZero];
    [_sidebar addSubview:_sidebarEdge];

    _titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    _titleLabel.text = @"PDF Notes";
    _titleLabel.font = [UIFont boldSystemFontOfSize:20.0f];
    _titleLabel.accessibilityTraits = UIAccessibilityTraitHeader;
    [_sidebar addSubview:_titleLabel];

    _table = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _table.dataSource = self;
    _table.delegate = self;
    _table.separatorStyle = UITableViewCellSeparatorStyleNone;
    _table.rowHeight = PDFMinTouchTarget;
    _table.backgroundColor = [UIColor clearColor];
    _table.tableFooterView = [[UIView alloc] initWithFrame:CGRectZero];
    [_sidebar addSubview:_table];

    _themeLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    _themeLabel.text = @"THEME";
    _themeLabel.font = [UIFont boldSystemFontOfSize:11.0f];
    [_sidebar addSubview:_themeLabel];

    _themeControl = [[UISegmentedControl alloc] initWithItems:@[ @"Paper", @"Midnight" ]];
    _themeControl.selectedSegmentIndex = PDFCurrentAppTheme();
    _themeControl.accessibilityLabel = @"App theme";
    [_themeControl addTarget:self action:@selector(themeControlChanged) forControlEvents:UIControlEventValueChanged];
    [_sidebar addSubview:_themeControl];

    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:self selector:@selector(themeChanged) name:PDFAppThemeDidChangeNotification object:nil];
    [center addObserver:self selector:@selector(libraryChanged) name:PDFLibraryDidChangeNotification object:nil];
    [self applyTheme];
    [self reloadFolders];
}

- (void)viewWillLayoutSubviews {
    [super viewWillLayoutSubviews];
    [self layoutPanes];
}

- (void)layoutPanes {
    CGSize size = self.view.bounds.size;
    BOOL roomy = size.width >= kSidebarMinScreenWidth;
    _sidebarShown = roomy && _libraryOnTop;
    CGFloat navX = _sidebarShown ? PDFSidebarWidth : 0.0f;
    _sidebar.hidden = !roomy;
    _sidebar.frame = CGRectMake(_sidebarShown ? 0.0f : -PDFSidebarWidth, 0.0f, PDFSidebarWidth, size.height);
    _nav.view.frame = CGRectMake(navX, 0.0f, size.width - navX, size.height);
    // Without the sidebar the library keeps its own buttons for the same destinations.
    for (UIViewController *vc in _nav.viewControllers) {
        if ([vc isKindOfClass:[LibraryViewController class]]) ((LibraryViewController *)vc).sidebarProvidesNavigation = roomy;
    }

    CGFloat top = self.topLayoutGuide.length;
    _sidebarEdge.frame = CGRectMake(PDFSidebarWidth - 1.0f, 0.0f, 1.0f, size.height);
    _titleLabel.frame = CGRectMake(PDFSpace2, top, PDFSidebarWidth - PDFSpace2 * 2.0f, kSidebarHeaderHeight);
    CGFloat tableTop = top + kSidebarHeaderHeight;
    _table.frame = CGRectMake(0.0f, tableTop, PDFSidebarWidth - 1.0f, MAX(0.0f, size.height - tableTop - kSidebarFooterHeight));
    CGFloat footerY = size.height - kSidebarFooterHeight;
    _themeLabel.frame = CGRectMake(PDFSpace2, footerY + PDFSpace1, PDFSidebarWidth - PDFSpace2 * 2.0f, 16.0f);
    _themeControl.frame = CGRectMake(PDFSpace2, footerY + 32.0f, PDFSidebarWidth - PDFSpace2 * 2.0f, 32.0f);
}

#pragma mark - Theme

- (void)applyTheme {
    self.view.backgroundColor = PDFColor(PDFColorBackground);
    self.view.window.tintColor = PDFColor(PDFColorAccent);
    _sidebar.backgroundColor = PDFColor(PDFColorSurface);
    _sidebarEdge.backgroundColor = PDFColor(PDFColorSeparator);
    _titleLabel.textColor = PDFColor(PDFColorTextPrimary);
    _themeLabel.textColor = PDFColor(PDFColorTextSecondary);
    _themeControl.tintColor = PDFColor(PDFColorAccent);
    _themeControl.selectedSegmentIndex = PDFCurrentAppTheme();
    _table.indicatorStyle = PDFAppThemeIsDark() ? UIScrollViewIndicatorStyleWhite : UIScrollViewIndicatorStyleDefault;
    PDFStyleNavigationBar(_nav.navigationBar);
    [_table reloadData];
    [self setNeedsStatusBarAppearanceUpdate];
}

- (void)themeChanged {
    [self applyTheme];
}

- (void)themeControlChanged {
    PDFApplyAppTheme((PDFAppTheme)_themeControl.selectedSegmentIndex);
}

#pragma mark - Navigation stack

- (void)showController:(UIViewController *)viewController animated:(BOOL)animated {
    BOOL library = [viewController isKindOfClass:[LibraryViewController class]];
    if (library) ((LibraryViewController *)viewController).sidebarProvidesNavigation = !_sidebar.hidden;
    if (library != _libraryOnTop) {
        _libraryOnTop = library;
        if (animated) {
            [UIView animateWithDuration:0.25 animations:^{ [self layoutPanes]; }];
        } else {
            [self layoutPanes];
        }
    }
    [_table reloadData];
}

- (void)navigationController:(UINavigationController *)navigationController
      willShowViewController:(UIViewController *)viewController
                    animated:(BOOL)animated {
    [self showController:viewController animated:animated];
}

// A cancelled back swipe ends on the screen it started from.
- (void)navigationController:(UINavigationController *)navigationController
       didShowViewController:(UIViewController *)viewController
                    animated:(BOOL)animated {
    [self showController:viewController animated:NO];
}

- (LibraryViewController *)topLibrary {
    UIViewController *top = _nav.topViewController;
    return [top isKindOfClass:[LibraryViewController class]] ? (LibraryViewController *)top : nil;
}

#pragma mark - Folders

- (void)libraryChanged {
    [self reloadFolders];
}

- (void)reloadFolders {
    NSString *docs = [AnnotationStore documentsDirectory];
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    NSFileManager *fm = [NSFileManager defaultManager];
    for (NSString *name in [fm contentsOfDirectoryAtPath:docs error:NULL]) {
        if ([name hasPrefix:@"."] || [name isEqualToString:@"Inbox"] || [name isEqualToString:@"Annotations"]) continue;
        NSDictionary *attrs = [fm attributesOfItemAtPath:[docs stringByAppendingPathComponent:name] error:NULL];
        if ([[attrs fileType] isEqualToString:NSFileTypeDirectory]) [names addObject:name];
    }
    [names sortUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
    _folders = names;
    [_table reloadData];
}

// The top-level folder the visible library screen is inside, if any.
- (NSString *)currentTopFolder {
    LibraryViewController *top = [self topLibrary];
    if (!top) return nil;
    NSString *docs = [[AnnotationStore documentsDirectory] stringByStandardizingPath];
    NSString *dir = [top.directoryPath stringByStandardizingPath];
    if (![dir hasPrefix:[docs stringByAppendingString:@"/"]]) return nil;
    NSString *relative = [dir substringFromIndex:docs.length + 1];
    return relative.pathComponents.firstObject;
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 2;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? PDFSidebarRowCount : (NSInteger)_folders.count;
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section {
    return section == 1 && _folders.count ? 36.0f : CGFLOAT_MIN;
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    if (section != 1 || _folders.count == 0) return nil;
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, PDFSidebarWidth, 36.0f)];
    header.backgroundColor = PDFColor(PDFColorSurface);
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(PDFSpace2, 14.0f, PDFSidebarWidth - PDFSpace2 * 2.0f, 16.0f)];
    label.text = @"FOLDERS";
    label.font = [UIFont boldSystemFontOfSize:11.0f];
    label.textColor = PDFColor(PDFColorTextSecondary);
    label.accessibilityTraits = UIAccessibilityTraitHeader;
    [header addSubview:label];
    return header;
}

- (BOOL)rowIsCurrent:(NSIndexPath *)indexPath {
    LibraryViewController *top = [self topLibrary];
    if (!top) return NO;
    NSString *folder = [self currentTopFolder];
    if (indexPath.section == 1) return [folder isEqualToString:_folders[(NSUInteger)indexPath.row]];
    if (folder) return NO;
    if (indexPath.row == PDFSidebarRowFavorites) return top.showingFavorites;
    return indexPath.row == PDFSidebarRowLibrary && !top.showingFavorites;
}

- (BOOL)rowIsEnabled:(NSIndexPath *)indexPath {
    if (indexPath.section != 0) return YES;
    NSString *docs = [AnnotationStore documentsDirectory];
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    if (indexPath.row == PDFSidebarRowContinue) return PDFLibraryContinueReadingPath(docs, defaults) != nil;
    if (indexPath.row == PDFSidebarRowRecent) return PDFLibraryHasStoredRecents(docs, defaults);
    return YES;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"SidebarCell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"SidebarCell"];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        UIView *pill = [[UIView alloc] initWithFrame:CGRectZero];
        pill.layer.cornerRadius = PDFRadiusControl;
        cell.backgroundView = [[UIView alloc] initWithFrame:CGRectZero];
        pill.frame = CGRectInset(cell.backgroundView.bounds, PDFSpace1, 2.0f);
        pill.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        pill.tag = 1;
        [cell.backgroundView addSubview:pill];
    }
    NSString *title = nil;
    UIImage *icon = nil;
    if (indexPath.section == 1) {
        title = _folders[(NSUInteger)indexPath.row];
        icon = PDFIconFolder();
    } else {
        switch ((PDFSidebarRow)indexPath.row) {
            case PDFSidebarRowLibrary:   title = @"Library";          icon = PDFIconRead(); break;
            case PDFSidebarRowFavorites: title = @"Favorites";        icon = PDFIconStar(); break;
            case PDFSidebarRowContinue:  title = @"Continue Reading"; icon = PDFIconBookmark(YES); break;
            case PDFSidebarRowRecent:    title = @"Recent";           icon = PDFIconClock(); break;
            case PDFSidebarRowCount: break;
        }
    }
    BOOL current = [self rowIsCurrent:indexPath];
    BOOL enabled = [self rowIsEnabled:indexPath];
    UIColor *content = current ? PDFColor(PDFColorAccent) : PDFColor(enabled ? PDFColorTextPrimary : PDFColorTextSecondary);
    cell.backgroundColor = [UIColor clearColor];
    [cell.backgroundView viewWithTag:1].backgroundColor = current ? PDFColor(PDFColorAccentFill) : [UIColor clearColor];
    cell.textLabel.text = title;
    cell.textLabel.font = current ? [UIFont boldSystemFontOfSize:15.0f] : [UIFont systemFontOfSize:15.0f];
    cell.textLabel.textColor = content;
    cell.textLabel.alpha = enabled ? 1.0f : 0.6f;
    cell.imageView.image = icon;
    cell.imageView.tintColor = current ? PDFColor(PDFColorAccent) : PDFColor(PDFColorTextSecondary);
    cell.imageView.alpha = enabled ? 1.0f : 0.5f;
    cell.accessibilityTraits = UIAccessibilityTraitButton | (current ? UIAccessibilityTraitSelected : 0) |
                               (enabled ? 0 : UIAccessibilityTraitNotEnabled);
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    if (![self rowIsEnabled:indexPath]) {
        [tableView reloadData];
        return;
    }
    if (indexPath.section == 1) {
        NSString *path = [[AnnotationStore documentsDirectory] stringByAppendingPathComponent:_folders[(NSUInteger)indexPath.row]];
        [_nav popToRootViewControllerAnimated:NO];
        [_library setShowingFavorites:NO];
        [_nav pushViewController:[[LibraryViewController alloc] initWithDirectory:path] animated:NO];
    } else {
        switch ((PDFSidebarRow)indexPath.row) {
            case PDFSidebarRowLibrary:
            case PDFSidebarRowFavorites:
                [_nav popToRootViewControllerAnimated:NO];
                [_library setShowingFavorites:indexPath.row == PDFSidebarRowFavorites];
                break;
            case PDFSidebarRowContinue:
                [([self topLibrary] ?: _library) continueReadingTapped];
                break;
            case PDFSidebarRowRecent:
                [([self topLibrary] ?: _library) showRecentFromView:tableView rect:[tableView rectForRowAtIndexPath:indexPath]];
                break;
            case PDFSidebarRowCount:
                break;
        }
    }
    [tableView reloadData];
}

@end
