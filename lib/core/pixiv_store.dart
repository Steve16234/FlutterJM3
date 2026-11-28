import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'offline_storage.dart';
import 'pixiv_client.dart';
import 'pixiv_models.dart';

/// Pixiv 本地存储（双轨隔离，借鉴 venera-miuix）：
/// * Pixiv 的「官方收藏」走 [PixivClient.setBookmark]，不写这里；
/// * 这里只存「本地收藏」（想离线保存的作品）与「已下载」记录、搜索历史、登录会话。
/// * 与 JM 的 settings.json / 下载索引完全分离，互不污染。
class PixivStore {
  PixivStore({this.directory});

  static const String fileName = 'pixiv.json';

  final Directory? directory;

  PixivSession? _session;
  final List<PixivIllust> _favorites = <PixivIllust>[];
  final Map<String, String> _downloads = <String, String>{}; // key -> 本地路径
  final List<String> _history = <String>[];
  String? _imageHost;
  PixivQuality _quality = PixivQuality.large;
  // 下载偏好（与 JM 设置双轨隔离，存同一份 pixiv.json）。
  String _downloadFormat = 'keep';
  int _downloadConcurrency = 4;
  bool _showInGallery = false;
  bool _guestMode = false;

  PixivSession? get session => _session;
  List<PixivIllust> get favorites => List.unmodifiable(_favorites);
  Map<String, String> get downloads => Map.unmodifiable(_downloads);
  List<String> get history => List.unmodifiable(_history);
  String? get imageHost => _imageHost;
  PixivQuality get quality => _quality;
  String get downloadFormat => _downloadFormat;
  int get downloadConcurrency => _downloadConcurrency;
  bool get showInGallery => _showInGallery;
  bool get guestMode => _guestMode;

  static const int maxHistory = 30;

  Future<File?> _file() async {
    try {
      final dir = directory ?? await getApplicationSupportDirectory();
      if (!await dir.exists()) await dir.create(recursive: true);
      return File('${dir.path}${Platform.pathSeparator}$fileName');
    } catch (_) {
      return null;
    }
  }

  Future<void> load() async {
    final file = await _file();
    if (file == null || !await file.exists()) return;
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) return;
      final map = decoded.cast<String, dynamic>();

      final s = map['session'];
      if (s is Map) {
        _session = PixivSession.fromJson(s.cast<String, dynamic>());
      }
      final favs = map['favorites'];
      if (favs is List) {
        _favorites
          ..clear()
          ..addAll(
            favs
                .whereType<Map>()
                .map((e) => PixivIllust.fromCache(e.cast<String, dynamic>())),
          );
      }
      final dl = map['downloads'];
      if (dl is Map) {
        _downloads
          ..clear()
          ..addAll(dl.map((k, v) => MapEntry<String, String>('$k', '$v')));
      }
      final hist = map['history'];
      if (hist is List) {
        _history
          ..clear()
          ..addAll(hist.whereType<String>());
      }
      _imageHost = map['imageHost'] as String?;
      _quality = PixivQuality.fromStorage(map['quality']);
      _downloadFormat = (map['downloadFormat'] as String?) ?? 'keep';
      final dlConc = map['downloadConcurrency'];
      _downloadConcurrency = dlConc is int ? dlConc.clamp(1, 16) : 4;
      _showInGallery = map['showInGallery'] as bool? ?? false;
      _guestMode = map['guestMode'] as bool? ?? false;
    } catch (_) {
      // 存档损坏时保持默认值，绝不因它崩溃。
    }
  }

  Future<void> _persist() async {
    final file = await _file();
    if (file == null) return;
    try {
      final payload = jsonEncode(<String, dynamic>{
        'session': _session?.toJson(),
        'favorites': _favorites.map((e) => e.toJson()).toList(),
        'downloads': _downloads,
        'history': _history,
        'imageHost': _imageHost,
        'quality': _quality.storageName,
        'downloadFormat': _downloadFormat,
        'downloadConcurrency': _downloadConcurrency,
        'showInGallery': _showInGallery,
        'guestMode': _guestMode,
      });
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(payload, flush: true);
      await tmp.rename(file.path);
    } catch (_) {}
  }

  void setSession(PixivSession? session) {
    _session = session;
    if (session != null) _guestMode = false;
    unawaitedPersist();
  }

  /// 进入 / 退出免登录访客模式。
  void setGuestMode(bool enabled) {
    _guestMode = enabled;
    if (enabled) _session = null;
    unawaitedPersist();
  }

  void setConfig({String? imageHost, PixivQuality? quality}) {
    if (imageHost != null) {
      _imageHost = imageHost.trim().isEmpty ? null : imageHost.trim();
    }
    if (quality != null) _quality = quality;
    unawaitedPersist();
  }

  /// 下载偏好设置：格式 / 并发数 / 相册可见性。
  void setDownloadPrefs({
    String? format,
    int? concurrency,
    bool? showInGallery,
  }) {
    if (format != null) _downloadFormat = format;
    if (concurrency != null) {
      _downloadConcurrency = concurrency.clamp(1, 16);
    }
    if (showInGallery != null) _showInGallery = showInGallery;
    unawaitedPersist();
  }

  bool isFavorite(int id) => _favorites.any((e) => e.id == id);

  Future<void> toggleFavorite(PixivIllust illust) async {
    final idx = _favorites.indexWhere((e) => e.id == illust.id);
    if (idx >= 0) {
      _favorites.removeAt(idx);
    } else {
      _favorites.insert(0, illust);
    }
    await _persist();
  }

  String? downloadPath(int id, int page) => _downloads['${id}_$page'];

  Future<void> recordDownload(int id, int page, String path) async {
    _downloads['${id}_$page'] = path;
    await _persist();
  }

  Future<void> addHistory(String word) async {
    final w = word.trim();
    if (w.isEmpty) return;
    _history.remove(w);
    _history.insert(0, w);
    if (_history.length > maxHistory) {
      _history.removeRange(maxHistory, _history.length);
    }
    await _persist();
  }

  Future<void> clearHistory() async {
    _history.clear();
    await _persist();
  }

  Future<Directory?> downloadDir() async {
    // 测试可通过 directory 注入临时根；正式走 JM 离线根目录下的 PixivDownloads。
    if (directory != null) {
      try {
        final dir = Directory('${directory!.path}${Platform.pathSeparator}pixiv_downloads');
        if (!await dir.exists()) await dir.create(recursive: true);
        return dir;
      } catch (_) {
        return null;
      }
    }
    return OfflineStorage.subDirectory('PixivDownloads');
  }

  void unawaitedPersist() {
    _persist();
  }
}
