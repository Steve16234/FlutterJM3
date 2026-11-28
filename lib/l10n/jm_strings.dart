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

  /// 按 key 取文案（公开入口，供枚举 / 外部动态 label 使用）。
  ///
  /// 与 [_v] 同样的回落链：当前语言 → 简中 → key 本身。
  String t(String key) => _v(key);

  // ------------------------------------------------------------ 通用

  String get retry => _v('retry');
  String get loading => _v('loading');
  String get cancel => _v('cancel');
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
  String get settingsGlassQuality => _v('settingsGlassQuality');
  String get glassQualityStandard => _v('glassQualityStandard');
  String get glassQualityUltra => _v('glassQualityUltra');
  String get glassQualityStandardHint => _v('glassQualityStandardHint');
  String get glassQualityUltraHint => _v('glassQualityUltraHint');
  String get glassQualityUltraWarn => _v('glassQualityUltraWarn');
  String get glassQualityExtreme => _v('glassQualityExtreme');
  String get glassQualityExtremeHint => _v('glassQualityExtremeHint');
  String get glassQualityExtremeWarn => _v('glassQualityExtremeWarn');
  String get glassQualityExtremeConfirmTitle =>
      _v('glassQualityExtremeConfirmTitle');
  String get glassQualityExtremeConfirmBody =>
      _v('glassQualityExtremeConfirmBody');
  String get glassQualitySupreme => _v('glassQualitySupreme');
  String get glassQualitySupremeHint => _v('glassQualitySupremeHint');
  String get glassQualitySupremeWarn => _v('glassQualitySupremeWarn');
  String get glassQualitySupremeConfirmTitle =>
      _v('glassQualitySupremeConfirmTitle');
  String get glassQualitySupremeConfirmBody =>
      _v('glassQualitySupremeConfirmBody');
  String get glassQualityUltimate => _v('glassQualityUltimate');
  String get glassQualityUltimateHint => _v('glassQualityUltimateHint');
  String get glassQualityUltimateWarn => _v('glassQualityUltimateWarn');
  String get glassQualityUltimateConfirmTitle =>
      _v('glassQualityUltimateConfirmTitle');
  String get glassQualityUltimateConfirmBody =>
      _v('glassQualityUltimateConfirmBody');
  String get settingsCaptureDpr => _v('settingsCaptureDpr');
  String get settingsCaptureDprHint => _v('settingsCaptureDprHint');
  String get captureDpr25 => _v('captureDpr25');
  String get captureDpr2 => _v('captureDpr2');
  String get captureDpr15 => _v('captureDpr15');
  String get captureDprOff => _v('captureDprOff');
  String get settingsGlassStatus => _v('settingsGlassStatus');
  String get glassStatusOff => _v('glassStatusOff');
  String get settingsLines => _v('settingsLines');
  String get settingsCurrentLine => _v('settingsCurrentLine');
  String get settingsNotConnected => _v('settingsNotConnected');
  String get settingsDownload => _v('settingsDownload');
  String get settingsShowInGallery => _v('settingsShowInGallery');
  String get settingsShowInGallerySubtitle => _v('settingsShowInGallerySubtitle');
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

  String cacheStats(String disk, String memory) => _v('cacheStats')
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

  String pageLabel(int page) =>
      _v('readerPage').replaceAll('{page}', '$page');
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
  String offlineProgress(int done, int total, String method) => _v(
        'offlineProgress',
      )
          .replaceAll('{done}', '$done')
          .replaceAll('{total}', '$total')
          .replaceAll('{method}', method);
  String get offlineDownloadingNow => _v('offlineDownloadingNow');
  String get offlineQueued => _v('offlineQueued');
  String get offlineDone => _v('offlineDone');
  String get offlineCancelled => _v('offlineCancelled');
  String offlineFailed(String error) =>
      _v('offlineFailed').replaceAll('{error}', error);
  String get offlineRead => _v('offlineRead');
  String get offlineSourcePixiv => _v('offlineSourcePixiv');
  String get offlineSourceEhentai => _v('offlineSourceEhentai');
  String offlinePagesDone(int count) =>
      _v('offlinePagesDone').replaceAll('{count}', '$count');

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
  String get offlinePreview => _v('offlinePreview');
  String get offlinePreviewLoading => _v('offlinePreviewLoading');
  String get offlinePreviewEmpty => _v('offlinePreviewEmpty');
  String offlinePreviewPage(int current, int total) =>
      _v('offlinePreviewPage')
          .replaceAll('{current}', '$current')
          .replaceAll('{total}', '$total');
  String get offlineRemove => _v('offlineRemove');

  // ------------------------------------------------------------ 阅读器

  String get readerLoadingChapter => _v('readerLoadingChapter');
  String get readerNoPages => _v('readerNoPages');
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

  // 搜索筛选（排序 / 时间 / 范围）。
  String get searchFilter => _v('searchFilter');
  String get searchOrder => _v('searchOrder');
  String get searchTime => _v('searchTime');
  String get searchScope => _v('searchScope');
  String get searchFilterHint => _v('searchFilterHint');
  String get searchReset => _v('searchReset');
  String get searchDirectIdTip => _v('searchDirectIdTip');

  // 设置页「搜索」分组。
  String get settingsSearch => _v('settingsSearch');
  String get settingsSearchOrder => _v('settingsSearchOrder');
  String get settingsSearchTime => _v('settingsSearchTime');
  String get settingsSearchScope => _v('settingsSearchScope');
  String get settingsHistoryLimit => _v('settingsHistoryLimit');
  String historyLimitValue(int count) =>
      _v('historyLimitValue').replaceAll('{count}', '$count');
  String get settingsAutoComplete => _v('settingsAutoComplete');
  String get settingsAutoCompleteSubtitle => _v('settingsAutoCompleteSubtitle');
  String get settingsDirectWhenId => _v('settingsDirectWhenId');
  String get settingsDirectWhenIdSubtitle =>
      _v('settingsDirectWhenIdSubtitle');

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
  String shareSelection(int total, int selected) => _v('shareSelection')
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
  String commentMore(int shown, int total) => _v('commentMore')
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
  String errLineCode(int code) => _v('errLineCode').replaceAll('{code}', '$code');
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
  String get trackAdded => _v('trackAdded');
  String get trackRemoved => _v('trackRemoved');
  String get wholeAlbum => _v('wholeAlbum');
  String get noNotifications => _v('noNotifications');
  String get noBody => _v('noBody');
  String get notificationDetail => _v('notificationDetail');
    String get settingsPixiv => _v('settingsPixiv');
  String get pixivAccountStatus => _v('pixivAccountStatus');
  String get pixivLoggedInAs => _v('pixivLoggedInAs');
  String get pixivNotLoggedIn => _v('pixivNotLoggedIn');
  String get pixivImageSource => _v('pixivImageSource');
  String get pixivSourceOfficial => _v('pixivSourceOfficial');
  String get pixivQuality => _v('pixivQuality');
  String get pixivQualityOriginal => _v('pixivQualityOriginal');
  String get pixivQualityLarge => _v('pixivQualityLarge');
  String get pixivQualityMedium => _v('pixivQualityMedium');
  
  // ---- E-Hentai ----
  String get ehTitle => _v('ehTitle');
  String get ehRefresh => _v('ehRefresh');
  String get ehSearchHint => _v('ehSearchHint');
  String get ehSearchResultPrefix => _v('ehSearchResultPrefix');
  String get ehClearSearch => _v('ehClearSearch');
  String get ehTabLatest => _v('ehTabLatest');
  String get ehTabYesterday => _v('ehTabYesterday');
  String get ehTabMonth => _v('ehTabMonth');
  String get ehTabYear => _v('ehTabYear');
  String get ehTabAll => _v('ehTabAll');
  String get ehLoadMore => _v('ehLoadMore');
  String get ehNoResults => _v('ehNoResults');
  String get ehNoResultsHint => _v('ehNoResultsHint');
  String get ehDetailTitle => _v('ehDetailTitle');
  String get ehPages => _v('ehPages');
  String get ehRetry => _v('ehRetry');
  String get ehImageFailed => _v('ehImageFailed');
  String get ehDownload => _v('ehDownload');
  String get ehDownloading => _v('ehDownloading');
  String get ehDownloadDone => _v('ehDownloadDone');
  String get ehDownloadFail => _v('ehDownloadFail');
  String get ehDownloadRangeTitle => _v('ehDownloadRangeTitle');
  String get ehDownloadRangeHint => _v('ehDownloadRangeHint');
  String get ehDownloadStartPage => _v('ehDownloadStartPage');
  String get ehDownloadEndPage => _v('ehDownloadEndPage');
  String get ehDownloadCount => _v('ehDownloadCount');
  String get ehDownloadFormat => _v('ehDownloadFormat');
  String get ehDownloadRangeInvalid => _v('ehDownloadRangeInvalid');

  // ---- Pixiv ----
  String get pixivTitle => _v('pixivTitle');
  String get pixivCollections => _v('pixivCollections');
  String get pixivLogout => _v('pixivLogout');
  String get pixivLogoutTitle => _v('pixivLogoutTitle');
  String get pixivSearchHint => _v('pixivSearchHint');
  String get pixivSearchResultPrefix => _v('pixivSearchResultPrefix');
  String get pixivClearSearch => _v('pixivClearSearch');
  String get pixivTabRecommended => _v('pixivTabRecommended');
  String get pixivTabDaily => _v('pixivTabDaily');
  String get pixivTabWeekly => _v('pixivTabWeekly');
  String get pixivTabMonthly => _v('pixivTabMonthly');
  String get pixivTabRookie => _v('pixivTabRookie');
  String get pixivTabOriginal => _v('pixivTabOriginal');
  String get pixivLoadMore => _v('pixivLoadMore');
  String get pixivNoResults => _v('pixivNoResults');
  String get pixivNoResultsHint => _v('pixivNoResultsHint');
  String get pixivLoginTitle => _v('pixivLoginTitle');
  String get pixivLoginHint => _v('pixivLoginHint');
  String get pixivTokenHint => _v('pixivTokenHint');
  String get pixivTokenGuide => _v('pixivTokenGuide');
  String get pixivTokenRequired => _v('pixivTokenRequired');
  String get pixivLoginButton => _v('pixivLoginButton');
  String get pixivGuestLogin => _v('pixivGuestLogin');
  String get pixivGuestHint => _v('pixivGuestHint');
  String get pixivLoggingIn => _v('pixivLoggingIn');
  /// Token 取得教學頁：標題 / 步驟（每行「標題|內容」）/ 複製授權網址 / 提示。
  String get pixivGuideTitle => _v('pixivGuideTitle');
  String get pixivGuideSteps => _v('pixivGuideSteps');
  String get pixivGuideCopyUrl => _v('pixivGuideCopyUrl');
  String get pixivGuideCopied => _v('pixivGuideCopied');
  String get pixivGuideNote => _v('pixivGuideNote');
  String get pixivWorkTitle => _v('pixivWorkTitle');
  String get pixivAuthor => _v('pixivAuthor');
  String get pixivFollow => _v('pixivFollow');
  String get pixivUnfollow => _v('pixivUnfollow');
  String get pixivFollowed => _v('pixivFollowed');
  String get pixivUnfollowed => _v('pixivUnfollowed');
  String get pixivBookmark => _v('pixivBookmark');
  String get pixivBookmarkAdded => _v('pixivBookmarkAdded');
  String get pixivBookmarkRemoved => _v('pixivBookmarkRemoved');
  String get pixivDownload => _v('pixivDownload');
  String get pixivDownloaded => _v('pixivDownloaded');
  String get pixivDownloadAll => _v('pixivDownloadAll');
  String get pixivDownloading => _v('pixivDownloading');
  String get pixivDownloadDone => _v('pixivDownloadDone');
  String get pixivDownloadFailed => _v('pixivDownloadFailed');
  String get pixivDownloadFormat => _v('pixivDownloadFormat');
  String get pixivDownloadFormatHint => _v('pixivDownloadFormatHint');
  String get pixivDownloadConcurrency => _v('pixivDownloadConcurrency');
  String get pixivShowInGallery => _v('pixivShowInGallery');
  String get pixivShowInGalleryHint => _v('pixivShowInGalleryHint');
  String get pixivLocalFavAdd => _v('pixivLocalFavAdd');
  String get pixivLocalFavRemove => _v('pixivLocalFavRemove');
  String get pixivLocalFavAdded => _v('pixivLocalFavAdded');
  String get pixivLocalFavRemoved => _v('pixivLocalFavRemoved');
  String get pixivNoImages => _v('pixivNoImages');
  String get pixivTabFavorites => _v('pixivTabFavorites');
  String get pixivTabDownloads => _v('pixivTabDownloads');
  String get pixivNoFavorites => _v('pixivNoFavorites');
  String get pixivNoFavoritesHint => _v('pixivNoFavoritesHint');
  String get pixivNoDownloads => _v('pixivNoDownloads');
  String get pixivNoDownloadsHint => _v('pixivNoDownloadsHint');
  String get pixivFileMissing => _v('pixivFileMissing');

  // 扩展设置 / 微调
  String get settingsGlassTuning => _v('settingsGlassTuning');
  String get settingsGlassTuningHint => _v('settingsGlassTuningHint');
  String get tuneReset => _v('tuneReset');
  String get tuneSaved => _v('tuneSaved');
  String get tuneInvalid => _v('tuneInvalid');
  String get tuneCustom => _v('tuneCustom');
  String get settingsGifAutoPlay => _v('settingsGifAutoPlay');
  String get settingsGifAutoPlayHint => _v('settingsGifAutoPlayHint');
  String get settingsExtended => _v('settingsExtended');
  String get extReaderPrefetch => _v('extReaderPrefetch');
  String get extDownloadConcurrency => _v('extDownloadConcurrency');
  String get extCardDensity => _v('extCardDensity');
  String get extAnimationScale => _v('extAnimationScale');
  String get extPageCacheLimit => _v('extPageCacheLimit');

  String albumIdLabel(String id) =>
      _v('albumIdLabel').replaceAll('{id}', id);
  String albumIdCopied(String id) =>
      _v('albumIdCopied').replaceAll('{id}', id);
  String chaptersFailed(String error) =>
      _v('chaptersFailed').replaceAll('{error}', error);
  String wholeAlbumPages(int count) =>
      _v('wholeAlbumPages').replaceAll('{count}', '$count');
  String loadFailed(String error) => _v('loadFailed').replaceAll('{error}', error);
  String refreshFailed(String error) =>
      _v('refreshFailed').replaceAll('{error}', error);
}

const Map<String, String> _zhHans = <String, String>{
  'retry': '重试',
  'loading': '加载中',
  'cancel': '取消',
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
  'settingsLowPerfSubtitle': '关闭液态玻璃特效；设备不支持 shader 或耗电时可开启',
  'lowPerfOn': '已开启低性能模式，液态玻璃特效已关闭',
  'settingsGlassQuality': '玻璃品质',
  'glassQualityStandard': '省电',
  'glassQualityUltra': '完整',
  'glassQualityStandardHint': '省电档：关闭色散与局部磨砂，更流畅、不易发热（推荐）',
  'glassQualityUltraHint': '完整档：色散 + 磨砂 + 折射全开，效果华丽但更耗电',
  'glassQualityUltraWarn': '已切换到完整档，耗电与发热会增加；日常使用建议省电档。',
  'glassQualityExtreme': '极致',
  'glassQualityExtremeHint': '理论最大采光：模糊/折射/色散全部推到上限并超采样，超级耗电发热卡顿，仅限展示。',
  'glassQualityExtremeWarn': '已切换到极致档，设备会明显发烫、耗电飙升且卡顿，仅限展示。',
  'glassQualityExtremeConfirmTitle': '确定开启极致画质？',
  'glassQualityExtremeConfirmBody': '极致档会忽略省电设定、以 1.5 倍分辨率超采样，并把所有 Shader 效果推到上限。设备会严重发热、耗电与卡顿。确定继续？',
  'glassQualitySupreme': '超级',
  'glassQualitySupremeHint': '超级画质：极致之上再翻倍，以 3 倍分辨率超采样、2 倍清晰度，清晰度约为极致的两倍。极度耗电发热卡顿，仅限展示。',
  'glassQualitySupremeWarn': '已切换到超级档，清晰度约为极致两倍，设备会剧烈发烫、耗电与卡顿，仅限展示。',
  'glassQualitySupremeConfirmTitle': '确定开启超级画质？',
  'glassQualitySupremeConfirmBody': '超级档会以 3 倍分辨率超采样（极致的 2 倍清晰度），并把所有 Shader 效果再放大一档。设备会剧烈发热、耗电飙升且严重卡顿，仅限展示。确定继续？',
  'glassQualityUltimate': '终极',
  'glassQualityUltimateHint': '终极画质：渲染量约为极致的 10 倍（4.74 倍分辨率超采样 + shader 全推极限），清晰度最高。极度耗电发热卡顿，仅限展示。',
  'glassQualityUltimateWarn': '已切换到终极档，渲染量约为极致 10 倍，设备会剧烈发烫、耗电与卡顿，仅限展示。',
  'glassQualityUltimateConfirmTitle': '确定开启终极画质？',
  'glassQualityUltimateConfirmBody': '终极档会以约 4.74 倍分辨率超采样（像素量约为极致的 10 倍），并把所有 Shader 效果推到极限。设备会剧烈发热、耗电飙升且严重卡顿，仅限展示。确定继续？',
  'settingsCaptureDpr': '背景捕获精度',
  'settingsCaptureDprHint': '无损提速：降低背景捕获分辨率让玻璃更流畅，折射/色散等效果不变',
  'captureDpr25': '2.5x 超采样',
  'captureDpr2': '2x 推荐',
  'captureDpr15': '1.5x 省电',
  'captureDprOff': '原始',
  'settingsGlassStatus': '玻璃渲染状态',
  'glassStatusOff': '已关闭（低性能模式）',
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
  'offlineSourcePixiv': 'Pixiv 下载',
  'offlineSourceEhentai': 'E 站下载',
  'offlinePagesDone': '已下载 {count} 张',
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
  'offlineCancelled': '已取消',
  'offlineFailed': '失败：{error}',
  'offlineRead': '阅读',
  'offlineShare': '分享',
  'offlinePreview': '预览',
  'offlinePreviewLoading': '正在读取图片…',
  'offlinePreviewEmpty': '没有可预览的图片',
  'offlinePreviewPage': '{current} / {total} 页',
  'offlineRemove': '移除',
  'readerLoadingChapter': '正在加载章节…',
  'readerNoPages': '该章节没有可显示的页面',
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
  // 搜索筛选
  'searchFilter': '筛选',
  'searchOrder': '排序',
  'searchTime': '时间',
  'searchScope': '范围',
  'searchFilterHint': '设置搜索的排序、时间与范围',
  'searchReset': '重置',
  'searchDirectIdTip': '已识别为作品号，正在直达作品页',
  'searchOrderLatest': '最新',
  'searchOrderViews': '最多浏览',
  'searchOrderLikes': '最多喜欢',
  'searchOrderPictures': '最多图片',
  'searchOrderComments': '最多评论',
  'searchTimeAll': '全部时间',
  'searchTimeToday': '今天',
  'searchTimeWeek': '本周',
  'searchTimeMonth': '本月',
  'searchScopeAll': '全站',
  'searchScopeWork': '作品名',
  'searchScopeAuthor': '作者',
  'searchScopeTag': '标签',
  'searchScopeActor': '角色',
  // 设置页搜索分组
  'settingsSearch': '搜索',
  'settingsSearchOrder': '默认排序',
  'settingsSearchTime': '默认时间范围',
  'settingsSearchScope': '默认搜索范围',
  'settingsHistoryLimit': '搜索历史条数',
  'historyLimitValue': '最多保留 {count} 条',
  'settingsAutoComplete': '搜索补全建议',
  'settingsAutoCompleteSubtitle': '输入时按历史记录给出建议',
  'settingsDirectWhenId': '作品号直达',
  'settingsDirectWhenIdSubtitle': '输入纯 JM 号时直接打开作品页',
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
  'settingsPixiv': 'Pixiv 画廊',
  'pixivAccountStatus': '账号状态',
  'pixivLoggedInAs': '已登录：',
  'pixivNotLoggedIn': '未登录（在 Pixiv 页签登录）',
  'pixivImageSource': '图片源',
  'pixivSourceOfficial': '官方',
  'pixivQuality': '预览画质',
  'pixivQualityOriginal': '原图',
  'pixivQualityLarge': '大图',
  'pixivQualityMedium': '中图',
  'ehTitle': 'E-Hentai 画廊',
  'ehRefresh': '刷新',
  'ehSearchHint': '搜索标题 / 标签，如 language:chinese',
  'ehSearchResultPrefix': '搜索：',
  'ehClearSearch': '清除搜索',
  'ehTabLatest': '最新',
  'ehTabYesterday': '昨日榜',
  'ehTabMonth': '月榜',
  'ehTabYear': '年榜',
  'ehTabAll': '总榜',
  'ehLoadMore': '加载更多',
  'ehNoResults': '没有找到画廊',
  'ehNoResultsHint': '换个关键词或榜单试试，若持续为空请检查网络',
  'ehDetailTitle': '画廊详情',
  'ehPages': '页',
  'ehRetry': '重试',
  'ehImageFailed': '图片加载失败',
  'ehDownload': '下载',
  'ehDownloading': '下载中',
  'ehDownloadDone': '下载完成',
  'ehDownloadFail': '下载失败',
  'ehDownloadRangeTitle': '选择下载范围',
  'ehDownloadRangeHint': '部分画廊有上万页，建议指定范围避免一次下载过多。留空表示全部。',
  'ehDownloadStartPage': '起始页',
  'ehDownloadEndPage': '结束页',
  'ehDownloadCount': '共 {n} 页',
  'ehDownloadFormat': '下载格式（与 Pixiv 共用）',
  'ehDownloadRangeInvalid': '范围无效，需在 1 – {max} 之间且起始不大于结束',
  'pixivTitle': 'Pixiv 画廊',
  'pixivCollections': '本地收藏',
  'pixivLogout': '退出登录',
  'pixivLogoutTitle': '确定退出 Pixiv 登录？',
  'pixivSearchHint': '搜索作品 / 标签 / 画师',
  'pixivSearchResultPrefix': '搜索结果：',
  'pixivClearSearch': '清除搜索',
  'pixivTabRecommended': '推荐',
  'pixivTabDaily': '日榜',
  'pixivTabWeekly': '周榜',
  'pixivTabMonthly': '月榜',
  'pixivTabRookie': '新人',
  'pixivTabOriginal': '原创',
  'pixivLoadMore': '加载更多',
  'pixivNoResults': '没有找到作品',
  'pixivNoResultsHint': '换个关键词或榜单试试',
  'pixivLoginTitle': '登录 Pixiv',
  'pixivLoginHint': '使用 refresh_token 登录（与第三方 Pixiv 客户端相同）',
  'pixivTokenHint': '粘贴 refresh_token',
  'pixivTokenGuide': '获取方式：浏览器登录 Pixiv → OAuth 授权取得 code → 用官方 client_id/secret 换取 refresh_token。token 仅保存在本机。',
  'pixivTokenRequired': '请输入 refresh_token',
  'pixivLoginButton': '登录',
  'pixivGuestLogin': '以访客身份浏览（免登录）',
  'pixivGuestHint': '免登录可看榜单/搜索/详情/收藏/下载；官方收藏与追踪需登录。',
  'pixivLoggingIn': '登录中…',
  'pixivGuideTitle': '如何取得 refresh_token',
  'pixivGuideSteps': '1|在本机浏览器打开 Pixiv 并登录你的账号。\n2|点下方「复制授权网址」，粘贴到浏览器地址栏打开。\n3|页面会跳到 Pixiv 授权页，点「许可 / Authorize」。\n4|浏览器跳到 localhost 后，地址栏会出现 ?code=xxxx，把这串 code 复制下来。\n5|把 code 发给能提供 token 兑换的 OAuth 工具/服务，用 client_id 换取 refresh_token（见下方参数）。\n6|回到 App 的 Pixiv 登录页，粘贴 refresh_token 完成登录。',
  'pixivGuideCopyUrl': '复制 OAuth 授权网址',
  'pixivGuideCopied': '已复制到剪贴簿，请粘贴到浏览器打开',
  'pixivGuideNote': '授权网址使用本 App 内置的公开 client_id。code 与 token 只在本机处理，请勿分享给你的 refresh_token。若不想折腾，可直接用「访客浏览」看榜单/搜索/详情。',
  'pixivWorkTitle': '作品详情',
  'pixivAuthor': '画师',
  'pixivFollow': '关注',
  'pixivUnfollow': '取消关注',
  'pixivFollowed': '已关注',
  'pixivUnfollowed': '已取消关注',
  'pixivBookmark': '收藏',
  'pixivBookmarkAdded': '已加入官方收藏',
  'pixivBookmarkRemoved': '已取消官方收藏',
  'pixivDownload': '下载原图',
  'pixivDownloaded': '已保存到本地',
  'pixivDownloadAll': '下载全部页',
  'pixivDownloading': '正在下载',
  'pixivDownloadDone': '已下载全部页',
  'pixivDownloadFailed': '下载失败，请重试',
  'pixivDownloadFormat': '下载格式',
  'pixivDownloadFormatHint': '自动转换格式；保留原图最快无损',
  'pixivDownloadConcurrency': '下载并发数',
  'pixivShowInGallery': '显示在系统相册',
  'pixivShowInGalleryHint': '关闭时用 .nomedia 隐藏，不在相册出现',
  'pixivLocalFavAdd': '本地收藏',
  'pixivLocalFavRemove': '移除本地收藏',
  'pixivLocalFavAdded': '已加入本地收藏',
  'pixivLocalFavRemoved': '已移除本地收藏',
  'pixivNoImages': '没有图片',
  'pixivTabFavorites': '本地收藏',
  'pixivTabDownloads': '已下载',
  'pixivNoFavorites': '还没有本地收藏',
  'pixivNoFavoritesHint': '在作品详情点「本地收藏」即可加入',
  'pixivNoDownloads': '还没有下载',
  'pixivNoDownloadsHint': '在作品详情点「下载原图」即可保存',
  'pixivFileMissing': '文件已不存在',
  'tuneCustom': '已自定义',
  'tuneCustomBody': '当前使用自定义参数',
  'tuneBlur': '模糊',
  'tuneHazeBlur': '磨砂',
  'tuneRefraction': '折射',
  'tuneBevel': '倒角',
  'tuneSaturation': '饱和度',
  'tuneBrightness': '亮度',
  'tuneDispersion': '色散',
  'settingsGlassTuning': '玻璃参数微调',
  'settingsGlassTuningHint': '手动调整玻璃效果，数值自动限制在安全范围（防炸）',
  'tuneReset': '重置默认',
  'tuneSaved': '已保存',
  'tuneInvalid': '部分输入无效，已按安全值处理',
  'settingsGifAutoPlay': 'GIF 自动播放',
  'settingsGifAutoPlayHint': '阅读漫画时自动播放 GIF 动图',
  'settingsExtended': '更多参数',
  'extReaderPrefetch': '预加载页数',
  'extDownloadConcurrency': '下载并发数',
  'extCardDensity': '卡片密度',
  'extAnimationScale': '动画速度',
  'extPageCacheLimit': '图片缓存上限',
};

const Map<String, String> _zhHant = <String, String>{
  'retry': '重試',
  'loading': '載入中',
  'cancel': '取消',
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
  'settingsLowPerfSubtitle': '關閉液態玻璃特效；裝置不支援 shader 或耗電時可開啟',
  'lowPerfOn': '已開啟低效能模式，液態玻璃特效已關閉',
  'settingsGlassQuality': '玻璃品質',
  'glassQualityStandard': '省電',
  'glassQualityUltra': '完整',
  'glassQualityStandardHint': '省電檔：關閉色散與局部磨砂，更流暢、不易發熱（建議）',
  'glassQualityUltraHint': '完整檔：色散 + 磨砂 + 折射全開，效果華麗但更耗電',
  'glassQualityUltraWarn': '已切換到完整檔，耗電與發熱會增加；日常使用建議省電檔。',
  'glassQualityExtreme': '極致',
  'glassQualityExtremeHint': '理論最大採光：模糊/折射/色散全部推到上限並超採樣，超級耗電發熱卡頓，僅限展示。',
  'glassQualityExtremeWarn': '已切換到極致檔，設備會明顯發燙、耗電飆升且卡頓，僅限展示。',
  'glassQualityExtremeConfirmTitle': '確定開啟極致畫質？',
  'glassQualityExtremeConfirmBody': '極致檔會忽略省電設定、以 1.5 倍解析度超採樣，並把所有 Shader 效果推到上限。_device_ 會嚴重發熱、耗電與卡頓。確定繼續？',
  'glassQualitySupreme': '超級',
  'glassQualitySupremeHint': '超級畫質：極致之上再翻倍，以 3 倍解析度超採樣、2 倍清晰度，清晰度約為極致的兩倍。極度耗電發熱卡頓，僅限展示。',
  'glassQualitySupremeWarn': '已切換到超級檔，清晰度約為極致兩倍，設備會劇烈發燙、耗電與卡頓，僅限展示。',
  'glassQualitySupremeConfirmTitle': '確定開啟超級畫質？',
  'glassQualitySupremeConfirmBody': '超級檔會以 3 倍解析度超採樣（極致的 2 倍清晰度），並把所有 Shader 效果再放大一檔。_device_ 會劇烈發熱、耗電飆升且嚴重卡頓，僅限展示。確定繼續？',
  'glassQualityUltimate': '終極',
  'glassQualityUltimateHint': '終極畫質：渲染量約為極致的 10 倍（4.74 倍解析度超採樣 + shader 全推極限），清晰度最高。極度耗電發熱卡頓，僅限展示。',
  'glassQualityUltimateWarn': '已切換到終極檔，渲染量約為極致 10 倍，設備會劇烈發燙、耗電與卡頓，僅限展示。',
  'glassQualityUltimateConfirmTitle': '確定開啟終極畫質？',
  'glassQualityUltimateConfirmBody': '終極檔會以約 4.74 倍解析度超採樣（像素量約為極致的 10 倍），並把所有 Shader 效果推到極限。_device_ 會劇烈發熱、耗電飆升且嚴重卡頓，僅限展示。確定繼續？',
  'settingsCaptureDpr': '背景擷取精度',
  'settingsCaptureDprHint': '無損提速：降低背景擷取解析度讓玻璃更流暢，折射/色散等效果不變',
  'captureDpr25': '2.5x 超採樣',
  'captureDpr2': '2x 建議',
  'captureDpr15': '1.5x 省電',
  'captureDprOff': '原始',
  'settingsGlassStatus': '玻璃渲染狀態',
  'glassStatusOff': '已關閉（低效能模式）',
  'settingsLines': '線路',
  'settingsCurrentLine': '目前線路',
  'settingsNotConnected': '尚未連線',
  'settingsDownload': '下載',
  'settingsShowInGallery': '在相簿中顯示',
  'settingsShowInGallerySubtitle': '開啟後離線漫畫會出現在系統相簿；關閉則隱藏',
  'galleryOn': '離線漫畫已加入相簿',
  'galleryOff': '離線漫畫已從相簿隱藏',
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
  'offlineSourcePixiv': 'Pixiv 下載',
  'offlineSourceEhentai': 'E 站下載',
  'offlinePagesDone': '已下載 {count} 張',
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
  'offlineCancelled': '已取消',
  'offlineFailed': '失敗：{error}',
  'offlineRead': '閱讀',
  'offlineShare': '分享',
  'offlinePreview': '預覽',
  'offlinePreviewLoading': '正在讀取圖片…',
  'offlinePreviewEmpty': '沒有可預覽的圖片',
  'offlinePreviewPage': '{current} / {total} 頁',
  'offlineRemove': '移除',
  'readerLoadingChapter': '正在載入章節…',
  'readerNoPages': '該章節沒有可顯示的頁面',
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
  // 搜尋篩選
  'searchFilter': '篩選',
  'searchOrder': '排序',
  'searchTime': '時間',
  'searchScope': '範圍',
  'searchFilterHint': '設定搜尋的排序、時間與範圍',
  'searchReset': '重設',
  'searchDirectIdTip': '已辨識為作品號，正在直達作品頁',
  'searchOrderLatest': '最新',
  'searchOrderViews': '最多瀏覽',
  'searchOrderLikes': '最多喜歡',
  'searchOrderPictures': '最多圖片',
  'searchOrderComments': '最多評論',
  'searchTimeAll': '全部時間',
  'searchTimeToday': '今天',
  'searchTimeWeek': '本週',
  'searchTimeMonth': '本月',
  'searchScopeAll': '全站',
  'searchScopeWork': '作品名',
  'searchScopeAuthor': '作者',
  'searchScopeTag': '標籤',
  'searchScopeActor': '角色',
  // 設定頁搜尋分組
  'settingsSearch': '搜尋',
  'settingsSearchOrder': '預設排序',
  'settingsSearchTime': '預設時間範圍',
  'settingsSearchScope': '預設搜尋範圍',
  'settingsHistoryLimit': '搜尋紀錄筆數',
  'historyLimitValue': '最多保留 {count} 筆',
  'settingsAutoComplete': '搜尋補全建議',
  'settingsAutoCompleteSubtitle': '輸入時依照紀錄給出建議',
  'settingsDirectWhenId': '作品號直達',
  'settingsDirectWhenIdSubtitle': '輸入純 JM 號時直接開啟作品頁',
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
  'settingsPixiv': 'Pixiv 畫廊',
  'pixivAccountStatus': '帳號狀態',
  'pixivLoggedInAs': '已登入：',
  'pixivNotLoggedIn': '未登入（在 Pixiv 分頁登入）',
  'pixivImageSource': '圖片源',
  'pixivSourceOfficial': '官方',
  'pixivQuality': '預覽畫質',
  'pixivQualityOriginal': '原圖',
  'pixivQualityLarge': '大圖',
  'pixivQualityMedium': '中圖',
  'ehTitle': 'E-Hentai 畫廊',
  'ehRefresh': '重新整理',
  'ehSearchHint': '搜尋標題 / 標籤，如 language:chinese',
  'ehSearchResultPrefix': '搜尋：',
  'ehClearSearch': '清除搜尋',
  'ehTabLatest': '最新',
  'ehTabYesterday': '昨日榜',
  'ehTabMonth': '月榜',
  'ehTabYear': '年榜',
  'ehTabAll': '總榜',
  'ehLoadMore': '載入更多',
  'ehNoResults': '找不到畫廊',
  'ehNoResultsHint': '試試其他關鍵詞或榜單，若持續空白請檢查網路',
  'ehDetailTitle': '畫廊詳情',
  'ehPages': '頁',
  'ehRetry': '重試',
  'ehImageFailed': '圖片載入失敗',
  'ehDownload': '下載',
  'ehDownloading': '下載中',
  'ehDownloadDone': '下載完成',
  'ehDownloadFail': '下載失敗',
  'ehDownloadRangeTitle': '選擇下載範圍',
  'ehDownloadRangeHint': '部分畫廊有上萬頁，建議指定範圍避免一次下載過多。留空表示全部。',
  'ehDownloadStartPage': '起始頁',
  'ehDownloadEndPage': '結束頁',
  'ehDownloadCount': '共 {n} 頁',
  'ehDownloadFormat': '下載格式（與 Pixiv 共用）',
  'ehDownloadRangeInvalid': '範圍無效，需在 1 – {max} 之間且起始不大於結束',
  'pixivTitle': 'Pixiv 畫廊',
  'pixivCollections': '本地收藏',
  'pixivLogout': '登出',
  'pixivLogoutTitle': '確定登出 Pixiv？',
  'pixivSearchHint': '搜尋作品 / 標籤 / 畫師',
  'pixivSearchResultPrefix': '搜尋結果：',
  'pixivClearSearch': '清除搜尋',
  'pixivTabRecommended': '推薦',
  'pixivTabDaily': '日榜',
  'pixivTabWeekly': '週榜',
  'pixivTabMonthly': '月榜',
  'pixivTabRookie': '新人',
  'pixivTabOriginal': '原創',
  'pixivLoadMore': '載入更多',
  'pixivNoResults': '找不到作品',
  'pixivNoResultsHint': '試試其他關鍵詞或榜單',
  'pixivLoginTitle': '登入 Pixiv',
  'pixivLoginHint': '使用 refresh_token 登入（與第三方 Pixiv 用戶端相同）',
  'pixivTokenHint': '貼上 refresh_token',
  'pixivTokenGuide': '取得方式：瀏覽器登入 Pixiv → OAuth 授權取得 code → 用官方 client_id/secret 換取 refresh_token。token 僅保存在本機。',
  'pixivTokenRequired': '請輸入 refresh_token',
  'pixivLoginButton': '登入',
  'pixivGuestLogin': '以訪客身份瀏覽（免登入）',
  'pixivGuestHint': '免登入可看榜單/搜尋/詳情/收藏/下載；官方收藏與追蹤需登入。',
  'pixivLoggingIn': '登入中…',
  'pixivGuideTitle': '如何取得 refresh_token',
  'pixivGuideSteps': '1|在本機瀏覽器開啟 Pixiv 並登入你的帳號。\n2|點下方「複製授權網址」，貼到瀏覽器網址列開啟。\n3|頁面會跳到 Pixiv 授權頁，點「許可 / Authorize」。\n4|瀏覽器跳到 localhost 後，網址列會出現 ?code=xxxx，把這串 code 複製下來。\n5|把 code 交給可兌換 token 的 OAuth 工具/服務，用 client_id 換取 refresh_token（參數見下方）。\n6|回到 App 的 Pixiv 登入頁，貼上 refresh_token 完成登入。',
  'pixivGuideCopyUrl': '複製 OAuth 授權網址',
  'pixivGuideCopied': '已複製到剪貼簿，請貼到瀏覽器開啟',
  'pixivGuideNote': '授權網址使用本 App 內建的公開 client_id。code 與 token 只在本機處理，請勿分享你的 refresh_token。若不想折騰，可直接用「訪客瀏覽」看榜單/搜尋/詳情。',
  'pixivWorkTitle': '作品詳情',
  'pixivAuthor': '畫師',
  'pixivFollow': '關注',
  'pixivUnfollow': '取消關注',
  'pixivFollowed': '已關注',
  'pixivUnfollowed': '已取消關注',
  'pixivBookmark': '收藏',
  'pixivBookmarkAdded': '已加入官方收藏',
  'pixivBookmarkRemoved': '已取消官方收藏',
  'pixivDownload': '下載原圖',
  'pixivDownloaded': '已儲存到本地',
  'pixivDownloadAll': '下載全部頁',
  'pixivDownloading': '正在下載',
  'pixivDownloadDone': '已下載全部頁',
  'pixivDownloadFailed': '下載失敗，請重試',
  'pixivDownloadFormat': '下載格式',
  'pixivDownloadFormatHint': '自動轉換格式；保留原圖最快無損',
  'pixivDownloadConcurrency': '下載並發數',
  'pixivShowInGallery': '顯示在系統相簿',
  'pixivShowInGalleryHint': '關閉時用 .nomedia 隱藏，不在相簿出現',
  'pixivLocalFavAdd': '本地收藏',
  'pixivLocalFavRemove': '移除本地收藏',
  'pixivLocalFavAdded': '已加入本地收藏',
  'pixivLocalFavRemoved': '已移除本地收藏',
  'pixivNoImages': '沒有圖片',
  'pixivTabFavorites': '本地收藏',
  'pixivTabDownloads': '已下載',
  'pixivNoFavorites': '還沒有本地收藏',
  'pixivNoFavoritesHint': '在作品詳情點「本地收藏」即可加入',
  'pixivNoDownloads': '還沒有下載',
  'pixivNoDownloadsHint': '在作品詳情點「下載原圖」即可儲存',
  'pixivFileMissing': '檔案已不存在',
  'tuneCustom': '已自訂',
  'tuneCustomBody': '目前使用自訂參數',
  'tuneBlur': '模糊',
  'tuneHazeBlur': '磨砂',
  'tuneRefraction': '折射',
  'tuneBevel': '倒角',
  'tuneSaturation': '飽和度',
  'tuneBrightness': '亮度',
  'tuneDispersion': '色散',
  'settingsGlassTuning': '玻璃參數微調',
  'settingsGlassTuningHint': '手動調整玻璃效果，數值自動限制在安全範圍（防炸）',
  'tuneReset': '重置預設',
  'tuneSaved': '已儲存',
  'tuneInvalid': '部分輸入無效，已按安全值處理',
  'settingsGifAutoPlay': 'GIF 自動播放',
  'settingsGifAutoPlayHint': '閱讀漫畫時自動播放 GIF 動圖',
  'settingsExtended': '更多參數',
  'extReaderPrefetch': '預載入頁數',
  'extDownloadConcurrency': '下載並發數',
  'extCardDensity': '卡片密度',
  'extAnimationScale': '動畫速度',
  'extPageCacheLimit': '圖片快取上限',
};

const Map<String, String> _en = <String, String>{
  'retry': 'Retry',
  'loading': 'Loading',
  'cancel': 'Cancel',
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
      'Turns off liquid glass effects. Enable it if the device has no shader '
          'support or the battery matters more',
  'lowPerfOn': 'Low performance mode on, liquid glass disabled',
  'settingsGlassQuality': 'Glass quality',
  'glassQualityStandard': 'Battery saver',
  'glassQualityUltra': 'Full',
  'glassQualityStandardHint': 'Saver: turns off dispersion and local frost for smoother, cooler rendering (recommended)',
  'glassQualityUltraHint': 'Full: dispersion + frost + refraction all on; gorgeous but uses more power',
  'glassQualityUltraWarn': 'Switched to Full quality. Higher power draw and heat; Battery saver is recommended for daily use.',
  'glassQualityExtreme': 'Extreme',
  'glassQualityExtremeHint': 'Max theoretical light: blur/refraction/dispersion pushed to the limit with 1.5x supersampling. Extremely power-hungry; demo only.',
  'glassQualityExtremeWarn': 'Extreme quality on. Your device will heat up, drain fast and lag. Demo only.',
  'glassQualityExtremeConfirmTitle': 'Enable Extreme quality?',
  'glassQualityExtremeConfirmBody': 'Extreme ignores power saving, supersamples at 1.5x resolution and maxes every shader effect. Your device will heat up, drain fast and lag. Continue?',
  'glassQualitySupreme': 'Supreme',
  'glassQualitySupremeHint': 'Supreme: one tier above Extreme — 3x resolution supersampling, 2x the clarity of Extreme. Extremely power-hungry and hot; demo only.',
  'glassQualitySupremeWarn': 'Supreme quality on. Roughly twice Extreme\'s clarity; your device will get extremely hot, drain fast and lag badly. Demo only.',
  'glassQualitySupremeConfirmTitle': 'Enable Supreme quality?',
  'glassQualitySupremeConfirmBody': 'Supreme supersamples at 3x resolution (2x Extreme\'s clarity) and pushes every shader effect one tier further. Your device will get extremely hot, drain fast and lag badly. Demo only. Continue?',
  'glassQualityUltimate': 'Ultimate',
  'glassQualityUltimateHint': 'Ultimate: ~10x Extreme\'s render load (4.74x resolution supersampling + every shader maxed). Sharpest image. Extremely power-hungry and hot; demo only.',
  'glassQualityUltimateWarn': 'Ultimate quality on. ~10x Extreme\'s render load; your device will get extremely hot, drain fast and lag badly. Demo only.',
  'glassQualityUltimateConfirmTitle': 'Enable Ultimate quality?',
  'glassQualityUltimateConfirmBody': 'Ultimate supersamples at ~4.74x resolution (~10x Extreme\'s pixel count) and pushes every shader effect to the limit. Your device will get extremely hot, drain fast and lag badly. Demo only. Continue?',
  'settingsCaptureDpr': 'Backdrop capture detail',
  'settingsCaptureDprHint': 'Lossless speedup: lowers backdrop capture resolution for smoother glass; refraction, dispersion and all effects stay unchanged',
  'captureDpr25': '2.5x (supersample)',
  'captureDpr2': '2x (recommended)',
  'captureDpr15': '1.5x (saver)',
  'captureDprOff': 'Native',
  'settingsGlassStatus': 'Glass rendering',
  'glassStatusOff': 'Off (low performance mode)',
  'settingsLines': 'Endpoints',
  'settingsCurrentLine': 'Current endpoint',
  'settingsNotConnected': 'Not connected',
  'settingsDownload': 'Downloads',
  'settingsShowInGallery': 'Show in gallery',
  'settingsShowInGallerySubtitle':
      'Offline comics appear in the system gallery when on, hidden when off',
  'galleryOn': 'Offline comics added to gallery',
  'galleryOff': 'Offline comics hidden from gallery',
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
  'offlineSourcePixiv': 'Pixiv downloads',
  'offlineSourceEhentai': 'E-Hentai downloads',
  'offlinePagesDone': '{count} pages downloaded',
  'loadAlbum': 'Loading work…',
  'accountTitle': 'JM account',
  'accountSubtitle': 'Sign in to favorite, comment and sync your history',
  'accountField': 'Account / Email',
  'passwordField': 'Password',
  'showPassword': 'Show password',
  'hidePassword': 'Hide password',
  'accountMissing': 'Enter your account and password',
  'accountFootnote': 'Stays signed in; sign in again if the server expires the session',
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
  'logoutBody': 'Favoriting and commenting need you to sign in again after signing out.',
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
  'offlineCancelled': 'Cancelled',
  'offlineFailed': 'Failed: {error}',
  'offlineRead': 'Read',
  'offlineShare': 'Share',
  'offlinePreview': 'Preview',
  'offlinePreviewLoading': 'Loading images…',
  'offlinePreviewEmpty': 'No images to preview',
  'offlinePreviewPage': '{current} / {total}',
  'offlineRemove': 'Remove',
  'readerLoadingChapter': 'Loading chapter…',
  'readerNoPages': 'This chapter has no pages',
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
  // Search filters
  'searchFilter': 'Filter',
  'searchOrder': 'Sort',
  'searchTime': 'Time',
  'searchScope': 'Scope',
  'searchFilterHint': 'Set sort order, time range and search scope',
  'searchReset': 'Reset',
  'searchDirectIdTip': 'Recognized as an album ID, opening it directly',
  'searchOrderLatest': 'Latest',
  'searchOrderViews': 'Most viewed',
  'searchOrderLikes': 'Most liked',
  'searchOrderPictures': 'Most pictures',
  'searchOrderComments': 'Most commented',
  'searchTimeAll': 'All time',
  'searchTimeToday': 'Today',
  'searchTimeWeek': 'This week',
  'searchTimeMonth': 'This month',
  'searchScopeAll': 'All',
  'searchScopeWork': 'Title',
  'searchScopeAuthor': 'Author',
  'searchScopeTag': 'Tag',
  'searchScopeActor': 'Actor',
  // Settings: search group
  'settingsSearch': 'Search',
  'settingsSearchOrder': 'Default sort',
  'settingsSearchTime': 'Default time range',
  'settingsSearchScope': 'Default search scope',
  'settingsHistoryLimit': 'Search history limit',
  'historyLimitValue': 'Keep up to {count} entries',
  'settingsAutoComplete': 'Search suggestions',
  'settingsAutoCompleteSubtitle': 'Suggest from history while typing',
  'settingsDirectWhenId': 'Open album by ID',
  'settingsDirectWhenIdSubtitle': 'Open album page directly for a pure JM ID',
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
  'offlineReaderMissing': 'Downloaded pages are gone, the files may have been moved or deleted',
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
  'settingsPixiv': 'Pixiv Gallery',
  'pixivAccountStatus': 'Account status',
  'pixivLoggedInAs': 'Signed in as ',
  'pixivNotLoggedIn': 'Not signed in (sign in from the Pixiv tab)',
  'pixivImageSource': 'Image source',
  'pixivSourceOfficial': 'Official',
  'pixivQuality': 'Preview quality',
  'pixivQualityOriginal': 'Original',
  'pixivQualityLarge': 'Large',
  'pixivQualityMedium': 'Medium',
  'ehTitle': 'E-Hentai Gallery',
  'ehRefresh': 'Refresh',
  'ehSearchHint': 'Search title / tags, e.g. language:chinese',
  'ehSearchResultPrefix': 'Search: ',
  'ehClearSearch': 'Clear search',
  'ehTabLatest': 'Latest',
  'ehTabYesterday': 'Yesterday',
  'ehTabMonth': 'Month',
  'ehTabYear': 'Year',
  'ehTabAll': 'All time',
  'ehLoadMore': 'Load more',
  'ehNoResults': 'No galleries found',
  'ehNoResultsHint': 'Try another keyword or ranking; if still empty check network',
  'ehDetailTitle': 'Gallery details',
  'ehPages': 'pages',
  'ehRetry': 'Retry',
  'ehImageFailed': 'Failed to load image',
  'ehDownload': 'Download',
  'ehDownloading': 'Downloading',
  'ehDownloadDone': 'Done',
  'ehDownloadFail': 'Failed',
  'ehDownloadRangeTitle': 'Choose download range',
  'ehDownloadRangeHint': 'Some galleries have tens of thousands of pages. Set a range to avoid huge downloads. Leave blank for all.',
  'ehDownloadStartPage': 'Start page',
  'ehDownloadEndPage': 'End page',
  'ehDownloadCount': '{n} pages',
  'ehDownloadFormat': 'Format (shared with Pixiv)',
  'ehDownloadRangeInvalid': 'Invalid range: must be 1 – {max} and start ≤ end',
  'pixivTitle': 'Pixiv Gallery',
  'pixivCollections': 'Local Favorites',
  'pixivLogout': 'Log out',
  'pixivLogoutTitle': 'Log out of Pixiv?',
  'pixivSearchHint': 'Search works / tags / artists',
  'pixivSearchResultPrefix': 'Results: ',
  'pixivClearSearch': 'Clear search',
  'pixivTabRecommended': 'Recommended',
  'pixivTabDaily': 'Daily',
  'pixivTabWeekly': 'Weekly',
  'pixivTabMonthly': 'Monthly',
  'pixivTabRookie': 'Rookie',
  'pixivTabOriginal': 'Original',
  'pixivLoadMore': 'Load more',
  'pixivNoResults': 'No works found',
  'pixivNoResultsHint': 'Try another keyword or ranking',
  'pixivLoginTitle': 'Sign in to Pixiv',
  'pixivLoginHint': 'Sign in with a refresh_token (same as other Pixiv clients)',
  'pixivTokenHint': 'Paste refresh_token',
  'pixivTokenGuide': 'How to get it: sign in to Pixiv in a browser → authorize OAuth for a code → exchange with official client_id/secret for a refresh_token. Stored locally only.',
  'pixivTokenRequired': 'Enter a refresh_token',
  'pixivLoginButton': 'Sign in',
  'pixivGuestLogin': 'Browse as guest (no login)',
  'pixivGuestHint': 'Guest can view ranking/search/detail/favorites/download; official bookmarks need login.',
  'pixivLoggingIn': 'Signing in…',
  'pixivGuideTitle': 'How to get a refresh_token',
  'pixivGuideSteps': '1|Open Pixiv in your browser and sign in to your account.\n2|Tap "Copy auth URL" below, paste it into the browser address bar and open.\n3|You will land on the Pixiv authorize page — tap "Authorize".\n4|After redirect to localhost, the address bar shows ?code=xxxx — copy that code.\n5|Exchange the code for a refresh_token using an OAuth tool/service and the client_id below.\n6|Back in the app Pixiv login page, paste the refresh_token to sign in.',
  'pixivGuideCopyUrl': 'Copy OAuth auth URL',
  'pixivGuideCopied': 'Copied to clipboard — paste it into your browser to open',
  'pixivGuideNote': 'The auth URL uses this app\'s built-in public client_id. The code and token are handled locally only — never share your refresh_token. If you prefer to skip this, use "Browse as guest" for ranking/search/detail.',
  'pixivWorkTitle': 'Work details',
  'pixivAuthor': 'Artist',
  'pixivFollow': 'Follow',
  'pixivUnfollow': 'Unfollow',
  'pixivFollowed': 'Followed',
  'pixivUnfollowed': 'Unfollowed',
  'pixivBookmark': 'Bookmark',
  'pixivBookmarkAdded': 'Added to bookmarks',
  'pixivBookmarkRemoved': 'Removed from bookmarks',
  'pixivDownload': 'Download original',
  'pixivDownloaded': 'Saved locally',
  'pixivDownloadAll': 'Download all pages',
  'pixivDownloading': 'Downloading',
  'pixivDownloadDone': 'All pages downloaded',
  'pixivDownloadFailed': 'Download failed, please retry',
  'pixivDownloadFormat': 'Download format',
  'pixivDownloadFormatHint': 'Auto-convert format; Keep is fastest & lossless',
  'pixivDownloadConcurrency': 'Download concurrency',
  'pixivShowInGallery': 'Show in system gallery',
  'pixivShowInGalleryHint': 'Off uses .nomedia to hide from gallery',
  'pixivLocalFavAdd': 'Local favorite',
  'pixivLocalFavRemove': 'Remove local favorite',
  'pixivLocalFavAdded': 'Added to local favorites',
  'pixivLocalFavRemoved': 'Removed from local favorites',
  'pixivNoImages': 'No images',
  'pixivTabFavorites': 'Favorites',
  'pixivTabDownloads': 'Downloads',
  'pixivNoFavorites': 'No local favorites yet',
  'pixivNoFavoritesHint': 'Tap "Local favorite" on a work to add it',
  'pixivNoDownloads': 'No downloads yet',
  'pixivNoDownloadsHint': 'Tap "Download original" on a work to save it',
  'pixivFileMissing': 'File no longer exists',
  'tuneCustom': 'Customized',
  'tuneCustomBody': 'Using custom values',
  'tuneBlur': 'Blur',
  'tuneHazeBlur': 'Haze',
  'tuneRefraction': 'Refraction',
  'tuneBevel': 'Bevel',
  'tuneSaturation': 'Saturation',
  'tuneBrightness': 'Brightness',
  'tuneDispersion': 'Dispersion',
  'settingsGlassTuning': 'Glass tuning',
  'settingsGlassTuningHint': 'Fine-tune glass effects; values are clamped to safe ranges',
  'tuneReset': 'Reset to default',
  'tuneSaved': 'Saved',
  'tuneInvalid': 'Some values were invalid and clamped',
  'settingsGifAutoPlay': 'Auto-play GIF',
  'settingsGifAutoPlayHint': 'Automatically play GIF animations while reading',
  'settingsExtended': 'More options',
  'extReaderPrefetch': 'Prefetch pages',
  'extDownloadConcurrency': 'Download concurrency',
  'extCardDensity': 'Card density',
  'extAnimationScale': 'Animation speed',
  'extPageCacheLimit': 'Image cache limit',
};

const Map<String, String> _ja = <String, String>{
  'retry': '再試行',
  'loading': '読み込み中',
  'cancel': 'キャンセル',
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
  'settingsLowPerfSubtitle':
      'リキッドグラス効果をオフにします。シェーダー非対応の端末やバッテリーを'
          '節約したいときに',
  'lowPerfOn': '低パフォーマンスモードをオン、リキッドグラスをオフにしました',
  'settingsGlassQuality': 'グラス品質',
  'glassQualityStandard': '省電力',
  'glassQualityUltra': 'フル',
  'glassQualityStandardHint': '省電力：色分散とローカルフロストをオフにし、より滑らかで発熱しにくくします（推奨）',
  'glassQualityUltraHint': 'フル：色分散 + フロスト + 屈折をすべてオン。華やかですが消費電力が増えます',
  'glassQualityUltraWarn': 'フル品質に切り替えました。発熱と消費電力が増えます。日常使用は省電力をお勧めします。',
  'glassQualityExtreme': '極限',
  'glassQualityExtremeHint': '理論上最大の採光：ぼかし/屈折/色分散を上限まで引き上げ 1.5 倍超サンプリング。消費電力・発熱が極大、デモ専用。',
  'glassQualityExtremeWarn': '極限品質に切り替えました。端末が激しく発熱し、電力を消費し、カクつきます。デモ専用。',
  'glassQualityExtremeConfirmTitle': '極限品質を有効にしますか？',
  'glassQualityExtremeConfirmBody': '極限品質は省電力設定を無視し、1.5 倍解像度で超サンプリングし、すべての Shader 効果を最大化します。発熱・耗電・カクつきが激しくなります。続けますか？',
  'glassQualitySupreme': '究極',
  'glassQualitySupremeHint': '究極品質：極限の上さらに一歩。3 倍解像度で超サンプリングし、極限の約 2 倍の鮮明さ。消費電力・発熱が極大、デモ専用。',
  'glassQualitySupremeWarn': '究極品質に切り替えました。極限の約 2 倍の鮮明さで、端末が激しく発熱し、電力を消費し、ひどくカクつきます。デモ専用。',
  'glassQualitySupremeConfirmTitle': '究極品質を有効にしますか？',
  'glassQualitySupremeConfirmBody': '究極品質は 3 倍解像度で超サンプリング（極限の 2 倍の鮮明さ）し、すべての Shader 効果をさらに一段階引き上げます。端末が激しく発熱し、電力を消費し、ひどくカクつきます。デモ専用。続けますか？',
  'glassQualityUltimate': '終極',
  'glassQualityUltimateHint': '終極品質：レンダリング量は極限の約 10 倍（4.74 倍超サンプリング + 全 Shader を極限まで）。最も鮮明。消費電力・発熱が極大、デモ専用。',
  'glassQualityUltimateWarn': '終極品質に切り替えました。極限の約 10 倍のレンダリング量で、端末が激しく発熱し、電力を消費し、ひどくカクつきます。デモ専用。',
  'glassQualityUltimateConfirmTitle': '終極品質を有効にしますか？',
  'glassQualityUltimateConfirmBody': '終極品質は約 4.74 倍解像度で超サンプリング（極限の約 10 倍のピクセル数）し、すべての Shader 効果を極限まで引き上げます。端末が激しく発熱し、電力を消費し、ひどくカクつきます。デモ専用。続けますか？',
  'settingsCaptureDpr': '背景キャプチャ精度',
  'settingsCaptureDprHint': '無損高速化：背景キャプチャ解像度を下げてガラスを滑らかに。屈折や色分散などの効果は不変です',
  'captureDpr25': '2.5x（超サンプリング）',
  'captureDpr2': '2x（推奨）',
  'captureDpr15': '1.5x（省電力）',
  'captureDprOff': 'ネイティブ',
  'settingsGlassStatus': 'グラス描画状態',
  'glassStatusOff': 'オフ（低パフォーマンスモード）',
  'settingsLines': '回線',
  'settingsCurrentLine': '現在の回線',
  'settingsNotConnected': '未接続',
  'settingsDownload': 'ダウンロード',
  'settingsShowInGallery': 'ギャラリーに表示',
  'settingsShowInGallerySubtitle': 'オンにするとオフライン漫画が端末のギャラリーに表示されます',
  'galleryOn': 'オフライン漫画をギャラリーに追加しました',
  'galleryOff': 'オフライン漫画をギャラリーから隠しました',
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
  'settingsDisclaimerBody': '本アプリは技術デモです。データは第三者の公開ゲートウェイから取得しており、'
      'コンテンツの著作権は原作者に帰属します。',
  'settingsLanguage': '言語',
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
  'offlineSourcePixiv': 'Pixiv ダウンロード',
  'offlineSourceEhentai': 'E-Hentai ダウンロード',
  'offlinePagesDone': '{count} ページ保存済み',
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
  'offlineCancelled': 'キャンセル済み',
  'offlineFailed': '失敗: {error}',
  'offlineRead': '読む',
  'offlineShare': '共有',
  'offlinePreview': 'プレビュー',
  'offlinePreviewLoading': '画像を読み込み中…',
  'offlinePreviewEmpty': 'プレビューできる画像がありません',
  'offlinePreviewPage': '{current} / {total} ページ',
  'offlineRemove': '削除',
  'readerLoadingChapter': '章を読み込み中…',
  'readerNoPages': 'この章には表示できるページがありません',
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
  // 検索フィルタ
  'searchFilter': '絞り込み',
  'searchOrder': '並び順',
  'searchTime': '期間',
  'searchScope': '検索範囲',
  'searchFilterHint': '並び順・期間・検索範囲を設定',
  'searchReset': 'リセット',
  'searchDirectIdTip': '作品番号と認識しました。作品ページを開きます',
  'searchOrderLatest': '最新',
  'searchOrderViews': '閲覧数順',
  'searchOrderLikes': 'いいね順',
  'searchOrderPictures': '画像数順',
  'searchOrderComments': 'コメント数順',
  'searchTimeAll': 'すべて',
  'searchTimeToday': '今日',
  'searchTimeWeek': '今週',
  'searchTimeMonth': '今月',
  'searchScopeAll': 'すべて',
  'searchScopeWork': '作品名',
  'searchScopeAuthor': '作者',
  'searchScopeTag': 'タグ',
  'searchScopeActor': '人物',
  // 設定ページ：検索グループ
  'settingsSearch': '検索',
  'settingsSearchOrder': '既定の並び順',
  'settingsSearchTime': '既定の期間',
  'settingsSearchScope': '既定の検索範囲',
  'settingsHistoryLimit': '検索履歴の件数',
  'historyLimitValue': '最大 {count} 件を保持',
  'settingsAutoComplete': '検索候補',
  'settingsAutoCompleteSubtitle': '入力中に履歴から候補を表示',
  'settingsDirectWhenId': '番号で直接開く',
  'settingsDirectWhenIdSubtitle': '純粋な JM 番号を入力したら作品ページを直接開く',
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
  'settingsPixiv': 'Pixiv ギャラリー',
  'pixivAccountStatus': 'アカウント状態',
  'pixivLoggedInAs': 'ログイン中: ',
  'pixivNotLoggedIn': '未ログイン（Pixiv タブでログイン）',
  'pixivImageSource': '画像ソース',
  'pixivSourceOfficial': '公式',
  'pixivQuality': 'プレビュー画質',
  'pixivQualityOriginal': '原図',
  'pixivQualityLarge': '大',
  'pixivQualityMedium': '中',
  'ehTitle': 'E-Hentai ギャラリー',
  'ehRefresh': '更新',
  'ehSearchHint': 'タイトル / タグを検索（例: language:chinese）',
  'ehSearchResultPrefix': '検索：',
  'ehClearSearch': '検索をクリア',
  'ehTabLatest': '最新',
  'ehTabYesterday': '昨日',
  'ehTabMonth': '月間',
  'ehTabYear': '年間',
  'ehTabAll': '総合',
  'ehLoadMore': 'もっと見る',
  'ehNoResults': 'ギャラリーが見つかりません',
  'ehNoResultsHint': '別のキーワードやランキングを試してください',
  'ehDetailTitle': 'ギャラリー詳細',
  'ehPages': 'ページ',
  'ehRetry': '再試行',
  'ehImageFailed': '画像の読み込みに失敗',
  'ehDownload': 'ダウンロード',
  'ehDownloading': 'ダウンロード中',
  'ehDownloadDone': '完了',
  'ehDownloadFail': '失敗',
  'ehDownloadRangeTitle': 'ダウンロード範囲を選択',
  'ehDownloadRangeHint': '数万ページある作品もあります。範囲を指定して大量ダウンロードを回避してください。空欄はすべて。',
  'ehDownloadStartPage': '開始ページ',
  'ehDownloadEndPage': '終了ページ',
  'ehDownloadCount': '全 {n} ページ',
  'ehDownloadFormat': 'ダウンロード形式（Pixiv と共通）',
  'ehDownloadRangeInvalid': '範囲が無効です。1 – {max} の間で開始 ≤ 終了にしてください',
  'pixivTitle': 'Pixiv ギャラリー',
  'pixivCollections': 'ローカルお気に入り',
  'pixivLogout': 'ログアウト',
  'pixivLogoutTitle': 'Pixiv からログアウト？',
  'pixivSearchHint': '作品・タグ・作者を検索',
  'pixivSearchResultPrefix': '検索結果: ',
  'pixivClearSearch': '検索をクリア',
  'pixivTabRecommended': 'おすすめ',
  'pixivTabDaily': 'デイリー',
  'pixivTabWeekly': 'ウィークリー',
  'pixivTabMonthly': 'マンスリー',
  'pixivTabRookie': '新人',
  'pixivTabOriginal': 'オリジナル',
  'pixivLoadMore': 'もっと見る',
  'pixivNoResults': '作品が見つかりません',
  'pixivNoResultsHint': '別のキーワードやランキングを試してください',
  'pixivLoginTitle': 'Pixiv にログイン',
  'pixivLoginHint': 'refresh_token でログイン（他アプリと同じ方式）',
  'pixivTokenHint': 'refresh_token を貼り付け',
  'pixivTokenGuide': '取得方法: ブラウザで Pixiv にログイン → OAuth で code を取得 → 公式 client_id/secret で refresh_token と交換。ローカルにのみ保存。',
  'pixivTokenRequired': 'refresh_token を入力してください',
  'pixivLoginButton': 'ログイン',
  'pixivGuestLogin': 'ゲストとして閲覧（ログイン不要）',
  'pixivGuestHint': 'ゲストはランキング/検索/詳細/お気に入り/ダウンロード可利用。公式ブックマークはログイン必要。',
  'pixivLoggingIn': 'ログイン中…',
  'pixivGuideTitle': 'refresh_token の取得方法',
  'pixivGuideSteps': '1|ブラウザで Pixiv を開き、アカウントにログインします。\n2|下の「認証URLをコピー」を押し、ブラウザのアドレスバーに貼り付けて開きます。\n3|Pixiv の認証画面が表示されたら「許可 / Authorize」を押します。\n4|localhost にリダイレクト後、アドレスバーに ?code=xxxx が表示されるので、その code をコピーします。\n5|OAuth ツール/サービスと下記 client_id を使い、code を refresh_token と交換します。\n6|アプリの Pixiv ログイン画面に戻り、refresh_token を貼り付けてログイン完了です。',
  'pixivGuideCopyUrl': 'OAuth 認証URLをコピー',
  'pixivGuideCopied': 'クリップボードにコピーしました。ブラウザに貼り付けて開いてください',
  'pixivGuideNote': '認証URLは本アプリ内蔵の公開 client_id を使用します。code と token は端末内のみで処理されます。refresh_token は他人に共有しないでください。面倒な場合は「ゲストとして閲覧」でランキング/検索/詳細が見られます。',
  'pixivWorkTitle': '作品詳細',
  'pixivAuthor': '作者',
  'pixivFollow': 'フォロー',
  'pixivUnfollow': 'フォロー解除',
  'pixivFollowed': 'フォローしました',
  'pixivUnfollowed': 'フォロー解除しました',
  'pixivBookmark': 'ブックマーク',
  'pixivBookmarkAdded': 'ブックマークに追加',
  'pixivBookmarkRemoved': 'ブックマークを解除',
  'pixivDownload': '原図をダウンロード',
  'pixivDownloaded': 'ローカルに保存しました',
  'pixivDownloadAll': '全ページをダウンロード',
  'pixivDownloading': 'ダウンロード中',
  'pixivDownloadDone': '全ページをダウンロードしました',
  'pixivDownloadFailed': 'ダウンロード失敗、再試行してください',
  'pixivDownloadFormat': 'ダウンロード形式',
  'pixivDownloadFormatHint': '形式を自動変換；オリジナル保持が最速・無劣化',
  'pixivDownloadConcurrency': 'ダウンロード並列数',
  'pixivShowInGallery': 'システムギャラリーに表示',
  'pixivShowInGalleryHint': 'オフなら .nomedia で非表示',
  'pixivLocalFavAdd': 'ローカルお気に入り',
  'pixivLocalFavRemove': 'ローカルお気に入り解除',
  'pixivLocalFavAdded': 'ローカルお気に入りに追加',
  'pixivLocalFavRemoved': 'ローカルお気に入りから削除',
  'pixivNoImages': '画像がありません',
  'pixivTabFavorites': 'お気に入り',
  'pixivTabDownloads': 'ダウンロード',
  'pixivNoFavorites': 'ローカルお気に入りはまだありません',
  'pixivNoFavoritesHint': '作品詳細で「ローカルお気に入り」を押してください',
  'pixivNoDownloads': 'ダウンロードはまだありません',
  'pixivNoDownloadsHint': '作品詳細で「原図をダウンロード」を押してください',
  'pixivFileMissing': 'ファイルが見つかりません',
  'tuneCustom': 'カスタム',
  'tuneCustomBody': 'カスタム値を使用中',
  'tuneBlur': 'ぼかし',
  'tuneHazeBlur': 'フロスト',
  'tuneRefraction': '屈折',
  'tuneBevel': 'ベベル',
  'tuneSaturation': '彩度',
  'tuneBrightness': '明るさ',
  'tuneDispersion': '分散',
  'settingsGlassTuning': 'ガラス調整',
  'settingsGlassTuningHint': 'ガラス効果を微調整、値は安全範囲に制限されます',
  'tuneReset': 'デフォルトに戻す',
  'tuneSaved': '保存しました',
  'tuneInvalid': '一部の値が無効なため安全値に修正',
  'settingsGifAutoPlay': 'GIF 自動再生',
  'settingsGifAutoPlayHint': '閲覧中に GIF アニメを自動再生',
  'settingsExtended': 'その他の設定',
  'extReaderPrefetch': '先読みページ数',
  'extDownloadConcurrency': 'ダウンロード並列数',
  'extCardDensity': 'カード密度',
  'extAnimationScale': 'アニメ速度',
  'extPageCacheLimit': '画像キャッシュ上限',
};
