import 'package:flutter_test/flutter_test.dart';
import 'package:flutterjm/data/models.dart';

void main() {
  group('发评论结果', () {
    test('status=ok 时 msg 里的提示词不算拒绝', () {
      final result = CommentSendResult.fromJson(<String, dynamic>{
        'msg': '勿短时间重复留言，请重新确认留言内容',
        'status': 'ok',
      });
      expect(result.ok, isTrue);
      expect(result.rejected, isFalse);
    });

    test('没有 status 时按提示词判为限流', () {
      final result = CommentSendResult.fromJson(<String, dynamic>{
        'msg': '勿短时间重复留言，请重新确认留言内容',
      });
      expect(result.ok, isFalse);
      expect(result.rejected, isTrue);
    });

    test('status 明确失败时视为拒绝', () {
      final result = CommentSendResult.fromJson(<String, dynamic>{
        'msg': '参数错误',
        'status': 'error',
      });
      expect(result.ok, isFalse);
      expect(result.rejected, isTrue);
    });
  });
}
