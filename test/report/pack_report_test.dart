import 'dart:convert';
import 'dart:io';

import 'package:bili_novel_packer/report/pack_report.dart';
import 'package:test/test.dart';

void main() {
  group("PackReport", () {
    late Directory tmp;

    setUp(() {
      tmp = Directory.systemTemp.createTempSync("pack_report_test");
    });

    tearDown(() {
      tmp.deleteSync(recursive: true);
    });

    test("test_no_warnings_by_default", () {
      PackReport report = PackReport();
      expect(report.hasWarnings, isFalse);
    });

    test("test_missing_image_triggers_warnings", () {
      PackReport report = PackReport();
      report.addMissingImage("第一章", "https://x.com/a.jpg", "下载失败");
      expect(report.hasWarnings, isTrue);
      expect(report.missingImages, hasLength(1));
      expect(report.missingImages.first["chapter"], equals("第一章"));
      expect(report.missingImages.first["url"], contains("a.jpg"));
    });

    test("test_failed_chapter_triggers_warnings", () {
      PackReport report = PackReport();
      report.addFailedChapter("第二章", "超时");
      expect(report.hasWarnings, isTrue);
      expect(report.failedChapters, hasLength(1));
    });

    test("test_save_writes_valid_json", () {
      PackReport report = PackReport();
      report.addMissingImage("第一章", "https://x.com/a.jpg", "下载失败");
      report.addFailedChapter("第二章", "超时");

      String? path = report.save(tmp.path);
      expect(path, isNotNull);

      Map<String, dynamic> json =
          jsonDecode(File(path!).readAsStringSync()) as Map<String, dynamic>;
      List<dynamic> missing = json["missingImages"] as List<dynamic>;
      List<dynamic> failed = json["failedChapters"] as List<dynamic>;
      expect(missing, hasLength(1));
      expect((missing.first as Map<String, dynamic>)["chapter"], equals("第一章"));
      expect(failed.first, contains("第二章"));
    });

    test("test_save_failure_returns_null", () {
      PackReport report = PackReport();
      // 不存在的目录（含非法嵌套文件占位）→ 落盘失败返回 null 而非抛异常
      String? path = report.save("${tmp.path}${Platform.pathSeparator}a.txt");
      expect(path, isNull);
    });
  });
}
