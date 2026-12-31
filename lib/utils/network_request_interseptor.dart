import 'dart:convert';
import 'dart:developer';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

class NetworkRequestInterseptor extends Interceptor {
  // Static so the counter is shared across all Dio instances
  static int _globalCallCount = 0;

  // Threshold above which responses are flagged as SLOW in debug logs
  static const int _slowThresholdMs = 1500;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (kDebugMode) {
      _globalCallCount++;
      final id = _globalCallCount;

      options.extra['_req_id'] = id;
      options.extra['_req_stopwatch'] = Stopwatch()..start();

      final sentBytes = _estimatePayloadSize(options.data);
      options.extra['_req_sent_bytes'] = sentBytes;

      final params = options.method == 'POST'
          ? (options.data is FormData
              ? (options.data as FormData).fields
              : options.data)
          : options.queryParameters;

      log(
        '→ #$id | ${options.method} | sent: ${_formatSize(sentBytes)} | ${options.path}'
        '${params != null && params.toString().isNotEmpty ? ' | params: $params' : ''}',
        name: 'API',
      );
    }
    handler.next(options);
  }

  int _estimatePayloadSize(dynamic data) {
    if (data == null) return 0;
    try {
      if (data is FormData) {
        var total = 0;
        for (final field in data.fields) {
          total += utf8.encode(field.key).length +
              utf8.encode(field.value).length +
              4;
        }
        for (final file in data.files) {
          total += file.value.length;
        }
        return total;
      }
      if (data is String) return utf8.encode(data).length;
      if (data is List<int>) return data.length;
      return utf8.encode(jsonEncode(data)).length;
    } catch (_) {
      return utf8.encode(data.toString()).length;
    }
  }

  String _formatSize(int bytes) {
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)}MB';
    }
    if (bytes >= 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)}KB';
    }
    return '${bytes}B';
  }

  String _summarizeResult(dynamic data) {
    if (data == null) return 'empty';
    if (data is List) return '${data.length} items';
    if (data is Map) {
      final inner = data['data'];
      if (inner is List) return '${inner.length} items';
      if (inner is Map) {
        final rows = inner['data'];
        final total = inner['total'];
        if (rows is List) {
          return total != null
              ? '${rows.length}/$total items'
              : '${rows.length} items';
        }
        return '${inner.length} fields';
      }
      if (inner == null) return 'null';
      return inner.runtimeType.toString();
    }
    return data.runtimeType.toString();
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    if (kDebugMode) {
      final opts = response.requestOptions;
      final id = opts.extra['_req_id'] ?? '?';
      final sw = opts.extra['_req_stopwatch'] as Stopwatch?;
      sw?.stop();

      final totalMs = sw?.elapsedMilliseconds ?? -1;
      final sentBytes = (opts.extra['_req_sent_bytes'] as int?) ?? 0;
      final data = response.data;
      final recvBytes = _estimatePayloadSize(data);

      final timingLabel = totalMs >= 0
          ? (totalMs >= _slowThresholdMs ? '${totalMs}ms SLOW' : '${totalMs}ms')
          : '?ms';

      final status = response.statusCode;
      final hasError = data is Map ? data['error'] == true : false;
      final code = data is Map ? data['code'] : null;
      final message = data is Map ? (data['message']?.toString() ?? '') : '';
      final resultSummary = _summarizeResult(data);

      // Extract server-reported processing time header if backend provides one
      final serverTime = response.headers.value('x-response-time') ??
          response.headers.value('server-timing');
      final serverPart =
          serverTime != null && serverTime.isNotEmpty ? ' | srv: $serverTime' : '';

      log(
        '← #$id | $status | total: $timingLabel$serverPart | sent: ${_formatSize(sentBytes)} | recv: ${_formatSize(recvBytes)} | result: $resultSummary | ${hasError ? "ERR${code != null ? "($code)" : ""}" : "OK"} | ${opts.method} ${opts.path}'
        '${message.isNotEmpty ? ' | $message' : ''}',
        name: 'API-Time',
      );

      // Keep full body for payload debugging
      final body = data?.toString() ?? '';
      log('#$id | $status | $timingLabel | ${opts.path} | $body', name: 'API-Res');
    }
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    if (kDebugMode) {
      final opts = err.requestOptions;
      final id = opts.extra['_req_id'] ?? '?';
      final sw = opts.extra['_req_stopwatch'] as Stopwatch?;
      sw?.stop();

      final totalMs = sw?.elapsedMilliseconds ?? -1;
      final sentBytes = (opts.extra['_req_sent_bytes'] as int?) ?? 0;
      final recvBytes = _estimatePayloadSize(err.response?.data);
      final timingLabel = totalMs >= 0 ? '${totalMs}ms' : '?ms';

      // Distinguish network/timeout errors from HTTP server errors
      final kind = switch (err.type) {
        DioExceptionType.connectionTimeout => 'CONN_TIMEOUT',
        DioExceptionType.sendTimeout => 'SEND_TIMEOUT',
        DioExceptionType.receiveTimeout => 'RECV_TIMEOUT',
        DioExceptionType.connectionError => 'NET_ERROR',
        DioExceptionType.badResponse => 'HTTP_${err.response?.statusCode ?? "?"}',
        DioExceptionType.cancel => 'CANCELLED',
        _ => err.type.name.toUpperCase(),
      };

      log(
        '✗ #$id | $kind | total: $timingLabel | sent: ${_formatSize(sentBytes)} | recv: ${_formatSize(recvBytes)} | ${opts.method} ${opts.path} | ${err.message}',
        name: 'API-Error',
      );
    }
    handler.next(err);
  }
}
