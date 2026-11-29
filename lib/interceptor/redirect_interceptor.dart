import 'dart:io';

import 'package:dio/dio.dart';

class RedirectInterceptor extends Interceptor {
  final Dio dio;

  static const String redirectKey = "redirect";

  // 防止恶意或异常配置的服务器造成无限重定向循环
  static const int maxRedirects = 10;

  RedirectInterceptor(this.dio);

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.followRedirects = false;
    handler.next(options);
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    if (response.statusCode == 301 || response.statusCode == 302) {
      var location = response.headers[HttpHeaders.locationHeader]?.firstOrNull;
      if (location != null) {
        var redirectOptions = response.requestOptions.copyWith(path: location);
        redirectOptions.extra[redirectKey] =
            redirectOptions.extra[redirectKey] as List? ?? <String>[];
        var redirectChain = redirectOptions.extra[redirectKey] as List<String>;
        if (redirectChain.length >= maxRedirects) {
          handler.reject(
            DioException(
              requestOptions: response.requestOptions,
              error: "重定向次数超过上限($maxRedirects): ${response.requestOptions.uri}",
            ),
          );
          return;
        }
        redirectChain.add(response.requestOptions.uri.toString());
        dio
            .fetch(redirectOptions)
            .then((resp) => handler.next(resp))
            .catchError((e) => handler.reject(e));
        return;
      }
    }
    handler.next(response);
  }
}