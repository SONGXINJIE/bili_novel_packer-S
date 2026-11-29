import 'dart:io';

import 'package:bili_novel_packer/light_novel/bili_novel/bili_novel_chapterlog.dart';
import 'package:bili_novel_packer/light_novel/bili_novel/bili_novel_restore.dart';
import 'package:html/dom.dart';
import 'package:html/parser.dart';
import 'package:test/test.dart';

/// 2026-11 站点实际下发的 chapterlog.js（javascript-obfuscator 字符串数组混淆格式）
final String obfuscatedJs = File(
  'test/fixtures/chapterlog_ab.js',
).readAsStringSync();

void main() {
  group("BiliChapterLogTemplate", () {
    test("test_try_parse_string_array_obfuscated_js", () {
      // 常量来自对混淆表达式的独立验算（PowerShell 十六进制求值）
      BiliChapterLogTemplate? template = BiliChapterLogTemplate.tryParse(
        obfuscatedJs,
      );
      expect(template, isNotNull);
      expect(template!.fixedLength, equals(20));
      expect(template.seedMultiplier, equals(891));
      expect(template.seedOffset, equals(403));
      expect(template.a, equals(9302));
      expect(template.c, equals(49397));
      expect(template.mod, equals(233280));
    });

    test("test_try_parse_returns_null_for_garbage", () {
      expect(BiliChapterLogTemplate.tryParse("var a = 1;"), isNull);
      expect(BiliChapterLogTemplate.tryParse(""), isNull);
    });
  });

  group("BiliNovelRestore with parsed params", () {
    /// 独立实现 chapterlog.js 对应的服务端正向打乱：
    /// 对段落值直接做 LCG Fisher-Yates（前 fixedLength 段固定），
    /// 等价于 served[i] = readable[perm[i]]。
    /// 浏览器/restore 端按 readable[perm[i]] = served[i] 还原。
    List<String> forwardShuffle(
      List<String> paragraphs,
      Map<String, int> params,
    ) {
      int count = paragraphs.length;
      int fixedLength = params["fixedLength"]!;
      List<String> head = paragraphs.sublist(
        0,
        fixedLength < count ? fixedLength : count,
      );
      List<String> tail = paragraphs.sublist(head.length);
      int seed = params["seed"]!;
      for (int i = tail.length - 1; i > 0; i--) {
        seed = (seed * params["a"]! + params["c"]!) % params["mod"]!;
        int j = (seed / params["mod"]! * (i + 1)).floor();
        String tmp = tail[i];
        tail[i] = tail[j];
        tail[j] = tmp;
      }
      return [...head, ...tail];
    }

    Document buildChapterDoc(List<String> paragraphTexts) {
      StringBuffer sb = StringBuffer("<html><body><div id='acontent'>");
      for (var text in paragraphTexts) {
        sb.write("<p>$text</p>");
      }
      sb.write("</div></body></html>");
      return parse(sb.toString());
    }

    Element contentOf(Document doc) => doc.querySelector("#acontent")!;

    test("test_restore_reverts_forward_shuffle", () {
      BiliChapterLogTemplate? template = BiliChapterLogTemplate.tryParse(
        obfuscatedJs,
      );
      expect(template, isNotNull);
      Map<String, int> params = template!.toShuffleParams(1234567);

      // 30 段 > fixedLength(20)，触发 LCG 洗牌
      List<String> original = [
        for (int i = 0; i < 30; i++) "第$i段正文内容，用于验证还原逻辑。",
      ];
      List<String> shuffled = forwardShuffle(original, params);

      Element content = contentOf(buildChapterDoc(shuffled));
      BiliNovelRestore.restore(content, params);

      List<String> restored = [
        for (var p in content.children) p.text,
      ];
      expect(restored, equals(original));
    });

    test("test_restore_keeps_short_paragraph_count", () {
      BiliChapterLogTemplate? template = BiliChapterLogTemplate.tryParse(
        obfuscatedJs,
      );
      expect(template, isNotNull);
      Map<String, int> params = template!.toShuffleParams(42);

      // 段落数 <= fixedLength 时不洗牌，原样保留
      List<String> original = [
        for (int i = 0; i < 10; i++) "短篇第$i段。",
      ];
      Element content = contentOf(buildChapterDoc(original));
      BiliNovelRestore.restore(content, params);
      expect([for (var p in content.children) p.text], equals(original));
    });
  });
}
