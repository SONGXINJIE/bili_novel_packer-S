import 'dart:io';
import 'dart:typed_data';

import 'package:bili_novel_packer/light_novel/base/light_novel_model.dart';
import 'package:bili_novel_packer/util/file_name_util.dart';
import 'package:bili_novel_packer/util/url_util.dart';
import 'package:path/path.dart' as path;

/// 打包断点续传缓存。
///
/// 命名规范（所有缓存路径与 key 必须经由本类生成，禁止外部散落拼接）：
/// ```
/// cache/<host>-<novelId>/
///   ├── chapters/<chapterKey>.html   # 章节原始内容（getNovelChapter 返回的 outerHtml）
///   └── images/<imageKey>.bin        # 图片原始字节
/// ```
/// - 章节目录名 = 站点 host(去掉 www.) + 小说数字 id，隔离不同站点/不同书
/// - chapterKey = 章节 URL 路径中最后一段数字（多页章节以第一页 URL 为准，天然稳定），
///   无数字时回退为 URL 的 FNV-1a 哈希
/// - imageKey = URL 文件名(净化后) + 完整 URL 的 FNV-1a 哈希前 8 位（防同名冲突）
class PackCache {
  static const String cacheRootName = "cache";
  static const String _chaptersDirName = "chapters";
  static const String _imagesDirName = "images";
  static const String _chapterExtension = ".html";
  static const String _imageExtension = ".bin";
  static const int _imageKeyHashLength = 8;
  static const int _imageKeyBaseMaxLength = 40;

  final Directory novelDir;

  PackCache._(this.novelDir);

  /// 按小说定位缓存目录，目录按需创建。
  factory PackCache.forNovel(Novel novel, {String? root}) {
    String base = root ?? cacheRootName;
    return PackCache._(
      Directory(path.join(base, _novelDirName(novel))),
    );
  }

  static String _novelDirName(Novel novel) {
    String host = Uri.tryParse(novel.url ?? "")?.host ?? "";
    if (host.toLowerCase().startsWith("www.")) {
      host = host.substring(4);
    }
    host = host.isEmpty ? "unknown" : host;
    return "$host-${novel.id}";
  }

  /// 章节 URL -> 缓存文件名 key（不含扩展名）。
  /// 只取路径部分的最后一段数字，避免 query 参数（时间戳等）导致缓存失效。
  static String chapterKey(Chapter chapter) {
    return _urlPathKey(chapter.chapterUrl) ?? _hashKey("name:${chapter.chapterName}");
  }

  /// 图片 URL -> 缓存文件名 key（不含扩展名）。
  /// 文件名保留可读性，完整 URL 哈希防同名冲突。
  static String imageKey(String url) {
    String base = FileNameUtil.sanitize(URLUtil.getFileName(url));
    base = base.replaceAll(RegExp(r"\s+"), "");
    if (base.isEmpty || base == "_") {
      base = "image";
    }
    if (base.length > _imageKeyBaseMaxLength) {
      base = base.substring(0, _imageKeyBaseMaxLength);
    }
    return "${base}_${_hashKey(url)}";
  }

  /// 提取 URL 路径中最后一段数字，无数字返回 null。
  static String? _urlPathKey(String? url) {
    if (url == null || url.trim().isEmpty) {
      return null;
    }
    Uri? uri = Uri.tryParse(url.trim());
    String pathPart = uri?.path ?? url.trim();
    Iterable<RegExpMatch> matches = RegExp(r"\d+").allMatches(pathPart);
    if (matches.isEmpty) {
      return null;
    }
    return matches.last.group(0);
  }

  /// 无数字可用时的回退 key：完整输入的 FNV-1a 哈希（纯算法，跨运行稳定，无第三方依赖）。
  static String _hashKey(String input) {
    const int fnvPrime = 0x01000193;
    int hash = 0x811C9DC5;
    for (int i = 0; i < input.length; i++) {
      hash ^= input.codeUnitAt(i);
      hash = (hash * fnvPrime) & 0xFFFFFFFF;
    }
    return hash.toRadixString(16).padLeft(_imageKeyHashLength, "0");
  }

  File _chapterFile(Chapter chapter) {
    return File(
      path.join(
        novelDir.path,
        _chaptersDirName,
        "${chapterKey(chapter)}$_chapterExtension",
      ),
    );
  }

  File _imageFile(String url) {
    return File(
      path.join(novelDir.path, _imagesDirName, "${imageKey(url)}$_imageExtension"),
    );
  }

  /// 读取章节缓存，未命中返回 null。
  String? loadChapter(Chapter chapter) {
    File file = _chapterFile(chapter);
    if (!file.existsSync()) {
      return null;
    }
    return file.readAsStringSync();
  }

  /// 保存章节缓存（内容为 getNovelChapter 返回的 outerHtml）。
  void saveChapter(Chapter chapter, String html) {
    File file = _chapterFile(chapter);
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(html);
  }

  /// 读取图片缓存，未命中返回 null。
  Uint8List? loadImage(String url) {
    File file = _imageFile(url);
    if (!file.existsSync()) {
      return null;
    }
    return file.readAsBytesSync();
  }

  /// 保存图片缓存。
  void saveImage(String url, Uint8List data) {
    File file = _imageFile(url);
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(data);
  }
}
