import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:provider/provider.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../providers/currency_provider.dart';
import '../../providers/cart_provider.dart';
import '../../providers/auth_provider.dart';
import '../../models/cart_item.dart';
import '../order/order_summary_page.dart';
import '../../utils/session_store.dart';
import '../location/simple_location_picker_page.dart';
import '../../utils/auth_guard.dart';

const _cartInk = Color(0xFF0A1933);
const _cartBlue = Color(0xFF1462EB);
const _cartSurface = Color(0xFFE2E8F0);
const _cartBorder = Color(0xFFCBD5E1);
const _cartMuted = Color(0xFF46536B);

class CartPage extends StatefulWidget {
  const CartPage({super.key});

  @override
  State<CartPage> createState() => _CartPageState();
}

class _CartPageState extends State<CartPage> {
  bool _fetchedOnce = false;
  final Set<String> _updatingItemIds = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      if (!await AuthGuard.requireLogin(context, action: 'عرض سلة المشتريات')) {
        if (mounted) Navigator.of(context).pop();
        return;
      }
      final cart = context.read<CartProvider>();

      // عند كل دخول للصفحة اجلب السلة من السيرفر
      // وداخل fetchCartFromServer يتم جلب stock الحقيقي لكل عنصر
      if (!_fetchedOnce) {
        _fetchedOnce = true;
        await cart.fetchCartFromServer();
      }
    });
  }

  int _stockForItem(CartProvider cartProvider, CartItem item) {
    return cartProvider.stockForCartItem(
      item.id,
      fallback: item.part.count,
    );
  }

  Future<Map<String, dynamic>?> _getSavedPinnedLocationData() async {
    final prefs = await SharedPreferences.getInstance();
    final lat = prefs.getDouble('user_lat');
    final lng = prefs.getDouble('user_lng');
    final name = prefs.getString('user_location_name');

    if (lat != null && lng != null) {
      return {
        'location': LatLng(lat, lng),
        'name':
            (name != null && name.trim().isNotEmpty) ? name : 'الموقع المثبت',
      };
    }
    return null;
  }

  Future<LatLng?> _showLocationChoiceDialog(
    LatLng savedLocation,
    String savedLocationName,
  ) async {
    return await showModalBottomSheet<LatLng>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(
              children: [
                const Center(
                  child: Text(
                    'اختيار موقع الطلب',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.location_on, color: Colors.blue),
                    title: const Text('استخدام الموقع المثبت'),
                    subtitle: Text(savedLocationName),
                    onTap: () {
                      Navigator.of(sheetContext).pop(savedLocation);
                    },
                  ),
                ),
                Card(
                  child: ListTile(
                    leading: const Icon(
                      Icons.edit_location_alt,
                      color: Colors.green,
                    ),
                    title: const Text('اختيار موقع جديد'),
                    subtitle: const Text('تحديد موقع جديد عبر GPS'),
                    onTap: () async {
                      final result = await Navigator.of(context)
                          .push<SimpleLocationResult>(
                        MaterialPageRoute(
                          builder: (_) => const SimpleLocationPickerPage(),
                        ),
                      );

                      if (result != null) {
                        final prefs = await SharedPreferences.getInstance();
                        await prefs.setDouble(
                          'user_lat',
                          result.location.latitude,
                        );
                        await prefs.setDouble(
                          'user_lng',
                          result.location.longitude,
                        );
                        await prefs.setString(
                          'user_location_name',
                          result.locationName,
                        );

                        if (!mounted) return;
                        Navigator.of(sheetContext).pop(result.location);
                      }
                    },
                  ),
                ),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.close, color: Colors.red),
                    title: const Text('إلغاء'),
                    onTap: () => Navigator.of(sheetContext).pop(null),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _proceedToOrder(String method, double finalTotal) async {
    final uid = await SessionStore.userId();
    if (uid == null || uid.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('⚠️ الرجاء تسجيل الدخول أولاً'),
        ),
      );
      return;
    }

    LatLng? location;
    final savedData = await _getSavedPinnedLocationData();

    if (savedData != null) {
      if (!mounted) return;
      location = await _showLocationChoiceDialog(
        savedData['location'] as LatLng,
        savedData['name'] as String,
      );
    } else {
      if (!mounted) return;
      final result = await Navigator.of(context).push<SimpleLocationResult>(
        MaterialPageRoute(
          builder: (_) => const SimpleLocationPickerPage(),
        ),
      );

      if (result != null) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setDouble('user_lat', result.location.latitude);
        await prefs.setDouble('user_lng', result.location.longitude);
        await prefs.setString('user_location_name', result.locationName);
        location = result.location;
      }
    }

    if (location == null) return;

    if (!mounted) return;
    _confirmOrderWithLocation(context, location, method, finalTotal);
  }

  Future<void> _changeQuantity({
    required CartItem item,
    required bool increase,
  }) async {
    final itemId = item.id;
    if (itemId == null) return;
    if (_updatingItemIds.contains(itemId)) return;

    setState(() {
      _updatingItemIds.add(itemId);
    });

    try {
      final cartProvider = context.read<CartProvider>();

      // جلب أحدث بيانات من السيرفر قبل القرار
      await cartProvider.fetchCartFromServer();
      if (!mounted) return;

      CartItem? freshItem;
      try {
        freshItem = cartProvider.cartItems.firstWhere((e) => e.id == itemId);
      } catch (_) {
        freshItem = null;
      }

      if (freshItem == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر العثور على العنصر')),
        );
        return;
      }

      final totalStock = cartProvider.stockForCartItem(
        freshItem.id,
        fallback: freshItem.part.count,
      );

      final cartQty = freshItem.quantity;
      final remainingToAdd = (totalStock - cartQty).clamp(0, 999999);

      if (!increase) {
        if (cartQty <= 1) return;

        final message = await cartProvider.updateQuantity(
          itemId,
          cartQty - 1,
        );

        if (!mounted) return;
        if (message != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(message)),
          );
        }
        return;
      }

      if (totalStock <= 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('هذه القطعة غير متوفرة حالياً')),
        );
        return;
      }

      if (remainingToAdd <= 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('وصلت للحد الأقصى المتاح لهذه القطعة')),
        );
        return;
      }

      final message = await cartProvider.updateQuantity(
        itemId,
        cartQty + 1,
      );

      if (!mounted) return;
      if (message != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message)),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _updatingItemIds.remove(itemId);
        });
      }
    }
  }

  Widget _buildModernQtyButton({
    required IconData icon,
    required bool enabled,
    required VoidCallback? onTap,
  }) {
    return Material(
      color: enabled ? Colors.white : const Color(0xFFE2E8F0),
      borderRadius: BorderRadius.circular(9),
      child: IconButton(
        tooltip: icon == Icons.add_rounded ? 'زيادة الكمية' : 'إنقاص الكمية',
        constraints: const BoxConstraints.tightFor(width: 40, height: 40),
        padding: EdgeInsets.zero,
        iconSize: 22,
        color: _cartBlue,
        disabledColor: const Color(0xFF94A3B8),
        onPressed: enabled ? onTap : null,
        icon: Icon(icon),
      ),
    );
  }

  Widget _buildQuantityControl(CartItem item, CartProvider cartProvider) {
    final itemId = item.id;
    final isUpdating = itemId != null && _updatingItemIds.contains(itemId);
    final totalStock = _stockForItem(cartProvider, item);
    final cartQty = item.quantity;
    final canDecrease = itemId != null && cartQty > 1 && !isUpdating;
    final canIncrease = itemId != null && totalStock > cartQty && !isUpdating;

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFFDCE4EF),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        _buildModernQtyButton(
          icon: Icons.add_rounded,
          enabled: canIncrease,
          onTap: () => _changeQuantity(item: item, increase: true),
        ),
        SizedBox(
          width: 38,
          height: 40,
          child: Center(
            child: isUpdating
                ? const SizedBox(
                    width: 17,
                    height: 17,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: _cartBlue))
                : FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('$cartQty',
                        style: const TextStyle(
                            color: _cartInk,
                            fontWeight: FontWeight.w900,
                            fontSize: 16))),
          ),
        ),
        _buildModernQtyButton(
          icon: Icons.remove_rounded,
          enabled: canDecrease,
          onTap: () => _changeQuantity(item: item, increase: false),
        ),
      ]),
    );
  }

  Widget _buildStockLabel(CartItem item, CartProvider cart) {
    final stock = _stockForItem(cart, item);
    final remaining = (stock - item.quantity).clamp(0, 999999);
    final color = stock <= 0
        ? const Color(0xFFB91C1C)
        : remaining <= 0
            ? const Color(0xFF92400E)
            : const Color(0xFF166534);
    final label = stock <= 0
        ? 'غير متوفر حالياً'
        : remaining <= 0
            ? 'المخزون: $stock • الحد الأقصى'
            : 'المخزون: $stock • متاح للإضافة: $remaining';
    return Row(children: [
      Icon(
          stock <= 0 ? Icons.error_outline_rounded : Icons.inventory_2_outlined,
          size: 15,
          color: color),
      const SizedBox(width: 5),
      Expanded(
          child: Text(label,
              style: TextStyle(
                  color: color, fontSize: 12, fontWeight: FontWeight.w600))),
    ]);
  }

  Widget _buildCartItemCard({
    required BuildContext context,
    required CartItem item,
    required CartProvider cartProvider,
    required CurrencyProvider currency,
  }) {
    final part = item.part;
    final vehicle = [
      part.manufacturer ?? '',
      part.model,
      if (part.year != 0) part.year.toString(),
    ].where((value) => value.trim().isNotEmpty).join(' • ');
    final imageUrl = part.imageUrl.trim().isNotEmpty
        ? part.imageUrl
        : (part.images.isNotEmpty ? part.images.first : '');
    final imageFallback = const Center(
      child: Icon(Icons.image_not_supported_outlined,
          color: Color(0xFF64748B), size: 32),
    );
    final isUpdating = item.id != null && _updatingItemIds.contains(item.id);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _cartSurface,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: _cartBorder),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 88,
              height: 88,
              child: ColoredBox(
                color: const Color(0xFFCBD5E1),
                child: imageUrl.isEmpty
                    ? imageFallback
                    : Image.network(
                        imageUrl,
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => imageFallback,
                      ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(part.name,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: _cartInk,
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                        height: 1.3)),
                if (vehicle.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(vehicle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: _cartMuted, fontSize: 12)),
                ],
                const SizedBox(height: 6),
                Text(currency.formatPrice(part.price),
                    style: const TextStyle(
                        color: _cartBlue,
                        fontSize: 16,
                        fontWeight: FontWeight.w800)),
                const Text('سعر القطعة',
                    style: TextStyle(color: _cartMuted, fontSize: 11)),
              ])),
          const SizedBox(width: 4),
          Material(
            color: const Color(0xFFFCE5E5),
            borderRadius: BorderRadius.circular(10),
            child: IconButton(
              tooltip: 'حذف القطعة من السلة',
              constraints: const BoxConstraints.tightFor(width: 36, height: 40),
              padding: EdgeInsets.zero,
              icon: const Icon(Icons.delete_outline_rounded,
                  color: Color(0xFFB91C1C), size: 21),
              onPressed: item.id == null || isUpdating
                  ? null
                  : () => _confirmDelete(context, cartProvider, item),
            ),
          ),
        ]),
        const SizedBox(height: 10),
        _buildStockLabel(item, cartProvider),
        const SizedBox(height: 10),
        const Divider(height: 1, color: _cartBorder),
        const SizedBox(height: 10),
        Row(children: [
          _buildQuantityControl(item, cartProvider),
          const SizedBox(width: 10),
          Expanded(
              child:
                  Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            const Text('إجمالي الصنف',
                style: TextStyle(color: _cartMuted, fontSize: 12)),
            const SizedBox(height: 3),
            Text(currency.formatPrice(part.price * item.quantity),
                textAlign: TextAlign.end,
                style: const TextStyle(
                    color: _cartInk,
                    fontWeight: FontWeight.w900,
                    fontSize: 17)),
          ])),
        ]),
      ]),
    );
  }

  Widget _buildCheckoutButtons(double finalTotal, {required bool enabled}) {
    Widget button(
        {required String method,
        required IconData icon,
        required bool primary}) {
      final child = FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 20),
          const SizedBox(width: 6),
          Text(method,
              style:
                  const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
        ]),
      );
      final callback =
          enabled ? () => _proceedToOrder(method, finalTotal) : null;
      final shape =
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(13));
      if (primary) {
        return ElevatedButton(
          onPressed: callback,
          style: ElevatedButton.styleFrom(
            backgroundColor: _cartBlue,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(48),
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 13),
            shape: shape,
          ),
          child: child,
        );
      }
      return OutlinedButton(
        onPressed: callback,
        style: OutlinedButton.styleFrom(
          foregroundColor: _cartBlue,
          minimumSize: const Size.fromHeight(48),
          side: const BorderSide(color: _cartBlue),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 13),
          shape: shape,
        ),
        child: child,
      );
    }

    return LayoutBuilder(builder: (_, constraints) {
      final cash = button(
          method: 'الدفع عند الاستلام',
          icon: Icons.delivery_dining,
          primary: true);
      final card = button(
          method: 'الدفع بالبطاقة',
          icon: Icons.credit_card_rounded,
          primary: false);
      if (constraints.maxWidth < 280) {
        return Column(children: [
          SizedBox(width: double.infinity, child: cash),
          const SizedBox(height: 8),
          SizedBox(width: double.infinity, child: card),
        ]);
      }
      return Row(children: [
        Expanded(child: cash),
        const SizedBox(width: 8),
        Expanded(child: card),
      ]);
    });
  }

  Widget _summaryLine(String label, String value, {Color color = _cartMuted}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [
        Expanded(
            child: Text(label,
                style: const TextStyle(
                    color: _cartMuted,
                    fontSize: 13,
                    fontWeight: FontWeight.w600))),
        const SizedBox(width: 8),
        Flexible(
            child: Text(value,
                textAlign: TextAlign.end,
                style: TextStyle(
                    color: color, fontSize: 14, fontWeight: FontWeight.w800))),
      ]),
    );
  }

  Widget _buildCheckoutSummary({
    required CurrencyProvider currency,
    required double total,
    required double discountRate,
    required double discountAmount,
    required double finalTotal,
    required bool enabled,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: _cartBorder)),
      ),
      child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (discountRate > 0) ...[
              _summaryLine('الإجمالي قبل الخصم', currency.formatPrice(total)),
              _summaryLine(
                  'الخصم (${(discountRate * 100).toStringAsFixed(0)}%)',
                  '− ${currency.formatPrice(discountAmount)}',
                  color: const Color(0xFF087F5B)),
              const SizedBox(height: 6),
              const Divider(height: 1, color: _cartBorder),
              const SizedBox(height: 6),
            ],
            Row(children: [
              const Expanded(
                  child: Text('إجمالي القطع',
                      style: TextStyle(
                          color: _cartInk,
                          fontWeight: FontWeight.w800,
                          fontSize: 15))),
              const SizedBox(width: 10),
              Flexible(
                  child: Text(currency.formatPrice(finalTotal),
                      textAlign: TextAlign.end,
                      style: const TextStyle(
                          color: _cartInk,
                          fontWeight: FontWeight.w900,
                          fontSize: 23))),
            ]),
            const SizedBox(height: 3),
            const Text('تُحسب تكلفة التوصيل بعد تحديد موقع الطلب',
                style: TextStyle(fontSize: 12, color: _cartMuted)),
            if (currency.currency == 'SYP' &&
                (!currency.hasRate || currency.usingCachedRate)) ...[
              const SizedBox(height: 4),
              Text(currency.rateSubtitle,
                  style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF92400E),
                      fontWeight: FontWeight.w600)),
            ],
            const SizedBox(height: 10),
            _buildCheckoutButtons(finalTotal, enabled: enabled),
          ]),
    );
  }

  Widget _emptyState(CartProvider cart) {
    final failed = cart.error != null || cart.errorMessage != null;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 90,
          height: 90,
          decoration:
              const BoxDecoration(color: _cartSurface, shape: BoxShape.circle),
          child: Icon(
              failed ? Icons.cloud_off_outlined : Icons.shopping_cart_outlined,
              color: _cartBlue,
              size: 44),
        ),
        const SizedBox(height: 18),
        Text(failed ? 'تعذّر تحميل السلة' : 'سلة مشترياتك فارغة',
            textAlign: TextAlign.center,
            style: const TextStyle(
                color: _cartInk, fontWeight: FontWeight.w900, fontSize: 20)),
        const SizedBox(height: 7),
        Text(
            failed
                ? 'تحقق من الاتصال بالإنترنت وحاول مرة أخرى'
                : 'تصفح القطع المتوفرة وأضف ما تحتاجه إلى السلة',
            textAlign: TextAlign.center,
            style: const TextStyle(color: _cartMuted, fontSize: 14)),
        const SizedBox(height: 18),
        ElevatedButton(
          onPressed: failed
              ? () => cart.fetchCartFromServer()
              : () => Navigator.pop(context),
          style: ElevatedButton.styleFrom(
            backgroundColor: _cartBlue,
            foregroundColor: Colors.white,
            elevation: 0,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
          ),
          child: Text(failed ? 'إعادة المحاولة' : 'متابعة التسوق'),
        ),
      ])),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartProvider>();
    final auth = context.watch<AuthProvider>();
    final currency = context.watch<CurrencyProvider>();

    final String role = auth.role ?? '';
    final double discountRate = role == 'mechanic' ? 0.15 : 0.0;
    final double total = cart.cartItems.fold<double>(
      0.0,
      (sum, CartItem item) => sum + (item.part.price * item.quantity),
    );
    final double discountAmount = total * discountRate;
    final double finalTotal = total - discountAmount;
    final itemCount =
        cart.cartItems.fold<int>(0, (sum, item) => sum + item.quantity);
    final hasItems = cart.cartItems.isNotEmpty;
    final summaryInList = MediaQuery.sizeOf(context).height < 520 ||
        MediaQuery.textScalerOf(context).scale(14) > 20;
    final checkout = _buildCheckoutSummary(
      currency: currency,
      total: total,
      discountRate: discountRate,
      discountAmount: discountAmount,
      finalTotal: finalTotal,
      enabled: !cart.isLoading && _updatingItemIds.isEmpty,
    );

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          title: const Text('سلة المشتريات',
              style: TextStyle(
                  color: _cartInk, fontWeight: FontWeight.w900, fontSize: 19)),
          centerTitle: true,
          backgroundColor: Colors.white,
          foregroundColor: _cartInk,
          elevation: 0,
          systemOverlayStyle: SystemUiOverlayStyle.dark,
          leading: IconButton(
            tooltip: 'رجوع',
            icon: const Icon(Icons.arrow_forward_rounded, color: _cartInk),
            onPressed: () => Navigator.pop(context),
          ),
        ),
        body: SafeArea(
          top: false,
          bottom: !hasItems || summaryInList,
          child: RefreshIndicator(
            color: _cartBlue,
            onRefresh: () => context.read<CartProvider>().fetchCartFromServer(),
            child: CustomScrollView(
              physics: const BouncingScrollPhysics(
                  parent: AlwaysScrollableScrollPhysics()),
              slivers: [
                if (cart.isLoading && !hasItems)
                  const SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                          child: CircularProgressIndicator(color: _cartBlue)))
                else if (!hasItems)
                  SliverFillRemaining(
                      hasScrollBody: false, child: _emptyState(cart))
                else ...[
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      child: Row(children: [
                        const Expanded(
                            child: Text('القطع في سلتك',
                                style: TextStyle(
                                    color: _cartInk,
                                    fontSize: 17,
                                    fontWeight: FontWeight.w900))),
                        Text('$itemCount قطعة',
                            style: const TextStyle(
                                color: _cartMuted,
                                fontSize: 13,
                                fontWeight: FontWeight.w600)),
                      ]),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) => _buildCartItemCard(
                          context: context,
                          item: cart.cartItems[index],
                          cartProvider: cart,
                          currency: currency,
                        ),
                        childCount: cart.cartItems.length,
                      ),
                    ),
                  ),
                  if (summaryInList) SliverToBoxAdapter(child: checkout),
                  const SliverToBoxAdapter(child: SizedBox(height: 12)),
                ],
              ],
            ),
          ),
        ),
        bottomNavigationBar: hasItems && !summaryInList
            ? SafeArea(top: false, child: checkout)
            : null,
      ),
    );
  }

  Future<void> _confirmDelete(
      BuildContext context, CartProvider cart, CartItem item) async {
    final id = item.id;
    if (id == null || _updatingItemIds.contains(id)) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('حذف القطعة'),
          content: const Text('هل أنت متأكد من حذف هذه القطعة من السلة؟'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFB91C1C),
                  foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('حذف'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || confirm != true || _updatingItemIds.contains(id)) return;
    setState(() => _updatingItemIds.add(id));
    try {
      await cart.deleteCartItem(id);
      if (!mounted) return;
      final removed = !cart.cartItems.any((element) => element.id == id);
      ScaffoldMessenger.of(this.context).showSnackBar(SnackBar(
        content: Text(removed
            ? 'تم حذف القطعة من السلة'
            : 'تعذّر حذف القطعة. حاول مرة أخرى.'),
      ));
    } finally {
      if (mounted) setState(() => _updatingItemIds.remove(id));
    }
  }

  void _confirmOrderWithLocation(
    BuildContext context,
    LatLng location,
    String method,
    double finalTotal,
  ) {
    final cart = context.read<CartProvider>();

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => OrderSummaryPage(
          items: cart.cartItems,
          total: finalTotal,
          location: location,
          paymentMethod: method,
        ),
      ),
    );
  }
}
