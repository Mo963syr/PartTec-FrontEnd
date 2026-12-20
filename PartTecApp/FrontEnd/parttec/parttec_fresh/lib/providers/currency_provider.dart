import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/currency_service.dart';
import '../utils/session_store.dart';

class CurrencyProvider extends ChangeNotifier with WidgetsBindingObserver {
  static const Duration refreshInterval = Duration(minutes: 5);
  static const Duration _minimumRequestGap = Duration(seconds: 30);
  static const String _cacheKey = 'lirascope.market.usd.old_syp.v1';

  String _currency = 'USD';
  CurrencyQuote? _quote;
  Timer? _timer;
  Future<void>? _initialization;
  DateTime? _lastAttempt;
  DateTime? _retryAfter;
  bool _ready = false;
  bool _disposed = false;
  bool _fetching = false;
  bool _cached = false;
  bool _currencyChanged = false;

  String get currency => _currency;
  double get rate => _quote?.oldSypPerUsd ?? 0;
  bool get hasRate => _quote != null;
  bool get isFetching => _fetching;
  bool get usingCachedRate => _cached;
  DateTime? get lastRateUpdate => _quote?.publishedAt;

  String get rateSubtitle {
    final quote = _quote;
    if (quote == null) {
      return _fetching
          ? 'LiraScope • جارٍ جلب السعر'
          : 'سعر الصرف غير متوفر • عرض بالدولار';
    }

    final updated = quote.publishedAt.toLocal();
    String pad(int n) => n.toString().padLeft(2, '0');
    final date =
        '${updated.day}/${updated.month} ${pad(updated.hour)}:${pad(updated.minute)}';
    final label = _cached ? 'آخر سعر محفوظ' : 'LiraScope • آخر نشر';
    return '1 USD = ${quote.oldSypPerUsd.toStringAsFixed(0)} ل.س قديمة\n$label: $date';
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> loadCurrency() => _initialization ??= _initialize();

  Future<void> _initialize() async {
    WidgetsBinding.instance.addObserver(this);
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = await SessionStore.getCurrency();
      if (_disposed) return;
      if (!_currencyChanged) _currency = saved == 'SYP' ? 'SYP' : 'USD';

      final raw = prefs.getString(_cacheKey);
      if (raw != null) {
        try {
          final data = jsonDecode(raw);
          final value = (data['oldSypPerUsd'] as num).toDouble();
          final publishedAt = DateTime.parse(data['publishedAt'] as String);
          if (value.isFinite && value > 0) {
            _quote =
                CurrencyQuote(oldSypPerUsd: value, publishedAt: publishedAt);
            _cached = true;
          }
        } catch (_) {
          // Ignore invalid cached data rather than displaying an incorrect rate.
        }
      }
    } catch (e) {
      debugPrint('Currency cache load failed: $e');
    }
    if (_disposed) return;
    _ready = true;
    _notify();
    _startTimerIfForeground();
    if (_isForeground) await fetchRate();
  }

  bool get _isForeground {
    final state = WidgetsBinding.instance.lifecycleState;
    return state == null || state == AppLifecycleState.resumed;
  }

  void _startTimerIfForeground() {
    _timer?.cancel();
    _timer = null;
    if (_disposed || !_ready || !_isForeground) return;
    _timer = Timer.periodic(refreshInterval, (_) {
      if (_isForeground) unawaited(fetchRate());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_disposed || !_ready) return;
    if (state == AppLifecycleState.resumed) {
      _startTimerIfForeground();
      unawaited(fetchRate());
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  Future<void> fetchRate() async {
    if (_disposed || _fetching || !_isForeground) return;

    final now = DateTime.now();
    if (_retryAfter != null && now.isBefore(_retryAfter!)) return;
    if (_lastAttempt != null &&
        now.difference(_lastAttempt!) < _minimumRequestGap) return;

    _lastAttempt = now;
    _fetching = true;
    _notify();

    try {
      final quote = await CurrencyService.getLatestQuote();
      if (_disposed) return;
      // Do not replace a more recent quote with an older response.
      if (_quote == null || !quote.publishedAt.isBefore(_quote!.publishedAt)) {
        _quote = quote;
        _cached = false;
        _retryAfter = null;
        try {
          final prefs = await SharedPreferences.getInstance();
          if (!_disposed) {
            await prefs.setString(
                _cacheKey,
                jsonEncode({
                  'oldSypPerUsd': quote.oldSypPerUsd,
                  'publishedAt': quote.publishedAt.toUtc().toIso8601String(),
                }));
          }
        } catch (e) {
          debugPrint('Currency cache save failed: $e');
        }
      } else {
        _cached = true;
      }
    } catch (e) {
      if (!_disposed) {
        _cached = _quote != null;
        if (e is CurrencyApiException && e.statusCode == 429) {
          _retryAfter = DateTime.now().add(e.retryAfter ?? refreshInterval);
        }
        debugPrint('LiraScope refresh failed: $e');
      }
    } finally {
      _fetching = false;
      _notify();
    }
  }

  Future<void> changeCurrency(String newCurrency) async {
    if (_disposed || (newCurrency != 'USD' && newCurrency != 'SYP')) return;
    _currencyChanged = true;
    _currency = newCurrency;
    _notify();
    try {
      await SessionStore.setCurrency(newCurrency);
    } catch (e) {
      debugPrint('Currency preference save failed: $e');
    }
    // No new request is needed when changing the display currency.
    if (!_ready) await loadCurrency();
    if (!hasRate) await fetchRate();
  }

  String formatPrice(double price) {
    if (_currency == 'SYP' && hasRate) {
      final syp = price * rate;
      return '${syp.toStringAsFixed(0)} ل.س';
    }
    // On the first offline launch there is no trustworthy conversion yet.
    return '\$${price.toStringAsFixed(2)}';
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
