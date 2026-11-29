import 'package:archive/archive.dart';

// 基础样式独立于章节标题开关：ruby 注音样式始终生效，
// 保证日文原文中的 <ruby>/<rt> 标签在阅读器中正常显示为上方小字。
const String baseCssText = """
ruby {
  ruby-position: over;
}
rt {
  font-size: 0.5em;
  color: #888;
}
""";

ArchiveFile baseCss() {
  return ArchiveFile.string("OEBPS/styles/base.css", baseCssText);
}

ArchiveFile styleCss() {
  return ArchiveFile.string(
    "OEBPS/styles/style.css",
    """.chapter-title {
    margin-top: 0.5em!important;
    font-size: 1.25em!important;
    font-weight: 800!important;
    text-align: center!important;
  }""",
  );
}
