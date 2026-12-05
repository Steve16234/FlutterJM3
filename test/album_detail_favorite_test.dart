import 'package:flutterjm/data/models.dart';
import 'package:flutter_test/flutter_test.dart';

AlbumDetail _detail(Map<String, dynamic> extra) => AlbumDetail.fromJson(<String, dynamic>{
      'id': '123',
      'name': '测试作品',
      ...extra,
    });

void main() {
  group('详情收藏状态 is_favorite', () {
    test('bool true / false', () {
      expect(_detail(<String, dynamic>{'is_favorite': true}).isFavorite, isTrue);
      expect(_detail(<String, dynamic>{'is_favorite': false}).isFavorite, isFalse);
    });

    test('数字 1 / 0', () {
      expect(_detail(<String, dynamic>{'is_favorite': 1}).isFavorite, isTrue);
      expect(_detail(<String, dynamic>{'is_favorite': 0}).isFavorite, isFalse);
    });

    test('字符串 1 / 0 / true / false', () {
      expect(_detail(<String, dynamic>{'is_favorite': '1'}).isFavorite, isTrue);
      expect(_detail(<String, dynamic>{'is_favorite': '0'}).isFavorite, isFalse);
      expect(_detail(<String, dynamic>{'is_favorite': 'true'}).isFavorite, isTrue);
      expect(_detail(<String, dynamic>{'is_favorite': 'false'}).isFavorite, isFalse);
    });

    test('字段缺失或 null 时默认未收藏', () {
      expect(_detail(<String, dynamic>{}).isFavorite, isFalse);
      expect(_detail(<String, dynamic>{'is_favorite': null}).isFavorite, isFalse);
    });

    test('不传 isFavorite 时构造默认 false', () {
      const d = AlbumDetail(
        id: '1',
        name: 'x',
        description: '',
        totalViews: 0,
        totalPhotos: 0,
        likes: 0,
        commentTotal: 0,
        addTime: 0,
        authors: <String>[],
        tags: <String>[],
        works: <String>[],
        actors: <String>[],
        series: <AlbumSummary>[],
        related: <AlbumSummary>[],
      );
      expect(d.isFavorite, isFalse);
    });
  });
}
