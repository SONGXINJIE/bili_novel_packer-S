/// Windows 文件系统保留设备名，任何大小写组合（含带扩展名）均不可用作文件名
const Set<String> _windowsReservedNames = {
  "CON", "PRN", "AUX", "NUL",
  "COM1", "COM2", "COM3", "COM4", "COM5", "COM6", "COM7", "COM8", "COM9",
  "LPT1", "LPT2", "LPT3", "LPT4", "LPT5", "LPT6", "LPT7", "LPT8", "LPT9",
};

/// 远程站点数据（书名、卷名）用作本地文件名前的清洗工具
class FileNameUtil {
  /// 清洗文件名：替换路径分隔符（防路径穿越）、Windows 非法字符与控制字符，
  /// 去除首尾点，处理 Windows 保留设备名，压缩连续空白。
  static String sanitize(String name) {
    // \x00-\x1F 为控制字符（含 NUL），在 Windows 文件名中非法，
    // 原实现中的 "\0" 是字面量两字符序列而非真正的 NUL，此处一并修正
    name = name.replaceAllMapped(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), (_) => " ");
    name = name.replaceAll("　", " ");
    if (name.startsWith(".")) {
      name = name.substring(1);
    }
    if (name.endsWith(".")) {
      name = name.substring(0, name.length - 1);
    }
    // 保留名必须放在去除尾部点之后判断，例如 "CON." 去点后即为保留名
    if (_windowsReservedNames.contains(name.toUpperCase())) {
      name = "_$name";
    }
    // 替换连续空格为一个空格
    name = name.replaceAllMapped(RegExp(r"\s{2,}"), (_) => " ");
    return name.trim();
  }
}
