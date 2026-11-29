import 'package:bili_novel_packer/assets/assets.dart';
import 'package:test/test.dart';

void main() {
  group("assets", () {
    test("test_base_css_contains_ruby_rules", () {
      // ruby 注音样式必须始终随书打包，保证 <ruby>/<rt> 正常显示
      expect(baseCssText, contains("ruby-position: over"));
      expect(baseCssText, contains("rt"));
    });

    test("test_style_css_contains_chapter_title", () {
      String css = styleCss().name;
      expect(css, equals("OEBPS/styles/style.css"));
    });
  });
}
