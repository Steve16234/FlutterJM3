import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../core/pixiv_client.dart';
import '../l10n/l10n.dart';
import '../state/app_state.dart';
import '../ui/icons/icons.dart';
import '../ui/section.dart';
import 'pixiv_token_guide_screen.dart';

/// Pixiv 登录表单：填写 refresh_token，走 OAuth 换取 access_token。
///
/// 获取 refresh_token 的方式与 venera-miuix 等第三方客户端一致：
/// 在浏览器登录 Pixiv → OAuth 授权拿到 code → 用官方 client_id/secret 换 refresh_token。
/// 本页只负责把用户拿到的 refresh_token 交给 [AppState.pixivLogin]。
class PixivLoginView extends StatefulWidget {
  const PixivLoginView({super.key});

  @override
  State<PixivLoginView> createState() => _PixivLoginViewState();
}

class _PixivLoginViewState extends State<PixivLoginView> {
  final TextEditingController _ctrl = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    final token = _ctrl.text.trim();
    if (token.isEmpty) {
      setState(() => _error = context.l10n.pixivTokenRequired);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    FocusScope.of(context).unfocus();
    try {
      await context.app.pixivLogin(token);
    } on PixivException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.l10n;
    return ListView(
      padding: EdgeInsets.fromLTRB(
        20,
        context.appBarInset + 24,
        20,
        32 + context.bottomInset,
      ),
      children: <Widget>[
        IconTheme(
          data: const IconThemeData(size: 56),
          child: Center(child: GlyphIcon(AppGlyphs.photos, size: 56)),
        ),
        const SizedBox(height: 16),
        Text(
          s.pixivLoginTitle,
          textAlign: TextAlign.center,
          style: AppTextStyle.title1.of(context),
        ),
        const SizedBox(height: 8),
        Text(
          s.pixivLoginHint,
          textAlign: TextAlign.center,
          style: context.listCaptionStyle,
        ),
        const SizedBox(height: 24),
        SectionCard(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                controller: _ctrl,
                obscureText: true,
                decoration: InputDecoration(hintText: s.pixivTokenHint),
                inputFormatters: <TextInputFormatter>[
                  FilteringTextInputFormatter.singleLineFormatter,
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          s.pixivTokenGuide,
          style: context.listCaptionStyle,
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: _openGuide,
          icon: const GlyphIcon(AppGlyphs.link, size: 18),
          label: Text(s.pixivGuideTitle),
        ),
        if (_error != null) ...<Widget>[
          const SizedBox(height: 12),
          Text(
            _error!,
            style: context.listCaptionStyle.copyWith(
              color: context.colorScheme.error,
            ),
          ),
        ],
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: _busy ? null : _login,
          icon: GlyphIcon(
            _busy ? AppGlyphs.sync : AppGlyphs.login,
            size: 18,
          ),
          label: Text(_busy ? s.pixivLoggingIn : s.pixivLoginButton),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: _busy ? null : _loginAsGuest,
          icon: const GlyphIcon(AppGlyphs.photos, size: 18),
          label: Text(s.pixivGuestLogin),
        ),
        const SizedBox(height: 8),
        Text(
          s.pixivGuestHint,
          textAlign: TextAlign.center,
          style: context.listCaptionStyle,
        ),
      ],
    );
  }

  void _openGuide() {
    Navigator.of(context).push(
      CardPageRoute<void>(builder: (_) => const PixivTokenGuideScreen()),
    );
  }

  Future<void> _loginAsGuest() async {
    context.app.pixivLoginAsGuest();
    if (!mounted) return;
    setState(() {});
  }
}
