import 'package:flutter_test/flutter_test.dart';
import 'package:flutterjm/core/content_block.dart';
import 'package:flutterjm/data/models.dart';

void main() {
  group('isAlbumBlocked', () {
    test('无规则时不屏蔽', () {
      expect(
        isAlbumBlocked(
          blockedTags: [],
          blockedAuthors: [],
          tags: ['tag1'],
          author: '作者A',
        ),
        isFalse,
      );
    });

    test('标签命中（忽略大小写和空白）', () {
      expect(
        isAlbumBlocked(
          blockedTags: ['  Tag1 '],
          blockedAuthors: [],
          tags: ['tag1', 'other'],
          author: 'x',
        ),
        isTrue,
      );
    });

    test('作者命中单个字符串', () {
      expect(
        isAlbumBlocked(blockedTags: [], blockedAuthors: ['作者A'], author: '作者A'),
        isTrue,
      );
    });

    test('多人作者串按 / 拆分命中', () {
      expect(
        isAlbumBlocked(
          blockedTags: [],
          blockedAuthors: ['作者B'],
          author: '作者A / 作者B',
        ),
        isTrue,
      );
    });

    test('详情作者列表命中', () {
      expect(
        isAlbumBlocked(
          blockedTags: [],
          blockedAuthors: ['作者B'],
          authors: ['作者A', '作者B'],
        ),
        isTrue,
      );
    });

    test('不命中时不屏蔽', () {
      expect(
        isAlbumBlocked(
          blockedTags: ['tagX'],
          blockedAuthors: ['作者Z'],
          tags: ['tag1'],
          author: '作者A',
        ),
        isFalse,
      );
    });

    test('标题命中屏蔽标签（忽略大小写）', () {
      expect(
        isAlbumBlocked(
          blockedTags: ['Tag1'],
          blockedAuthors: [],
          title: '[Tag1] 作品名',
        ),
        isTrue,
      );
    });

    test('标题按标点切分后任一段命中即屏蔽', () {
      expect(
        isAlbumBlocked(
          blockedTags: ['tag1'],
          blockedAuthors: [],
          title: '作品名【TAG1】后篇',
        ),
        isTrue,
      );
    });

    test('标题包含屏蔽词即屏蔽（子串匹配，忽略大小写）', () {
      expect(
        isAlbumBlocked(
          blockedTags: ['NTR'],
          blockedAuthors: [],
          title: 'NTR妻子',
        ),
        isTrue,
      );
      expect(
        isAlbumBlocked(
          blockedTags: ['ntr'],
          blockedAuthors: [],
          title: '被NTR的我',
        ),
        isTrue,
      );
    });

    test('标签包含屏蔽词即屏蔽（子串匹配）', () {
      expect(
        isAlbumBlocked(
          blockedTags: ['NTR'],
          blockedAuthors: [],
          tags: ['NTR作品', '其他'],
          author: '作者A',
        ),
        isTrue,
      );
    });

    test('标题不命中时不屏蔽', () {
      expect(
        isAlbumBlocked(
          blockedTags: ['tagX'],
          blockedAuthors: [],
          tags: ['tag1'],
          author: '作者A',
          title: '[Tag1] 作品名',
        ),
        isFalse,
      );
    });
  });

  group('isCommentBlocked', () {
    test('无评论屏蔽词时不屏蔽', () {
      expect(
        isCommentBlocked(content: '任何评论', blockedWords: const <String>[]),
        isFalse,
      );
    });

    test('子串命中且忽略大小写', () {
      expect(
        isCommentBlocked(content: '这游戏有 NTR 剧情', blockedWords: ['ntr']),
        isTrue,
      );
    });

    test('中文子串命中', () {
      expect(isCommentBlocked(content: '加群领取福利', blockedWords: ['加群']), isTrue);
    });

    test('屏蔽词首尾空白会被忽略', () {
      expect(
        isCommentBlocked(content: '一条普通评论', blockedWords: ['  普通  ']),
        isTrue,
      );
    });

    test('不命中时不屏蔽', () {
      expect(
        isCommentBlocked(content: '正常讨论剧情', blockedWords: ['加群', '广告']),
        isFalse,
      );
    });

    test('findMatchedCommentWord 返回命中的原词', () {
      expect(
        findMatchedCommentWord(
          content: '请看我的主页',
          blockedWords: const <String>['加群', '主页'],
        ),
        '主页',
      );
    });
  });

  group('findMatchedBlockTerm', () {
    test('标签子串命中时返回原屏蔽词', () {
      expect(
        findMatchedBlockTerm(
          blockedTags: const <String>['NTR'],
          blockedAuthors: const <String>[],
          tags: const <String>['NTR作品'],
        ),
        'NTR',
      );
    });

    test('标题命中时返回屏蔽词', () {
      expect(
        findMatchedBlockTerm(
          blockedTags: const <String>['ntr'],
          blockedAuthors: const <String>[],
          title: '被NTR的我',
        ),
        'ntr',
      );
    });

    test('作者精确命中时返回屏蔽词', () {
      expect(
        findMatchedBlockTerm(
          blockedTags: const <String>[],
          blockedAuthors: const <String>['作者B'],
          author: '作者A / 作者B',
        ),
        '作者B',
      );
    });

    test('作者只按整段匹配，不会误命中标签子串', () {
      expect(
        findMatchedBlockTerm(
          blockedTags: const <String>[],
          blockedAuthors: const <String>['作者A'],
          tags: const <String>['作者ABC'],
          author: '作者AB',
        ),
        isNull,
      );
    });

    test('没有命中时返回 null', () {
      expect(
        findMatchedBlockTerm(
          blockedTags: const <String>['tagX'],
          blockedAuthors: const <String>['作者Z'],
          tags: const <String>['tag1'],
          author: '作者A',
          title: '普通作品',
        ),
        isNull,
      );
    });
  });

  group('filterBlockedAlbums', () {
    test('列表条目的分类字段含屏蔽词时直接过滤（搜索/列表层生效）', () {
      final rules = ContentBlockRules.instance;
      rules.replace(tags: ['NTR'], authors: const <String>[]);
      final items = <AlbumSummary>[
        // 列表接口常见形态：tags 为空，NTR 在 category 里。
        AlbumSummary(
          id: '1',
          name: '某个普通标题',
          author: '作者A',
          description: '',
          image: '',
          categoryTitle: 'NTR',
          categorySubTitle: '',
          updateAt: 0,
          addDate: '',
        ),
        AlbumSummary(
          id: '2',
          name: '正常作品',
          author: '作者B',
          description: '',
          image: '',
          categoryTitle: '纯爱',
          categorySubTitle: '',
          updateAt: 0,
          addDate: '',
        ),
      ];
      final visible = filterBlockedAlbums(items);
      expect(visible.map((e) => e.id), <String>['2']);
      rules.replace(tags: const <String>[], authors: const <String>[]);
    });
  });
}
