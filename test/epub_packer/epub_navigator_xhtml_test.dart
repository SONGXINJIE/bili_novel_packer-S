import 'package:bili_novel_packer/epub_packer/epub_navigator_xhtml.dart';
import 'package:bili_novel_packer/epub_packer/epub_navigator_ncx.dart';
import 'package:test/test.dart';

void main() {
  group("EpubNavigatorXHtml", () {
    test("test_build_nav_does_not_crash_when_first_nav_point_has_no_src", () {
      // 合并打包时零章节分卷的 NavPoint 没有 src，构建 toc 时不得崩溃
      var nav = EpubNavigatorXHtml();
      NavPoint volumePoint = NavPoint("第一卷");
      nav.addNavPoint(volumePoint);
      expect(nav.build().toXmlString(pretty: true), isNotEmpty);
    });

    test("test_build_nav_with_children_falls_back_to_empty_href", () {
      var nav = EpubNavigatorXHtml();
      NavPoint volumePoint = NavPoint("第一卷");
      volumePoint.addChild(NavPoint("第一章", src: "chapter000001.xhtml"));
      nav.addNavPoint(volumePoint);
      String xml = nav.build().toXmlString(pretty: true);
      expect(xml, contains("第一卷"));
      expect(xml, contains("chapter000001.xhtml"));
    });
  });
}
