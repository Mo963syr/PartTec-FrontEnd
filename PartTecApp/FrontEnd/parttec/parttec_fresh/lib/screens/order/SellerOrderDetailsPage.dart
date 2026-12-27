import 'package:parttec/Widgets/cached_image.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../../providers/seller_orders_provider.dart';
import '../../theme/app_theme.dart';

class SellerOrderDetailsPage extends StatefulWidget {
  final String customerName;
  final List<Map<String, dynamic>> orders;

  const SellerOrderDetailsPage({
    super.key,
    required this.customerName,
    required this.orders,
  });

  @override
  State<SellerOrderDetailsPage> createState() => _SellerOrderDetailsPageState();
}

class _SellerOrderDetailsPageState extends State<SellerOrderDetailsPage> {
  String? _address;
  bool _loadingAddress = true;

  @override
  void initState() {
    super.initState();
    _fetchAddress();
  }

  Future<void> _fetchAddress() async {
    final order =
        widget.orders.isNotEmpty ? widget.orders.first : <String, dynamic>{};

    List? coords = order['coordinates'] as List?;
    if (coords == null || coords.length < 2) {
      final loc = order['location'] as List?;
      if (loc != null && loc.length >= 2) coords = loc;
    }
    if (coords != null && coords.length >= 2) {
      final lon = double.tryParse(coords[0].toString());
      final lat = double.tryParse(coords[1].toString());
      if (lat != null && lon != null) {
        try {
          final uri = Uri.parse(
              'https://nominatim.openstreetmap.org/reverse?lat=$lat&lon=$lon&format=jsonv2');
          final res = await http.get(uri,
              headers: {'User-Agent': 'parttec-app/1.0 (https://example.com)'});
          if (res.statusCode == 200) {
            final data = jsonDecode(res.body) as Map?;
            setState(() {
              _address = data?['display_name']?.toString();
              _loadingAddress = false;
            });
            return;
          }
        } catch (_) {}
      }
    }
    setState(() {
      _address = null;
      _loadingAddress = false;
    });
  }

  Future<void> _callCustomer(String phoneNumber) async {
    final phoneUri = Uri(scheme: 'tel', path: phoneNumber.trim());
    try {
      if (!await launchUrl(phoneUri) && mounted) {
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

  double _numToDouble(dynamic v) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v) ?? 0.0;
    return 0.0;
  }

  List<String> _itemImages(Map<String, dynamic> item) {
    final rawImages = item['images'];
    final rawImageUrl = item['imageUrl'];
    final values = <dynamic>[];
    if (rawImages is List) values.addAll(rawImages);
    if (rawImages is String) values.add(rawImages);
    if (rawImageUrl is List) values.addAll(rawImageUrl);
    if (rawImageUrl is String) values.add(rawImageUrl);

    return values
        .map((value) => value.toString().trim())
        .where((url) => url.isNotEmpty && url.toLowerCase() != 'null')
        .toSet()
        .toList();
  }

  void _showImagePreview(List<String> images, int initialIndex) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (context) => _PartImagePreview(
        images: images,
        initialIndex: initialIndex,
      ),
    );
  }

  String _timeAgo(String? iso) {
    if (iso == null || iso.isEmpty) return '';
    final d = DateTime.tryParse(iso);
    if (d == null) return iso;
    final diff = DateTime.now().difference(d);
    if (diff.inDays > 0) return 'منذ ${diff.inDays} يوم';
    if (diff.inHours > 0) return 'منذ ${diff.inHours} ساعة';
    if (diff.inMinutes > 0) return 'منذ ${diff.inMinutes} دقيقة';
    return 'الآن';
  }

  Widget _customerAvatar(String imageUrl) {
    const size = 20.0;
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: Colors.grey.shade200,
      child: ClipOval(
        child: imageUrl.isEmpty
            ? const Icon(Icons.person, size: size, color: Colors.grey)
            : CachedImage.network(
                imageUrl,
                width: size,
                height: size,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) =>
                    const Icon(Icons.person, size: size, color: Colors.grey),
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final order =
        widget.orders.isNotEmpty ? widget.orders.first : <String, dynamic>{};

    final orderId = (order['_id'] ?? order['orderId'])?.toString() ?? '';
    final status = (order['status'] ?? '').toString();
    final createdAt = _timeAgo((order['createdAt'] ?? '').toString());
    final customer = (order['customer'] as Map?) ?? {};
    final customerProfileImage = (customer['profileImage'] ??
            customer['imageUrl'] ??
            order['profileImage'] ??
            '')
        .toString()
        .trim();
    final customerPhone = (customer['phoneNumber'] ??
            customer['phone'] ??
            customer['mobile'] ??
            order['phoneNumber'] ??
            '')
        .toString();

    final List<Map<String, dynamic>> items = ((order['items'] as List?) ?? [])
        .map<Map<String, dynamic>>((e) => (e as Map).cast<String, dynamic>())
        .toList();

    final totalAmount = (order['totalAmount'] != null)
        ? _numToDouble(order['totalAmount'])
        : items.fold<double>(0.0, (s, it) {
            final qty = _numToDouble(it['quantity']).toInt();
            final price = _numToDouble(it['price']);
            final tot =
                it['total'] != null ? _numToDouble(it['total']) : (price * qty);
            return s + tot;
          });

    final shouldShowActions = status == 'قيد التجهيز' || status == 'مؤكد';

    List<dynamic>? coordsList = order['coordinates'] as List?;
    if (coordsList == null || coordsList.length < 2) {
      coordsList = order['location'] as List?;
    }
    double? lat;
    double? lon;
    if (coordsList != null && coordsList.length >= 2) {
      lon = double.tryParse(coordsList[0].toString());
      lat = double.tryParse(coordsList[1].toString());
    }

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('تفاصيل الطلب'),
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        _customerAvatar(customerProfileImage),
                        const SizedBox(width: 6),
                        Text(
                          'الزبون: ${widget.customerName}',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                      ],
                    ),
                    if (customerPhone.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          const Icon(Icons.call, size: 17, color: Colors.green),
                          const SizedBox(width: 6),
                          const Text('رقم الزبون: '),
                          InkWell(
                            onTap: () => _callCustomer(customerPhone),
                            child: Text(
                              customerPhone,
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                color: Colors.green,
                                decoration: TextDecoration.underline,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 6),
                    if (status.isNotEmpty) Text('الحالة الحالية: $status'),
                    if (createdAt.isNotEmpty) Text(createdAt),
                    const SizedBox(height: 10),
                    if (_loadingAddress)
                      const Row(
                        children: [
                          SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          SizedBox(width: 8),
                          Text('جاري جلب الموقع...'),
                        ],
                      )
                    else if (_address != null)
                      Text('الموقع: $_address')
                    else if (lat != null && lon != null)
                      Text(
                          'إحداثيات الموقع: ${lat.toStringAsFixed(5)}, ${lon.toStringAsFixed(5)}'),
                  ],
                ),
              ),
            ),
            Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'تفاصيل الفاتورة',
                      style:
                          TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                    const SizedBox(height: 8),
                    ...items.map((it) {
                      final name = (it['name'] ?? 'بدون اسم').toString();
                      final manufacturer =
                          (it['manufacturer'] ?? 'غير محدد').toString();
                      final model = (it['model'] ?? 'غير محدد').toString();
                      final year = (it['year'] ?? 'غير محدد').toString();
                      final serialNumber =
                          (it['serialNumber'] ?? '').toString().trim();
                      final qty = _numToDouble(it['quantity']).toInt();
                      final price = _numToDouble(it['price']);
                      final itemTotal = it['total'] != null
                          ? _numToDouble(it['total'])
                          : price * qty;
                      final description =
                          (it['description'] ?? '').toString().trim();
                      final location = (it['location'] ?? '').toString().trim();
                      final images = _itemImages(it);

                      return Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        clipBehavior: Clip.antiAlias,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(color: Colors.grey.shade200),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(name,
                                  style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold)),
                              const SizedBox(height: 10),
                              if (images.isNotEmpty)
                                SizedBox(
                                  height: 110,
                                  child: ListView.separated(
                                    scrollDirection: Axis.horizontal,
                                    itemCount: images.length,
                                    separatorBuilder: (_, __) =>
                                        const SizedBox(width: 8),
                                    itemBuilder: (context, index) => InkWell(
                                      onTap: () =>
                                          _showImagePreview(images, index),
                                      borderRadius: BorderRadius.circular(10),
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(10),
                                        child: CachedImage.network(
                                          images[index],
                                          width: 130,
                                          height: 110,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) =>
                                              Container(
                                            width: 130,
                                            height: 110,
                                            color: Colors.grey.shade100,
                                            child: const Icon(
                                                Icons.broken_image_outlined),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                )
                              else
                                Container(
                                  height: 76,
                                  width: double.infinity,
                                  decoration: BoxDecoration(
                                    color: Colors.grey.shade100,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: const Icon(
                                      Icons.image_not_supported_outlined,
                                      color: Colors.grey),
                                ),
                              const SizedBox(height: 12),
                              const Text(
                                'تفاصيل القطعة',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.primary,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(' $manufacturer $model $year '),
                              const SizedBox(height: 3),
                              // Text('الموديل: '),
                              // const SizedBox(height: 3),
                              // Text('السنة: '),
                              if (serialNumber.isNotEmpty) ...[
                                const SizedBox(height: 3),
                                Row(
                                  children: [
                                    const Text('الرقم التسلسلي: '),
                                    Flexible(
                                      child: SelectableText(
                                        serialNumber,
                                        textDirection: TextDirection.ltr,
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'نسخ الرقم التسلسلي',
                                      visualDensity: VisualDensity.compact,
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(),
                                      onPressed: () async {
                                        await Clipboard.setData(
                                            ClipboardData(text: serialNumber));
                                        if (!context.mounted) return;
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          const SnackBar(
                                              content: Text(
                                                  'تم نسخ الرقم التسلسلي')),
                                        );
                                      },
                                      icon: const Icon(Icons.copy, size: 18),
                                    ),
                                  ],
                                ),
                              ],
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 16,
                                runSpacing: 6,
                                children: [
                                  Text('الكمية: $qty'),
                                  Text(
                                      'سعر القطعة: ${price.toStringAsFixed(2)}'),
                                  Text(
                                      'الإجمالي: ${itemTotal.toStringAsFixed(2)}'),
                                ],
                              ),
                              if (description.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Text('الوصف: $description'),
                              ],
                              if (location.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text('الموقع: $location'),
                              ],
                              if (images.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Text('اضغط على الصورة للتكبير والمعاينة',
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: Colors.grey.shade600)),
                              ],
                            ],
                          ),
                        ),
                      );
                    }),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Spacer(),
                        const Text(
                          'المجموع:',
                          style: TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          totalAmount.toStringAsFixed(2),
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (shouldShowActions)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        if (orderId.isEmpty || orderId == 'null') {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text('معرف الطلب غير صالح')),
                          );
                          return;
                        }
                        final ok = await context
                            .read<SellerOrdersProvider>()
                            .updateStatus(orderId, 'ملغي');
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                              content: Text(
                                  ok ? 'تم إلغاء الطلب' : 'فشل إلغاء الطلب')),
                        );
                        if (ok) Navigator.of(context).pop();
                      },
                      icon: const Icon(Icons.cancel_outlined),
                      label: const Text('إلغاء'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () async {
                        if (orderId.isEmpty || orderId == 'null') {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text('معرف الطلب غير صالح')),
                          );
                          return;
                        }
                        final ok = await context
                            .read<SellerOrdersProvider>()
                            .updateStatus(orderId, 'موافق عليها');
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                              content: Text(ok
                                  ? 'تمت الموافقة على الطلب'
                                  : 'فشل تحديث الطلب')),
                        );
                        if (ok) Navigator.of(context).pop();
                      },
                      icon: const Icon(Icons.check_circle_outline),
                      label: const Text('موافق'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _PartImagePreview extends StatefulWidget {
  final List<String> images;
  final int initialIndex;

  const _PartImagePreview({
    required this.images,
    required this.initialIndex,
  });

  @override
  State<_PartImagePreview> createState() => _PartImagePreviewState();
}

class _PartImagePreviewState extends State<_PartImagePreview> {
  late final PageController _pageController;
  late int _currentIndex;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog.fullscreen(
      backgroundColor: Colors.black,
      child: Stack(
        children: [
          PageView.builder(
            controller: _pageController,
            itemCount: widget.images.length,
            onPageChanged: (index) => setState(() => _currentIndex = index),
            itemBuilder: (context, index) => InteractiveViewer(
              minScale: 0.7,
              maxScale: 5,
              child: Center(
                child: CachedImage.network(
                  widget.images[index],
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const Icon(
                    Icons.broken_image_outlined,
                    color: Colors.white70,
                    size: 64,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 12,
            right: 12,
            child: IconButton.filledTonal(
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close),
              color: Colors.white,
            ),
          ),
          if (widget.images.length > 1)
            Positioned(
              bottom: 24,
              left: 0,
              right: 0,
              child: Center(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    child: Text(
                      '${_currentIndex + 1} / ${widget.images.length}',
                      style: const TextStyle(color: Colors.white),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
