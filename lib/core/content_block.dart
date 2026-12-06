/// 内容屏蔽的纯判定逻辑。
///
/// 规则来源：AppState 的 blockedTags / blockedAuthors。
/// 匹配策略：忽略大小写、去掉首尾空白；标签/作者完全相等即命中。
/// 列表作品的 author 可能是 "a / b" 这种多人串，按 " / " 拆开逐项匹配。
library;

import 'package:flutter/foundation.dart';

/// 全局屏蔽规则：由 AppState 在启动时/规则变更时同步。
///
/// 数据模型解析层（无 context、无 provider）从这里读取规则，以便在 JSON → 模型
/// 阶段就把命中作品过滤掉，覆盖所有列表入口而不用逐个页面改。
class ContentBlockRules extends ChangeNotifier {
  final List<String> _tags = <String>[];
  final List<String> _authors = <String>[];

  List<String> get tags => List<String>.unmodifiable(_tags);
  List<String> get authors => List<String>.unmodifiable(_authors);

  static final ContentBlockRules instance = ContentBlockRules._();
  ContentBlockRules._();

  /// 用 AppState 的规则整体替换（同一性比较，无变化不通知）。
  void replace({required List<String> tags, required List<String> authors}) {
    var changed = false;
    if (!_listEquals(_tags, tags)) {
      _tags
        ..clear()
        ..addAll(tags);
      changed = true;
    }
    if (!_listEquals(_authors, authors)) {
      _authors
        ..clear()
        ..addAll(authors);
      changed = true;
    }
    if (changed) notifyListeners();
  }

  bool get isEmpty => _tags.isEmpty && _authors.isEmpty;

  /// 列表作品是否命中当前规则（标签 / 作者 / 标题）。
  bool blocksAlbum({
    required Iterable<String> tags,
    required String author,
    String title = '',
  }) => isAlbumBlocked(
    blockedTags: _tags,
    blockedAuthors: _authors,
    tags: tags,
    author: author,
    title: title,
  );
}

bool _listEquals(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// 归一化屏蔽关键词：去首尾空白 + 转小写。
String normalizeBlockTerm(String term) => term.trim().toLowerCase();

/// 把作者串拆成若干作者（列表接口把多人写成 "a / b"）。
List<String> _splitAuthors(String author) => author
    .split(RegExp(r'\s*/\s*'))
    .map((e) => e.trim())
    .where((e) => e.isNotEmpty)
    .toList(growable: false);

/// 子串命中：任一屏蔽词作为子串出现在任一值里即命中（忽略大小写）。
///
/// 标签和标题都用这个宽松匹配：屏蔽「NTR」要能挡住「NTR妻子」「被NTR的我」
/// 以及值为「NTR作品」的标签，而不是只有整段完全相等才挡。
bool _containsHit(Iterable<String> values, Iterable<String> blockedNormalized) {
  if (blockedNormalized.isEmpty) return false;
  for (final value in values) {
    final normalized = normalizeBlockTerm(value);
    if (normalized.isEmpty) continue;
    for (final term in blockedNormalized) {
      if (term.isNotEmpty && normalized.contains(term)) return true;
    }
  }
  return false;
}

/// 精确命中：整段相等（作者用，避免「作者A」误伤「作者AB」）。
bool _hits(Iterable<String> values, Iterable<String> blockedNormalized) {
  if (blockedNormalized.isEmpty) return false;
  for (final value in values) {
    final normalized = normalizeBlockTerm(value);
    if (normalized.isEmpty) continue;
    if (blockedNormalized.contains(normalized)) return true;
  }
  return false;
}

/// 作品是否命中屏蔽规则。
///
/// [tags] 来自列表的 AlbumSummary.tags 或详情 AlbumDetail.tags；
/// [author] 来自列表的 AlbumSummary.author（可能是多人串）；
/// [authors] 来自详情 AlbumDetail.authors；
/// [title] 来自作品名（AlbumSummary.name / AlbumDetail.name）。
/// 屏蔽词命中标题中的任一段（按常见分隔符切分）即视为命中。
bool isAlbumBlocked({
  required Iterable<String> blockedTags,
  required Iterable<String> blockedAuthors,
  Iterable<String> tags = const <String>[],
  String author = '',
  Iterable<String> authors = const <String>[],
  String title = '',
}) {
  final normalizedTags = blockedTags
      .map(normalizeBlockTerm)
      .where((e) => e.isNotEmpty)
      .toSet();
  final normalizedAuthors = blockedAuthors
      .map(normalizeBlockTerm)
      .where((e) => e.isNotEmpty)
      .toSet();

  if (_containsHit(tags, normalizedTags)) return true;

  final allAuthors = <String>[..._splitAuthors(author), ...authors];
  if (_hits(allAuthors, normalizedAuthors)) return true;

  return _containsHit([title], normalizedTags);
}

/// 返回作品命中的第一个屏蔽词（原样，未归一化），未命中返回 null。
/// 用于 JM 号直达时的「命中屏蔽词，仍要查看吗」提示。
///
/// 匹配规则与 [isAlbumBlocked] 完全一致：标签 / 标题按子串、作者按整段相等，
/// 免得「出现提示」和「列表里被过滤」两套判定对不上。
String? findMatchedBlockTerm({
  required Iterable<String> blockedTags,
  required Iterable<String> blockedAuthors,
  Iterable<String> tags = const <String>[],
  String author = '',
  Iterable<String> authors = const <String>[],
  String title = '',
}) {
  final tagValues = tags
      .where((e) => e.trim().isNotEmpty)
      .toList(growable: false);
  final normalizedTitle = normalizeBlockTerm(title);

  for (final term in blockedTags) {
    final normalized = normalizeBlockTerm(term);
    if (normalized.isEmpty) continue;
    if (_containsHit(tagValues, <String>{normalized})) return term;
    if (normalizedTitle.isNotEmpty && normalizedTitle.contains(normalized)) {
      return term;
    }
  }

  final allAuthors = <String>[..._splitAuthors(author), ...authors];
  for (final term in blockedAuthors) {
    final normalized = normalizeBlockTerm(term);
    if (normalized.isEmpty) continue;
    if (_hits(allAuthors, <String>{normalized})) return term;
  }
  return null;
}

/// 评论正文命中的第一个评论屏蔽词（原样，未归一化），未命中返回 null。
///
/// 评论屏蔽词与标签/标题使用同一套子串匹配：忽略大小写、去首尾空白。
String? findMatchedCommentWord({
  required String content,
  required Iterable<String> blockedWords,
}) {
  final normalizedContent = normalizeBlockTerm(content);
  if (normalizedContent.isEmpty) return null;
  for (final word in blockedWords) {
    final normalized = normalizeBlockTerm(word);
    if (normalized.isNotEmpty && normalizedContent.contains(normalized)) {
      return word;
    }
  }
  return null;
}

/// 评论正文是否命中评论屏蔽词。
bool isCommentBlocked({
  required String content,
  required Iterable<String> blockedWords,
}) =>
    findMatchedCommentWord(content: content, blockedWords: blockedWords) !=
    null;
