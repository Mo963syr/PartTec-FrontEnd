import 'package:parttec/Widgets/cached_image.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../providers/seller_orders_provider.dart';
import 'SellerOrderDetailsPage.dart';

class GroupedOrdersPage extends StatefulWidget {
  const GroupedOrdersPage({super.key});

  @override
  _GroupedOrdersPageState createState() => _GroupedOrdersPageState();
}

class _GroupedOrdersPageState extends State<GroupedOrdersPage>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late TabController _tabController;
  Timer? _refreshTimer;
  bool _initialLoadStarted = false;
  bool _appIsActive = true;

  final Map<String, String> statusesMap = {
    'الكل': 'كل الطلبات',
    'مؤكد': 'طلبات جديدة',
    'موافق عليها': 'موافق عليها',
    'تم التوصيل': 'تم التوصيل',
    'ملغي': 'ملغي',
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _tabController = TabController(length: statusesMap.length, vsync: this);
    _refreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && _appIsActive) {
        context.read<SellerOrdersProvider>().fetchOrders();
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _initialLoadStarted) return;
      _initialLoadStarted = true;
      context.read<SellerOrdersProvider>().fetchOrders();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appIsActive = state == AppLifecycleState.resumed;
    if (_appIsActive && _initialLoadStarted) {
      context.read<SellerOrdersProvider>().fetchOrders();
    }
  }

  Future<void> _callCustomer(String phoneNumber) async {
    final phoneUri = Uri(scheme: 'tel', path: phoneNumber.trim());
    try {
      if (!await launchUrl(phoneUri)) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر فتح تطبيق الاتصال')),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر فتح تطبيق الاتصال')),
      );
    }
  }

  Widget _customerAvatar(String imageUrl) {
    const size = 50.0;
    const size1 = 80.0;
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: Colors.blue.shade50,
      child: ClipOval(
        child: imageUrl.isEmpty
            ? Icon(Icons.person, color: Colors.blue.shade800)
            : CachedImage.network(
                imageUrl,
                width: size,
                height: size,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) =>
                    Icon(Icons.person, color: Colors.blue.shade800),
              ),
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _refreshTimer?.cancel();
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SellerOrdersProvider>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('الطلبات المقدمة من الزبون'),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabs: statusesMap.values.map((label) => Tab(text: label)).toList(),
        ),
      ),
      body: provider.isLoading && provider.orders.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : provider.error != null
              ? Center(child: Text(provider.error!))
              : Stack(
                  children: [
                    TabBarView(
                      controller: _tabController,
                      children: statusesMap.keys.map((status) {
                        final allOrders = provider.orders;

                        final filtered = status == 'الكل'
                            ? allOrders
                            : status == 'موافق عليها'
                                ? allOrders.where((o) {
                                    final s = (o['status'] ?? '').toString();
                                    return s == 'موافق عليها' ||
                                        s == 'مستلمة' ||
                                        s == 'على الطريق';
                                  }).toList()
                                : allOrders
                                    .where((o) => (o['status'] ?? '') == status)
                                    .toList();

                        if (filtered.isEmpty) {
                          return Center(
                              child: Text(
                                  'لا توجد طلبات بحالة "${statusesMap[status]}"'));
                        }

                        final Map<String, List<Map<String, dynamic>>> grouped =
                            {};
                        for (final o in filtered) {
                          final c = (o['customer'] as Map?) ?? {};
                          final id = (c['_id'] ?? 'unknown').toString();
                          grouped.putIfAbsent(id, () => []).add(o);
                        }

                        return ListView(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          children: grouped.entries.map((entry) {
                            final customerOrders = entry.value;
                            final customer =
                                ((customerOrders.first['customer'] as Map?) ??
                                    {});
                            final name =
                                (customer['name'] ?? 'مستخدم غير معروف')
                                    .toString();
                            final profileImage = (customer['profileImage'] ??
                                    customer['imageUrl'] ??
                                    '')
                                .toString()
                                .trim();
                            final phoneNumber = (customer['phoneNumber'] ??
                                    customer['phone'] ??
                                    customer['mobile'] ??
                                    '')
                                .toString();

                            return Card(
                              margin: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 6),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                              elevation: 1,
                              color: Colors.white,
                              child: ExpansionTile(
                                leading: _customerAvatar(profileImage),
                                title: Text(name,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold)),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (phoneNumber.isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 6),
                                        child: InkWell(
                                          onTap: () =>
                                              _callCustomer(phoneNumber),
                                          borderRadius:
                                              BorderRadius.circular(20),
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                                vertical: 3, horizontal: 2),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(Icons.call,
                                                    size: 16,
                                                    color:
                                                        Colors.green.shade700),
                                                const SizedBox(width: 6),
                                                Text(
                                                  phoneNumber,
                                                  textDirection:
                                                      TextDirection.ltr,
                                                  style: TextStyle(
                                                    color:
                                                        Colors.green.shade800,
                                                    fontWeight: FontWeight.w700,
                                                    decoration: TextDecoration
                                                        .underline,
                                                  ),
                                                ),
                                                const SizedBox(width: 5),
                                                Text(
                                                  'اتصال',
                                                  style: TextStyle(
                                                    color:
                                                        Colors.green.shade700,
                                                    fontSize: 12,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                children: customerOrders.map((o) {
                                  final items = (o['items'] as List?) ?? [];
                                  final itemCount = items.fold<int>(
                                    0,
                                    (count, item) {
                                      if (item is! Map) return count;
                                      final quantity = item['quantity'];
                                      final parsedQuantity = quantity is num
                                          ? quantity.toInt()
                                          : int.tryParse(
                                                  quantity?.toString() ?? '') ??
                                              1;
                                      return count + parsedQuantity;
                                    },
                                  );
                                  final totalValue = o['totalAmount'];
                                  final total = totalValue is num
                                      ? totalValue.toDouble()
                                      : double.tryParse(
                                              totalValue?.toString() ?? '') ??
                                          0.0;

                                  return Card(
                                    margin: const EdgeInsets.symmetric(
                                        horizontal: 12, vertical: 5),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    elevation: 0,
                                    color: Colors.blueGrey.shade50,
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(12),
                                      onTap: () {
                                        Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) =>
                                                SellerOrderDetailsPage(
                                              customerName: name,
                                              orders: [o],
                                            ),
                                          ),
                                        );
                                      },
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 14, vertical: 13),
                                        child: Row(
                                          children: [
                                            Icon(Icons.receipt_long,
                                                color: Colors.blue.shade700),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Text(
                                                'عدد العناصر: $itemCount',
                                                style: TextStyle(
                                                  color:
                                                      Colors.blueGrey.shade900,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                            Text(
                                              '\$${total.toStringAsFixed(2)}',
                                              style: TextStyle(
                                                color: Colors.blue.shade800,
                                                fontWeight: FontWeight.bold,
                                                fontSize: 15,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            );
                          }).toList(),
                        );
                      }).toList(),
                    ),
                    if (provider.isLoading || provider.isRefreshing)
                      const Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        child: LinearProgressIndicator(minHeight: 2),
                      ),
                  ],
                ),
    );
  }
}
