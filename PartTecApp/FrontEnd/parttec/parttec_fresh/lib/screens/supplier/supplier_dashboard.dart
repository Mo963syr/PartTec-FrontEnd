import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:parttec/screens/part/PartsSectionPage.dart';
import '../auth/auth_page.dart';
import '../cart/cart_page.dart';
import '../order/MyOrdersDashboard.dart';
import '../order/recommendation_orders_page.dart';
import '../order/GroupedOrdersPage.dart';
import '../part/added_parts_page.dart';
import 'DeliveredOrdersPage.dart';
import 'sellers.dart';
import '../../providers/user_provider.dart';
import '../../utils/session_store.dart';

const _ink = Color(0xFF0A1933);
const _blue = Color(0xFF1462EB);
const _surface = Color(0xFFE2E8F0);
const _border = Color(0xFFCBD5E1);
const _muted = Color(0xFF46536B);
const _background = Color(0xFFF8FAFC);
const _teal = Color(0xFF0F766E);

class SupplierDashboard extends StatefulWidget {
  const SupplierDashboard({super.key});

  @override
  State<SupplierDashboard> createState() => _SupplierDashboardState();
}

class _SupplierDashboardState extends State<SupplierDashboard> {
  LatLng? _pinnedLocation;

  Future<void> _loadPinnedLocation() async {
    final prefs = await SharedPreferences.getInstance();
    final lat = prefs.getDouble('user_lat');
    final lng = prefs.getDouble('user_lng');
    if (mounted && lat != null && lng != null) {
      setState(() => _pinnedLocation = LatLng(lat, lng));
    }
  }

  Future<void> _savePinnedLocationLocal(LatLng p) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('user_lat', p.latitude);
    await prefs.setDouble('user_lng', p.longitude);
    if (mounted) setState(() => _pinnedLocation = p);
  }

  Future<LatLng?> _pickLocationOnMap() async {
    return await showModalBottomSheet<LatLng>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.9,
        maxChildSize: 0.96,
        minChildSize: 0.6,
        builder: (ctx, controller) => ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: const Material(
              color: Colors.white, child: _LocationPickerSheet()),
        ),
      ),
    );
  }

  Future<void> _pinUserLocationToProfile() async {
    final picked = await _pickLocationOnMap();
    if (picked == null) return;

    await _savePinnedLocationLocal(picked);

    if (!mounted) return;
    final userProv = Provider.of<UserProvider>(context, listen: false);

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('جاري حفظ موقعك في الحساب...')),
    );

    final ok = await userProv.updateUserLocation(
      lat: picked.latitude,
      lng: picked.longitude,
    );

    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();

    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حفظ موقعك في الحساب بنجاح')),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(userProv.error ?? 'تعذّر حفظ الموقع')),
      );
    }
  }

  @override
  void initState() {
    super.initState();
    _loadPinnedLocation();
  }

  void _open(Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _background,
        drawer: _buildDrawer(),
        appBar: AppBar(
          title: const Text('لوحة التاجر',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 20,
              )),
          centerTitle: true,
          backgroundColor: Colors.white,
          foregroundColor: _ink,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          systemOverlayStyle: SystemUiOverlayStyle.dark,
        ),
        body: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                children: [
                  _sectionTitle('المبيعات'),
                  _salesCard(),
                  const SizedBox(height: 10),
                  _actionCard(
                    icon: Icons.request_quote_outlined,
                    title: 'طلبات التوصية',
                    description: 'استعرض الطلبات وقدّم عروضك',
                    color: _teal,
                    onTap: () => _open(
                        const RecommendationOrdersPage(roleOverride: 'user')),
                    horizontal: true,
                  ),
                  const SizedBox(height: 22),
                  _sectionTitle('إدارة القطع'),
                  _pair(
                    _actionCard(
                      icon: Icons.add_box_outlined,
                      title: 'إضافة قطع',
                      description: 'إضافة قطعة أو رفع Excel',
                      color: _blue,
                      onTap: () => _open(const PartsSectionPage()),
                    ),
                    _actionCard(
                      icon: Icons.inventory_2_outlined,
                      title: 'القطع المضافة',
                      description: 'عرض وإدارة قطعك',
                      color: _blue,
                      onTap: () => _open(const AddedPartsPage()),
                    ),
                  ),
                  const SizedBox(height: 22),
                  _sectionTitle('المشتريات'),
                  _pair(
                    _actionCard(
                      icon: Icons.shopping_bag_outlined,
                      title: 'طلباتي',
                      description: 'طلباتك وعروض الأسعار',
                      color: _blue,
                      onTap: () => _open(const MyOrdersDashboard()),
                    ),
                    _actionCard(
                      icon: Icons.shopping_cart_outlined,
                      title: 'سلة المشتريات',
                      description: 'مراجعة القطع قبل الطلب',
                      color: _blue,
                      onTap: () => _open(const CartPage()),
                    ),
                  ),
                  const SizedBox(height: 22),
                  _sectionTitle('التجار والسجل'),
                  _pair(
                    _actionCard(
                      icon: Icons.storefront_outlined,
                      title: 'التعامل مع التجار',
                      description: 'طلبات وعروض بين التجار',
                      color: _teal,
                      onTap: () => _open(const TradersDashboard()),
                    ),
                    _actionCard(
                      icon: Icons.bar_chart_rounded,
                      title: 'سجل المعاملات',
                      description: 'المبيعات والمشتريات',
                      color: _teal,
                      onTap: () => _open(DeliveredOrdersPage()),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _sectionTitle(String title) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(title,
            style: const TextStyle(
              color: _ink,
              fontWeight: FontWeight.w800,
              fontSize: 18,
            )),
      );

  Widget _salesCard() => Material(
        color: _ink,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _open(GroupedOrdersPage()),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(.12),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Icon(Icons.receipt_long_outlined,
                      color: Colors.white, size: 29),
                ),
                const SizedBox(width: 14),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('طلبات الزبائن',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 19,
                          )),
                      SizedBox(height: 5),
                      Text('متابعة الطلبات الواردة وحالات التوصيل',
                          style: TextStyle(
                            color: Color(0xFFCBD5E1),
                            fontSize: 12.5,
                            height: 1.5,
                          )),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(Icons.arrow_back_ios_new_rounded,
                    size: 17, color: Color(0xFF93C5FD)),
              ],
            ),
          ),
        ),
      );

  Widget _pair(Widget first, Widget second) => LayoutBuilder(
        builder: (context, constraints) {
          final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
          if (constraints.maxWidth < 300 || scale > 1.35) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [first, const SizedBox(height: 10), second],
            );
          }
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: first),
                const SizedBox(width: 10),
                Expanded(child: second),
              ],
            ),
          );
        },
      );

  Widget _actionCard({
    required IconData icon,
    required String title,
    required String description,
    required Color color,
    required VoidCallback onTap,
    bool horizontal = false,
  }) {
    final iconBox = Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, color: color, size: 23),
    );
    final label = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
            style: const TextStyle(
              color: _ink,
              fontSize: 15,
              fontWeight: FontWeight.w800,
            )),
        const SizedBox(height: 5),
        Text(description,
            style: const TextStyle(
              color: _muted,
              fontSize: 12,
              height: 1.45,
            )),
      ],
    );
    const arrow =
        Icon(Icons.arrow_back_ios_new_rounded, color: _muted, size: 14);
    return Material(
      color: _surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: _border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: horizontal
              ? Row(
                  children: [
                    iconBox,
                    const SizedBox(width: 12),
                    Expanded(child: label),
                    const SizedBox(width: 6),
                    arrow,
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [iconBox, arrow],
                    ),
                    const SizedBox(height: 12),
                    label,
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildDrawer() {
    final location = _pinnedLocation;
    return Drawer(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: _ink,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Row(
                  children: [
                    CircleAvatar(
                      radius: 25,
                      backgroundColor: Color(0xFF243A59),
                      child: Icon(Icons.storefront_outlined,
                          color: Colors.white, size: 27),
                    ),
                    SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('PartTec',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 20,
                              )),
                          SizedBox(height: 3),
                          Text('حساب التاجر',
                              style: TextStyle(
                                color: Color(0xFFCBD5E1),
                                fontSize: 13,
                              )),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
                children: [
                  _sectionTitle('الحساب'),
                  Material(
                    color: _surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: const BorderSide(color: _border),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      leading:
                          const Icon(Icons.location_on_outlined, color: _blue),
                      title: const Text('تثبيت موقعي في الحساب',
                          style: TextStyle(
                              color: _ink,
                              fontWeight: FontWeight.w700,
                              fontSize: 14)),
                      subtitle: Text(
                        location == null
                            ? 'الموقع المحلي غير محدد'
                            : '${location.latitude.toStringAsFixed(5)}, ${location.longitude.toStringAsFixed(5)}',
                        textDirection: location == null
                            ? TextDirection.rtl
                            : TextDirection.ltr,
                        textAlign: TextAlign.start,
                        style: const TextStyle(color: _muted, fontSize: 12),
                      ),
                      trailing: const Icon(Icons.arrow_back_ios_new_rounded,
                          color: _muted, size: 14),
                      onTap: () async {
                        Navigator.of(context).pop();
                        await _pinUserLocationToProfile();
                      },
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    foregroundColor: const Color(0xFFB91C1C),
                    side: const BorderSide(color: Color(0xFFFECACA)),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(Icons.logout_rounded, size: 20),
                  label: const Text('تسجيل الخروج'),
                  onPressed: () async {
                    await SessionStore.clear();
                    if (context.mounted) {
                      Navigator.pushAndRemoveUntil(
                        context,
                        MaterialPageRoute(builder: (_) => const AuthPage()),
                        (route) => false,
                      );
                    }
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// ودجت اختيار الموقع (نفس اللي بالـ HomePage)
class _LocationPickerSheet extends StatefulWidget {
  const _LocationPickerSheet();
  @override
  State<_LocationPickerSheet> createState() => _LocationPickerSheetState();
}

class _LocationPickerSheetState extends State<_LocationPickerSheet> {
  final MapController _map = MapController();
  LatLng _center = const LatLng(33.5138, 36.2765);
  LatLng? _picked;

  @override
  void initState() {
    super.initState();
    _picked = _center;
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            alignment: AlignmentDirectional.centerStart,
            decoration: const BoxDecoration(
              color: _surface,
              border: Border(bottom: BorderSide(color: _border)),
            ),
            child: const Text(
              'اضغط على الخريطة لتثبيت الدبوس، ثم اضغط حفظ',
              style: TextStyle(fontWeight: FontWeight.w700, color: _ink),
            ),
          ),
          Expanded(
            child: FlutterMap(
              mapController: _map,
              options: MapOptions(
                initialCenter: _center,
                initialZoom: 14,
                onTap: (tapPos, latlng) => setState(() => _picked = latlng),
              ),
              children: [
                TileLayer(
                  urlTemplate:
                      'https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png',
                  subdomains: const ['a', 'b', 'c'],
                  userAgentPackageName: 'com.example.parttec',
                ),
                if (_picked != null)
                  MarkerLayer(markers: [
                    Marker(
                      point: _picked!,
                      width: 42,
                      height: 42,
                      child: const Icon(Icons.location_pin,
                          size: 42, color: Colors.red),
                    ),
                  ]),
              ],
            ),
          ),
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _picked == null
                        ? 'لم يتم اختيار موقع'
                        : 'Lat: ${_picked!.latitude.toStringAsFixed(6)} • Lng: ${_picked!.longitude.toStringAsFixed(6)}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop<LatLng>(null),
                  child: const Text('إلغاء'),
                ),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  onPressed: _picked == null
                      ? null
                      : () => Navigator.of(context).pop<LatLng>(_picked),
                  icon: const Icon(Icons.save),
                  label: const Text('حفظ'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _blue,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
