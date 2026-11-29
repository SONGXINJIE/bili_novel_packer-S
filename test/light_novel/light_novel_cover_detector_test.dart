import 'dart:typed_data';

import 'package:bili_novel_packer/light_novel/base/light_novel_cover_detector.dart';
import 'package:test/test.dart';

void main() {
  group("LightNovelCoverDetector", () {
    test("test_add_throws_unsupported_image_exception_for_malformed_data", () {
      // 损坏/畸形数据解析时抛出的 RangeError 等异常必须统一包装，
      // 否则会逃逸调用方的 catch 导致整个打包中止
      var detector = LightNovelCoverDetector();
      expect(
        () => detector.add("img", Uint8List.fromList([0x00, 0x01, 0x02])),
        throwsA(isA<UnsupportedImageException>()),
      );
    });

    test("test_add_throws_unsupported_image_exception_for_truncated_webp", () {
      var detector = LightNovelCoverDetector();
      // RIFF 头存在但数据被截断
      expect(
        () => detector.add(
          "img",
          Uint8List.fromList([0x52, 0x49, 0x46, 0x46, 0x00, 0x01]),
        ),
        throwsA(isA<UnsupportedImageException>()),
      );
    });

    test("test_add_parses_valid_png", () {
      // 标准 PNG 头: 签名(8B) + IHDR 长度(4B) + "IHDR"(4B) + 宽(4B) + 高(4B)
      // 解析器只读宽高的低 2 字节(索引 18-19 / 22-23)
      var detector = LightNovelCoverDetector();
      detector.add(
        "img",
        Uint8List.fromList([
          0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, // 签名 (0-7)
          0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52, // 长度 + "IHDR" (8-15)
          0x00, 0x00, 0x00, 0x04, // width = 4 (16-19)
          0x00, 0x00, 0x00, 0x03, // height = 3 (20-23)
        ]),
      );
      expect(detector.detectCover(), isNotNull);
    });
  });
}
