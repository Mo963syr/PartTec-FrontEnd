import 'package:parttec/Widgets/cached_image.dart';
import 'package:flutter/material.dart';
import 'package:parttec/utils/app_settings.dart';
import 'package:provider/provider.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:parttec/providers/parts_provider.dart';
import '../../theme/app_theme.dart';
import '../../providers/favorites_provider.dart';
import '../cart/cart_page.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../../providers/cart_provider.dart';
import '../../models/part.dart';
import 'part_reviews_section.dart';
import '../../utils/session_store.dart';
import '../../utils/auth_guard.dart';
import '../../providers/currency_provider.dart';

const _detailInk = Color(0xFF0A1933);
const _detailBlue = Color(0xFF1462EB);
const _detailMuted = Color(0xFF46536B);
const _detailSurface = Color(0xFFE2E8F0);
const _detailImage = Color(0xFFCBD5E1);
const _detailBorder = Color(0xFFCBD5E1);

class PartDetailsPage extends StatefulWidget {
  final Part part;

  const PartDetailsPage({super.key, required this.part});

  @override
  State<PartDetailsPage> createState() => _PartDetailsPageState();
}

class _PartDetailsPageState extends State<PartDetailsPage> {
  late final PageController _pageController;
  int _currentImageIndex = 0;

  List<String> get _galleryImages {
    final list = <String>[];
    if (widget.part.images.isNotEmpty) {
      for (final img in widget.part.images) {
        final clean = img.trim();
        if (clean.isNotEmpty && !list.contains(clean)) {
          list.add(clean);
        }
      }
    }
    if (list.isEmpty && widget.part.imageUrl.trim().isNotEmpty) {
      list.add(widget.part.imageUrl.trim());
    }
    return list;
  }

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Provider.of<PartRatingProvider>(context, listen: false)
          .fetchRating(widget.part.id);
    });
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  static const String _whatsAppNumber = '963968738781';

  String _inquiryValue(String? value) {
    final cleaned = value?.trim() ?? '';
    return cleaned.isEmpty ? 'غير محدد' : cleaned;
  }

  Future<void> _openPartWhatsApp() async {
    final part = widget.part;
    final price = context.read<CurrencyProvider>().formatPrice(part.price);

    final message = [
      'مرحباً، أود الاستفسار عن هذه القطعة من تطبيق PartTec:',
      '',
      'اسم القطعة: ${_inquiryValue(part.name)}',
      'الماركة: ${_inquiryValue(part.manufacturer)}',
      'الموديل: ${_inquiryValue(part.model)}',
      'سنة الصنع: ${part.year == 0 ? 'غير محدد' : part.year}',
      'الفئة: ${_inquiryValue(part.category)}',
      'نوع الوقود: ${_inquiryValue(part.fuelType)}',
      'حالة القطعة: ${_inquiryValue(part.status)}',
      'السعر: $price',
      'الرقم التسلسلي: ${_inquiryValue(part.serialNumber)}',
      if (part.id.trim().isNotEmpty) 'معرف القطعة: ${part.id}',
      '',
      'أرجو تزويدي بمزيد من المعلومات عن هذه القطعة.',
    ].join('\n');

    final uri = Uri.https('wa.me', '/$_whatsAppNumber', {
      'text': message,
    });

    try {
      final opened = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (opened || !mounted) return;
    } catch (_) {
      if (!mounted) return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('تعذّر فتح واتساب. يرجى المحاولة مرة أخرى.'),
      ),
    );
  }

  void _openFullScreenGallery(int initialIndex) {
    final images = _galleryImages;
    if (images.isEmpty) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _FullScreenGalleryPage(
          images: images,
          initialIndex: initialIndex,
          title: widget.part.name,
        ),
      ),
    );
  }

  bool _updatingFavorite = false;

  Future<void> _toggleFavorite() async {
    if (_updatingFavorite) return;
    if (!await AuthGuard.requireLogin(context,
        action: 'إضافة القطعة إلى المفضلة')) return;
    if (!mounted || _updatingFavorite) return;
    final provider = context.read<FavoritesProvider>();
    final wasFavorite = provider.isFavorite(widget.part.id);
    setState(() => _updatingFavorite = true);
    try {
      await provider.toggleFavorite(widget.part);
      if (!mounted) return;
      final isFavorite = provider.isFavorite(widget.part.id);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(isFavorite == wasFavorite
            ? 'تعذّر تحديث المفضلة'
            : (isFavorite
                ? 'تمت الإضافة إلى المفضلة'
                : 'تمت الإزالة من المفضلة')),
      ));
    } finally {
      if (mounted) setState(() => _updatingFavorite = false);
    }
  }

  Future<void> _copyPartDetails() async {
    final part = widget.part;
    final price = context.read<CurrencyProvider>().formatPrice(part.price);
    final text = [
      part.name,
      'الماركة: ${_inquiryValue(part.manufacturer)}',
      'الموديل: ${_inquiryValue(part.model)}',
      'سنة الصنع: ${part.year == 0 ? 'غير محدد' : part.year}',
      'السعر: $price',
      'الرقم التسلسلي: ${_inquiryValue(part.serialNumber)}',
      'PartTec',
    ].join('\n');
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم نسخ معلومات القطعة')),
    );
  }

  Widget _image(String url, {bool thumbnail = false}) {
    return Image.network(
      url,
      fit: BoxFit.contain,
      loadingBuilder: (_, child, progress) {
        if (progress == null) return child;
        return const Center(child: CircularProgressIndicator(strokeWidth: 2));
      },
      errorBuilder: (_, __, ___) => Center(
        child: Icon(Icons.broken_image_outlined,
            size: thumbnail ? 22 : 52, color: const Color(0xFF8493A8)),
      ),
    );
  }

  Widget _buildGallery(List<String> images) {
    final current = images.isEmpty
        ? 0
        : _currentImageIndex.clamp(0, images.length - 1).toInt();
    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: ColoredBox(
            color: _detailImage,
            child: AspectRatio(
              aspectRatio: 1.24,
              child: images.isEmpty
                  ? const Center(
                      child: Icon(Icons.image_not_supported_outlined,
                          size: 60, color: Color(0xFF8493A8)))
                  : Stack(
                      fit: StackFit.expand,
                      children: [
                        PageView.builder(
                          controller: _pageController,
                          itemCount: images.length,
                          onPageChanged: (i) =>
                              setState(() => _currentImageIndex = i),
                          itemBuilder: (_, i) => GestureDetector(
                            onTap: () => _openFullScreenGallery(i),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: _image(images[i]),
                            ),
                          ),
                        ),
                        if (images.length > 1)
                          Positioned(
                            top: 10,
                            left: 10,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(12)),
                              child: Text('${current + 1} / ${images.length}',
                                  textDirection: TextDirection.ltr,
                                  style: const TextStyle(
                                      color: _detailInk,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12)),
                            ),
                          ),
                        Positioned(
                          bottom: 10,
                          left: 10,
                          child: Material(
                            color: Colors.white,
                            shape: const CircleBorder(),
                            child: IconButton(
                              tooltip: 'عرض الصورة بالحجم الكامل',
                              icon: const Icon(Icons.fullscreen_rounded,
                                  color: _detailInk),
                              onPressed: () => _openFullScreenGallery(current),
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
        if (images.length > 1) ...[
          const SizedBox(height: 10),
          if (images.length <= 8)
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 0; i < images.length; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: i == current ? 16 : 7,
                  height: 7,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    color: i == current ? _detailBlue : _detailBorder,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
            ]),
          const SizedBox(height: 10),
          SizedBox(
            height: 66,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: Row(children: [
                for (var i = 0; i < images.length; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Semantics(
                      selected: i == current,
                      label: 'الصورة ${i + 1}',
                      button: true,
                      child: GestureDetector(
                        onTap: () => _pageController.animateToPage(i,
                            duration: const Duration(milliseconds: 240),
                            curve: Curves.easeOut),
                        child: Container(
                          width: 76,
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: _detailImage,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: i == current ? _detailBlue : _detailBorder,
                              width: i == current ? 2 : 1,
                            ),
                          ),
                          child: _image(images[i], thumbnail: true),
                        ),
                      ),
                    ),
                  ),
              ]),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildSummary() {
    final part = widget.part;
    final vehicle = [
      part.manufacturer ?? '',
      part.model,
      if (part.year != 0) part.year.toString(),
    ].where((s) => s.trim().isNotEmpty).join(' • ');
    final available = part.count > 0;
    final price = context.watch<CurrencyProvider>().formatPrice(part.price);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
            child: Text(part.name,
                style: const TextStyle(
                    fontSize: 23,
                    height: 1.25,
                    fontWeight: FontWeight.w900,
                    color: _detailInk))),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color:
                available ? const Color(0xFFD8F3DE) : const Color(0xFFFCE4E4),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(available ? 'متوفر' : 'غير متوفر',
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: available
                      ? const Color(0xFF166534)
                      : const Color(0xFFB91C1C))),
        ),
      ]),
      if (vehicle.isNotEmpty) ...[
        const SizedBox(height: 5),
        Text(vehicle,
            style: const TextStyle(color: _detailMuted, fontSize: 14)),
      ],
      const SizedBox(height: 10),
      Text(price,
          style: const TextStyle(
              fontSize: 26, color: _detailInk, fontWeight: FontWeight.w900)),
      const SizedBox(height: 12),
      SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          onPressed: _openPartWhatsApp,
          icon: const Icon(Icons.chat_outlined, size: 24),
          label: const Text('استفسار عبر واتساب'),
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF087F5B),
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(52),
            elevation: 0,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
      ),
    ]);
  }

  Widget _buildSpecifications() {
    final part = widget.part;
    final entries = <_DetailSpec>[
      _DetailSpec(Icons.factory_outlined, 'الماركة', part.manufacturer),
      _DetailSpec(Icons.directions_car_outlined, 'الموديل', part.model),
      _DetailSpec(Icons.calendar_today_outlined, 'سنة الصنع',
          part.year == 0 ? null : part.year.toString()),
      _DetailSpec(Icons.qr_code_2, 'الرقم التسلسلي', part.serialNumber,
          onCopy: part.serialNumber?.trim().isNotEmpty == true
              ? () async {
                  await Clipboard.setData(
                      ClipboardData(text: part.serialNumber!));
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('تم نسخ الرقم التسلسلي')),
                  );
                }
              : null),
      _DetailSpec(Icons.verified_outlined, 'الحالة', part.status),
      _DetailSpec(
          Icons.inventory_2_outlined, 'الكمية المتوفرة', part.count.toString()),
      _DetailSpec(
          Icons.local_gas_station_outlined, 'نوع الوقود', part.fuelType),
      _DetailSpec(Icons.category_outlined, 'الفئة', part.category),
    ];
    return _DetailCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const _DetailHeading('مواصفات القطعة'),
        const SizedBox(height: 8),
        LayoutBuilder(builder: (_, constraints) {
          final columns = constraints.maxWidth >= 260 ? 2 : 1;
          return Column(children: [
            for (var start = 0; start < entries.length; start += columns) ...[
              if (start > 0) const Divider(height: 1, color: _detailBorder),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (var i = start;
                    i < start + columns && i < entries.length;
                    i++)
                  Expanded(
                      child: Padding(
                    padding:
                        const EdgeInsets.symmetric(vertical: 10, horizontal: 3),
                    child: entries[i],
                  )),
              ]),
            ],
          ]);
        }),
      ]),
    );
  }

  Widget _ratingSummary() {
    return Consumer<PartRatingProvider>(builder: (_, prov, __) {
      if (prov.isLoading) {
        return const Padding(
          padding: EdgeInsets.all(12),
          child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
        );
      }
      if (prov.ratingsCount == 0) {
        return const Text('لا توجد تقييمات بعد',
            style: TextStyle(color: _detailMuted, fontWeight: FontWeight.w600));
      }
      return Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(prov.averageRating.toStringAsFixed(1),
                style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 24,
                    color: _detailInk)),
            Row(mainAxisSize: MainAxisSize.min, children: [
              for (var i = 0; i < 5; i++)
                Icon(
                    i < prov.averageRating.round()
                        ? Icons.star_rounded
                        : Icons.star_border_rounded,
                    size: 20,
                    color: Colors.amber),
            ]),
            Text('(${prov.ratingsCount} تقييم)',
                style: const TextStyle(color: _detailMuted)),
          ]);
    });
  }

  @override
  Widget build(BuildContext context) {
    final images = _galleryImages;
    final favorite =
        context.watch<FavoritesProvider>().isFavorite(widget.part.id);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          automaticallyImplyLeading: false,
          backgroundColor: Colors.white,
          foregroundColor: _detailInk,
          elevation: 0,
          systemOverlayStyle: SystemUiOverlayStyle.dark,
          title: Image.asset('assets/images/logo.png',
              height: 42,
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => const Text('PartTec',
                  style: TextStyle(
                      color: _detailInk, fontWeight: FontWeight.w900))),
          centerTitle: false,
          actions: [
            IconButton(
              tooltip: 'السلة',
              icon: const Icon(Icons.shopping_cart_outlined, color: _detailInk),
              onPressed: () async {
                if (!await AuthGuard.requireLogin(context, action: 'عرض السلة'))
                  return;
                if (!mounted) return;
                await Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const CartPage()));
              },
            ),
            const SizedBox(width: 6),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(60),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Container(
                height: 52,
                decoration: BoxDecoration(
                    color: _detailSurface,
                    borderRadius: BorderRadius.circular(14)),
                child: Row(children: [
                  IconButton(
                    tooltip: 'رجوع',
                    icon: const Icon(Icons.arrow_forward_rounded,
                        color: _detailInk),
                    onPressed: () => Navigator.pop(context),
                  ),
                  const Expanded(
                      child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('تفاصيل القطعة',
                              style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w900,
                                  color: _detailInk)))),
                  IconButton(
                    tooltip:
                        favorite ? 'إزالة من المفضلة' : 'إضافة إلى المفضلة',
                    onPressed: _updatingFavorite ? null : _toggleFavorite,
                    icon: Icon(
                        favorite ? Icons.favorite : Icons.favorite_border,
                        color: favorite ? AppColors.error : _detailInk),
                  ),
                  IconButton(
                    tooltip: 'نسخ معلومات القطعة',
                    onPressed: _copyPartDetails,
                    icon: const Icon(Icons.copy_outlined,
                        color: _detailInk, size: 21),
                  ),
                ]),
              ),
            ),
          ),
        ),
        body: SafeArea(
          top: false,
          bottom: false,
          child: ListView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
            children: [
              _buildGallery(images),
              const SizedBox(height: 18),
              _buildSummary(),
              const SizedBox(height: 18),
              _buildSpecifications(),
              const SizedBox(height: 18),
              const _DetailHeading('الوصف'),
              const SizedBox(height: 8),
              Text(
                  widget.part.description?.trim().isNotEmpty == true
                      ? widget.part.description!
                      : 'لا يوجد وصف',
                  style: const TextStyle(
                      fontSize: 15, height: 1.6, color: _detailMuted)),
              const SizedBox(height: 18),
              _DetailCard(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    const _DetailHeading('التقييمات'),
                    const SizedBox(height: 10),
                    _ratingSummary(),
                    const SizedBox(height: 12),
                    const Divider(height: 1, color: _detailBorder),
                    const SizedBox(height: 12),
                    _PartStarRating(partId: widget.part.id),
                  ])),
              const SizedBox(height: 12),
              _DetailCard(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    const _DetailHeading('تقييمات الزبائن'),
                    const SizedBox(height: 10),
                    _ReviewsGate(partId: widget.part.id),
                  ])),
            ],
          ),
        ),
        bottomNavigationBar: DecoratedBox(
          decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: _detailBorder))),
          child: SafeArea(
              top: false,
              child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                  child: _BottomAddToCart(part: widget.part))),
        ),
      ),
    );
  }
}

class _DetailHeading extends StatelessWidget {
  final String title;
  const _DetailHeading(this.title);

  @override
  Widget build(BuildContext context) => Text(title,
      style: const TextStyle(
          fontSize: 17, fontWeight: FontWeight.w900, color: _detailInk));
}

class _DetailCard extends StatelessWidget {
  final Widget child;
  const _DetailCard({required this.child});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: _detailSurface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _detailBorder)),
        child: child,
      );
}

class _DetailSpec extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? value;
  final VoidCallback? onCopy;
  const _DetailSpec(this.icon, this.label, this.value, {this.onCopy});

  @override
  Widget build(BuildContext context) {
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
            color: const Color(0xFFDCE6F5),
            borderRadius: BorderRadius.circular(9)),
        child: Icon(icon, size: 19, color: _detailInk),
      ),
      const SizedBox(width: 6),
      Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label,
            style: const TextStyle(
                fontSize: 12, fontWeight: FontWeight.w800, color: _detailInk)),
        const SizedBox(height: 3),
        Text(value?.trim().isNotEmpty == true ? value! : 'غير محدد',
            style: const TextStyle(
                fontSize: 13, height: 1.35, color: _detailMuted)),
        if (onCopy != null)
          InkWell(
            onTap: onCopy,
            child: const Padding(
                padding: EdgeInsets.symmetric(vertical: 5),
                child: Text('نسخ الرقم',
                    style: TextStyle(
                        fontSize: 12,
                        color: _detailBlue,
                        fontWeight: FontWeight.w700))),
          ),
      ])),
    ]);
  }
}

class _FullScreenGalleryPage extends StatefulWidget {
  final List<String> images;
  final int initialIndex;
  final String title;

  const _FullScreenGalleryPage({
    required this.images,
    required this.initialIndex,
    required this.title,
  });

  @override
  State<_FullScreenGalleryPage> createState() => _FullScreenGalleryPageState();
}

class _FullScreenGalleryPageState extends State<_FullScreenGalleryPage> {
  late final PageController _controller;
  late int _index;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex;
    _controller = PageController(initialPage: widget.initialIndex);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: Text(
            '${widget.title} (${_index + 1}/${widget.images.length})',
            style: const TextStyle(fontSize: 15),
          ),
        ),
        body: PageView.builder(
          controller: _controller,
          itemCount: widget.images.length,
          onPageChanged: (i) => setState(() => _index = i),
          itemBuilder: (context, i) {
            return InteractiveViewer(
              minScale: 1.0,
              maxScale: 4.0,
              child: Center(
                child: CachedImage.network(
                  widget.images[i],
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const Icon(
                    Icons.broken_image_outlined,
                    color: Colors.white54,
                    size: 64,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _BottomAddToCart extends StatefulWidget {
  final Part part;
  const _BottomAddToCart({required this.part});

  @override
  State<_BottomAddToCart> createState() => _BottomAddToCartState();
}

class _BottomAddToCartState extends State<_BottomAddToCart> {
  int _quantity = 1;
  bool _adding = false;

  void _increase() {
    if (_quantity < widget.part.count) setState(() => _quantity++);
  }

  void _decrease() {
    if (_quantity > 1) setState(() => _quantity--);
  }

  Future<void> _addToCart() async {
    if (_adding || widget.part.count <= 0) return;
    if (!await AuthGuard.requireLogin(context,
        action: 'إضافة القطعة إلى السلة')) return;
    if (!mounted || _adding) return;
    final quantity = _quantity;
    setState(() => _adding = true);
    try {
      final success = await context
          .read<CartProvider>()
          .addToCartToServer(widget.part, quantity);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content:
            Text(success ? 'تمت إضافة $quantity إلى السلة' : 'فشلت الإضافة'),
        backgroundColor: success ? AppColors.success : AppColors.error,
      ));
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  Widget _step(IconData icon, String label, VoidCallback? callback) {
    return IconButton(
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 38, height: 48),
      tooltip: label,
      color: _detailBlue,
      onPressed: callback,
      icon: Icon(icon, size: 23),
    );
  }

  @override
  Widget build(BuildContext context) {
    final available = widget.part.count > 0;
    final stepper = Container(
      height: 52,
      decoration: BoxDecoration(
          color: _detailSurface,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: _detailBorder)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        _step(Icons.remove_rounded, 'إنقاص الكمية',
            available && !_adding && _quantity > 1 ? _decrease : null),
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 30, maxWidth: 46),
          child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(available ? '$_quantity' : '0',
                  style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 18,
                      color: _detailInk))),
        ),
        _step(
            Icons.add_rounded,
            'زيادة الكمية',
            available && !_adding && _quantity < widget.part.count
                ? _increase
                : null),
      ]),
    );
    final cartButton = ElevatedButton(
      onPressed: available && !_adding ? _addToCart : null,
      style: ElevatedButton.styleFrom(
        backgroundColor: _detailBlue,
        foregroundColor: Colors.white,
        disabledBackgroundColor: const Color(0xFFDCE4EF),
        disabledForegroundColor: _detailMuted,
        elevation: 0,
        minimumSize: const Size.fromHeight(52),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (_adding)
            const SizedBox(
                width: 19,
                height: 19,
                child: CircularProgressIndicator(strokeWidth: 2))
          else
            const Icon(Icons.add_shopping_cart_rounded, size: 23),
          const SizedBox(width: 7),
          Text(!available
              ? 'غير متوفر'
              : (_adding ? 'جارٍ الإضافة...' : 'إضافة إلى السلة')),
        ]),
      ),
    );
    return LayoutBuilder(builder: (_, constraints) {
      if (constraints.maxWidth < 250) {
        return Column(mainAxisSize: MainAxisSize.min, children: [
          stepper,
          const SizedBox(height: 8),
          SizedBox(width: double.infinity, child: cartButton),
        ]);
      }
      return Row(children: [
        Expanded(child: cartButton),
        const SizedBox(width: 10),
        stepper,
      ]);
    });
  }
}

class _ReviewsGate extends StatefulWidget {
  final String partId;
  const _ReviewsGate({super.key, required this.partId});

  @override
  State<_ReviewsGate> createState() => _ReviewsGateState();
}

class _ReviewsGateState extends State<_ReviewsGate>
    with AutomaticKeepAliveClientMixin {
  late final Future<String?> _uidFuture;

  @override
  void initState() {
    super.initState();
    _uidFuture = SessionStore.userId();
  }

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return FutureBuilder<String?>(
      future: _uidFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(16.0),
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          );
        }
        final uid = snapshot.data;
        if (uid == null || uid.isEmpty) {
          return const Text("⚠️ الرجاء تسجيل الدخول لعرض/إضافة التقييمات.");
        }
        return PartReviewsSection(
          key: const ValueKey('part_reviews_section_key'),
          partId: widget.partId,
        );
      },
    );
  }
}

class _PartStarRating extends StatefulWidget {
  final String partId;
  const _PartStarRating({super.key, required this.partId});

  @override
  State<_PartStarRating> createState() => _PartStarRatingState();
}

class _PartStarRatingState extends State<_PartStarRating> {
  int _rating = 0;
  bool _submitting = false;
  String? _uid;

  @override
  void initState() {
    super.initState();
    SessionStore.userId().then((id) {
      if (mounted) setState(() => _uid = id);
    });
  }

  Future<void> _submit() async {
    if (_uid == null || _uid!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('الرجاء تسجيل الدخول لإرسال التقييم')),
      );
      return;
    }
    if (_rating < 1 || _rating > 5) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اختر تقييمًا من 1 إلى 5')),
      );
      return;
    }
    setState(() => _submitting = true);
    try {
      final url =
          Uri.parse('${AppSettings.serverurl}/part/ratePart/${widget.partId}');
      final res = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'userId': _uid, 'rating': _rating}),
      );
      if (!mounted) return;
      if (res.statusCode >= 200 && res.statusCode < 300) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم إرسال تقييمك بنجاح')),
        );
      } else {
        final msg = _extractError(res.body);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg ?? 'فشل إرسال التقييم')),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر الاتصال بالخادم')),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  String? _extractError(String body) {
    try {
      final obj = jsonDecode(body);
      if (obj is Map && obj['message'] is String) return obj['message'];
      if (obj is Map && obj['error'] is String) return obj['error'];
    } catch (_) {}
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'قيّم هذه القطعة',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        Wrap(
          children: List.generate(5, (i) {
            final idx = i + 1;
            final filled = _rating >= idx;
            return IconButton(
              onPressed:
                  _submitting ? null : () => setState(() => _rating = idx),
              icon: Icon(
                filled ? Icons.star : Icons.star_border,
                size: 28,
                color: filled ? Colors.amber : Colors.grey,
              ),
              tooltip: '$idx',
            );
          }),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: _submitting ? null : _submit,
            icon: _submitting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.send),
            label: Text(_submitting ? 'جارٍ الإرسال...' : 'إرسال التقييم'),
            style: ElevatedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              backgroundColor: AppColors.primary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
