import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../utils/app_settings.dart';
import '../utils/session_store.dart';

class SellerOrdersProvider with ChangeNotifier {
  String? _sellerId;

  List<Map<String, dynamic>> _orders = [];
  Future<void>? _fetching;
  double totalAmount = 0.0;
  bool isLoading = false;
  bool isRefreshing = false;
  String? error;

  List<Map<String, dynamic>> get orders => _orders;

  Future<void> fetchOrders() {
    final activeFetch = _fetching;
    if (activeFetch != null) return activeFetch;

    late final Future<void> request;
    request = _loadOrders().whenComplete(() {
      if (identical(_fetching, request)) _fetching = null;
    });
    _fetching = request;
    return request;
  }

  Future<void> _loadOrders() async {
    final currentSellerId = await SessionStore.userId();

    if (currentSellerId == null || currentSellerId.isEmpty) {
      error = 'لم يتم العثور على معرف البائع';
      _orders.clear();
      totalAmount = 0.0;
      notifyListeners();
      return;
    }

    _sellerId = currentSellerId;

    // Keep existing orders visible while refreshing; show a spinner only
    // during the very first load.
    isLoading = _orders.isEmpty;
    isRefreshing = _orders.isNotEmpty;
    error = null;
    notifyListeners();

    final url = Uri.parse(
      '${AppSettings.serverurl}/order/getOrderForSellrer/$_sellerId',
    );

    try {
      final response = await http.get(url);
      final data = jsonDecode(response.body);

      if (response.statusCode == 200 &&
          data is Map &&
          data['success'] == true) {
        final items = (data['orders'] as List?) ?? [];
        _orders = items
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        totalAmount = (data['totalAmount'] as num?)?.toDouble() ?? 0.0;
      } else {
        if (_orders.isEmpty) {
          error = (data is Map ? data['message']?.toString() : null) ??
              'فشل تحميل الطلبات';
          totalAmount = 0.0;
        }
      }
    } catch (e) {
      if (_orders.isEmpty) {
        error = 'حدث خطأ في تحميل الطلبات: $e';
        totalAmount = 0.0;
      }
    }

    isLoading = false;
    isRefreshing = false;
    notifyListeners();
  }

  Future<bool> updateStatus(String orderId, String newStatus) async {
    final url = Uri.parse(
      '${AppSettings.serverurl}/order/updateOrderStatus/$orderId',
    );

    try {
      final response = await http.put(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'status': newStatus}),
      );

      final data = jsonDecode(response.body);
      if (response.statusCode == 200 &&
          data is Map &&
          data['success'] == true) {
        await fetchOrders();
        return true;
      } else {
        error = (data is Map ? data['message']?.toString() : null) ??
            'فشل تحديث حالة الطلب';
        notifyListeners();
        return false;
      }
    } catch (e) {
      error = 'حدث خطأ أثناء تحديث الحالة: $e';
      notifyListeners();
      return false;
    }
  }

  Map<String, List<Map<String, dynamic>>> get groupedOrdersByCustomer {
    final Map<String, List<Map<String, dynamic>>> grouped = {};
    for (var order in _orders) {
      final customer = order['customer'] as Map?;
      final customerId = (customer?['_id'] ?? 'unknown').toString();
      grouped.putIfAbsent(customerId, () => []).add(order);
    }
    return grouped;
  }
}
