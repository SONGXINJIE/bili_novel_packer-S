import 'dart:typed_data';

import 'package:bili_novel_packer/util/image_format.dart';
import 'package:test/test.dart';

/// 手工构造各格式的 magic bytes 样本（补充填充到合法大小以上）
Uint8List buildBytes(List<int> header) {
  List<int> data = [...header];
  while (data.length < 150) {
    data.add(0);
  }
  return Uint8List.fromList(data);
}

void main() {
  group("ImageFormat.detectExtension", () {
    test("test_detect_jpeg", () {
      Uint8List data = buildBytes([0xFF, 0xD8, 0xFF, 0xE0]);
      expect(ImageFormat.detectExtension(data), equals("jpg"));
    });

    test("test_detect_png", () {
      Uint8List data = buildBytes([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A]);
      expect(ImageFormat.detectExtension(data), equals("png"));
    });

    test("test_detect_gif", () {
      Uint8List data = buildBytes([0x47, 0x49, 0x46, 0x38, 0x39, 0x61]);
      expect(ImageFormat.detectExtension(data), equals("gif"));
    });

    test("test_detect_bmp", () {
      Uint8List data = buildBytes([0x42, 0x4D]);
      expect(ImageFormat.detectExtension(data), equals("bmp"));
    });

    test("test_detect_webp", () {
      Uint8List data = buildBytes([
        0x52, 0x49, 0x46, 0x46, // RIFF
        0x00, 0x00, 0x00, 0x00, // size
        0x57, 0x45, 0x42, 0x50, // WEBP
      ]);
      expect(ImageFormat.detectExtension(data), equals("webp"));
    });

    test("test_detect_unknown_returns_null", () {
      Uint8List data = buildBytes([0x00, 0x01, 0x02, 0x03]);
      expect(ImageFormat.detectExtension(data), isNull);
    });

    test("test_detect_too_short_returns_null", () {
      expect(ImageFormat.detectExtension(Uint8List.fromList([0xFF, 0xD8])), isNull);
    });
  });

  group("ImageFormat.detectMediaType", () {
    test("test_media_type_matches_extension", () {
      expect(
        ImageFormat.detectMediaType(buildBytes([0xFF, 0xD8, 0xFF])),
        equals("image/jpeg"),
      );
      expect(
        ImageFormat.detectMediaType(buildBytes([0x89, 0x50, 0x4E, 0x47])),
        equals("image/png"),
      );
      expect(
        ImageFormat.detectMediaType(buildBytes([
          0x52, 0x49, 0x46, 0x46, 0, 0, 0, 0, 0x57, 0x45, 0x42, 0x50,
        ])),
        equals("image/webp"),
      );
      expect(ImageFormat.detectMediaType(buildBytes([0x01, 0x02])), isNull);
    });
  });

  group("ImageFormat.isValid", () {
    test("test_valid_jpeg_passes", () {
      expect(ImageFormat.isValid(buildBytes([0xFF, 0xD8, 0xFF])), isTrue);
    });

    test("test_undersized_data_fails", () {
      expect(ImageFormat.isValid(Uint8List.fromList([0xFF, 0xD8, 0xFF])), isFalse);
    });

    test("test_unknown_format_fails", () {
      expect(ImageFormat.isValid(buildBytes([0x01, 0x02, 0x03, 0x04])), isFalse);
    });

    test("test_empty_data_fails", () {
      expect(ImageFormat.isValid(Uint8List(0)), isFalse);
    });
  });
}
