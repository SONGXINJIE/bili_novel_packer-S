import 'dart:typed_data';

import 'package:bili_novel_packer/media_type.dart' as media_type;

/// 图片真实格式检测（magic bytes）。
///
/// 用于修正 EPUB 内图片扩展名与 OPF mediaType 不符的问题：
/// 站点可能返回 PNG/WebP，若一律按 jpeg 命名/标注，老阅读器会显示异常。
/// 只做检测不做转换（方案甲，零新依赖）。
class ImageFormat {
  // 合法图片文件（JPEG/JFIF 等）实际远大于此值，
  // 小于该阈值的响应视为下载被截断/损坏。
  static const int _minValidSize = 100;

  /// 数据是否为一张可用的图片（非空、足够大、格式可识别）。
  static bool isValid(Uint8List data) {
    return data.length >= _minValidSize && detectExtension(data) != null;
  }

  /// 依据 magic bytes 识别文件扩展名（不含点），未识别返回 null。
  static String? detectExtension(Uint8List data) {
    if (data.length < 12) {
      return null;
    }
    if (data[0] == 0xFF && data[1] == 0xD8 && data[2] == 0xFF) {
      return "jpg";
    }
    if (data[0] == 0x89 && data[1] == 0x50 && data[2] == 0x4E && data[3] == 0x47) {
      return "png";
    }
    if (data[0] == 0x47 && data[1] == 0x49 && data[2] == 0x46 && data[3] == 0x38) {
      return "gif";
    }
    if (data[0] == 0x42 && data[1] == 0x4D) {
      return "bmp";
    }
    // WebP: "RIFF" + 4 字节长度 + "WEBP"
    if (data[0] == 0x52 &&
        data[1] == 0x49 &&
        data[2] == 0x46 &&
        data[3] == 0x46 &&
        data[8] == 0x57 &&
        data[9] == 0x45 &&
        data[10] == 0x42 &&
        data[11] == 0x50) {
      return "webp";
    }
    return null;
  }

  /// 依据 magic bytes 识别 OPF media type，未识别返回 null。
  static String? detectMediaType(Uint8List data) {
    return switch (detectExtension(data)) {
      "jpg" => media_type.jpeg,
      "png" => media_type.png,
      "gif" => media_type.gif,
      "bmp" => media_type.bmp,
      "webp" => media_type.webp,
      _ => null,
    };
  }
}
