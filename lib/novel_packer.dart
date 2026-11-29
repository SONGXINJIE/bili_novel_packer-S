import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:bili_novel_packer/assets/assets.dart';
import 'package:bili_novel_packer/cache/pack_cache.dart';
import 'package:bili_novel_packer/console/console.dart';
import 'package:bili_novel_packer/epub_packer/epub_navigator_ncx.dart';
import 'package:bili_novel_packer/epub_packer/epub_packer.dart';
import 'package:bili_novel_packer/light_novel/base/light_novel_cover_detector.dart';
import 'package:bili_novel_packer/light_novel/base/light_novel_model.dart';
import 'package:bili_novel_packer/light_novel/base/light_novel_source.dart';
import 'package:bili_novel_packer/logger.dart';
import 'package:bili_novel_packer/media_type.dart' as media_type;
import 'package:bili_novel_packer/pack_option.dart';
import 'package:bili_novel_packer/report/pack_report.dart';
import 'package:bili_novel_packer/util/file_name_util.dart';
import 'package:bili_novel_packer/util/html_util.dart';
import 'package:bili_novel_packer/util/image_format.dart';
import 'package:bili_novel_packer/util/sequence.dart';
import 'package:bili_novel_packer/util/volume_util.dart';
import 'package:html/dom.dart';
import 'package:html/parser.dart';

class NovelPacker {
  final LightNovelSource source;

  // 断点续传缓存，由 packVolume/packCombine 按当前小说初始化。
  // 用实例字段而非函数参数，避免调用链参数继续膨胀。
  PackCache? _cache;

  // 打包告警收集（缺图/失败章节），打包结束输出汇总并落盘。
  final PackReport _report = PackReport();

  // 并发预取批次大小。
  // 网络抓取（章节 + 图片）可并发，EPUB 写入必须按原顺序串行：
  // RateLimitInterceptor 是 QueuedInterceptor，并发请求会排队，总速率不变。
  static const int _prefetchBatchSize = 4;

  NovelPacker(this.source);

  Future<void> packVolume({
    required LightNovelSource source,
    required Volume volume,
    required PackOption option,
  }) async {
    Novel novel = volume.catalog.novel;
    String epubName = _getEpubVolumeName(volume);
    if (File(epubName).existsSync()) {
      console.writeLine("EPUB 已存在，跳过打包（如需重新打包请删除文件）: $epubName\n");
      logger.i("EPUB 已存在，跳过: $epubName");
      return;
    }
    console.writeLine("开始打包 ${volume.volumeName}...");
    logger.i("开始打包 ${volume.volumeName}");
    _cache = PackCache.forNovel(novel);
    EpubPacker packer = EpubPacker(epubName);
    _fillEpubVolume(packer, volume);
    // 基础样式（ruby 注音等）始终生效，与章节标题开关无关
    packer.addStylesheet(baseCss());
    if (option.addChapterTitle) {
      packer.addStylesheet(styleCss());
    }
    LightNovelCoverDetector detector = LightNovelCoverDetector();

    Sequence chapterSeq = Sequence();
    Sequence imageSeq = Sequence();
    int total = volume.chapters.length;
    int chapterIndex = 0;
    while (chapterIndex < total) {
      int batchEnd = chapterIndex + _prefetchBatchSize;
      if (batchEnd > total) {
        batchEnd = total;
      }
      List<Chapter> batch = volume.chapters.sublist(chapterIndex, batchEnd);
      if (batch.length > 1) {
        console.writeLine("抓取中: 第 ${chapterIndex + 1}-$batchEnd 章");
      }
      List<_PreparedChapter> preparedList = await Future.wait(
        batch.map(_prepareChapter),
      );

      for (int j = 0; j < preparedList.length; j++) {
        int i = chapterIndex + j;
        _PreparedChapter prepared = preparedList[j];
        var chapter = prepared.chapter;
        console.write("[${i + 1}/$total] ${chapter.chapterName}");
        if (prepared.error != null) {
          console.writeLine(" ✗ 失败: ${prepared.error}");
          if (option.skipFailedChapters) {
            _report.addFailedChapter(chapter.chapterName, "${prepared.error}");
            continue;
          }
          Error.throwWithStackTrace(
            prepared.error!,
            prepared.stackTrace ?? StackTrace.current,
          );
        }
        Document doc = await _resolveChapter(
          chapter: chapter,
          prepared: prepared,
          packer: packer,
          imageSeq: imageSeq,
          addChapterTitle: option.addChapterTitle,
          detector: detector,
        );
        _addTitle(doc, chapter.chapterName);
        String html = _closeTag(doc);
        html = _appendXmlDeclare(html);
        String chapterId = chapterSeq.next.toString().padLeft(6, "0");
        packer.addChapter(
          name: "OEBPS/chapter$chapterId.xhtml",
          title: chapter.chapterName,
          chapterContent: html,
        );
        console.writeLine(" ✓");
      }
      chapterIndex = batchEnd;
    }
    // 设置封面
    await _resolveCover(
      volume: volume,
      packer: packer,
      imageSeq: imageSeq,
      coverDetector: detector,
    );
    // 写出目标文件
    packer.pack();
    _finishReport(epubName);
    logger.i("EPUB file: ${packer.absolutePath}\n");
    console.writeLine("打包完成: ${packer.absolutePath}\n");
  }

  /// 打包结束输出告警汇总并落盘报告（仅在有警告时提示文件路径）。
  void _finishReport(String epubName) {
    _report.printSummary();
    String? reportPath = _report.save(File(epubName).parent.path);
    if (_report.hasWarnings && reportPath != null) {
      console.writeLine("  报告文件: $reportPath");
    }
  }

  String _getEpubVolumeName(Volume volume) {
    String title = FileNameUtil.sanitize(volume.catalog.novel.title);
    String volumeName = FileNameUtil.sanitize(volume.volumeName);
    if (volumeName == "") {
      return "$title${Platform.pathSeparator}$title.epub";
    }
    if (volumeName.startsWith(title)) {
      return "$title${Platform.pathSeparator}$volumeName.epub";
    }
    return "$title${Platform.pathSeparator}$title $volumeName.epub";
  }

  void _fillEpubVolume(EpubPacker packer, Volume volume) {
    var novel = volume.catalog.novel;
    packer.docTitle = "${volume.catalog.novel.title} ${volume.volumeName}";
    if (volume.volumeName.startsWith(volume.catalog.novel.title)) {
      packer.docTitle = volume.volumeName;
    }
    packer.creator = volume.catalog.novel.author;
    packer.source = novel.url;
    packer.publisher = novel.publisher;
    packer.subjects = novel.tags ?? [];
    packer.description = novel.description;
    // 当识别出丛书编号时才设置丛书名 否则丛书编号会被当成1
    packer.calibreSeriesIndex = VolumeUtil.getSeriesIndex(volume.volumeName);
    if (packer.calibreSeriesIndex != null) {
      packer.calibreSeries = volume.catalog.novel.title;
    }
  }

  Future<void> packCombine({
    required LightNovelSource source,
    required Novel novel,
    required PackOption option,
  }) async {
    String epubName = _getEpubCombineName(novel);
    if (File(epubName).existsSync()) {
      console.writeLine("EPUB 已存在，跳过打包（如需重新打包请删除文件）: $epubName");
      logger.i("EPUB 已存在，跳过: $epubName");
      return;
    }
    _cache = PackCache.forNovel(novel);
    EpubPacker packer = EpubPacker(epubName);
    _fillEpubCombine(packer, novel);

    Sequence chapterSeq = Sequence();
    Sequence imageSeq = Sequence();

    Uint8List? coverData = novel.coverUrl == null
        ? null
        : await _downloadImageByUrl(novel.coverUrl!, "封面");
    if (coverData != null && coverData.isNotEmpty) {
      String coverId = imageSeq.next.toString().padLeft(6, '0');
      String coverName = "images/$coverId.jpg";
      packer.addImage(name: "OEBPS/$coverName", data: coverData);
      packer.cover = coverName;
    }

    if (option.addChapterTitle) {
      packer.addStylesheet(styleCss());
    }
    // 基础样式（ruby 注音等）始终生效，与章节标题开关无关
    packer.addStylesheet(baseCss());

    int chapterDone = 0;
    int chapterTotal = option.selectedVolumes.fold(
      0,
      (sum, volume) => sum + volume.chapters.length,
    );
    for (Volume volume in option.selectedVolumes) {
      logger.i("开始处理: ${volume.volumeName}");
      console.writeLine("正在处理: ${volume.volumeName}");
      NavPoint volumeNavPoint = NavPoint(volume.volumeName);

      int chapterIndex = 0;
      int volumeChapterCount = volume.chapters.length;
      while (chapterIndex < volumeChapterCount) {
        int batchEnd = chapterIndex + _prefetchBatchSize;
        if (batchEnd > volumeChapterCount) {
          batchEnd = volumeChapterCount;
        }
        List<Chapter> batch = volume.chapters.sublist(chapterIndex, batchEnd);
        if (batch.length > 1) {
          console.writeLine(
            "抓取中: ${volume.volumeName} 第 ${chapterIndex + 1}-$batchEnd 章",
          );
        }
        List<_PreparedChapter> preparedList = await Future.wait(
          batch.map(_prepareChapter),
        );

        for (int j = 0; j < preparedList.length; j++) {
          int i = chapterIndex + j;
          _PreparedChapter prepared = preparedList[j];
          var chapter = prepared.chapter;
          chapterDone++;
          console.write("[$chapterDone/$chapterTotal] ${chapter.chapterName}");
          if (prepared.error != null) {
            console.writeLine(" ✗ 失败: ${prepared.error}");
            if (option.skipFailedChapters) {
              _report.addFailedChapter(chapter.chapterName, "${prepared.error}");
              continue;
            }
            Error.throwWithStackTrace(
              prepared.error!,
              prepared.stackTrace ?? StackTrace.current,
            );
          }
          Document doc = await _resolveChapter(
            chapter: chapter,
            prepared: prepared,
            packer: packer,
            imageSeq: imageSeq,
            addChapterTitle: option.addChapterTitle,
          );
          _addTitle(doc, chapter.chapterName);
          String html = _closeTag(doc);
          html = _appendXmlDeclare(html);
          String chapterId = chapterSeq.next.toString().padLeft(6, "0");
          String name = "chapter$chapterId.xhtml";
          packer.addChapter(
            addNavPoint: false,
            name: "OEBPS/$name",
            title: chapter.chapterName,
            chapterContent: html,
          );
          NavPoint chapterNavPoint = NavPoint(chapter.chapterName, src: name);
          volumeNavPoint.addChild(chapterNavPoint);
          if (i == 0) {
            volumeNavPoint.src = name;
          }
          console.writeLine(" ✓");
        }
        chapterIndex = batchEnd;
      }
      packer.addNavPoint(volumeNavPoint);
      logger.i("处理完成: ${volume.volumeName}");
    }
    packer.pack();
    _finishReport(epubName);
    logger.i("EPUB file: ${packer.absolutePath}");
    console.writeLine("打包完成: ${packer.absolutePath}");
  }

  String _getEpubCombineName(Novel novel) {
    String title = FileNameUtil.sanitize(novel.title);
    return "$title${Platform.pathSeparator}$title.epub";
  }

  void _fillEpubCombine(EpubPacker packer, Novel novel) {
    packer.docTitle = novel.title;
    packer.creator = novel.author;
    packer.source = novel.url;
    packer.publisher = novel.publisher;
    packer.subjects = novel.tags ?? [];
    packer.description = novel.description;
  }

  /// 预取单章：并发抓取章节文档并预下载本章图片。
  /// 网络错误不在此处抛出，随结果返回，由顺序写入阶段决定中断还是跳过。
  Future<_PreparedChapter> _prepareChapter(Chapter chapter) async {
    try {
      Document doc = await _loadOrFetchChapter(chapter);
      Map<String, Uint8List?> images = await _prefetchImages(
        doc,
        chapter.chapterName,
      );
      return _PreparedChapter(chapter: chapter, doc: doc, images: images);
    } catch (e, stackTrace) {
      return _PreparedChapter(
        chapter: chapter,
        error: e,
        stackTrace: stackTrace,
      );
    }
  }

  /// 并发下载本章全部图片到 URL -> 字节 映射。
  /// _downloadImageByUrl 内部已处理异常并记录缺图，此处不会抛出。
  Future<Map<String, Uint8List?>> _prefetchImages(
    Document doc,
    String chapterName,
  ) async {
    Map<String, Uint8List?> images = {};
    List<Future<void>> tasks = [];
    for (var img in doc.querySelectorAll("img")) {
      String? src = img.attributes["src"];
      if (src == null || src.trim().isEmpty) {
        continue;
      }
      if (images.containsKey(src)) {
        continue;
      }
      images[src] = null; // 占位，同章重复 URL 只下载一次
      tasks.add(
        _downloadImageByUrl(src, chapterName).then((data) {
          images[src] = data;
        }),
      );
    }
    await Future.wait(tasks);
    return images;
  }

  Future<Document> _resolveChapter({
    required Chapter chapter,
    required _PreparedChapter prepared,
    required EpubPacker packer,
    required bool addChapterTitle,
    required Sequence imageSeq,
    LightNovelCoverDetector? detector,
  }) async {
    Document doc = prepared.doc!;
    // 处理图片资源
    await _resolveImages(
      doc: doc,
      chapter: chapter,
      images: prepared.images!,
      packer: packer,
      imageSeq: imageSeq,
      detector: detector,
    );
    // 清理洗牌还原/站点模板残留的空段落
    HTMLUtil.removeEmptyParagraphs(doc.body!);

    // 添加章节标题
    if (addChapterTitle) {
      doc.head!.append(
        Element.html(
          '<link rel="stylesheet" type="text/css" href="styles/style.css">',
        ),
      );
      var firstChild = doc.body!.firstChild;
      Node chapterTitle = HTMLUtil.buildChapterTitle(chapter.chapterName);
      doc.body!.insertBefore(chapterTitle, firstChild);
    }
    return doc;
  }

  /// 章节缓存优先：命中则跳过网络请求，是断点续传的核心路径。
  Future<Document> _loadOrFetchChapter(Chapter chapter) async {
    String? cachedHtml = _cache?.loadChapter(chapter);
    if (cachedHtml != null) {
      logger.i("章节缓存命中: ${chapter.chapterName}");
      return parse(cachedHtml);
    }
    Document doc = await source.getNovelChapter(chapter);
    _cache?.saveChapter(chapter, doc.outerHtml);
    return doc;
  }

  Future<void> _resolveImages({
    required Document doc,
    required Chapter chapter,
    required Map<String, Uint8List?> images,
    required EpubPacker packer,
    required Sequence imageSeq,
    required LightNovelCoverDetector? detector,
  }) async {
    List<Element> imgList = doc.querySelectorAll("img");
    for (var img in imgList) {
      String? src = img.attributes["src"];
      Uint8List? imageData = src == null ? null : images[src];
      if (imageData == null) {
        // 下载失败/为空的图片已在预取阶段记录，这里不重复报告
        continue;
      }
      // 数据损坏/格式无法识别：不写入 EPUB，记入报告避免静默缺图
      if (!ImageFormat.isValid(imageData)) {
        _report.addMissingImage(
          chapter.chapterName,
          src ?? "<无src>",
          "图片数据损坏(${imageData.length}B 或格式无法识别)",
        );
        continue;
      }
      // 按真实格式命名并标注，避免站点返回 PNG/WebP 时错标 image/jpeg
      String ext = ImageFormat.detectExtension(imageData) ?? "jpg";
      String mediaType =
          ImageFormat.detectMediaType(imageData) ?? media_type.jpeg;
      String imageName = "${imageSeq.next.toString().padLeft(6, '0')}.$ext";
      String relativeSrc = "images/$imageName";
      packer.addImage(
        name: "OEBPS/$relativeSrc",
        data: imageData,
        mediaType: mediaType,
      );
      img.attributes["src"] = relativeSrc;
      try {
        detector?.add("OEBPS/$relativeSrc", imageData);
      } on UnsupportedImageException catch (e) {
        console.writeLine("$src ${e.message}");
      }
    }
    HTMLUtil.wrapDuoKanImage(doc.body!);
  }

  Future<Uint8List?> _downloadImageByUrl(String url, String chapterName) async {
    try {
      Uint8List? imageData = _cache?.loadImage(url);
      if (imageData == null) {
        logger.i("开始下载图片: $url");
        imageData = await source.getImage(url);
        if (imageData.isNotEmpty) {
          _cache?.saveImage(url, imageData);
        }
      } else {
        logger.i("图片缓存命中: $url");
      }
      if (imageData.isEmpty) {
        console.writeLine("$url 图片下载失败: 图片下载为空");
        _report.addMissingImage(chapterName, url, "图片下载为空");
        return null;
      }
      return imageData;
    } catch (e) {
      console.writeLine("$url 图片下载失败: $e");
      _report.addMissingImage(chapterName, url, "下载失败: $e");
      return null;
    }
  }

  Future<void> _resolveCover({
    required Volume volume,
    required EpubPacker packer,
    required Sequence imageSeq,
    required LightNovelCoverDetector coverDetector,
  }) async {
    // 优先使用volume.cover 但需检测比例
    if (volume.cover != null) {
      String coverId = imageSeq.next.toString().padLeft(6, '0');
      Uint8List? coverData = await _downloadImageByUrl(volume.cover!, "封面");
      if (coverData != null && ImageFormat.isValid(coverData)) {
        String ext = ImageFormat.detectExtension(coverData) ?? "jpg";
        String mediaType =
            ImageFormat.detectMediaType(coverData) ?? media_type.jpeg;
        String coverName = "images/$coverId.$ext";
        packer.addImage(
          name: "OEBPS/$coverName",
          data: coverData,
          mediaType: mediaType,
        );
        coverDetector.addFirst("OEBPS/$coverName", coverData);
      }
    }
    String? cover = coverDetector.detectCover();
    if (cover != null) {
      packer.cover = cover.replaceFirst("OEBPS/", "");
    }
  }

  // 添加title元素
  void _addTitle(Document document, String title) {
    var element = document.createElement("title");
    element.text = title;
    document.head?.append(element);
  }

  /// 将标签闭合
  String _closeTag(Document document) {
    String html = document.outerHtml;
    RegExp regExp = RegExp("(<(?:img|link).*?)>");
    Iterable<RegExpMatch> matches = regExp.allMatches(html);
    for (var match in matches) {
      String segment = match.group(0)!;
      if (!segment.endsWith("/>")) {
        String newImg = "${match.group(1)!}/>";
        html = html.replaceAll(segment, newImg);
      }
    }
    return html;
  }

  String _appendXmlDeclare(String html) {
    String xml = '<?xml version="1.0" encoding="utf-8"?>';
    String docType = '<!DOCTYPE html>';
    return '$xml\n$docType\n$html';
  }
}

/// 并发预取结果：成功时携带文档与图片字节映射，失败时携带异常。
/// 异常不在预取阶段抛出，推迟到按顺序写入时处理，保证宽松/严格策略一致。
class _PreparedChapter {
  _PreparedChapter({
    required this.chapter,
    this.doc,
    this.images,
    this.error,
    this.stackTrace,
  });

  final Chapter chapter;
  final Document? doc;
  final Map<String, Uint8List?>? images;
  final Object? error;
  final StackTrace? stackTrace;
}
