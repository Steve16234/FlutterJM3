import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../core/pixiv_client.dart';
import '../l10n/l10n.dart';
import '../ui/icons/icons.dart';
import '../ui/page.dart';
import '../ui/section.dart';

/// Pixiv refresh_token 取得教學页：完整 OAuth 步骤 + 一键复制授权网址。
///
/// 从 Pixiv 登录页的「如何取得 Token」按钮进入（CardPageRoute，可返回）。
class PixivTokenGuideScreen extends StatefulWidget {
  const PixivTokenGuideScreen({super.key});

  @override
  State<PixivTokenGuideScreen> createState() => _PixivTokenGuideScreenState();
}

class _PixivTokenGuideScreenState extends State<PixivTokenGuideScreen> {
  bool _copied = false;

  Future<void> _copyAuthUrl() async {
    await Clipboard.setData(
      const ClipboardData(text: PixivClient.oauthAuthorizeUrl),
    );
    if (!mounted) return;
    setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.l10n;
    final steps = s.pixivGuideSteps
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();

    return JmPage(
      title: s.pixivGuideTitle,
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 32 + context.bottomInset),
        children: <Widget>[
          Text(s.pixivTokenGuide, style: context.listCaptionStyle),
          const SizedBox(height: 16),
          SectionHeader(title: s.pixivGuideTitle),
          SectionCard(
            children: <Widget>[
              for (var i = 0; i < steps.length; i++) ...<Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Text(
                    steps[i].contains('|')
                        ? steps[i].substring(0, steps[i].indexOf('|'))
                        : '${i + 1}',
                    style: context.listTitleStyle,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Text(
                    steps[i].contains('|')
                        ? steps[i].substring(steps[i].indexOf('|') + 1)
                        : steps[i],
                    style: context.listCaptionStyle,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 16),
          SectionHeader(title: s.pixivGuideCopyUrl),
          SectionCard(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.all(12),
                child: SelectableText(
                  PixivClient.oauthAuthorizeUrl,
                  style: context.listCaptionStyle.copyWith(fontSize: 12),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _copyAuthUrl,
            icon: GlyphIcon(
              _copied ? AppGlyphs.checkCircle : AppGlyphs.copy,
              size: 18,
            ),
            label: Text(s.pixivGuideCopyUrl),
          ),
          if (_copied) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              s.pixivGuideCopied,
              textAlign: TextAlign.center,
              style: context.listCaptionStyle.copyWith(
                color: context.colorScheme.primary,
              ),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(top: 2, right: 8),
                child: GlyphIcon(AppGlyphs.warning, size: 16),
              ),
              Expanded(
                child: Text(s.pixivGuideNote, style: context.listCaptionStyle),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
