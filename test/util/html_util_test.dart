import 'package:bili_novel_packer/util/html_util.dart';
import 'package:html/parser.dart';
import 'package:test/test.dart';

void main() {
  group("HTMLUtil.buildChapterTitle", () {
    test("test_build_chapter_title_escapes_html_injection", () {
      // 章节标题来自远程站点，含标签字符时必须转义而不是被解析为元素
      var element = HTMLUtil.buildChapterTitle('<script>alert(1)</script>');
      String html = element.outerHtml;
      expect(html, isNot(contains("<script>")));
      expect(element.text, equals('<script>alert(1)</script>'));
    });

    test("test_build_chapter_title_keeps_class", () {
      var element = HTMLUtil.buildChapterTitle("第一章 开端");
      expect(element.className, equals("chapter-title"));
      expect(element.outerHtml, contains('<div class="chapter-title">'));
    });
  });

  group("HTMLUtil.removeEmptyParagraphs", () {
    test("test_removes_empty_and_whitespace_paragraphs", () {
      var doc = parse(
        "<body><div id='acontent'><p>有字</p><p>   </p><p></p></div></body>",
      );
      HTMLUtil.removeEmptyParagraphs(doc.querySelector("#acontent")!);
      var ps = doc.querySelectorAll("#acontent p");
      expect(ps, hasLength(1));
      expect(ps.first.text, equals("有字"));
    });

    test("test_keeps_paragraph_with_image", () {
      var doc = parse(
        "<body><div id='acontent'><p><img src='a.jpg'/></p></div></body>",
      );
      HTMLUtil.removeEmptyParagraphs(doc.querySelector("#acontent")!);
      expect(doc.querySelectorAll("#acontent p"), hasLength(1));
    });

    test("test_keeps_paragraph_with_nested_text", () {
      var doc = parse(
        "<body><div id='acontent'><p><span>嵌套文本</span></p></div></body>",
      );
      HTMLUtil.removeEmptyParagraphs(doc.querySelector("#acontent")!);
      expect(doc.querySelectorAll("#acontent p"), hasLength(1));
    });
  });
}
