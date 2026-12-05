import 'package:flutterjm/ui/icons/app_glyphs.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('GitHub 图标路径可解析且有合理边界', () {
    final github = AppGlyphs.github;
    expect(github.shapes.length, 1);
    final path = github.shapes.single.path;
    final bounds = path.getBounds();
    // GitHub mark 铺满 24×24 网格的大部分，路径必须解析出非空矩形。
    expect(bounds.width, greaterThan(10));
    expect(bounds.height, greaterThan(10));
    expect(bounds.left, greaterThanOrEqualTo(0));
    expect(bounds.top, greaterThanOrEqualTo(0));
    expect(bounds.right, lessThanOrEqualTo(24.5));
    expect(bounds.bottom, lessThanOrEqualTo(24.5));
  });
}
