import 'dart:convert';

import 'package:anx_reader/models/book.dart';

/// Resolves and validates allowed origins for the Web postMessage bridge.
class WebBridgeOriginPolicy {
  final Set<String> allowedOrigins;
  final String? targetOrigin;

  const WebBridgeOriginPolicy._({
    required this.allowedOrigins,
    required this.targetOrigin,
  });

  /// Resolves allowed origins from `--dart-define=ANX_HOST_ORIGINS` (CSV),
  /// falling back to the origin of [referrer] and then [locationOrigin].
  factory WebBridgeOriginPolicy.resolve({
    required String envOrigins,
    String? referrer,
    String? locationOrigin,
  }) {
    final normalizedEnv = envOrigins
        .split(',')
        .map(_normalizeOrigin)
        .whereType<String>()
        .toList();

    if (normalizedEnv.isNotEmpty) {
      return WebBridgeOriginPolicy._(
        allowedOrigins: normalizedEnv.toSet(),
        targetOrigin: normalizedEnv.first,
      );
    }

    final referrerOrigin = _normalizeOrigin(referrer);
    if (referrerOrigin != null) {
      return WebBridgeOriginPolicy._(
        allowedOrigins: {referrerOrigin},
        targetOrigin: referrerOrigin,
      );
    }

    final selfOrigin = _normalizeOrigin(locationOrigin);
    if (selfOrigin != null) {
      return WebBridgeOriginPolicy._(
        allowedOrigins: {selfOrigin},
        targetOrigin: selfOrigin,
      );
    }

    return const WebBridgeOriginPolicy._(
      allowedOrigins: <String>{},
      targetOrigin: null,
    );
  }

  bool isAllowed(String origin) {
    final normalized = _normalizeOrigin(origin);
    if (normalized == null) return false;
    return allowedOrigins.contains(normalized);
  }

  static String? _normalizeOrigin(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed == 'null' || trimmed == '*') return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme || !uri.hasAuthority) return null;
    if (uri.scheme != 'http' && uri.scheme != 'https') return null;
    return uri.origin;
  }
}

/// Safely decodes a raw `MessageEvent.data` payload into a JSON object map.
Map<String, dynamic>? parseBridgeMessage(Object? rawData) {
  if (rawData == null) return null;
  try {
    final dynamic decoded =
        rawData is String ? jsonDecode(rawData) : jsonDecode(rawData.toString());
    if (decoded is Map<String, dynamic>) {
      return decoded;
    }
    if (decoded is Map) {
      return Map<String, dynamic>.from(decoded);
    }
  } catch (_) {
    return null;
  }
  return null;
}

/// Parses a single book payload received from the Web host bridge.
Book parseBridgeBook(
  Map<dynamic, dynamic> raw, {
  DateTime Function()? now,
}) {
  final clock = now ?? DateTime.now;
  final timestamp = clock();

  int parsedId = 1;
  final dynamic rawId = raw['id'];
  if (rawId is int) {
    parsedId = rawId;
  } else if (rawId != null) {
    final idStr = rawId.toString();
    parsedId = int.tryParse(idStr) ?? idStr.hashCode.abs();
  }

  return Book(
    id: parsedId,
    title: raw['title']?.toString() ?? 'Untitled',
    author: raw['author']?.toString() ?? 'Unknown',
    coverPath:
        raw['coverPath']?.toString() ?? raw['cover']?.toString() ?? '',
    filePath: raw['filePath']?.toString() ?? '',
    lastReadPosition: raw['lastReadPosition']?.toString() ?? '',
    readingPercentage: (raw['readingPercentage'] is num)
        ? (raw['readingPercentage'] as num).toDouble()
        : 0.0,
    rating: (raw['rating'] is num) ? (raw['rating'] as num).toDouble() : 0.0,
    isDeleted: false,
    description: raw['description']?.toString() ?? '',
    createTime:
        DateTime.tryParse(raw['createTime']?.toString() ?? '') ?? timestamp,
    updateTime:
        DateTime.tryParse(raw['updateTime']?.toString() ?? '') ?? timestamp,
  );
}
