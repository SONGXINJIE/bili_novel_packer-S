import 'dart:io';
import 'dart:typed_data';

import 'package:bili_novel_packer/cache/pack_cache.dart';
import 'package:bili_novel_packer/light_novel/base/light_novel_model.dart';
import 'package:path/path.dart' as path;
import 'package:test/test.dart';

Novel buildNovel({String url = "https://www.bilinovel.net/novel/2340.html"}) {
  return Novel()
    ..id = "2340"
    ..url = url
    ..title = "测试小说";
}

Chapter buildChapter() {
  Volume volume = Volume("第一卷", Catalog(buildNovel()));
  return Chapter("第一章 开端", "https://www.bilinovel.net/novel/2340/123456.html", volume);
}

void main() {
  group("PackCache 命名规范", () {
    test("test_chapter_key_uses_last_path_digits", () {
      expect(PackCache.chapterKey(buildChapter()), equals("123456"));
    });

    test("test_chapter_key_ignores_query_timestamp", () {
      Volume volume = Volume("第一卷", Catalog(buildNovel()));
      // query 中的时间戳不得影响章节 key
      Chapter a = Chapter("a", "https://x.com/novel/1/100.html?v=1719562558", volume);
      Chapter b = Chapter("b", "https://x.com/novel/1/100.html?v=9999999999", volume);
      expect(PackCache.chapterKey(a), equals(PackCache.chapterKey(b)));
    });

    test("test_chapter_key_falls_back_to_hash_without_digits", () {
      Volume volume = Volume("第一卷", Catalog(buildNovel()));
      Chapter chapter = Chapter("无数字", "https://x.com/chapter/abc.html", volume);
      String key = PackCache.chapterKey(chapter);
      expect(key, isNot(contains("/")));
      expect(key.length, greaterThanOrEqualTo(8));
    });

    test("test_image_key_sanitized_with_hash_suffix", () {
      String url = "https://www.bilinovel.net/files/article/image/2340s.jpg?1719562558";
      String key = PackCache.imageKey(url);
      // 可读文件名前缀 + 8 位哈希后缀
      expect(key, startsWith("2340s.jpg_"));
      expect(key, matches(RegExp(r"_[0-9a-f]{8}$")));
      // 同一 URL key 稳定（跨运行一致）
      expect(PackCache.imageKey(url), equals(PackCache.imageKey(url)));
      // 不同 URL 不冲突（即使文件名相同）
      String other = "https://www.bilinovel.net/other/dir/2340s.jpg?1";
      expect(PackCache.imageKey(other), isNot(equals(key)));
    });

    test("test_image_key_rejects_path_traversal_chars", () {
      // 文件名段无法携带路径穿越字符
      String url = "https://x.com/a/b/../../evil:*.jpg";
      String key = PackCache.imageKey(url);
      expect(key.contains("/"), isFalse);
      expect(key.contains(r"\"), isFalse);
      expect(key.contains(".."), isFalse);
      expect(key.contains(":"), isFalse);
    });

    test("test_novel_dir_isolates_host_and_id", () {
      String dirBili = PackCache.forNovel(
        buildNovel(),
        root: "cache",
      ).novelDir.path;
      String dirWenku = PackCache.forNovel(
        buildNovel(url: "https://www.wenku8.net/2340.html"),
        root: "cache",
      ).novelDir.path;
      expect(dirBili, contains("bilinovel.net-2340"));
      expect(dirWenku, contains("wenku8.net-2340"));
      expect(dirBili, isNot(equals(dirWenku)));
    });
  });

  group("PackCache 存取", () {
    late Directory tmp;
    late PackCache cache;

    setUp(() {
      tmp = Directory.systemTemp.createTempSync("pack_cache_test");
      cache = PackCache.forNovel(buildNovel(), root: tmp.path);
    });

    tearDown(() {
      tmp.deleteSync(recursive: true);
    });

    test("test_chapter_roundtrip", () {
      Chapter chapter = buildChapter();
      expect(cache.loadChapter(chapter), isNull);
      cache.saveChapter(chapter, "<html><body>内容</body></html>");
      expect(cache.loadChapter(chapter), contains("内容"));
    });

    test("test_image_roundtrip", () {
      String url = "https://www.bilinovel.net/files/2340s.jpg";
      expect(cache.loadImage(url), isNull);
      cache.saveImage(url, Uint8List.fromList([1, 2, 3, 255]));
      expect(cache.loadImage(url), equals([1, 2, 3, 255]));
    });

    test("test_cache_file_lays_under_novel_dir", () {
      Chapter chapter = buildChapter();
      cache.saveChapter(chapter, "data");
      String chapterPath = cache.loadChapter(chapter)!;
      // 返回的是内容而非路径，改为直接断言文件位置
      File file = File(
        path.join(
          tmp.path,
          "bilinovel.net-2340",
          "chapters",
          "123456.html",
        ),
      );
      expect(file.existsSync(), isTrue);
      expect(file.readAsStringSync(), "data");
      expect(chapterPath, "data");
    });
  });
}
