import 'dart:convert';
import 'dart:io';

import 'package:bili_novel_packer/console/console.dart';
import 'package:bili_novel_packer/logger.dart';

/// 打包过程告警收集器。
///
/// 收集缺图（下载失败/数据损坏）与失败章节，打包结束输出汇总并落盘
/// pack-report.json，让"成品少了什么"可追溯，而不是静默跳过。
class PackReport {
  final List<Map<String, String>> missingImages = [];
  final List<String> failedChapters = [];

  static const String _reportFileName = "pack-report.json";

  bool get hasWarnings => missingImages.isNotEmpty || failedChapters.isNotEmpty;

  void addMissingImage(String chapterName, String url, String reason) {
    missingImages.add({"chapter": chapterName, "url": url, "reason": reason});
    logger.w("缺图 [$chapterName] $url: $reason");
  }

  void addFailedChapter(String chapterName, String reason) {
    failedChapters.add("$chapterName: $reason");
    logger.e("失败章节 [$chapterName]: $reason");
  }

  /// 打包结束时输出 ⚠ 汇总，无警告时静默。
  void printSummary() {
    if (!hasWarnings) {
      return;
    }
    console.writeLine("⚠ 打包完成，但有警告:");
    if (missingImages.isNotEmpty) {
      console.writeLine("  - 缺图 ${missingImages.length} 张");
    }
    if (failedChapters.isNotEmpty) {
      console.writeLine(
        "  - 失败章节 ${failedChapters.length} 个: ${failedChapters.join("; ")}",
      );
    }
  }

  /// 报告落盘到书目录，成功返回文件路径。
  /// 落盘失败仅记日志，不影响打包结果。
  String? save(String bookDir) {
    try {
      File file = File("$bookDir${Platform.pathSeparator}$_reportFileName");
      String json = const JsonEncoder.withIndent("  ").convert({
        "missingImages": missingImages,
        "failedChapters": failedChapters,
      });
      file.writeAsStringSync(json);
      return file.path;
    } catch (e) {
      logger.w("打包报告落盘失败: $e");
      return null;
    }
  }
}
