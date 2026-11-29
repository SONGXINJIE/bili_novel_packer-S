import 'package:dio/dio.dart';

const _retryInfoKey = "retry_info";

/// 网络请求重试拦截器。
///
/// [maxRetries] 为 null 时无限重试直到成功——必须配合请求超时使用
/// （否则站点无响应时请求会永久挂起，无限重试也没有机会触发）。
/// 只重试可能自行恢复的错误：超时、连接中断、5xx、429；
/// 404/403 等确定性错误立即抛出，避免对死链做无意义的无限重试。
class RetryInterceptor extends Interceptor {
  final Dio dio;

  /// 最大重试次数，null 表示无限重试
  final int? maxRetries;

  /// 首次重试前的基础等待时长，之后按指数退避递增
  final Duration delay;

  /// 单次重试等待上限，防止指数退避无限增长
  final Duration maxRetryDelay;

  /// 重试提示回调（输出"第 N 次重试"等用户可见信息）
  final void Function(String message)? onRetry;

  RetryInterceptor({
    required this.dio,
    this.maxRetries,
    this.delay = Duration.zero,
    this.maxRetryDelay = const Duration(seconds: 30),
    this.onRetry,
  });

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    if (!_shouldRetry(err)) {
      super.onError(err, handler);
      return;
    }
    int attempt = err.retried + 1;
    onRetry?.call("${_describe(err)}，第 $attempt 次重试: ${err.requestOptions.uri}");
    await _delay(attempt);
    await _retry(err, handler);
  }

  bool _shouldRetry(DioException err) {
    if (err.isCanceled()) {
      return false;
    }
    if (maxRetries != null && err.retried >= maxRetries!) {
      return false;
    }
    return _isRetryable(err);
  }

  /// 只重试可自行恢复的错误；确定性错误立即失败，避免无限重试必然失败的死链。
  bool _isRetryable(DioException err) {
    switch (err.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.connectionError:
      case DioExceptionType.unknown:
        return true;
      case DioExceptionType.badResponse:
        int? status = err.response?.statusCode;
        if (status == null) {
          return true;
        }
        return status == 429 || status >= 500;
      case DioExceptionType.badCertificate:
      case DioExceptionType.cancel:
      case DioExceptionType.transformTimeout:
        return false;
    }
  }

  String _describe(DioException err) {
    return switch (err.type) {
      DioExceptionType.connectionTimeout => "连接超时",
      DioExceptionType.sendTimeout => "发送超时",
      DioExceptionType.receiveTimeout => _describeReceiveTimeout(err),
      DioExceptionType.connectionError => "连接中断",
      DioExceptionType.badResponse => "服务器错误(${err.response?.statusCode})",
      DioExceptionType.badCertificate => "证书校验失败",
      DioExceptionType.cancel => "请求已取消",
      DioExceptionType.transformTimeout => "响应转换超时",
      DioExceptionType.unknown => "网络异常",
    };
  }

  String _describeReceiveTimeout(DioException err) {
    Duration? timeout = err.requestOptions.receiveTimeout;
    if (timeout == null) {
      return "接收超时";
    }
    return "接收超时(${_formatDuration(timeout)}无响应)";
  }

  String _formatDuration(Duration duration) {
    if (duration.inMinutes >= 1) {
      return "${duration.inMinutes}min";
    }
    return "${duration.inSeconds}s";
  }

  Future<void> _delay(int attempt) async {
    if (delay <= Duration.zero) {
      return;
    }
    // 指数退避：delay × 2^(attempt-1)，封顶 maxRetryDelay。
    // 因子封顶 16 避免位移溢出，等待时长最终由 maxRetryDelay 截断。
    int factor = attempt > 5 ? 16 : (1 << (attempt - 1));
    Duration wait = delay * factor;
    if (wait > maxRetryDelay) {
      wait = maxRetryDelay;
    }
    await Future<void>.delayed(wait);
  }

  Future<void> _retry(DioException err, ErrorInterceptorHandler handler) async {
    // dio.fetch 失败时会抛出异常而不是经过本拦截器的 onError，
    // 若不捕获会变成 unhandled async error 导致进程崩溃。
    try {
      err.retried++;
      var resp = await dio.fetch(err.requestOptions);
      handler.resolve(resp);
    } on DioException catch (e) {
      handler.reject(e);
    }
  }
}

class _RetryInfo {
  int retried = 0;
}

extension _RetryInfoExt on DioException {
  bool isCanceled() {
    var opts = requestOptions;
    return opts.cancelToken?.isCancelled ?? false;
  }

  int get retried => retryInfo().retried;

  set retried(int retried) => retryInfo().retried = retried;

  _RetryInfo retryInfo() {
    var opts = requestOptions;
    opts.extra[_retryInfoKey] ??= _RetryInfo();
    return opts.extra[_retryInfoKey];
  }
}
