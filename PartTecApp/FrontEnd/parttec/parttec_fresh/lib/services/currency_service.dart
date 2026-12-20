import 'dart:convert';
import 'package:http/http.dart' as http;

/// The app already uses old Syrian pounds. LiraScope returns new pounds.
class CurrencyQuote {
  final double oldSypPerUsd;
  final DateTime publishedAt;

  const CurrencyQuote({
    required this.oldSypPerUsd,
    required this.publishedAt,
  });
}

class CurrencyApiException implements Exception {
  final int statusCode;
  final Duration? retryAfter;

  const CurrencyApiException(this.statusCode, {this.retryAfter});

  @override
  String toString() => 'LiraScope HTTP $statusCode';
}

class CurrencyService {
  static const double oldPoundsPerNewPound = 100.0;
  static final Uri _url = Uri.https(
    'lirascope.syria-cloud.sy',
    '/api/v1/rates/latest',
    {'currencies': 'USD'},
  );

  static Future<CurrencyQuote> getLatestQuote() async {
    final response = await http.get(
      _url,
      headers: const {
        'Accept': 'application/json',
        'User-Agent': 'PartTec/1.0',
      },
    ).timeout(const Duration(seconds: 12));

    if (response.statusCode != 200) {
      final seconds = int.tryParse(response.headers['retry-after'] ?? '');
      throw CurrencyApiException(
        response.statusCode,
        retryAfter:
            seconds != null && seconds > 0 ? Duration(seconds: seconds) : null,
      );
    }
    return parseQuote(utf8.decode(response.bodyBytes));
  }

  /// Parse the MARKET quote only. Never switch silently to the official rate.
  /// LiraScope's recommended basis is sell, with mid/buy as fallback.
  static CurrencyQuote parseQuote(String body) {
    final data = jsonDecode(body);
    if (data is! Map || data['marketRates'] is! List) {
      throw const FormatException('Missing LiraScope market rates');
    }

    final rates = data['marketRates'] as List;
    for (final row in rates) {
      if (row is! Map || row['currency'] != 'USD') continue;

      double? newRate;
      for (final key in ['sell', 'mid', 'buy']) {
        final raw = row[key];
        final value = raw is num ? raw.toDouble() : double.tryParse('$raw');
        if (value != null && value.isFinite && value > 0) {
          newRate = value;
          break;
        }
      }
      final publishedAt = DateTime.tryParse(
        '${row['timestampUtc'] ?? data['timestampUtc'] ?? ''}',
      );
      if (newRate == null || publishedAt == null) {
        throw const FormatException('Invalid USD market quote');
      }
      final oldRate = newRate * oldPoundsPerNewPound;
      if (!oldRate.isFinite || oldRate <= 0) {
        throw const FormatException('Invalid converted rate');
      }
      return CurrencyQuote(
        oldSypPerUsd: oldRate,
        publishedAt: publishedAt.toUtc(),
      );
    }
    throw const FormatException('USD market quote not found');
  }

  // Keep the existing service method available for other callers.
  static Future<double> getUsdToSypRate() async {
    return (await getLatestQuote()).oldSypPerUsd;
  }
}
