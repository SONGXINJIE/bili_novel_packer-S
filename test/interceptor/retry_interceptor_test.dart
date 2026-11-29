import 'dart:async';
import 'dart:io';

import 'package:bili_novel_packer/interceptor/retry_interceptor.dart';
import 'package:dio/dio.dart';
import 'package:test/test.dart';

void main() {
  group("RetryInterceptor", () {
    late HttpServer server;
    late Dio dio;
    late int hits;
    late List<String> retryMessages;

    /// 启动本地服务并用 [handler] 处理每个请求，统计命中次数。
    Future<void> serve(
      Future<void> Function(HttpRequest request, int hit) handler,
    ) async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      hits = 0;
      retryMessages = [];
      server.listen((request) {
        hits++;
        handler(request, hits);
      });
      dio = Dio(
        BaseOptions(
          baseUrl: "http://127.0.0.1:${server.port}",
          receiveTimeout: const Duration(milliseconds: 100),
          connectTimeout: const Duration(seconds: 5),
        ),
      );
    }

    void addRetryInterceptor({int? maxRetries}) {
      dio.interceptors.add(
        RetryInterceptor(
          dio: dio,
          maxRetries: maxRetries,
          delay: const Duration(milliseconds: 10),
          onRetry: retryMessages.add,
        ),
      );
    }

    tearDown(() async {
      await server.close(force: true);
    });

    test("test_retries_on_receive_timeout_until_success", () async {
      await serve((request, hit) async {
        try {
          // 先发送响应头，再延迟 body，稳定触发客户端接收超时
          request.response.write("");
          await request.response.flush();
          if (hit <= 2) {
            await Future.delayed(const Duration(milliseconds: 400));
          }
          request.response.write("ok");
          await request.response.close();
        } catch (e) {
          // 客户端超时后已主动断开，此时写入失败属测试预期，忽略
          print("忽略客户端断开: $e");
        }
      });
      addRetryInterceptor();

      var response = await dio.get("/");
      expect(response.data, "ok");
      expect(hits, equals(3));
      expect(retryMessages, hasLength(2));
      expect(retryMessages.first, contains("接收超时"));
    });

    test("test_no_retry_on_404", () async {
      await serve((request, hit) async {
        request.response.statusCode = 404;
        await request.response.close();
      });
      addRetryInterceptor();

      await expectLater(dio.get("/"), throwsA(isA<DioException>()));
      expect(hits, equals(1));
      expect(retryMessages, isEmpty);
    });

    test("test_no_retry_on_403", () async {
      await serve((request, hit) async {
        request.response.statusCode = 403;
        await request.response.close();
      });
      addRetryInterceptor();

      await expectLater(dio.get("/"), throwsA(isA<DioException>()));
      expect(hits, equals(1));
      expect(retryMessages, isEmpty);
    });

    test("test_retries_on_500_then_succeeds", () async {
      await serve((request, hit) async {
        request.response.statusCode = hit <= 2 ? 500 : 200;
        request.response.write("ok");
        await request.response.close();
      });
      addRetryInterceptor();

      var response = await dio.get("/");
      expect(response.data, "ok");
      expect(hits, equals(3));
      expect(retryMessages, hasLength(2));
      expect(retryMessages.first, contains("服务器错误(500)"));
    });

    test("test_retries_on_429", () async {
      await serve((request, hit) async {
        request.response.statusCode = hit == 1 ? 429 : 200;
        request.response.write("ok");
        await request.response.close();
      });
      addRetryInterceptor();

      var response = await dio.get("/");
      expect(response.data, "ok");
      expect(hits, equals(2));
      expect(retryMessages.single, contains("服务器错误(429)"));
    });

    test("test_stops_at_max_retries", () async {
      await serve((request, hit) async {
        request.response.statusCode = 500;
        await request.response.close();
      });
      addRetryInterceptor(maxRetries: 2);

      await expectLater(dio.get("/"), throwsA(isA<DioException>()));
      // 首次请求 + 2 次重试
      expect(hits, equals(3));
      expect(retryMessages, hasLength(2));
    });

    test("test_unlimited_retries_until_success", () async {
      await serve((request, hit) async {
        request.response.statusCode = hit <= 4 ? 500 : 200;
        request.response.write("ok");
        await request.response.close();
      });
      // maxRetries 默认 null = 无限重试
      addRetryInterceptor();

      var response = await dio.get("/");
      expect(response.data, "ok");
      expect(hits, equals(5));
      expect(retryMessages, hasLength(4));
    });
  });
}
