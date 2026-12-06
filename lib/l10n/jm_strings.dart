import 'dart:ui' show Locale;

/// 应用自己的文案表。
///
/// 为什么不用 `flutter gen-l10n`：这个 App 只有四种语言、一百来条文案，
/// 生成器会多出一整套 ARB + 代码生成步骤，热重载时还要重跑；直接用手写的
/// 常量表更省事，也方便把「一条文案四种语言」摆在一起对照。
///
/// 用法：`context.l10n.tabSettings`（见 `lib/l10n/l10n.dart`）。
/// 缺 key 时依次回落「当前语言 → 简体中文 → key 本身」，所以新增文案只补
/// 需要的语言也不会在运行时崩。
class JmStrings {
  const JmStrings(this.locale, this._values);

  final Locale locale;
  final Map<String, String> _values;

  /// 当前界面语言。数据层（网关错误、格式化工具）没有 `BuildContext`，
  /// 用 `JmStrings.current.xxx` 取文案；由 `JmLocalizations` 的 delegate 在
  /// 每次加载语言时写这里。
  static JmStrings _current = zhHans;
  static JmStrings get current => _current;
  static void setCurrent(JmStrings value) => _current = value;

  static const JmStrings zhHans = JmStrings(Locale('zh', 'CN'), _zhHans);
  static const JmStrings zhHant = JmStrings(Locale('zh', 'TW'), _zhHant);
  static const JmStrings en = JmStrings(Locale('en'), _en);
  static const JmStrings ja = JmStrings(Locale('ja'), _ja);

  /// 按系统 / 设置的 [locale] 选一张表。
  ///
  /// 中文按脚本 / 地区分简繁：`Hant` 或 TW/HK/MO 走繁体，其余走简体；
  /// 认不出来的语言一律回落简体中文（原来是唯一的界面语言）。
  static JmStrings forLocale(Locale? locale) {
    if (locale == null) return zhHans;
    switch (locale.languageCode) {
      case 'en':
        return en;
      case 'ja':
        return ja;
      case 'zh':
        final script = locale.scriptCode;
        if (script == 'Hant') return zhHant;
        if (script == 'Hans') return zhHans;
        const traditional = <String>{'TW', 'HK', 'MO'};
        return traditional.contains(locale.countryCode) ? zhHant : zhHans;
      default:
        return zhHans;
    }
  }

  String _v(String key) => _values[key] ?? _zhHans[key] ?? key;

  // ------------------------------------------------------------ 通用

  String get retry => _v('retry');
  String get loading => _v('loading');
  String get cancel => _v('cancel');
  String get add => _v('add');
  String get confirm => _v('confirm');
  String get close => _v('close');
  String get back => _v('back');
  String get search => _v('search');
  String get refresh => _v('refresh');
  String get more => _v('more');
  String get clear => _v('clear');
  String get followSystem => _v('followSystem');

  // ------------------------------------------------------------ 导航

  String get tabDiscover => _v('tabDiscover');
  String get tabLibrary => _v('tabLibrary');
  String get tabOffline => _v('tabOffline');
  String get tabAccount => _v('tabAccount');
  String get tabLogin => _v('tabLogin');
  String get tabSettings => _v('tabSettings');

  // ------------------------------------------------------------ 设置

  String get settingsAppearance => _v('settingsAppearance');
  String get settingsTheme => _v('settingsTheme');
  String get themeLight => _v('themeLight');
  String get themeDark => _v('themeDark');
  String get settingsLowPerf => _v('settingsLowPerf');
  String get settingsLowPerfSubtitle => _v('settingsLowPerfSubtitle');
  String get lowPerfOn => _v('lowPerfOn');
  String get settingsLines => _v('settingsLines');
  String get settingsCurrentLine => _v('settingsCurrentLine');
  String get settingsNotConnected => _v('settingsNotConnected');
  String get settingsDownload => _v('settingsDownload');
  String get settingsShowInGallery => _v('settingsShowInGallery');
  String get settingsShowInGallerySubtitle =>
      _v('settingsShowInGallerySubtitle');
  String get galleryOn => _v('galleryOn');
  String get galleryOff => _v('galleryOff');
  String get settingsCache => _v('settingsCache');
  String get settingsPageCache => _v('settingsPageCache');
  String get cacheCounting => _v('cacheCounting');
  String get cacheEmpty => _v('cacheEmpty');
  String get settingsCacheNote => _v('settingsCacheNote');
  String get settingsClearCache => _v('settingsClearCache');
  String get settingsClearCacheBody => _v('settingsClearCacheBody');
  String get settingsCacheCleared => _v('settingsCacheCleared');
  String get settingsAbout => _v('settingsAbout');
  String get settingsVersion => _v('settingsVersion');
  String get settingsImageCdn => _v('settingsImageCdn');
  String get settingsRenderEngine => _v('settingsRenderEngine');
  String get settingsRenderEngineValue => _v('settingsRenderEngineValue');
  String get settingsDisclaimerTitle => _v('settingsDisclaimerTitle');
  String get settingsDisclaimerBody => _v('settingsDisclaimerBody');
  String get settingsLanguage => _v('settingsLanguage');

  // 内容屏蔽
  String get settingsBlock => _v('settingsBlock');
  String get settingsBlockSubtitle => _v('settingsBlockSubtitle');
  String get blockTags => _v('blockTags');
  String get blockAuthors => _v('blockAuthors');
  String get blockTagHint => _v('blockTagHint');
  String get blockAuthorHint => _v('blockAuthorHint');
  String get blockAddTag => _v('blockAddTag');
  String get blockAddAuthor => _v('blockAddAuthor');
  String get blockEmptyTags => _v('blockEmptyTags');
  String get blockEmptyAuthors => _v('blockEmptyAuthors');
  String get blockCommentWords => _v('blockCommentWords');
  String get blockCommentWordHint => _v('blockCommentWordHint');
  String get blockAddCommentWord => _v('blockAddCommentWord');
  String get blockEmptyCommentWords => _v('blockEmptyCommentWords');
  String get blockLongPressHint => _v('blockLongPressHint');
  String get blockConfirmTagTitle => _v('blockConfirmTagTitle');
  String blockConfirmTagBody(String tag) =>
      _v('blockConfirmTagBody').replaceAll('{tag}', tag);
  String commentBlockedNotice(int count) =>
      _v('commentBlockedNotice').replaceAll('{count}', '$count');
  String get blockActionTag => _v('blockActionTag');
  String get blockActionAuthor => _v('blockActionAuthor');
  String get blockAdded => _v('blockAdded');
  String get blockRemoved => _v('blockRemoved');
  String get blockContentHidden => _v('blockContentHidden');
  String get blockContentHiddenBody => _v('blockContentHiddenBody');
  String get blockDirectAskTitle => _v('blockDirectAskTitle');
  String blockDirectAskBody(String name, String matched) =>
      _v('blockDirectAskBody')
          .replaceAll('{name}', name)
          .replaceAll('{matched}', matched);
  String get blockDirectContinue => _v('blockDirectContinue');

  // ------------------------------------------------------------ 本地收藏分组

  String get folderAll => _v('folderAll');
  String get folderUngrouped => _v('folderUngrouped');
  String get folderManage => _v('folderManage');
  String get folderNew => _v('folderNew');
  String get folderNameHint => _v('folderNameHint');
  String get folderRename => _v('folderRename');
  String get folderDelete => _v('folderDelete');
  String get folderDeleteConfirm => _v('folderDeleteConfirm');
  String get folderMoveTo => _v('folderMoveTo');
  String get folderRemoveFrom => _v('folderRemoveFrom');
  String get folderEmpty => _v('folderEmpty');
  String get folderNoneYet => _v('folderNoneYet');
  String get folderCreated => _v('folderCreated');
  String get folderDeleted => _v('folderDeleted');
  String get folderRenamed => _v('folderRenamed');
  String get favoriteSync => _v('favoriteSync');
  String get favoriteSyncing => _v('favoriteSyncing');
  String get favoriteSyncNone => _v('favoriteSyncNone');
  String favoriteSyncDone(String count) =>
      _v('favoriteSyncDone').replaceAll('{count}', count);
  String favoriteSyncFailed(String error) =>
      _v('favoriteSyncFailed').replaceAll('{error}', error);
  String get searchInList => _v('searchInList');
  String get historyCleared => _v('historyCleared');

  // ------------------------------------------------------------ 应用更新

  String get settingsCheckUpdate => _v('settingsCheckUpdate');
  String get settingsUpdateDesktop => _v('settingsUpdateDesktop');
  String get updateOpenRelease => _v('updateOpenRelease');
  String get settingsDownloadDir => _v('settingsDownloadDir');
  String get settingsDownloadDirFailed => _v('settingsDownloadDirFailed');
  String get downloadDirCustom => _v('downloadDirCustom');
  String get openFolder => _v('openFolder');
  String get changeDir => _v('changeDir');
  String get pickFolder => _v('pickFolder');
  String get useDefaultDir => _v('useDefaultDir');
  String get downloadDirChanged => _v('downloadDirChanged');
  String get downloadDirChangeFailed => _v('downloadDirChangeFailed');
  String get downloadDirCopied => _v('downloadDirCopied');
  String get downloadDirOpenFailed => _v('downloadDirOpenFailed');
  String settingsCurrentVersion(String version) =>
      _v('settingsCurrentVersion').replaceAll('{version}', version);
  String get settingsGitHub => _v('settingsGitHub');
  String get updateNone => _v('updateNone');
  String updateFoundTitle(String version) =>
      _v('updateFoundTitle').replaceAll('{version}', version);
  String get updateDownload => _v('updateDownload');
  String get updateLater => _v('updateLater');
  String get updateDownloadStarted => _v('updateDownloadStarted');
  String updateDownloadFailed(String error) =>
      _v('updateDownloadFailed').replaceAll('{error}', error);
  String updateCheckFailed(String error) =>
      _v('updateCheckFailed').replaceAll('{error}', error);
  String get updateChecking => _v('updateChecking');
  String get updateInstalling => _v('updateInstalling');
  String get updateInstallBlocked => _v('updateInstallBlocked');
  String get blockClearAll => _v('blockClearAll');
  String get blockClearConfirm => _v('blockClearConfirm');
  String blockAddedName(String name) =>
      _v('blockAddedName').replaceAll('{name}', name);

  String cacheStats(String disk, String memory) =>
      _v('cacheStats')
          .replaceAll('{disk}', disk)
          .replaceAll('{memory}', memory);

  String switchedHost(String host) =>
      _v('settingsSwitchedHost').replaceAll('{host}', host);

  // ------------------------------------------------------------ 首页

  String get homeLatest => _v('homeLatest');
  String get homeWeekly => _v('homeWeekly');
  String get homeConnecting => _v('homeConnecting');

  // ------------------------------------------------------------ 详情页

  String get detailWatch => _v('detailWatch');
  String get detailFavorite => _v('detailFavorite');
  String get detailFavorited => _v('detailFavorited');
  String get detailTrack => _v('detailTrack');
  String get detailTracked => _v('detailTracked');

  String detailPages(int count) =>
      _v('detailPages').replaceAll('{count}', '$count');

  // ------------------------------------------------------------ 阅读器

  String pageLabel(int page) => _v('readerPage').replaceAll('{page}', '$page');
  String get readerPageJumpHint => _v('readerPageJumpHint');
  String get readerPageInputHint => _v('readerPageInputHint');

  // ------------------------------------------------------------ 离线 / 状态

  String get offlineEmptyTitle => _v('offlineEmptyTitle');
  String get offlineEmptyBody => _v('offlineEmptyBody');
  String get loadAlbum => _v('loadAlbum');
  String get emptyHere => _v('emptyHere');

  // ------------------------------------------------------------ 通用 / 列表

  String get emptyNoContent => _v('emptyNoContent');
  String get endOfList => _v('endOfList');
  String get loadFailedRetry => _v('loadFailedRetry');
  String get errorHint => _v('errorHint');
  String get scrollToTop => _v('scrollToTop');
  String get switchToGrid => _v('switchToGrid');
  String get switchToList => _v('switchToList');
  String loadFailedRetryErr(String error) =>
      _v('loadFailedRetryErr').replaceAll('{error}', error);

  // ------------------------------------------------------------ 书库

  String get libraryCategories => _v('libraryCategories');
  String get libraryRandom => _v('libraryRandom');
  String get libraryLoadingCategories => _v('libraryLoadingCategories');
  String get libraryNoCategories => _v('libraryNoCategories');
  String get libraryNoCategoriesHint => _v('libraryNoCategoriesHint');
  String get libraryRefreshFailed => _v('libraryRefreshFailed');
  String get libraryBrowseAll => _v('libraryBrowseAll');
  String libraryAlbumsCount(String count) =>
      _v('libraryAlbumsCount').replaceAll('{count}', count);

  // ------------------------------------------------------------ 离线

  String offlineDownloading(int count) =>
      _v('offlineDownloading').replaceAll('{count}', '$count');
  String offlineDownloadList(int count) =>
      _v('offlineDownloadList').replaceAll('{count}', '$count');
  String offlineStorage(String path) =>
      _v('offlineStorage').replaceAll('{path}', path);
  String offlineProgress(int done, int total, String method) =>
      _v('offlineProgress')
          .replaceAll('{done}', '$done')
          .replaceAll('{total}', '$total')
          .replaceAll('{method}', method);

  /// 页数单位（离线卡片的小字里用）。
  String get offlinePageUnit => _v('offlinePageUnit');
  String get offlineDownloadingNow => _v('offlineDownloadingNow');
  String get offlineQueued => _v('offlineQueued');
  String get offlineDone => _v('offlineDone');
  String get offlineCancelled => _v('offlineCancelled');
  String offlineFailed(String error) =>
      _v('offlineFailed').replaceAll('{error}', error);
  String get offlineRead => _v('offlineRead');

  String get offlineReaderMissing => _v('offlineReaderMissing');
  String get offlineReaderLoading => _v('offlineReaderLoading');
  String get offlineReaderNoPages => _v('offlineReaderNoPages');
  String get offlineReaderFailed => _v('offlineReaderFailed');
  String get searchTryOther => _v('searchTryOther');

  String get searchNoResults => _v('searchNoResults');
  String get favoriteFolder => _v('favoriteFolder');
  String get notificationFallback => _v('notificationFallback');
  String get clearSearchText => _v('clearSearchText');
  String offlineReaderTitle(String title) =>
      _v('offlineReaderTitle').replaceAll('{title}', title);
  String get offlineShare => _v('offlineShare');
  String get offlineRemove => _v('offlineRemove');

  // ------------------------------------------------------------ 阅读器

  String get readerLoadingChapter => _v('readerLoadingChapter');
  String get readerNoPages => _v('readerNoPages');
  String get readerEmptyHint => _v('readerEmptyHint');
  String get readerBack => _v('readerBack');
  String readerPageFailed(int page) =>
      _v('readerPageFailed').replaceAll('{page}', '$page');

  // ------------------------------------------------------------ 搜索

  String get searchTitle => _v('searchTitle');
  String get searchHint => _v('searchHint');
  String get searching => _v('searching');
  String get searchHistory => _v('searchHistory');
  String get searchHotTags => _v('searchHotTags');
  String get searchStartTyping => _v('searchStartTyping');
  String get searchPlaceholder => _v('searchPlaceholder');
  String get searchClose => _v('searchClose');
  String get searchNoResultsHint => _v('searchNoResultsHint');
  String searchNoResult(String keyword) =>
      _v('searchNoResult').replaceAll('{keyword}', keyword);
  String searchResultsApprox(int count) =>
      _v('searchResultsApprox').replaceAll('{count}', '$count');

  // ------------------------------------------------------------ 起始页 / 周榜

  String get startPickLine => _v('startPickLine');
  String get startSpeedTesting => _v('startSpeedTesting');
  String get startSpeedDone => _v('startSpeedDone');
  String get startTesting => _v('startTesting');
  String get startRetest => _v('startRetest');
  String get startEntering => _v('startEntering');
  String get startFastest => _v('startFastest');
  String get weekTitle => _v('weekTitle');
  String get weekLoadingIssues => _v('weekLoadingIssues');
  String get weekEmpty => _v('weekEmpty');
  String get weekLoadingList => _v('weekLoadingList');
  String get weekEmptyIssue => _v('weekEmptyIssue');
  String weekIssueNo(String id) => _v('weekIssueNo').replaceAll('{id}', id);

  // ------------------------------------------------------------ 分享 / 评论 / 下载

  String shareTitle(String title) =>
      _v('shareTitle').replaceAll('{title}', title);
  String get shareStartedZip => _v('shareStartedZip');
  String get shareStartedImages => _v('shareStartedImages');
  String get shareFailed => _v('shareFailed');
  String get shareSelectAll => _v('shareSelectAll');
  String get shareClearSelection => _v('shareClearSelection');
  String get shareZipWhole => _v('shareZipWhole');
  String get shareImagesSelected => _v('shareImagesSelected');
  String get shareNoPages => _v('shareNoPages');
  String shareSelection(int total, int selected) =>
      _v('shareSelection')
          .replaceAll('{total}', '$total')
          .replaceAll('{selected}', '$selected');
  String shareZipSelected(int count) =>
      _v('shareZipSelected').replaceAll('{count}', '$count');

  String get commentTitle => _v('commentTitle');
  String get commentWrite => _v('commentWrite');
  String get commentEmpty => _v('commentEmpty');
  String get commentNoMore => _v('commentNoMore');
  String get commentHint => _v('commentHint');
  String get commentPost => _v('commentPost');

  String get commentPostFailed => _v('commentPostFailed');
  String get commentPostOk => _v('commentPostOk');
  String get commentSpoiler => _v('commentSpoiler');
  String get commentSpoilerBody => _v('commentSpoilerBody');
  String get commentSpoilerNote => _v('commentSpoilerNote');
  String commentMore(int shown, int total) =>
      _v('commentMore')
          .replaceAll('{shown}', '$shown')
          .replaceAll('{total}', '$total');

  String downloadAdded(String name) =>
      _v('downloadAdded').replaceAll('{name}', name);
  String get downloadNoChapters => _v('downloadNoChapters');
  String downloadSheetTitle(int count) =>
      _v('downloadSheetTitle').replaceAll('{count}', '$count');
  String downloadSort(String sort) =>
      _v('downloadSort').replaceAll('{sort}', sort);

  // ------------------------------------------------------------ 数据层（无 context）

  String get dlInterrupted => _v('dlInterrupted');
  String get dlCancelled => _v('dlCancelled');
  String get dlZipIncomplete => _v('dlZipIncomplete');
  String get dlZipCorrupt => _v('dlZipCorrupt');
  String get dlNoPages => _v('dlNoPages');
  String get dlUntitledChapter => _v('dlUntitledChapter');
  String get errBadData => _v('errBadData');
  String get errTimeout => _v('errTimeout');
  String get errConnect => _v('errConnect');
  String get errNetwork => _v('errNetwork');
  String get errSessionExpired => _v('errSessionExpired');
  String get errLoginFailed => _v('errLoginFailed');
  String get errDownloadEmpty => _v('errDownloadEmpty');
  String get errImageCache => _v('errImageCache');
  String get errOfflineLost => _v('errOfflineLost');
  String get errOfflineCache => _v('errOfflineCache');
  String get timeJustNow => _v('timeJustNow');
  String timeMinutesAgo(int n) => _v('timeMinutesAgo').replaceAll('{n}', '$n');
  String timeHoursAgo(int n) => _v('timeHoursAgo').replaceAll('{n}', '$n');
  String timeDaysAgo(int n) => _v('timeDaysAgo').replaceAll('{n}', '$n');
  String get unitHundredMillion => _v('unitHundredMillion');
  String get unitTenThousand => _v('unitTenThousand');
  String errLineCode(int code) =>
      _v('errLineCode').replaceAll('{code}', '$code');
  String errDownloadHttp(int code) =>
      _v('errDownloadHttp').replaceAll('{code}', '$code');
  String errImageLoad(int code) =>
      _v('errImageLoad').replaceAll('{code}', '$code');

  // ------------------------------------------------------------ 账号

  String get accountTitle => _v('accountTitle');
  String get accountSubtitle => _v('accountSubtitle');
  String get accountField => _v('accountField');
  String get passwordField => _v('passwordField');
  String get showPassword => _v('showPassword');
  String get hidePassword => _v('hidePassword');
  String get accountMissing => _v('accountMissing');
  String get accountFootnote => _v('accountFootnote');
  String get profileFallback => _v('profileFallback');
  String get myContent => _v('myContent');
  String get myFavorites => _v('myFavorites');
  String get favoritesEmpty => _v('favoritesEmpty');
  String get watchHistory => _v('watchHistory');
  String get historyEmpty => _v('historyEmpty');
  String get myTracking => _v('myTracking');
  String get trackingEmpty => _v('trackingEmpty');
  String get notifications => _v('notifications');
  String get logout => _v('logout');
  String get logoutBody => _v('logoutBody');
  String get logoutConfirm => _v('logoutConfirm');
  String get loggedOut => _v('loggedOut');
  String get accountNote => _v('accountNote');

  // ------------------------------------------------------------ 详情页小标题

  String get copy => _v('copy');
  String get statViews => _v('statViews');
  String get statLikes => _v('statLikes');
  String get statPages => _v('statPages');
  String get statComments => _v('statComments');
  String get sectionTags => _v('sectionTags');
  String get sectionWorks => _v('sectionWorks');
  String get sectionActors => _v('sectionActors');
  String get sectionSeries => _v('sectionSeries');
  String get sectionRelated => _v('sectionRelated');
  String get loginFirst => _v('loginFirst');
  String get favoriteAdded => _v('favoriteAdded');
  String get favoriteRemoved => _v('favoriteRemoved');
  String get favoriteRemove => _v('favoriteRemove');
  String favoriteRemoveConfirm(String name) =>
      _v('favoriteRemoveConfirm').replaceAll('{name}', name);
  String get favoriteToggleFailed => _v('favoriteToggleFailed');
  String get trackAdded => _v('trackAdded');
  String get trackRemoved => _v('trackRemoved');
  String get wholeAlbum => _v('wholeAlbum');
  String get noNotifications => _v('noNotifications');
  String get noBody => _v('noBody');
  String get notificationDetail => _v('notificationDetail');

  String albumIdLabel(String id) => _v('albumIdLabel').replaceAll('{id}', id);
  String albumIdCopied(String id) => _v('albumIdCopied').replaceAll('{id}', id);
  String chaptersFailed(String error) =>
      _v('chaptersFailed').replaceAll('{error}', error);
  String wholeAlbumPages(int count) =>
      _v('wholeAlbumPages').replaceAll('{count}', '$count');
  String loadFailed(String error) =>
      _v('loadFailed').replaceAll('{error}', error);
  String refreshFailed(String error) =>
      _v('refreshFailed').replaceAll('{error}', error);
}

const Map<String, String> _zhHans = <String, String>{
  'retry': '重试',
  'loading': '加载中',
  'cancel': '取消',
  'add': '添加',
  'confirm': '确定',
  'close': '关闭',
  'back': '返回',
  'search': '搜索',
  'refresh': '刷新',
  'more': '更多',
  'clear': '清理',
  'followSystem': '跟随系统',
  'tabDiscover': '发现',
  'tabLibrary': '书库',
  'tabOffline': '离线',
  'tabAccount': '我的',
  'tabLogin': '登录',
  'tabSettings': '设置',
  'settingsAppearance': '外观',
  'settingsTheme': '主题',
  'themeLight': '浅色',
  'themeDark': '深色',
  'settingsLowPerf': '低性能模式',
  'settingsLowPerfSubtitle': '切换至省电玻璃档：关闭色散与局部磨砂，更流畅、不易发热',
  'lowPerfOn': '已开启低性能模式，液态玻璃切换为省电档',
  'settingsLines': '线路',
  'settingsCurrentLine': '当前线路',
  'settingsNotConnected': '尚未连接',
  'settingsDownload': '下载',
  'settingsShowInGallery': '在相册中显示',
  'settingsShowInGallerySubtitle': '开启后离线漫画会出现在系统相册；关闭则隐藏',
  'galleryOn': '离线漫画已加入相册',
  'galleryOff': '离线漫画已从相册隐藏',
  'settingsCache': '缓存',
  'settingsPageCache': '页图缓存',
  'cacheCounting': '统计中…',
  'cacheEmpty': '暂无缓存',
  'cacheStats': '磁盘 {disk} · 内存 {memory}',
  'settingsCacheNote': '看过的页会缓存在本地，退出阅读器或重启 App 后再进入无需重新下载。',
  'settingsClearCache': '清理缓存',
  'settingsClearCacheBody': '将删除已缓存的页图和章节列表，清理后再进入需要重新下载。',
  'settingsCacheCleared': '缓存已清理',
  'settingsSwitchedHost': '已切换到 {host}',
  'settingsAbout': '关于',
  'settingsVersion': '版本',
  'settingsImageCdn': '图片 CDN',
  'settingsRenderEngine': '渲染引擎',
  'settingsRenderEngineValue': 'Flutter · prism_ui · 预测式返回动画',
  'settingsDisclaimerTitle': '内容声明',
  'settingsDisclaimerBody': '本应用仅用于技术演示，数据来自第三方公开网关，内容版权归原作者所有。',
  'settingsLanguage': '语言',
  'settingsBlock': '内容屏蔽',
  'settingsBlockSubtitle': '隐藏含指定标签或作者的作品，并屏蔽含指定词的评论',
  'blockTags': '屏蔽标签',
  'blockAuthors': '屏蔽作者',
  'blockTagHint': '含这些标签的作品将不展示',
  'blockAuthorHint': '这些作者的作品将不展示',
  'blockAddTag': '添加标签',
  'blockAddAuthor': '添加作者',
  'blockEmptyTags': '还没有屏蔽任何标签',
  'blockEmptyAuthors': '还没有屏蔽任何作者',
  'blockCommentWords': '评论屏蔽词',
  'blockCommentWordHint': '含这些词的评论将不展示',
  'blockAddCommentWord': '添加评论屏蔽词',
  'blockEmptyCommentWords': '还没有屏蔽任何评论词',
  'blockLongPressHint': '在作品详情页长按标签可屏蔽标签，长按作品卡片可屏蔽作者',
  'blockConfirmTagTitle': '屏蔽这个标签？',
  'blockConfirmTagBody': '含「{tag}」的作品将不再展示，可在「内容屏蔽」中取消。',
  'commentBlockedNotice': '已屏蔽 {count} 条含屏蔽词的评论',
  'blockActionTag': '屏蔽此标签',
  'blockActionAuthor': '屏蔽此作者',
  'blockAdded': '已加入屏蔽列表',
  'blockRemoved': '已从屏蔽列表移除',
  'blockContentHidden': '作品已屏蔽',
  'blockContentHiddenBody': '该作品命中了你的内容屏蔽规则，不加载内容',
  'blockDirectAskTitle': '这部作品命中了屏蔽规则',
  'blockDirectAskBody': '「{name}」命中了屏蔽词「{matched}」。你是主动输入号码打开它的，仍要查看吗？',
  'blockDirectContinue': '仍然查看',
  'folderAll': '全部',
  'folderUngrouped': '未分组',
  'folderManage': '分组管理',
  'folderNew': '新建分组',
  'folderNameHint': '分组名称',
  'folderRename': '重命名',
  'folderDelete': '删除分组',
  'folderDeleteConfirm': '删除这个分组？组内作品会回到「未分组」，收藏本身不受影响。',
  'folderMoveTo': '移动到分组',
  'folderRemoveFrom': '移出分组',
  'folderEmpty': '这个分组还没有作品',
  'folderNoneYet': '还没有自定义分组',
  'folderCreated': '已创建分组',
  'folderDeleted': '已删除分组',
  'folderRenamed': '已重命名',
  'favoriteSync': '同步到云端',
  'favoriteSyncing': '正在同步…',
  'favoriteSyncNone': '没有需要同步的收藏',
  'favoriteSyncDone': '已同步 {count} 部到云端',
  'favoriteSyncFailed': '同步失败：{error}',
  'favoriteRemove': '取消收藏',
  'favoriteRemoveConfirm': '确定要取消收藏「{name}」吗？',
  'favoriteToggleFailed': '收藏状态未能同步，请刷新后重试',
  'searchInList': '搜索标题或标签',
  'historyCleared': '已清空浏览历史',
  'settingsCheckUpdate': '检查更新',
  'settingsUpdateDesktop': '桌面版：检查更新后由浏览器打开发布页',
  'updateOpenRelease': '打开发布页',
  'settingsDownloadDir': '下载目录',
  'settingsDownloadDirFailed': '无法创建下载目录，点此重试',
  'downloadDirCustom': '自定义',
  'openFolder': '打开',
  'changeDir': '更改',
  'pickFolder': '选择文件夹…',
  'useDefaultDir': '恢复默认',
  'downloadDirChanged': '下载目录已切换',
  'downloadDirChangeFailed': '无法使用该目录',
  'downloadDirCopied': '打不开资源管理器（以管理员运行时会被系统拦截），路径已复制到剪贴板',
  'downloadDirOpenFailed': '打不开下载目录，请手动到「文档/JMComic」查看',
  'settingsCurrentVersion': '当前版本 {version}',
  'settingsGitHub': 'GitHub 开源地址',
  'updateNone': '已是最新版本',
  'updateFoundTitle': '发现新版本 {version}',
  'updateDownload': '下载更新',
  'updateLater': '稍后',
  'updateDownloadStarted': '已开始下载，通知栏可查看进度',
  'updateDownloadFailed': '下载失败：{error}',
  'updateCheckFailed': '检查更新失败：{error}',
  'updateChecking': '正在检查更新…',
  'updateInstalling': '下载完成，正在打开安装器',
  'updateInstallBlocked': '如果没弹出安装界面，请到系统设置里允许本应用安装未知应用',
  'blockClearAll': '清空全部',
  'blockClearConfirm': '确定清空这条屏蔽列表吗？',
  'blockAddedName': '已屏蔽：{name}',
  'homeLatest': '连载更新',
  'homeWeekly': '每周必看',
  'homeConnecting': '正在连接线路…',
  'detailWatch': '观看漫画',
  'detailFavorite': '收藏',
  'detailFavorited': '已收藏',
  'detailTrack': '关注',
  'detailTracked': '已关注',
  'detailPages': '共 {count} 页',
  'readerPage': '第 {page} 页',
  'readerPageJumpHint': '直接点击数字可以输入页数跳转',
  'readerPageInputHint': '页数',
  'offlineEmptyTitle': '还没有离线漫画',
  'offlineEmptyBody': '在漫画详情页点下载按钮，选章节即可离线观看。',
  'loadAlbum': '正在加载作品…',
  'accountTitle': '禁漫账号',
  'accountSubtitle': '登录后可收藏、评论、同步浏览历史',
  'accountField': '账号 / 邮箱',
  'passwordField': '密码',
  'showPassword': '显示密码',
  'hidePassword': '隐藏密码',
  'accountMissing': '请输入账号和密码',
  'accountFootnote': '登录后长期有效，服务端失效时需重新登录',
  'profileFallback': '已登录',
  'myContent': '我的内容',
  'myFavorites': '我的收藏',
  'favoritesEmpty': '还没有收藏任何作品',
  'watchHistory': '浏览历史',
  'historyEmpty': '还没有浏览记录',
  'myTracking': '我的关注',
  'trackingEmpty': '还没有关注的作品',
  'notifications': '站内通知',
  'logout': '退出登录',
  'logoutBody': '退出后收藏、评论等操作需要重新登录。',
  'logoutConfirm': '退出',
  'loggedOut': '已退出登录',
  'accountNote': '登录状态长期有效；若服务端判定失效，会自动退出并要求重新登录。',
  'albumIdLabel': '漫画号：{id}',
  'copy': '复制',
  'statViews': '浏览',
  'statLikes': '喜欢',
  'statPages': '页数',
  'statComments': '评论',
  'sectionTags': '标签',
  'sectionWorks': '作品',
  'sectionActors': '角色',
  'sectionSeries': '系列',
  'sectionRelated': '相关推荐',
  'loginFirst': '请先在底栏「登录」页登录',
  'favoriteAdded': '已加入收藏',
  'favoriteRemoved': '已取消收藏',
  'trackAdded': '已关注',
  'trackRemoved': '已取消关注',
  'albumIdCopied': '漫画号已复制：{id}',
  'chaptersFailed': '获取章节失败：{error}',
  'wholeAlbum': '全本',
  'wholeAlbumPages': '全本（{count} 页）',
  'noNotifications': '还没有通知',
  'noBody': '（无正文）',
  'notificationDetail': '通知详情',
  'loadFailed': '加载失败：{error}',
  'refreshFailed': '刷新失败：{error}',
  'emptyHere': '这里还没有内容',
  'emptyNoContent': '没有内容',
  'endOfList': '已经到底了',
  'loadFailedRetry': '加载失败，点击重试',
  'errorHint': '请检查网络或稍后再试。',
  'scrollToTop': '返回顶部',
  'switchToGrid': '切换为网格',
  'switchToList': '切换为列表',
  'loadFailedRetryErr': '加载失败，点击重试：{error}',
  'libraryCategories': '分类',
  'libraryRandom': '随机推荐',
  'libraryLoadingCategories': '正在加载分类…',
  'libraryNoCategories': '没有分类数据',
  'libraryNoCategoriesHint': '点右上角的刷新按钮再试一次。',
  'libraryRefreshFailed': '分类刷新失败',
  'libraryBrowseAll': '浏览全部',
  'libraryAlbumsCount': '{count} 部',
  'offlineDownloading': '{count} 项下载中…',
  'offlineDownloadList': '下载列表（{count}）',
  'offlineStorage': '存储位置：{path}',
  'offlineProgress': '{done}/{total} 页 · {method}',
  'offlineDownloadingNow': '下载中…',
  'offlineQueued': '排队中',
  'offlineDone': '已完成',
  'offlinePageUnit': '页',
  'offlineCancelled': '已取消',
  'offlineFailed': '失败：{error}',
  'offlineRead': '阅读',
  'offlineShare': '分享',
  'offlineRemove': '移除',
  'readerLoadingChapter': '正在加载章节…',
  'readerNoPages': '该章节没有可显示的页面',
  'readerEmptyHint': '服务端没有下发图片，换个线路重试即可',
  'readerBack': '返回',
  'readerPageFailed': '第 {page} 页加载失败',
  'searchTitle': '搜索',
  'searchHint': '搜索作品名 / 作者 / 标签',
  'searching': '搜索中…',
  'searchHistory': '搜索历史',
  'searchHotTags': '热门标签',
  'searchStartTyping': '输入关键词开始搜索',
  'searchPlaceholder': '搜索漫画 / 作者 / 标签，或输入 JM 号直达…',
  'searchClose': '关闭搜索',
  'searchNoResultsHint': '换个关键词，或直接输入 JM 号直达。',
  'searchNoResult': '“{keyword}” 没有结果',
  'searchResultsApprox': '约 {count} 个结果',
  'startPickLine': '选择线路',
  'startSpeedTesting': '正在自动测速…',
  'startSpeedDone': '测速完成，已标注最快线路',
  'startTesting': '测速中…',
  'startRetest': '重新测速',
  'startEntering': '正在进入…',
  'startFastest': '最快',
  'weekTitle': '每周必看',
  'weekLoadingIssues': '正在加载期数…',
  'weekEmpty': '暂无榜单',
  'weekLoadingList': '正在加载榜单…',
  'weekEmptyIssue': '该期暂无内容',
  'weekIssueNo': '第 {id} 期',
  'shareTitle': '分享 · {title}',
  'shareStartedZip': '已拉起系统分享（zip）',
  'shareStartedImages': '已拉起系统分享（图片）',
  'shareFailed': '分享失败',
  'shareSelectAll': '全选',
  'shareClearSelection': '取消全选',
  'shareZipWhole': '分享整章 ZIP',
  'shareImagesSelected': '分享选中图片',
  'shareNoPages': '没有可分享的页面',
  'shareSelection': '共 {total} 页，已选 {selected} 页',
  'shareZipSelected': '选中 ZIP（{count} 页）',
  'commentTitle': '评论',
  'commentWrite': '写评论',
  'commentEmpty': '还没有评论',
  'commentNoMore': '没有更多评论了',
  'commentHint': '说点什么吧…',
  'commentPost': '发表',
  'commentSpoiler': '剧透',
  'commentSpoilerBody': '包含剧透，点击查看',
  'commentSpoilerNote': '剧透内容会被折叠，需点击才显示',
  'commentMore': '查看更多评论（{shown}/{total}）',
  'downloadAdded': '已加入下载：{name}',
  'downloadNoChapters': '该漫画没有可下载的章节',
  'downloadSheetTitle': '下载章节（{count}）',
  'downloadSort': '排序 {sort}',
  'dlInterrupted': '下载被中断',
  'dlCancelled': '已取消',
  'dlZipIncomplete': 'zip 下载未完成',
  'dlZipCorrupt': 'zip 文件损坏',
  'dlNoPages': '该章节没有可下载页面',
  'dlUntitledChapter': '未命名章节',
  'errBadData': '数据格式异常',
  'errTimeout': '连接超时',
  'errConnect': '无法连接',
  'errNetwork': '网络请求失败',
  'errSessionExpired': '登录已失效，请重新登录',
  'errLoginFailed': '登录失败，请检查账号或密码',
  'errDownloadEmpty': '下载失败：空响应',
  'errImageCache': '图片缓存失败',
  'errOfflineLost': '离线页面已丢失',
  'errOfflineCache': '离线图片缓存失败',
  'timeJustNow': '刚刚',
  'timeMinutesAgo': '{n} 分钟前',
  'timeHoursAgo': '{n} 小时前',
  'timeDaysAgo': '{n} 天前',
  'unitHundredMillion': '亿',
  'unitTenThousand': '万',
  'errLineCode': '线路返回 {code}',
  'errDownloadHttp': '下载失败 HTTP {code}',
  'errImageLoad': '图片加载失败（{code}）',
  'offlineReaderMissing': '没有找到已下载的页面，可能文件已被移动或删除',
  'offlineReaderLoading': '正在读取离线页面…',
  'offlineReaderNoPages': '该章节没有可显示的离线页面',
  'offlineReaderFailed': '离线页面读取失败',
  'offlineReaderTitle': '离线 · {title}',
  'searchTryOther': '换个关键词再试试。',
  'clearSearchText': '清空搜索',
  'searchNoResults': '没有找到相关结果',
  'favoriteFolder': '收藏夹',
  'notificationFallback': '通知',
  'commentPostFailed': '发表失败',
  'commentPostOk': '发表成功',
};

const Map<String, String> _zhHant = <String, String>{
  'retry': '重試',
  'loading': '載入中',
  'cancel': '取消',
  'add': '新增',
  'confirm': '確定',
  'close': '關閉',
  'back': '返回',
  'search': '搜尋',
  'refresh': '重新整理',
  'more': '更多',
  'clear': '清理',
  'followSystem': '跟隨系統',
  'tabDiscover': '發現',
  'tabLibrary': '書庫',
  'tabOffline': '離線',
  'tabAccount': '我的',
  'tabLogin': '登入',
  'tabSettings': '設定',
  'settingsAppearance': '外觀',
  'settingsTheme': '主題',
  'themeLight': '淺色',
  'themeDark': '深色',
  'settingsLowPerf': '低效能模式',
  'settingsLowPerfSubtitle': '切換至省電玻璃檔：關閉色散與局部磨砂，更流暢、不易發熱',
  'lowPerfOn': '已開啟低效能模式，液態玻璃切換為省電檔',
  'settingsLines': '線路',
  'settingsCurrentLine': '目前線路',
  'settingsNotConnected': '尚未連線',
  'settingsDownload': '下載',
  'settingsShowInGallery': '在相簿中顯示',
  'settingsShowInGallerySubtitle': '開啟後離線漫畫會出現在系統相簿；關閉則隱藏',
  'galleryOn': '離線漫畫已加入相簿',
  'galleryOff': '離線漫畫已從相簿隱藏',
  'settingsDownloadDir': '下載目錄',
  'settingsDownloadDirFailed': '無法建立下載目錄，點此重試',
  'downloadDirCustom': '自訂',
  'openFolder': '開啟',
  'changeDir': '變更',
  'pickFolder': '選擇資料夾…',
  'useDefaultDir': '恢復預設',
  'downloadDirChanged': '下載目錄已切換',
  'downloadDirChangeFailed': '無法使用該目錄',
  'downloadDirCopied': '無法開啟檔案總管（以系統管理員執行時會被系統攔截），路徑已複製到剪貼簿',
  'downloadDirOpenFailed': '打不開下載目錄，請手動到「文件/JMComic」查看',
  'settingsUpdateDesktop': '桌面版：檢查更新後由瀏覽器開啟發佈頁',
  'updateOpenRelease': '開啟發佈頁',
  'settingsCache': '快取',
  'settingsPageCache': '頁圖快取',
  'cacheCounting': '統計中…',
  'cacheEmpty': '暫無快取',
  'cacheStats': '磁碟 {disk} · 記憶體 {memory}',
  'settingsCacheNote': '看過的頁會快取在本機，離開閱讀器或重啟 App 後再進入無需重新下載。',
  'settingsClearCache': '清理快取',
  'settingsClearCacheBody': '將刪除已快取的頁圖和章節列表，清理後再進入需要重新下載。',
  'settingsCacheCleared': '快取已清理',
  'settingsSwitchedHost': '已切換到 {host}',
  'settingsAbout': '關於',
  'settingsVersion': '版本',
  'settingsImageCdn': '圖片 CDN',
  'settingsRenderEngine': '渲染引擎',
  'settingsRenderEngineValue': 'Flutter · prism_ui · 預測式返回動畫',
  'settingsDisclaimerTitle': '內容聲明',
  'settingsDisclaimerBody': '本應用僅供技術演示，資料來自第三方公開閘道，內容版權歸原作者所有。',
  'settingsLanguage': '語言',
  'settingsBlock': '內容屏蔽',
  'settingsBlockSubtitle': '隱藏含指定標籤或作者的作品，並屏蔽含指定詞的評論',
  'blockTags': '屏蔽標籤',
  'blockAuthors': '屏蔽作者',
  'blockTagHint': '含這些標籤的作品將不展示',
  'blockAuthorHint': '這些作者的作品將不展示',
  'blockAddTag': '新增標籤',
  'blockAddAuthor': '新增作者',
  'blockEmptyTags': '還沒有屏蔽任何標籤',
  'blockEmptyAuthors': '還沒有屏蔽任何作者',
  'blockCommentWords': '評論屏蔽詞',
  'blockCommentWordHint': '含這些詞的評論將不展示',
  'blockAddCommentWord': '新增評論屏蔽詞',
  'blockEmptyCommentWords': '還沒有屏蔽任何評論詞',
  'blockLongPressHint': '在作品詳情頁長按標籤可屏蔽標籤，長按作品卡片可屏蔽作者',
  'blockConfirmTagTitle': '屏蔽這個標籤？',
  'blockConfirmTagBody': '含「{tag}」的作品將不再展示，可在「內容屏蔽」中取消。',
  'commentBlockedNotice': '已屏蔽 {count} 條含屏蔽詞的評論',
  'blockActionTag': '屏蔽此標籤',
  'blockActionAuthor': '屏蔽此作者',
  'blockAdded': '已加入屏蔽列表',
  'blockRemoved': '已從屏蔽列表移除',
  'blockContentHidden': '作品已屏蔽',
  'blockContentHiddenBody': '該作品命中了你的內容屏蔽規則，不載入內容',
  'blockDirectAskTitle': '這部作品命中了屏蔽規則',
  'blockDirectAskBody': '「{name}」命中了屏蔽詞「{matched}」。你是主動輸入號碼打開它的，仍要查看嗎？',
  'blockDirectContinue': '仍然查看',
  'folderAll': '全部',
  'folderUngrouped': '未分組',
  'folderManage': '分組管理',
  'folderNew': '新增分組',
  'folderNameHint': '分組名稱',
  'folderRename': '重新命名',
  'folderDelete': '刪除分組',
  'folderDeleteConfirm': '刪除這個分組？組內作品會回到「未分組」，收藏本身不受影響。',
  'folderMoveTo': '移動到分組',
  'folderRemoveFrom': '移出分組',
  'folderEmpty': '這個分組還沒有作品',
  'folderNoneYet': '還沒有自訂分組',
  'folderCreated': '已建立分組',
  'folderDeleted': '已刪除分組',
  'folderRenamed': '已重新命名',
  'favoriteSync': '同步到雲端',
  'favoriteSyncing': '正在同步…',
  'favoriteSyncNone': '沒有需要同步的收藏',
  'favoriteSyncDone': '已同步 {count} 部到雲端',
  'favoriteSyncFailed': '同步失敗：{error}',
  'favoriteRemove': '取消收藏',
  'favoriteRemoveConfirm': '確定要取消收藏「{name}」嗎？',
  'favoriteToggleFailed': '收藏狀態未能同步，請重新整理後重試',
  'searchInList': '搜尋標題或標籤',
  'historyCleared': '已清空瀏覽歷史',
  'blockClearAll': '清空全部',
  'blockClearConfirm': '確定清空這條屏蔽列表嗎？',
  'blockAddedName': '已屏蔽：{name}',
  'homeLatest': '連載更新',
  'homeWeekly': '每週必看',
  'homeConnecting': '正在連線線路…',
  'detailWatch': '觀看漫畫',
  'detailFavorite': '收藏',
  'detailFavorited': '已收藏',
  'detailTrack': '關注',
  'detailTracked': '已關注',
  'detailPages': '共 {count} 頁',
  'readerPage': '第 {page} 頁',
  'readerPageJumpHint': '直接點擊數字可以輸入頁數跳轉',
  'readerPageInputHint': '頁數',
  'offlineEmptyTitle': '還沒有離線漫畫',
  'offlineEmptyBody': '在漫畫詳情頁點下載按鈕，選章節即可離線觀看。',
  'loadAlbum': '正在載入作品…',
  'accountTitle': '禁漫帳號',
  'accountSubtitle': '登入後可收藏、留言、同步瀏覽歷史',
  'accountField': '帳號 / 信箱',
  'passwordField': '密碼',
  'showPassword': '顯示密碼',
  'hidePassword': '隱藏密碼',
  'accountMissing': '請輸入帳號和密碼',
  'accountFootnote': '登入後長期有效，伺服器失效時需重新登入',
  'profileFallback': '已登入',
  'myContent': '我的內容',
  'myFavorites': '我的收藏',
  'favoritesEmpty': '還沒有收藏任何作品',
  'watchHistory': '瀏覽歷史',
  'historyEmpty': '還沒有瀏覽紀錄',
  'myTracking': '我的關注',
  'trackingEmpty': '還沒有關注的作品',
  'notifications': '站內通知',
  'logout': '登出',
  'logoutBody': '登出後收藏、留言等操作需要重新登入。',
  'logoutConfirm': '登出',
  'loggedOut': '已登出',
  'accountNote': '登入狀態長期有效；若伺服器判定失效，會自動登出並要求重新登入。',
  'albumIdLabel': '漫畫號：{id}',
  'copy': '複製',
  'statViews': '瀏覽',
  'statLikes': '喜歡',
  'statPages': '頁數',
  'statComments': '留言',
  'sectionTags': '標籤',
  'sectionWorks': '作品',
  'sectionActors': '角色',
  'sectionSeries': '系列',
  'sectionRelated': '相關推薦',
  'loginFirst': '請先在底欄「登入」頁登入',
  'favoriteAdded': '已加入收藏',
  'favoriteRemoved': '已取消收藏',
  'trackAdded': '已關注',
  'trackRemoved': '已取消關注',
  'albumIdCopied': '漫畫號已複製：{id}',
  'chaptersFailed': '取得章節失敗：{error}',
  'wholeAlbum': '全本',
  'wholeAlbumPages': '全本（{count} 頁）',
  'noNotifications': '還沒有通知',
  'noBody': '（無正文）',
  'notificationDetail': '通知詳情',
  'loadFailed': '載入失敗：{error}',
  'refreshFailed': '重新整理失敗：{error}',
  'emptyHere': '這裡還沒有內容',
  'emptyNoContent': '沒有內容',
  'endOfList': '已經到底了',
  'loadFailedRetry': '載入失敗，點擊重試',
  'errorHint': '請檢查網路或稍後再試。',
  'scrollToTop': '返回頂部',
  'switchToGrid': '切換為網格',
  'switchToList': '切換為列表',
  'loadFailedRetryErr': '載入失敗，點擊重試：{error}',
  'libraryCategories': '分類',
  'libraryRandom': '隨機推薦',
  'libraryLoadingCategories': '正在載入分類…',
  'libraryNoCategories': '沒有分類資料',
  'libraryNoCategoriesHint': '點右上角的重新整理按鈕再試一次。',
  'libraryRefreshFailed': '分類重新整理失敗',
  'libraryBrowseAll': '瀏覽全部',
  'libraryAlbumsCount': '{count} 部',
  'offlineDownloading': '{count} 項下載中…',
  'offlineDownloadList': '下載列表（{count}）',
  'offlineStorage': '儲存位置：{path}',
  'offlineProgress': '{done}/{total} 頁 · {method}',
  'offlineDownloadingNow': '下載中…',
  'offlineQueued': '排隊中',
  'offlineDone': '已完成',
  'offlinePageUnit': '頁',
  'offlineCancelled': '已取消',
  'offlineFailed': '失敗：{error}',
  'offlineRead': '閱讀',
  'offlineShare': '分享',
  'offlineRemove': '移除',
  'readerLoadingChapter': '正在載入章節…',
  'readerNoPages': '該章節沒有可顯示的頁面',
  'readerEmptyHint': '服務端沒有下發圖片，換條線路重試即可',
  'readerBack': '返回',
  'readerPageFailed': '第 {page} 頁載入失敗',
  'searchTitle': '搜尋',
  'searchHint': '搜尋作品名 / 作者 / 標籤',
  'searching': '搜尋中…',
  'searchHistory': '搜尋紀錄',
  'searchHotTags': '熱門標籤',
  'searchStartTyping': '輸入關鍵字開始搜尋',
  'searchPlaceholder': '搜尋漫畫 / 作者 / 標籤，或輸入 JM 號直達…',
  'searchClose': '關閉搜尋',
  'searchNoResultsHint': '換個關鍵字，或直接輸入 JM 號。',
  'searchNoResult': '「{keyword}」沒有結果',
  'searchResultsApprox': '約 {count} 個結果',
  'startPickLine': '選擇線路',
  'startSpeedTesting': '正在自動測速…',
  'startSpeedDone': '測速完成，已標註最快線路',
  'startTesting': '測速中…',
  'startRetest': '重新測速',
  'startEntering': '正在進入…',
  'startFastest': '最快',
  'weekTitle': '每週必看',
  'weekLoadingIssues': '正在載入期數…',
  'weekEmpty': '暫無榜單',
  'weekLoadingList': '正在載入榜單…',
  'weekEmptyIssue': '該期暫無內容',
  'weekIssueNo': '第 {id} 期',
  'shareTitle': '分享 · {title}',
  'shareStartedZip': '已開啟系統分享（zip）',
  'shareStartedImages': '已開啟系統分享（圖片）',
  'shareFailed': '分享失敗',
  'shareSelectAll': '全選',
  'shareClearSelection': '取消全選',
  'shareZipWhole': '分享整章 ZIP',
  'shareImagesSelected': '分享選取圖片',
  'shareNoPages': '沒有可分享的頁面',
  'shareSelection': '共 {total} 頁，已選 {selected} 頁',
  'shareZipSelected': '選取 ZIP（{count} 頁）',
  'commentTitle': '留言',
  'commentWrite': '寫留言',
  'commentEmpty': '還沒有留言',
  'commentNoMore': '沒有更多留言了',
  'commentHint': '說點什麼吧…',
  'commentPost': '發表',
  'commentSpoiler': '劇透',
  'commentSpoilerBody': '包含劇透，點擊查看',
  'commentSpoilerNote': '劇透內容會被摺疊，需點擊才顯示',
  'commentMore': '查看更多留言（{shown}/{total}）',
  'downloadAdded': '已加入下載：{name}',
  'downloadNoChapters': '該漫畫沒有可下載的章節',
  'downloadSheetTitle': '下載章節（{count}）',
  'downloadSort': '排序 {sort}',
  'dlInterrupted': '下載被中斷',
  'dlCancelled': '已取消',
  'dlZipIncomplete': 'zip 下載未完成',
  'dlZipCorrupt': 'zip 檔案損毀',
  'dlNoPages': '該章節沒有可下載頁面',
  'dlUntitledChapter': '未命名章節',
  'errBadData': '資料格式異常',
  'errTimeout': '連線逾時',
  'errConnect': '無法連線',
  'errNetwork': '網路請求失敗',
  'errSessionExpired': '登入已失效，請重新登入',
  'errLoginFailed': '登入失敗，請檢查帳號或密碼',
  'errDownloadEmpty': '下載失敗：空回應',
  'errImageCache': '圖片快取失敗',
  'errOfflineLost': '離線頁面已遺失',
  'errOfflineCache': '離線圖片快取失敗',
  'timeJustNow': '剛剛',
  'timeMinutesAgo': '{n} 分鐘前',
  'timeHoursAgo': '{n} 小時前',
  'timeDaysAgo': '{n} 天前',
  'unitHundredMillion': '億',
  'unitTenThousand': '萬',
  'errLineCode': '線路返回 {code}',
  'errDownloadHttp': '下載失敗 HTTP {code}',
  'errImageLoad': '圖片載入失敗（{code}）',
  'offlineReaderMissing': '沒有找到已下載的頁面，可能檔案已被移動或刪除',
  'offlineReaderLoading': '正在讀取離線頁面…',
  'offlineReaderNoPages': '該章節沒有可顯示的離線頁面',
  'offlineReaderFailed': '離線頁面讀取失敗',
  'offlineReaderTitle': '離線 · {title}',
  'searchTryOther': '換個關鍵字再試試。',
  'clearSearchText': '清空搜尋',
  'searchNoResults': '沒有找到相關結果',
  'favoriteFolder': '收藏夾',
  'notificationFallback': '通知',
  'commentPostFailed': '發表失敗',
  'commentPostOk': '發表成功',
};

const Map<String, String> _en = <String, String>{
  'retry': 'Retry',
  'loading': 'Loading',
  'cancel': 'Cancel',
  'add': 'Add',
  'confirm': 'OK',
  'close': 'Close',
  'back': 'Back',
  'search': 'Search',
  'refresh': 'Refresh',
  'more': 'More',
  'clear': 'Clear',
  'followSystem': 'Follow system',
  'tabDiscover': 'Discover',
  'tabLibrary': 'Library',
  'tabOffline': 'Offline',
  'tabAccount': 'Me',
  'tabLogin': 'Sign in',
  'tabSettings': 'Settings',
  'settingsAppearance': 'Appearance',
  'settingsTheme': 'Theme',
  'themeLight': 'Light',
  'themeDark': 'Dark',
  'settingsLowPerf': 'Low performance mode',
  'settingsLowPerfSubtitle':
      'Battery saver glass: turns off dispersion and local frost for smoother, '
      'cooler rendering',
  'lowPerfOn': 'Low performance mode on, glass switched to battery saver tier',
  'settingsLines': 'Endpoints',
  'settingsCurrentLine': 'Current endpoint',
  'settingsNotConnected': 'Not connected',
  'settingsDownload': 'Downloads',
  'settingsShowInGallery': 'Show in gallery',
  'settingsShowInGallerySubtitle':
      'Offline comics appear in the system gallery when on, hidden when off',
  'galleryOn': 'Offline comics added to gallery',
  'galleryOff': 'Offline comics hidden from gallery',
  'settingsDownloadDir': 'Download folder',
  'settingsDownloadDirFailed': 'Cannot create the download folder; tap to retry',
  'downloadDirCustom': 'Custom',
  'openFolder': 'Open',
  'changeDir': 'Change',
  'pickFolder': 'Choose folder…',
  'useDefaultDir': 'Use default',
  'downloadDirChanged': 'Download folder changed',
  'downloadDirChangeFailed': 'Cannot use that folder',
  'downloadDirCopied':
      'Cannot open Explorer (Windows blocks it when running as administrator); '
      'the path was copied to the clipboard',
  'downloadDirOpenFailed':
      'Cannot open the download folder; look in Documents/JMComic',
  'settingsUpdateDesktop':
      'Desktop: update check opens the release page in your browser',
  'updateOpenRelease': 'Open release page',
  'settingsCache': 'Cache',
  'settingsPageCache': 'Page cache',
  'cacheCounting': 'Counting…',
  'cacheEmpty': 'No cache yet',
  'cacheStats': 'Disk {disk} · Memory {memory}',
  'settingsCacheNote':
      'Pages you have read are cached locally, so reopening the reader after '
      'a restart needs no extra download.',
  'settingsClearCache': 'Clear cache',
  'settingsClearCacheBody':
      'This deletes cached pages and chapter lists; the next visit downloads '
      'them again.',
  'settingsCacheCleared': 'Cache cleared',
  'settingsSwitchedHost': 'Switched to {host}',
  'settingsAbout': 'About',
  'settingsVersion': 'Version',
  'settingsImageCdn': 'Image CDN',
  'settingsRenderEngine': 'Renderer',
  'settingsRenderEngineValue': 'Flutter · prism_ui · predictive back',
  'settingsDisclaimerTitle': 'Disclaimer',
  'settingsDisclaimerBody':
      'This app is a technical demo. Data comes from third-party public '
      'gateways and all content remains the property of its authors.',
  'settingsLanguage': 'Language',
  'settingsBlock': 'Content block',
  'settingsBlockSubtitle': 'Hide works with blocked tags or authors, and comments with blocked words',
  'blockTags': 'Blocked tags',
  'blockAuthors': 'Blocked authors',
  'blockTagHint': 'Works with these tags will be hidden',
  'blockAuthorHint': 'Works by these authors will be hidden',
  'blockAddTag': 'Add tag',
  'blockAddAuthor': 'Add author',
  'blockEmptyTags': 'No blocked tags yet',
  'blockEmptyAuthors': 'No blocked authors yet',
  'blockCommentWords': 'Blocked comment words',
  'blockCommentWordHint': 'Comments containing these words will be hidden',
  'blockAddCommentWord': 'Add comment word',
  'blockEmptyCommentWords': 'No blocked comment words yet',
  'blockLongPressHint':
      'Long-press a tag on an album page to block the tag, '
      'or long-press an album card to block its author',
  'blockConfirmTagTitle': 'Block this tag?',
  'blockConfirmTagBody': 'Works containing “{tag}” will be hidden. You can undo this in Content block.',
  'commentBlockedNotice': '{count} comments hidden by blocked words',
  'blockActionTag': 'Block this tag',
  'blockActionAuthor': 'Block this author',
  'blockAdded': 'Added to block list',
  'blockRemoved': 'Removed from block list',
  'blockContentHidden': 'Work blocked',
  'blockContentHiddenBody':
      'This work matches your content block rules and will not be loaded',
  'blockDirectAskTitle': 'This work matches your block rules',
  'blockDirectAskBody': '"{name}" matched the blocked term "{matched}". You opened it by entering its number directly. Still view it?',
  'blockDirectContinue': 'View anyway',
  'folderAll': 'All',
  'folderUngrouped': 'Ungrouped',
  'folderManage': 'Manage folders',
  'folderNew': 'New folder',
  'folderNameHint': 'Folder name',
  'folderRename': 'Rename',
  'folderDelete': 'Delete folder',
  'folderDeleteConfirm': 'Delete this folder? Its items return to "Ungrouped"; your favorites stay intact.',
  'folderMoveTo': 'Move to folder',
  'folderRemoveFrom': 'Remove from folder',
  'folderEmpty': 'No items in this folder yet',
  'folderNoneYet': 'No custom folders yet',
  'folderCreated': 'Folder created',
  'folderDeleted': 'Folder deleted',
  'folderRenamed': 'Renamed',
  'blockClearAll': 'Clear all',
  'blockClearConfirm': 'Clear this block list?',
  'blockAddedName': 'Blocked: {name}',
  'homeLatest': 'Latest updates',
  'homeWeekly': 'Weekly picks',
  'homeConnecting': 'Connecting to endpoint…',
  'detailWatch': 'Read',
  'detailFavorite': 'Favorite',
  'detailFavorited': 'Favorited',
  'detailTrack': 'Follow',
  'detailTracked': 'Following',
  'detailPages': '{count} pages',
  'readerPage': 'Page {page}',
  'readerPageJumpHint': 'Tap the page number to type a page and jump',
  'readerPageInputHint': 'Page',
  'offlineEmptyTitle': 'No offline comics yet',
  'offlineEmptyBody':
      'Tap download on a comic page and pick chapters to read them offline.',
  'loadAlbum': 'Loading work…',
  'accountTitle': 'JM account',
  'accountSubtitle': 'Sign in to favorite, comment and sync your history',
  'accountField': 'Account / Email',
  'passwordField': 'Password',
  'showPassword': 'Show password',
  'hidePassword': 'Hide password',
  'accountMissing': 'Enter your account and password',
  'accountFootnote':
      'Stays signed in; sign in again if the server expires the session',
  'profileFallback': 'Signed in',
  'myContent': 'My content',
  'myFavorites': 'Favorites',
  'favoritesEmpty': 'No favorites yet',
  'watchHistory': 'History',
  'historyEmpty': 'No history yet',
  'myTracking': 'Following',
  'trackingEmpty': 'Not following anything yet',
  'notifications': 'Notifications',
  'logout': 'Sign out',
  'logoutBody':
      'Favoriting and commenting need you to sign in again after signing out.',
  'logoutConfirm': 'Sign out',
  'loggedOut': 'Signed out',
  'accountNote': 'The session lasts until the server expires it; then the app signs out and asks again.',
  'albumIdLabel': 'Comic ID: {id}',
  'copy': 'Copy',
  'statViews': 'Views',
  'statLikes': 'Likes',
  'statPages': 'Pages',
  'statComments': 'Comments',
  'sectionTags': 'Tags',
  'sectionWorks': 'Works',
  'sectionActors': 'Characters',
  'sectionSeries': 'Series',
  'sectionRelated': 'Related',
  'loginFirst': 'Sign in from the bottom bar first',
  'favoriteAdded': 'Added to favorites',
  'favoriteRemoved': 'Removed from favorites',
  'favoriteRemove': 'Remove from favorites',
  'favoriteRemoveConfirm': 'Remove "{name}" from your favorites?',
  'favoriteToggleFailed':
      'Could not sync the favorite state. Refresh and try again.',
  'trackAdded': 'Following',
  'trackRemoved': 'Unfollowed',
  'albumIdCopied': 'Comic ID copied: {id}',
  'chaptersFailed': 'Failed to load chapters: {error}',
  'wholeAlbum': 'Whole book',
  'wholeAlbumPages': 'Whole book ({count} pages)',
  'noNotifications': 'No notifications yet',
  'noBody': '(empty)',
  'notificationDetail': 'Notification',
  'loadFailed': 'Failed to load: {error}',
  'refreshFailed': 'Refresh failed: {error}',
  'emptyHere': 'Nothing here yet',
  'emptyNoContent': 'Nothing here',
  'endOfList': 'That is all',
  'loadFailedRetry': 'Failed to load, tap to retry',
  'errorHint': 'Check your network and try again.',
  'scrollToTop': 'Back to top',
  'switchToGrid': 'Grid view',
  'switchToList': 'List view',
  'loadFailedRetryErr': 'Failed to load, tap to retry: {error}',
  'libraryCategories': 'Categories',
  'libraryRandom': 'Random picks',
  'libraryLoadingCategories': 'Loading categories…',
  'libraryNoCategories': 'No categories',
  'libraryNoCategoriesHint': 'Tap refresh at the top right to try again.',
  'libraryRefreshFailed': 'Failed to refresh categories',
  'libraryBrowseAll': 'Browse all',
  'libraryAlbumsCount': '{count} titles',
  'offlineDownloading': 'Downloading {count}…',
  'offlineDownloadList': 'Downloads ({count})',
  'offlineStorage': 'Storage: {path}',
  'offlineProgress': '{done}/{total} pages · {method}',
  'offlineDownloadingNow': 'Downloading…',
  'offlineQueued': 'Queued',
  'offlineDone': 'Done',
  'offlinePageUnit': 'pages',
  'offlineCancelled': 'Cancelled',
  'offlineFailed': 'Failed: {error}',
  'offlineRead': 'Read',
  'offlineShare': 'Share',
  'offlineRemove': 'Remove',
  'readerLoadingChapter': 'Loading chapter…',
  'readerNoPages': 'This chapter has no pages',
  'readerEmptyHint': 'The server returned no images. Retry on another line.',
  'readerBack': 'Back',
  'readerPageFailed': 'Page {page} failed to load',
  'searchTitle': 'Search',
  'searchHint': 'Search title, author or tag',
  'searching': 'Searching…',
  'searchHistory': 'Recent searches',
  'searchHotTags': 'Trending tags',
  'searchStartTyping': 'Type a keyword to search',
  'searchPlaceholder': 'Search comics, authors, tags, or a JM ID…',
  'searchClose': 'Close search',
  'searchNoResultsHint': 'Try another keyword, or enter a JM ID.',
  'searchNoResult': 'No results for “{keyword}”',
  'searchResultsApprox': 'About {count} results',
  'startPickLine': 'Choose an endpoint',
  'startSpeedTesting': 'Testing endpoints…',
  'startSpeedDone': 'Done, the fastest endpoint is marked',
  'startTesting': 'Testing…',
  'startRetest': 'Test again',
  'startEntering': 'Entering…',
  'startFastest': 'Fastest',
  'weekTitle': 'Weekly picks',
  'weekLoadingIssues': 'Loading issues…',
  'weekEmpty': 'No ranking yet',
  'weekLoadingList': 'Loading ranking…',
  'weekEmptyIssue': 'Nothing in this issue yet',
  'weekIssueNo': 'Issue {id}',
  'shareTitle': 'Share · {title}',
  'shareStartedZip': 'Share sheet opened (zip)',
  'shareStartedImages': 'Share sheet opened (images)',
  'shareFailed': 'Sharing failed',
  'shareSelectAll': 'Select all',
  'shareClearSelection': 'Clear selection',
  'shareZipWhole': 'Share whole chapter as ZIP',
  'shareImagesSelected': 'Share selected images',
  'shareNoPages': 'No pages to share',
  'shareSelection': '{total} pages, {selected} selected',
  'shareZipSelected': 'Selected ZIP ({count} pages)',
  'commentTitle': 'Comments',
  'commentWrite': 'Write a comment',
  'commentEmpty': 'No comments yet',
  'commentNoMore': 'No more comments',
  'commentHint': 'Say something…',
  'commentPost': 'Post',
  'commentSpoiler': 'Spoiler',
  'commentSpoilerBody': 'Contains spoilers, tap to show',
  'commentSpoilerNote': 'Spoilers are collapsed until tapped',
  'commentMore': 'More comments ({shown}/{total})',
  'downloadAdded': 'Added to downloads: {name}',
  'downloadNoChapters': 'This comic has no downloadable chapters',
  'downloadSheetTitle': 'Download chapters ({count})',
  'downloadSort': 'Sort {sort}',
  'dlInterrupted': 'Download interrupted',
  'dlCancelled': 'Cancelled',
  'dlZipIncomplete': 'ZIP download incomplete',
  'dlZipCorrupt': 'ZIP file corrupted',
  'dlNoPages': 'This chapter has no downloadable pages',
  'dlUntitledChapter': 'Untitled chapter',
  'errBadData': 'Unexpected data format',
  'errTimeout': 'Connection timed out',
  'errConnect': 'Cannot connect',
  'errNetwork': 'Network request failed',
  'errSessionExpired': 'Session expired, please sign in again',
  'errLoginFailed': 'Sign in failed, check your account or password',
  'errDownloadEmpty': 'Download failed: empty response',
  'errImageCache': 'Failed to cache image',
  'errOfflineLost': 'Offline page is missing',
  'errOfflineCache': 'Failed to cache offline image',
  'timeJustNow': 'Just now',
  'timeMinutesAgo': '{n} min ago',
  'timeHoursAgo': '{n} h ago',
  'timeDaysAgo': '{n} d ago',
  'unitHundredMillion': 'M',
  'unitTenThousand': 'K',
  'errLineCode': 'Endpoint returned {code}',
  'errDownloadHttp': 'Download failed: HTTP {code}',
  'errImageLoad': 'Image failed to load ({code})',
  'offlineReaderMissing':
      'Downloaded pages are gone, the files may have been moved or deleted',
  'offlineReaderLoading': 'Reading offline page…',
  'offlineReaderNoPages': 'This chapter has no offline pages',
  'offlineReaderFailed': 'Failed to read the offline page',
  'offlineReaderTitle': 'Offline · {title}',
  'searchTryOther': 'Try another keyword.',
  'clearSearchText': 'Clear search',
  'searchNoResults': 'No results found',
  'favoriteFolder': 'Favorites',
  'notificationFallback': 'Notification',
  'commentPostFailed': 'Failed to post',
  'commentPostOk': 'Posted',
};

const Map<String, String> _ja = <String, String>{
  'retry': '再試行',
  'loading': '読み込み中',
  'cancel': 'キャンセル',
  'add': '追加',
  'confirm': 'OK',
  'close': '閉じる',
  'back': '戻る',
  'search': '検索',
  'refresh': '更新',
  'more': 'もっと見る',
  'clear': 'クリア',
  'followSystem': 'システムに従う',
  'tabDiscover': '発見',
  'tabLibrary': '本棚',
  'tabOffline': 'オフライン',
  'tabAccount': 'マイページ',
  'tabLogin': 'ログイン',
  'tabSettings': '設定',
  'settingsAppearance': '外観',
  'settingsTheme': 'テーマ',
  'themeLight': 'ライト',
  'themeDark': 'ダーク',
  'settingsLowPerf': '低パフォーマンスモード',
  'settingsLowPerfSubtitle': '省電力グラスに切り替え：色分散とローカルフロストをオフにし、より滑らかで発熱しにくくします',
  'lowPerfOn': '低パフォーマンスモードをオン、グラスを省電力モードに切り替えました',
  'settingsLines': '回線',
  'settingsCurrentLine': '現在の回線',
  'settingsNotConnected': '未接続',
  'settingsDownload': 'ダウンロード',
  'settingsShowInGallery': 'ギャラリーに表示',
  'settingsShowInGallerySubtitle': 'オンにするとオフライン漫画が端末のギャラリーに表示されます',
  'galleryOn': 'オフライン漫画をギャラリーに追加しました',
  'galleryOff': 'オフライン漫画をギャラリーから隠しました',
  'settingsDownloadDir': 'ダウンロード先',
  'settingsDownloadDirFailed': 'ダウンロード先を作成できません。タップで再試行',
  'downloadDirCustom': 'カスタム',
  'openFolder': '開く',
  'changeDir': '変更',
  'pickFolder': 'フォルダーを選択…',
  'useDefaultDir': '既定に戻す',
  'downloadDirChanged': 'ダウンロード先を変更しました',
  'downloadDirChangeFailed': 'そのフォルダーは使用できません',
  'downloadDirCopied': 'エクスプローラーを開けません（管理者として実行中はブロックされます）。パスをクリップボードにコピーしました',
  'downloadDirOpenFailed':
      'ダウンロード先を開けません。「ドキュメント/JMComic」を確認してください',
  'settingsUpdateDesktop': 'デスクトップ版：更新確認はブラウザでリリースページを開きます',
  'updateOpenRelease': 'リリースページを開く',
  'settingsCache': 'キャッシュ',
  'settingsPageCache': 'ページキャッシュ',
  'cacheCounting': '集計中…',
  'cacheEmpty': 'キャッシュなし',
  'cacheStats': 'ディスク {disk} · メモリ {memory}',
  'settingsCacheNote': '読んだページは端末にキャッシュされ、アプリを再起動しても再ダウンロード不要です。',
  'settingsClearCache': 'キャッシュを消去',
  'settingsClearCacheBody': 'キャッシュしたページ画像と章リストを削除します。次回は再ダウンロードが必要です。',
  'settingsCacheCleared': 'キャッシュを消去しました',
  'settingsSwitchedHost': '{host} に切り替えました',
  'settingsAbout': '情報',
  'settingsVersion': 'バージョン',
  'settingsImageCdn': '画像 CDN',
  'settingsRenderEngine': 'レンダラー',
  'settingsRenderEngineValue': 'Flutter · prism_ui · 予測型戻るアニメーション',
  'settingsDisclaimerTitle': '免責事項',
  'settingsDisclaimerBody':
      '本アプリは技術デモです。データは第三者の公開ゲートウェイから取得しており、'
      'コンテンツの著作権は原作者に帰属します。',
  'settingsLanguage': '言語',
  'settingsBlock': 'コンテンツブロック',
  'settingsBlockSubtitle': '指定したタグや作者の作品を非表示にし、指定した語を含むコメントをブロックします',
  'blockTags': 'ブロックするタグ',
  'blockAuthors': 'ブロックする作者',
  'blockTagHint': 'これらのタグを含む作品は表示されません',
  'blockAuthorHint': 'これらの作者の作品は表示されません',
  'blockAddTag': 'タグを追加',
  'blockAddAuthor': '作者を追加',
  'blockEmptyTags': 'ブロック中のタグはありません',
  'blockEmptyAuthors': 'ブロック中の作者はいません',
  'blockCommentWords': 'コメントのブロック語',
  'blockCommentWordHint': 'これらの語を含むコメントは表示されません',
  'blockAddCommentWord': 'ブロック語を追加',
  'blockEmptyCommentWords': 'ブロック中のコメント語はありません',
  'blockLongPressHint': '作品詳細ページでタグを長押しするとタグを、作品カードを長押しすると作者をブロックできます',
  'blockConfirmTagTitle': 'このタグをブロックしますか？',
  'blockConfirmTagBody': '「{tag}」を含む作品は表示されなくなります。「コンテンツブロック」で解除できます。',
  'commentBlockedNotice': 'ブロック語を含むコメントを {count} 件非表示にしました',
  'blockActionTag': 'このタグをブロック',
  'blockActionAuthor': 'この作者をブロック',
  'blockAdded': 'ブロックリストに追加しました',
  'blockRemoved': 'ブロックリストから削除しました',
  'blockContentHidden': '作品がブロックされています',
  'blockContentHiddenBody': 'この作品はブロック設定に一致するため読み込みません',
  'blockDirectAskTitle': 'この作品はブロック設定に一致します',
  'blockDirectAskBody':
      '「{name}」はブロック語「{matched}」に一致しました。番号を直接入力して開きましたが、表示しますか？',
  'blockDirectContinue': 'それでも表示',
  'folderAll': 'すべて',
  'folderUngrouped': '未分類',
  'folderManage': 'フォルダ管理',
  'folderNew': '新規フォルダ',
  'folderNameHint': 'フォルダ名',
  'folderRename': '名前を変更',
  'folderDelete': 'フォルダを削除',
  'folderDeleteConfirm': 'このフォルダを削除しますか？中の作品は「未分類」に戻り、お気に入り自体は残ります。',
  'folderMoveTo': 'フォルダへ移動',
  'folderRemoveFrom': 'フォルダから外す',
  'folderEmpty': 'このフォルダにはまだ作品がありません',
  'folderNoneYet': 'カスタムフォルダはまだありません',
  'folderCreated': 'フォルダを作成しました',
  'folderDeleted': 'フォルダを削除しました',
  'folderRenamed': '名前を変更しました',
  'blockClearAll': 'すべて消去',
  'blockClearConfirm': 'このブロックリストを消去しますか？',
  'blockAddedName': 'ブロックしました：{name}',
  'homeLatest': '連載更新',
  'homeWeekly': '今週の必見',
  'homeConnecting': '回線に接続中…',
  'detailWatch': '読む',
  'detailFavorite': 'お気に入り',
  'detailFavorited': 'お気に入り済み',
  'detailTrack': 'フォロー',
  'detailTracked': 'フォロー中',
  'detailPages': '全 {count} ページ',
  'readerPage': '{page} ページ',
  'readerPageJumpHint': 'ページ番号をタップするとページを入力して移動できます',
  'readerPageInputHint': 'ページ',
  'offlineEmptyTitle': 'オフライン漫画はまだありません',
  'offlineEmptyBody': '作品ページでダウンロードを押し、章を選ぶとオフラインで読めます。',
  'loadAlbum': '作品を読み込み中…',
  'accountTitle': 'JM アカウント',
  'accountSubtitle': 'ログインするとお気に入り・コメント・履歴の同期ができます',
  'accountField': 'アカウント / メール',
  'passwordField': 'パスワード',
  'showPassword': 'パスワードを表示',
  'hidePassword': 'パスワードを隠す',
  'accountMissing': 'アカウントとパスワードを入力してください',
  'accountFootnote': 'ログインは長期間有効です。サーバー側で無効になった場合は再ログインが必要です',
  'profileFallback': 'ログイン済み',
  'myContent': 'マイコンテンツ',
  'myFavorites': 'お気に入り',
  'favoritesEmpty': 'お気に入りはまだありません',
  'watchHistory': '閲覧履歴',
  'historyEmpty': '閲覧履歴はまだありません',
  'myTracking': 'フォロー',
  'trackingEmpty': 'フォロー中の作品はありません',
  'notifications': 'お知らせ',
  'logout': 'ログアウト',
  'logoutBody': 'ログアウトするとお気に入りやコメントには再ログインが必要です。',
  'logoutConfirm': 'ログアウト',
  'loggedOut': 'ログアウトしました',
  'accountNote': 'ログイン状態は長期間有効です。サーバー側で無効になると自動でログアウトします。',
  'albumIdLabel': '作品番号: {id}',
  'copy': 'コピー',
  'statViews': '閲覧',
  'statLikes': 'いいね',
  'statPages': 'ページ',
  'statComments': 'コメント',
  'sectionTags': 'タグ',
  'sectionWorks': '作品',
  'sectionActors': 'キャラ',
  'sectionSeries': 'シリーズ',
  'sectionRelated': '関連作品',
  'loginFirst': '先に下部の「ログイン」からログインしてください',
  'favoriteAdded': 'お気に入りに追加しました',
  'favoriteRemoved': 'お気に入りから削除しました',
  'favoriteRemove': 'お気に入り解除',
  'favoriteRemoveConfirm': '「{name}」をお気に入りから削除しますか？',
  'favoriteToggleFailed': 'お気に入りの状態を同期できませんでした。更新してから再試行してください',
  'trackAdded': 'フォローしました',
  'trackRemoved': 'フォローを解除しました',
  'albumIdCopied': '作品番号をコピー: {id}',
  'chaptersFailed': '章の取得に失敗: {error}',
  'wholeAlbum': '全巻',
  'wholeAlbumPages': '全巻（{count} ページ）',
  'noNotifications': 'お知らせはまだありません',
  'noBody': '（本文なし）',
  'notificationDetail': 'お知らせ',
  'loadFailed': '読み込みに失敗: {error}',
  'refreshFailed': '更新に失敗: {error}',
  'emptyHere': 'ここにはまだ何もありません',
  'emptyNoContent': 'コンテンツがありません',
  'endOfList': '最後まで表示しました',
  'loadFailedRetry': '読み込みに失敗しました。タップして再試行',
  'errorHint': 'ネットワークを確認して、しばらくしてから再試行してください。',
  'scrollToTop': 'トップへ戻る',
  'switchToGrid': 'グリッド表示',
  'switchToList': 'リスト表示',
  'loadFailedRetryErr': '読み込みに失敗しました。タップして再試行: {error}',
  'libraryCategories': 'カテゴリ',
  'libraryRandom': 'ランダム',
  'libraryLoadingCategories': 'カテゴリを読み込み中…',
  'libraryNoCategories': 'カテゴリがありません',
  'libraryNoCategoriesHint': '右上の更新ボタンでもう一度お試しください。',
  'libraryRefreshFailed': 'カテゴリの更新に失敗',
  'libraryBrowseAll': 'すべて見る',
  'libraryAlbumsCount': '{count} 作品',
  'offlineDownloading': '{count} 件をダウンロード中…',
  'offlineDownloadList': 'ダウンロード一覧（{count}）',
  'offlineStorage': '保存先: {path}',
  'offlineProgress': '{done}/{total} ページ · {method}',
  'offlineDownloadingNow': 'ダウンロード中…',
  'offlineQueued': '待機中',
  'offlineDone': '完了',
  'offlinePageUnit': 'ページ',
  'offlineCancelled': 'キャンセル済み',
  'offlineFailed': '失敗: {error}',
  'offlineRead': '読む',
  'offlineShare': '共有',
  'offlineRemove': '削除',
  'readerLoadingChapter': '章を読み込み中…',
  'readerNoPages': 'この章には表示できるページがありません',
  'readerEmptyHint': 'サーバーが画像を返しませんでした。回線を変えて再試行してください',
  'readerBack': '戻る',
  'readerPageFailed': '{page} ページの読み込みに失敗',
  'searchTitle': '検索',
  'searchHint': '作品名・作者・タグを検索',
  'searching': '検索中…',
  'searchHistory': '検索履歴',
  'searchHotTags': '人気タグ',
  'searchStartTyping': 'キーワードを入力して検索',
  'searchPlaceholder': '漫画・作者・タグ、または JM 番号で検索…',
  'searchClose': '検索を閉じる',
  'searchNoResultsHint': '別のキーワードか JM 番号を入力してください。',
  'searchNoResult': '「{keyword}」の結果はありません',
  'searchResultsApprox': '約 {count} 件',
  'startPickLine': '回線を選択',
  'startSpeedTesting': '速度を自動測定中…',
  'startSpeedDone': '測定完了。最速の回線に印を付けました',
  'startTesting': '測定中…',
  'startRetest': '再測定',
  'startEntering': '入場中…',
  'startFastest': '最速',
  'weekTitle': '今週の必見',
  'weekLoadingIssues': '号を読み込み中…',
  'weekEmpty': 'ランキングはまだありません',
  'weekLoadingList': 'ランキングを読み込み中…',
  'weekEmptyIssue': 'この号にはまだ内容がありません',
  'weekIssueNo': '第 {id} 号',
  'shareTitle': '共有 · {title}',
  'shareStartedZip': '共有シートを開きました（zip）',
  'shareStartedImages': '共有シートを開きました（画像）',
  'shareFailed': '共有に失敗',
  'shareSelectAll': 'すべて選択',
  'shareClearSelection': '選択を解除',
  'shareZipWhole': '章全体を ZIP で共有',
  'shareImagesSelected': '選択した画像を共有',
  'shareNoPages': '共有できるページがありません',
  'shareSelection': '全 {total} ページ、{selected} ページ選択',
  'shareZipSelected': '選択を ZIP（{count} ページ）',
  'commentTitle': 'コメント',
  'commentWrite': 'コメントを書く',
  'commentEmpty': 'コメントはまだありません',
  'commentNoMore': 'これ以上のコメントはありません',
  'commentHint': '何か書いてみましょう…',
  'commentPost': '投稿',
  'commentSpoiler': 'ネタバレ',
  'commentSpoilerBody': 'ネタバレを含みます。タップで表示',
  'commentSpoilerNote': 'ネタバレは折りたたまれています。タップで表示',
  'commentMore': 'コメントをさらに表示（{shown}/{total}）',
  'downloadAdded': 'ダウンロードに追加: {name}',
  'downloadNoChapters': 'この漫画にはダウンロードできる章がありません',
  'downloadSheetTitle': '章をダウンロード（{count}）',
  'downloadSort': '並び順 {sort}',
  'dlInterrupted': 'ダウンロードが中断されました',
  'dlCancelled': 'キャンセル済み',
  'dlZipIncomplete': 'zip のダウンロードが未完了です',
  'dlZipCorrupt': 'zip ファイルが破損しています',
  'dlNoPages': 'この章にはダウンロードできるページがありません',
  'dlUntitledChapter': '無題の章',
  'errBadData': 'データ形式が異常です',
  'errTimeout': '接続がタイムアウトしました',
  'errConnect': '接続できません',
  'errNetwork': '通信に失敗しました',
  'errSessionExpired': 'ログインの有効期限が切れました。再度ログインしてください',
  'errLoginFailed': 'ログインに失敗しました。アカウントかパスワードを確認してください',
  'errDownloadEmpty': 'ダウンロード失敗: 空の応答',
  'errImageCache': '画像のキャッシュに失敗',
  'errOfflineLost': 'オフラインのページが見つかりません',
  'errOfflineCache': 'オフライン画像のキャッシュに失敗',
  'timeJustNow': 'たった今',
  'timeMinutesAgo': '{n} 分前',
  'timeHoursAgo': '{n} 時間前',
  'timeDaysAgo': '{n} 日前',
  'unitHundredMillion': '億',
  'unitTenThousand': '万',
  'errLineCode': '回線が {code} を返しました',
  'errDownloadHttp': 'ダウンロード失敗 HTTP {code}',
  'errImageLoad': '画像の読み込みに失敗（{code}）',
  'offlineReaderMissing': 'ダウンロード済みのページが見つかりません。ファイルが移動または削除された可能性があります',
  'offlineReaderLoading': 'オフラインのページを読み込み中…',
  'offlineReaderNoPages': 'この章には表示できるオフラインページがありません',
  'offlineReaderFailed': 'オフラインページの読み込みに失敗',
  'offlineReaderTitle': 'オフライン · {title}',
  'searchTryOther': '別のキーワードでお試しください。',
  'clearSearchText': '検索をクリア',
  'searchNoResults': '該当する結果がありません',
  'favoriteFolder': 'お気に入り',
  'notificationFallback': 'お知らせ',
  'commentPostFailed': '投稿に失敗',
  'commentPostOk': '投稿しました',
};
