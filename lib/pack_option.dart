import 'package:bili_novel_packer/light_novel/base/light_novel_model.dart';

class PackOption {
  // 是否添加章节标题
  late bool addChapterTitle;

  // 章节下载失败时是否跳过继续（默认 false = 严格模式，失败即中断整包）
  late bool skipFailedChapters;

  // 选择要打包的分卷
  late List<Volume> selectedVolumes;

  PackOption();

  PackOption.all({
    required this.addChapterTitle,
    required this.selectedVolumes,
    this.skipFailedChapters = false,
  });

  @override
  String toString() {
    return 'addChapterTitle = $addChapterTitle, skipFailedChapters = $skipFailedChapters, selectedVolumes = $selectedVolumes';
  }
}
