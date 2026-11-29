import 'dart:io';

import 'package:dio/dio.dart';

class BiliNovelRedirectInterceptor extends Interceptor {
  const BiliNovelRedirectInterceptor(this.onRedirectDomain);

  final void Function(String redirectDomain)? onRedirectDomain;

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    if (response.statusCode == 301 || response.statusCode == 302) {
      var location = response.headers[HttpHeaders.locationHeader]?.firstOrNull;
      if (location != null) {
        // 相对路径的 Location 解析不出 host，此时保持原 baseUrl 不变，
        // 否则回调会把 baseUrl 污染成 "https://" 导致后续请求全部失败
        var redirectDomain = Uri.tryParse(location)?.host ?? "";
        if (redirectDomain.isNotEmpty) {
          onRedirectDomain?.call(redirectDomain);
        }
      }
    }
    handler.next(response);
  }
}
