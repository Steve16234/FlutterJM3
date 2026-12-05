import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/l10n.dart';
import '../state/app_state.dart';
import '../ui/icons/icons.dart';
import '../ui/page.dart';
import '../ui/rows.dart';
import '../ui/section.dart';

/// 内容屏蔽管理页：集中添加/删除被屏蔽的标签与作者。
///
/// 规则由 AppState 持久化；列表解析层与详情页都会读取同一份规则，
/// 命中即不展示作品。
class BlockRulesScreen extends StatefulWidget {
  const BlockRulesScreen({super.key});

  @override
  State<BlockRulesScreen> createState() => _BlockRulesScreenState();
}

class _BlockRulesScreenState extends State<BlockRulesScreen> {
  /// 弹出输入框，返回用户填的词（空则返回 null）。
  ///
  /// 控制器由对话框自己的 State 持有：点「添加」只是 pop 路由，对话框还要播
  /// ~404ms 的退场动画，这期间 TextField 仍然挂载着。若在 pop 后立刻 dispose
  /// 控制器，TextField 会读到已释放的 controller，进而在 Overlay 卸载时触发
  /// `_dependents.isEmpty` 断言红屏。
  Future<String?> _prompt(String title, String hint) async {
    return showFloatingDialog<String>(
      context: context,
      child: _TextPromptDialog(title: title, hint: hint),
    );
  }

  Future<void> _addTag() async {
    final value = await _prompt(
      context.l10n.blockAddTag,
      context.l10n.blockTagHint,
    );
    if (value == null || !mounted) return;
    context.read<AppState>().addBlockedTag(value);
    _banner(context.l10n.blockAddedName(value));
  }

  Future<void> _addAuthor() async {
    final value = await _prompt(
      context.l10n.blockAddAuthor,
      context.l10n.blockAuthorHint,
    );
    if (value == null || !mounted) return;
    context.read<AppState>().addBlockedAuthor(value);
    _banner(context.l10n.blockAddedName(value));
  }

  Future<void> _addCommentWord() async {
    final value = await _prompt(
      context.l10n.blockAddCommentWord,
      context.l10n.blockCommentWordHint,
    );
    if (value == null || !mounted) return;
    context.read<AppState>().addBlockedCommentWord(value);
    _banner(context.l10n.blockAddedName(value));
  }

  void _banner(String message) {
    BannerHost.maybeOf(context)?.show(message, level: BannerLevel.success);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final strings = context.l10n;
    final tags = app.blockedTags;
    final authors = app.blockedAuthors;
    final commentWords = app.blockedCommentWords;

    return JmPage(
      title: strings.settingsBlock,
      body: ListView(
        // 和设置页一致：顶栏是浮动的，顶部留白按真实 bar 高度算，
        // 不要写死数字（否则不同设备 / 横竖屏下会被模糊的顶栏压住）。
        padding: EdgeInsets.fromLTRB(
          16,
          context.appBarInset + 4,
          16,
          32,
        ),
        children: <Widget>[
          // 快捷屏蔽提示：详情页长按标签直接加入这里。
          SettingRow(
            glyph: AppGlyphs.info,
            title: strings.blockLongPressHint,
          ),
          const SizedBox(height: 8),

          // ---- 标签 ----
          SectionHeader(title: strings.blockTags),
          SectionCard(
            children: <Widget>[
              if (tags.isEmpty)
                SettingRow(
                  title: strings.blockEmptyTags,
                  subtitle: strings.blockTagHint,
                )
              else
                for (final tag in tags)
                  SettingRow(
                    glyph: AppGlyphs.tag,
                    title: tag,
                    trailing: IconButton(
                      tooltip: strings.blockRemoved,
                      onPressed: () {
                        app.removeBlockedTag(tag);
                        _banner(strings.blockRemoved);
                      },
                      icon: const GlyphIcon(AppGlyphs.delete),
                    ),
                  ),
              SettingRow(
                glyph: AppGlyphs.add,
                title: strings.blockAddTag,
                onPressed: _addTag,
              ),
            ],
          ),

          const SizedBox(height: 24),

          // ---- 作者 ----
          SectionHeader(title: strings.blockAuthors),
          SectionCard(
            children: <Widget>[
              if (authors.isEmpty)
                SettingRow(
                  title: strings.blockEmptyAuthors,
                  subtitle: strings.blockAuthorHint,
                )
              else
                for (final author in authors)
                  SettingRow(
                    glyph: AppGlyphs.account,
                    title: author,
                    trailing: IconButton(
                      tooltip: strings.blockRemoved,
                      onPressed: () {
                        app.removeBlockedAuthor(author);
                        _banner(strings.blockRemoved);
                      },
                      icon: const GlyphIcon(AppGlyphs.delete),
                    ),
                  ),
              SettingRow(
                glyph: AppGlyphs.add,
                title: strings.blockAddAuthor,
                onPressed: _addAuthor,
              ),
            ],
          ),

          const SizedBox(height: 24),

          // ---- 评论屏蔽词 ----
          SectionHeader(title: strings.blockCommentWords),
          SectionCard(
            children: <Widget>[
              if (commentWords.isEmpty)
                SettingRow(
                  title: strings.blockEmptyCommentWords,
                  subtitle: strings.blockCommentWordHint,
                )
              else
                for (final word in commentWords)
                  SettingRow(
                    glyph: AppGlyphs.comment,
                    title: word,
                    trailing: IconButton(
                      tooltip: strings.blockRemoved,
                      onPressed: () {
                        app.removeBlockedCommentWord(word);
                        _banner(strings.blockRemoved);
                      },
                      icon: const GlyphIcon(AppGlyphs.delete),
                    ),
                  ),
              SettingRow(
                glyph: AppGlyphs.add,
                title: strings.blockAddCommentWord,
                onPressed: _addCommentWord,
              ),
            ],
          ),

          const SizedBox(height: 16),
          Text(
            strings.settingsBlockSubtitle,
            style: AppTextStyle.footnote
                .of(context)
                .copyWith(color: context.colorScheme.onSurfaceVariant),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

/// 带输入框的对话框：控制器随对话框 State 一起释放，避免退场动画期间
/// TextField 读到已 dispose 的 controller。
class _TextPromptDialog extends StatefulWidget {
  const _TextPromptDialog({required this.title, required this.hint});

  final String title;
  final String hint;

  @override
  State<_TextPromptDialog> createState() => _TextPromptDialogState();
}

class _TextPromptDialogState extends State<_TextPromptDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
  }

  @override
  void dispose() {
    // 此时路由已经退场完毕、TextField 也已卸载，释放才安全。
    _controller.dispose();
    super.dispose();
  }

  String? _submit(String value) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: widget.title,
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.l10n.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_submit(_controller.text)),
          child: Text(context.l10n.add),
        ),
      ],
      hasFields: true,
      child: TextField(
        controller: _controller,
        autofocus: true,
        autocorrect: false,
        textInputAction: TextInputAction.done,
        decoration: InputDecoration(hintText: widget.hint),
        onSubmitted: (value) => Navigator.of(context).pop(_submit(value)),
      ),
    );
  }
}