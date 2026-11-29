import 'package:bili_novel_packer/util/file_name_util.dart';
import 'package:test/test.dart';

void main() {
  group("FileNameUtil.sanitize", () {
    test("test_sanitize_replaces_path_separators", () {
      // 远程书名含路径分隔符时不得产生目录穿越
      expect(FileNameUtil.sanitize("../../etc/passwd"), equals(". .. etc passwd"));
      expect(FileNameUtil.sanitize("Fate/Strange Fake"), equals("Fate Strange Fake"));
      expect(FileNameUtil.sanitize(r"a\b\c"), equals("a b c"));
    });

    test("test_sanitize_replaces_windows_illegal_chars", () {
      expect(FileNameUtil.sanitize("问题儿童都来自异世界?"), equals("问题儿童都来自异世界"));
      expect(FileNameUtil.sanitize("16:00的召唤魔法"), equals("16 00的召唤魔法"));
      expect(FileNameUtil.sanitize('a<b>c"d|e*f'), equals("a b c d e f"));
    });

    test("test_sanitize_strips_control_chars", () {
      // 控制字符(含 NUL)在 Windows 文件名中非法，必须被替换
      expect(FileNameUtil.sanitize("a\x00b\x01c\x1Fd"), equals("a b c d"));
    });

    test("test_sanitize_handles_windows_reserved_names", () {
      expect(FileNameUtil.sanitize("CON"), equals("_CON"));
      expect(FileNameUtil.sanitize("con"), equals("_con"));
      expect(FileNameUtil.sanitize("Nul"), equals("_Nul"));
      expect(FileNameUtil.sanitize("COM1"), equals("_COM1"));
      expect(FileNameUtil.sanitize("LPT9"), equals("_LPT9"));
      // "CON." 去掉尾部点后才是保留名
      expect(FileNameUtil.sanitize("CON."), equals("_CON"));
      // 普通名字不受影响
      expect(FileNameUtil.sanitize("console"), equals("console"));
    });

    test("test_sanitize_trims_leading_and_trailing_dots", () {
      expect(FileNameUtil.sanitize(".123456."), equals("123456"));
    });

    test("test_sanitize_keeps_normal_name", () {
      expect(FileNameUtil.sanitize("无职转生"), equals("无职转生"));
    });
  });
}
