import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:parttec/screens/recommendation/request_recommendation_page.dart';
import 'package:provider/provider.dart';
import 'package:geocoding/geocoding.dart';
import 'package:parttec/models/part.dart';
import '../../theme/app_theme.dart';
import '../order/MyOrdersDashboard.dart';
import 'package:parttec/providers/currency_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../providers/home_provider.dart';
import '../cart/cart_page.dart';
import '../favorites/favorite_parts_page.dart';
import '../order/user_delivered_orders_page.dart';
import '../auth/auth_page.dart';
import 'package:carousel_slider/carousel_slider.dart';
import '../../utils/session_store.dart';
import '../../utils/auth_guard.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../providers/user_provider.dart';
import '../../screens/profile/profile_page.dart';
import '../../providers/cart_provider.dart';
import '../../providers/favorites_provider.dart';
import '../../providers/parts_provider.dart';
import '../part/part_details_page.dart';
import '../../pages/my_cars_section.dart';
import '../location/location_picker_sheet.dart';

part 'home_components.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  _HomePageState createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with TickerProviderStateMixin {
  int _selectedIndex = 2;
  String? _locationName;
  bool _loadingLocationName = false;
  late AnimationController _fabController;
  late Animation<double> _fabAnimation;
  // نستخدم نفس الكنترولر
  late final TextEditingController _serialController;
  final int _currentPart = 0;

  // حقول البحث الجديدة
  String _searchQuery = '';
  List<Part> _searchResults = [];

  final List<Map<String, dynamic>> _categories = const [
    {'label': 'محرك', 'icon': Icons.settings},
    {'label': 'هيكل', 'icon': Icons.car_repair},
    {'label': 'فرامل', 'icon': Icons.album_outlined},
    {'label': 'كهرباء', 'icon': Icons.bolt_outlined},
    {'label': 'إطارات', 'icon': Icons.tire_repair},
    {'label': 'نظام التعليق', 'icon': Icons.sync_alt},
  ];
  int _selectedCategoryIndex = 0;
  bool _isGuest = true;
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  LatLng? _pinnedLocation;

  Future<void> _logout() async {
    await SessionStore.clear();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const AuthPage()),
      (route) => false,
    );
  }

  Future<void> _resolveLocationName(double lat, double lng) async {
    if (!mounted) return;

    setState(() {
      _loadingLocationName = true;
    });

    try {
      final placemarks = await placemarkFromCoordinates(
        lat,
        lng,
      );

      String name = 'الموقع المحدد';

      if (placemarks.isNotEmpty) {
        final p = placemarks.first;

        final List<String> parts = [];

        if (p.administrativeArea != null &&
            p.administrativeArea!.trim().isNotEmpty) {
          parts.add(p.administrativeArea!.trim());
        }

        if (p.locality != null && p.locality!.trim().isNotEmpty) {
          parts.add(p.locality!.trim());
        }

        if (p.subLocality != null && p.subLocality!.trim().isNotEmpty) {
          parts.add(p.subLocality!.trim());
        }

        if (p.street != null && p.street!.trim().isNotEmpty) {
          parts.add(p.street!.trim());
        }

        if (p.thoroughfare != null && p.thoroughfare!.trim().isNotEmpty) {
          parts.add(p.thoroughfare!.trim());
        }

        if (p.subThoroughfare != null && p.subThoroughfare!.trim().isNotEmpty) {
          parts.add('رقم ${p.subThoroughfare!.trim()}');
        }

        final List<String> uniqueParts = [];
        for (final part in parts) {
          if (!uniqueParts.contains(part)) {
            uniqueParts.add(part);
          }
        }

        if (uniqueParts.isNotEmpty) {
          name = uniqueParts.join(' - ');
        }
      }

      if (!mounted) return;
      setState(() {
        _locationName = name;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _locationName = 'الموقع المحدد';
      });
    }

    if (!mounted) return;
    setState(() {
      _loadingLocationName = false;
    });
  }

  Future<void> _openWhatsApp() async {
    final Uri url = Uri.parse(
      'https://wa.me/message/YAOUPXTYYIZ4E1',
    );

    if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذّر فتح واتساب')),
      );
    }
  }

  Future<bool> _confirmLogout() async {
    final res = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تأكيد تسجيل الخروج'),
        content: const Text('هل تريد تسجيل الخروج وإنهاء الجلسة؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('خروج'),
          ),
        ],
      ),
    );
    return res ?? false;
  }

  Future<void> _loadPinnedLocation() async {
    final prefs = await SharedPreferences.getInstance();
    final lat = prefs.getDouble('user_lat');
    final lng = prefs.getDouble('user_lng');

    if (lat != null && lng != null) {
      setState(() {
        _pinnedLocation = LatLng(lat, lng);
      });

      await _resolveLocationName(lat, lng);
    }
  }

  Future<void> _savePinnedLocationLocal(LatLng p,
      {String? locationName}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('user_lat', p.latitude);
    await prefs.setDouble('user_lng', p.longitude);

    if (locationName != null && locationName.trim().isNotEmpty) {
      await prefs.setString('user_location_name', locationName.trim());
    }

    setState(() => _pinnedLocation = p);
  }

  Future<LatLng?> _pickLocationOnMap() async {
    final initial = _pinnedLocation ?? const LatLng(33.5138, 36.2765);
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
          child: Material(
            color: Colors.white,
            child: LocationPickerSheet(
              initialLocation: initial,
            ),
          ),
        ),
      ),
    );
  }

  void _showCircularProfilePreview(ImageProvider imageProvider) {
    showDialog(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(24),
        child: Stack(
          alignment: Alignment.topRight,
          children: [
            Center(
              child: InteractiveViewer(
                minScale: 0.8,
                maxScale: 4,
                child: Container(
                  width: 260,
                  height: 260,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    image: DecorationImage(
                      image: imageProvider,
                      fit: BoxFit.cover,
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Colors.black26,
                        blurRadius: 20,
                        offset: Offset(0, 10),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            IconButton(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(
                Icons.close,
                color: Colors.white,
                size: 28,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pinUserLocationToProfile() async {
    if (!await AuthGuard.requireLogin(context, action: 'حفظ موقعك في الحساب')) {
      return;
    }
    final picked = await _pickLocationOnMap();
    if (picked == null) return;
    await _resolveLocationName(picked.latitude, picked.longitude);
    await _savePinnedLocationLocal(
      picked,
      locationName: _locationName ?? 'الموقع المثبت',
    );
    if (!mounted) return;
    final userProv = Provider.of<UserProvider>(context, listen: false);
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('جاري حفظ موقعك في الحساب...')));
    final ok = await userProv.updateUserLocation(
      lat: picked.latitude,
      lng: picked.longitude,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم حفظ موقعك في الحساب بنجاح')));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(userProv.error ?? 'تعذّر حفظ الموقع')));
    }
  }

  @override
  void initState() {
    super.initState();

    _fabController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );

    _fabAnimation = Tween<double>(begin: 1.0, end: 1.08).animate(
      CurvedAnimation(
        parent: _fabController,
        curve: Curves.easeInOut,
      ),
    );

    _fabController.repeat(reverse: true);

    _serialController = TextEditingController();
    _loadPinnedLocation();
    SessionStore.userId().then((userId) {
      if (mounted) setState(() => _isGuest = userId == null || userId.isEmpty);
    });

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _refresh();
      if (!_isGuest) {
        await Provider.of<HomeProvider>(context, listen: false)
            .fetchRecommendations();

        final userProv = context.read<UserProvider>();
        await userProv.fetchMyProfile();
        await userProv.fetchProfileImage();
      }
    });
  }

  @override
  void dispose() {
    _serialController.dispose();
    _fabController.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final provider = Provider.of<HomeProvider>(context, listen: false);
    final userId = await SessionStore.userId();
    if (userId != null && userId.isNotEmpty) {
      await provider.fetchUserCars();
    }
    await provider.fetchAvailableParts();
  }

  // مقارنة البحث: بالاسم والرقم التسلسلي
  bool _matchesPart(Part part, String q) {
    final qq = q.trim().toLowerCase();
    if (qq.isEmpty) return false;

    final name = (part.name ?? '').trim().toLowerCase();
    final sn = (part.serialNumber ?? '').trim().toLowerCase();

    final byName = name.contains(qq);
    final bySerial = sn == qq || sn.contains(qq);

    return byName || bySerial;
  }

  void _performSearch() {
    final provider = Provider.of<HomeProvider>(context, listen: false);
    final query = _serialController.text;
    setState(() {
      _searchQuery = query;
      _searchResults = query.trim().isEmpty
          ? []
          : provider.availableParts
              .where((p) => _matchesPart(p, query))
              .toList();
    });
  }

  void _clearSearch() {
    _serialController.clear();
    setState(() {
      _searchQuery = '';
      _searchResults = [];
    });
  }

  List<Part> _filterByCategory(List<Part> parts) {
    final selectedLabel =
        _categories[_selectedCategoryIndex]['label'] as String;
    return parts
        .where((p) => (p.category ?? '').trim() == selectedLabel)
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<HomeProvider>(context);
    return Scaffold(
      key: _scaffoldKey,
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: Stack(
          children: [
            const Positioned.fill(child: ColoredBox(color: Colors.white)),
            (provider.isLoadingAvailable && provider.availableParts.isEmpty)
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _refresh,
                    displacement: 140,
                    strokeWidth: 2.8,
                    child: CustomScrollView(
                      physics: const BouncingScrollPhysics(
                          parent: AlwaysScrollableScrollPhysics()),
                      slivers: [
                        SliverAppBar(
                          pinned: true,
                          stretch: true,
                          elevation: 0,
                          scrolledUnderElevation: 0,
                          backgroundColor: Colors.white,
                          systemOverlayStyle: SystemUiOverlayStyle.dark,
                          surfaceTintColor: Colors.transparent,
                          title: Image.asset('assets/images/logo.png',
                              height: 44,
                              fit: BoxFit.contain,
                              errorBuilder: (_, __, ___) => const Text(
                                  'PartTec',
                                  style: TextStyle(
                                      color: _ink,
                                      fontWeight: FontWeight.w900))),
                          centerTitle: false,
                          leading: Builder(
                            builder: (context) => IconButton(
                              icon: const Icon(Icons.menu_rounded, color: _ink),
                              onPressed: () =>
                                  _scaffoldKey.currentState?.openEndDrawer(),
                            ),
                          ),
                          actions: [
                            IconButton(
                              tooltip: 'السلة',
                              icon: const Icon(Icons.shopping_cart_outlined,
                                  color: _ink, size: 28),
                              onPressed: () async {
                                if (!await AuthGuard.requireLogin(context,
                                    action: 'عرض سلة المشتريات')) {
                                  return;
                                }
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (_) => const CartPage()),
                                ).then((_) => _refresh());
                              },
                            ),
                          ],
                        ),
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Material(
                              color: _ice,
                              borderRadius: BorderRadius.circular(12),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: _pinUserLocationToProfile,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 9),
                                  child: Row(children: [
                                    const Icon(Icons.location_on_outlined,
                                        size: 21, color: _ink),
                                    const SizedBox(width: 6),
                                    Expanded(
                                        child: Text(
                                            _loadingLocationName
                                                ? 'جارٍ تحديد الموقع…'
                                                : _locationName ??
                                                    'حدّد موقع التوصيل',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                                color: _ink,
                                                fontWeight: FontWeight.w600))),
                                    const Icon(
                                        Icons.keyboard_arrow_down_rounded,
                                        color: _ink),
                                  ]),
                                ),
                              ),
                            ),
                          ),
                        ),
                        SliverPersistentHeader(
                          pinned: true,
                          delegate: _SearchBarHeader(
                            minExtent: 74,
                            maxExtent: 74,
                            child: _HomeSearch(
                              controller: _serialController,
                              search: _performSearch,
                              clear: _clearSearch,
                              filter: _openCategories,
                            ),
                          ),
                        ),
                        SliverToBoxAdapter(
                          child: _GarageBanner(
                            cars: provider.userCars,
                            manage: _manageCars,
                            isPrivate: provider.isPrivate,
                            onChanged: (val) async {
                              if (val == provider.isPrivate) return;
                              if (val &&
                                  !await AuthGuard.requireLogin(context,
                                      action:
                                          'عرض القطع المتوافقة مع سياراتك')) {
                                return;
                              }
                              provider.toggleIsPrivate();
                            },
                          ),
                        ),
                        SliverToBoxAdapter(
                          child: _Categories(
                            items: _categories,
                            index: _selectedCategoryIndex,
                            select: (i) =>
                                setState(() => _selectedCategoryIndex = i),
                          ),
                        ),
                        if (_searchQuery.isNotEmpty) ...[
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 10),
                              child: _SectionTitle(
                                title: 'نتائج البحث',
                                trailing: Text(
                                  '${_searchResults.length} نتيجة',
                                  style: TextStyle(
                                      color: Colors.grey[600],
                                      fontWeight: FontWeight.w600),
                                ),
                              ),
                            ),
                          ),
                          SliverToBoxAdapter(
                            child: SizedBox(
                              height: 260,
                              child: _searchResults.isEmpty
                                  ? const Center(
                                      child: Text('لا توجد نتائج مطابقة'))
                                  : ListView.builder(
                                      scrollDirection: Axis.horizontal,
                                      reverse: false,
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 16),
                                      itemCount: _searchResults.length,
                                      itemBuilder: (_, i) {
                                        return SizedBox(
                                            width: 180,
                                            child: _HomePartCard(
                                                part: _searchResults[i]));
                                      },
                                    ),
                            ),
                          ),
                        ] else ...[
                          const SliverToBoxAdapter(
                            child: Padding(
                              padding: EdgeInsets.fromLTRB(16, 12, 16, 8),
                              child: _SectionTitle(title: 'قطع متوفرة'),
                            ),
                          ),
                          SliverToBoxAdapter(
                            child: Builder(
                              builder: (context) {
                                final parts =
                                    _filterByCategory(provider.availableParts);

                                if (parts.isEmpty) {
                                  return Container(
                                    height: 180,
                                    alignment: Alignment.center,
                                    child: Text(
                                      "لا يوجد قطع",
                                      style: TextStyle(
                                        fontSize: 16,
                                        color: Colors.grey[600],
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  );
                                }
                                return SizedBox(
                                    height: 260,
                                    child: CarouselSlider.builder(
                                        itemCount: parts.length,
                                        itemBuilder: (context, i, realIndex) {
                                          return Center(
                                            child: SizedBox(
                                              width: 180,
                                              child:
                                                  _HomePartCard(part: parts[i]),
                                            ),
                                          );
                                        },
                                        options: CarouselOptions(
                                          height: 260,
                                          autoPlay: true,
                                          autoPlayInterval:
                                              const Duration(seconds: 3),
                                          autoPlayAnimationDuration:
                                              const Duration(milliseconds: 800),
                                          autoPlayCurve: Curves.easeInOut,
                                          enlargeCenterPage: true,
                                          viewportFraction: 0.5,
                                        )));
                              },
                            ),
                          ),
                        ],
                        const SliverToBoxAdapter(child: SizedBox(height: 64)),
                      ],
                    ),
                  ),
          ],
        ),
      ),
      endDrawer: _buildHomeDrawer(context),
      floatingActionButton: ScaleTransition(
        scale: _fabAnimation,
        child: Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              colors: [
                Color(0xFF1E88E5),
                Color(0xFF1565C0),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.blue.withOpacity(0.45),
                blurRadius: 16,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: FloatingActionButton(
            heroTag: "request_part",
            tooltip: "طلب قطعة",
            elevation: 0,
            backgroundColor: Colors.transparent,
            onPressed: () async {
              if (!await AuthGuard.requireLogin(context,
                  action: 'إرسال طلب قطعة')) {
                return;
              }
              if (!mounted) return;
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const RequestRecommendationPage(),
                ),
              ).then((_) => _refresh());
            },
            child: const Icon(
              Icons.add,
              size: 30,
              color: Colors.white,
            ),
          ),
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      bottomNavigationBar: _buildBottomAppBar(),
    );
  }

  Future<void> _manageCars() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      showDragHandle: true,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
              12, 0, 12, 24 + MediaQuery.viewInsetsOf(ctx).bottom),
          child: const MyCarsSection(),
        ),
      ),
    );
  }

  Future<void> _openCategories() async {
    final selected = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
            child: ListView(shrinkWrap: true, children: [
          for (var i = 0; i < _categories.length; i++)
            ListTile(
              selected: _selectedCategoryIndex == i,
              leading: Icon(_categories[i]['icon'] as IconData),
              title: Text(_categories[i]['label'] as String),
              trailing:
                  i == _selectedCategoryIndex ? const Icon(Icons.check) : null,
              onTap: () => Navigator.pop(ctx, i),
            ),
        ])),
      ),
    );
    if (!mounted || selected == null) return;
    _clearSearch();
    setState(() => _selectedCategoryIndex = selected);
  }

  Widget _buildHomeDrawer(BuildContext context) {
    final width =
        (MediaQuery.sizeOf(context).width * 0.88).clamp(0.0, 360.0).toDouble();
    return Drawer(
      width: width,
      backgroundColor: Colors.white,
      elevation: 3,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(left: Radius.circular(24)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 16, 5),
                child: Row(children: [
                  Image.asset(
                    'assets/images/logo.png',
                    height: 40,
                    width: 116,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => const Text('PartTec',
                        style: TextStyle(
                            color: _ink,
                            fontSize: 22,
                            fontWeight: FontWeight.w900)),
                  ),
                  const Spacer(),
                  Material(
                    color: _ice,
                    borderRadius: BorderRadius.circular(12),
                    child: IconButton(
                      tooltip: 'إغلاق القائمة',
                      icon: const Icon(Icons.close_rounded, color: _ink),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ),
                ]),
              ),
              Expanded(
                child: ListView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 20),
                  children: [
                    _buildDrawerProfile(context),
                    const SizedBox(height: 18),
                    const _DrawerSectionLabel('الحساب'),
                    _drawerGroup([
                      _drawerTile(
                        icon: Icons.person_outline_rounded,
                        title: 'الملف الشخصي',
                        subtitle: 'عرض وتعديل بيانات حسابك',
                        onTap: () async {
                          Navigator.pop(context);
                          if (!await AuthGuard.requireLogin(context,
                              action: 'عرض الملف الشخصي')) return;
                          if (!context.mounted) return;
                          await context.read<UserProvider>().fetchMyProfile();
                          if (!context.mounted) return;
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const ProfilePage()),
                          );
                        },
                      ),
                      _drawerTile(
                        icon: Icons.location_on_outlined,
                        title: 'تثبيت موقعي في الحساب',
                        subtitle: _pinnedLocation == null
                            ? 'اضغط لتحديد الموقع'
                            : _loadingLocationName
                                ? 'جاري تحديد المنطقة...'
                                : (_locationName ?? 'غير معروف'),
                        onTap: () async {
                          Navigator.of(context).pop();
                          await _pinUserLocationToProfile();
                        },
                      ),
                    ]),
                    const SizedBox(height: 18),
                    const _DrawerSectionLabel('التفضيلات'),
                    _drawerGroup([
                      Consumer<CurrencyProvider>(
                        builder: (context, currencyProv, _) {
                          return _drawerTile(
                            icon: Icons.currency_exchange_rounded,
                            title: 'العملة',
                            subtitle: currencyProv.rateSubtitle,
                            trailing: Container(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 8),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: _border),
                              ),
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  value: currencyProv.currency == 'SYP'
                                      ? 'SYP'
                                      : 'USD',
                                  isDense: true,
                                  icon: const Icon(
                                      Icons.keyboard_arrow_down_rounded,
                                      color: _blue),
                                  dropdownColor: Colors.white,
                                  style: const TextStyle(
                                      color: _ink,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700),
                                  items: const [
                                    DropdownMenuItem(
                                        value: 'USD', child: Text('USD')),
                                    DropdownMenuItem(
                                        value: 'SYP', child: Text('SYP')),
                                  ],
                                  onChanged: (value) {
                                    if (value != null) {
                                      context
                                          .read<CurrencyProvider>()
                                          .changeCurrency(value);
                                    }
                                  },
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ]),
                    const SizedBox(height: 18),
                    const _DrawerSectionLabel('المساعدة'),
                    _drawerGroup([
                      _drawerTile(
                        icon: Icons.support_agent_rounded,
                        title: 'الاتصال بالدعم',
                        subtitle: 'تواصل معنا عبر واتساب',
                        color: const Color(0xFF087F5B),
                        onTap: () {
                          Navigator.pop(context);
                          _openWhatsApp();
                        },
                      ),
                    ]),
                    if (!_isGuest) ...[
                      const SizedBox(height: 18),
                      const _DrawerSectionLabel('إدارة الحساب'),
                      _drawerGroup([
                        _drawerTile(
                          icon: Icons.logout_rounded,
                          title: 'تسجيل الخروج',
                          onTap: () async {
                            final ok = await _confirmLogout();
                            if (ok && mounted) {
                              Navigator.of(context).pop();
                              await _logout();
                            }
                          },
                        ),
                        _drawerTile(
                          icon: Icons.delete_outline_rounded,
                          title: 'حذف الحساب',
                          color: const Color(0xFFB91C1C),
                          onTap: () => _deleteAccountFromDrawer(context),
                        ),
                      ]),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDrawerProfile(BuildContext context) {
    return Consumer<UserProvider>(
      builder: (_, userProvider, __) {
        final userName = userProvider.profile?.name?.trim();
        final imageUrl = userProvider.profile?.imageUrl;
        final ImageProvider? avatarProvider =
            !_isGuest && imageUrl != null && imageUrl.trim().isNotEmpty
                ? NetworkImage(imageUrl)
                : null;
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF16457F), Color(0xFF071D40)],
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
            ),
            borderRadius: BorderRadius.circular(18),
          ),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              GestureDetector(
                onTap: avatarProvider == null
                    ? null
                    : () => _showCircularProfilePreview(avatarProvider),
                child: CircleAvatar(
                  radius: 28,
                  backgroundColor: Colors.white,
                  foregroundImage: avatarProvider,
                  onForegroundImageError:
                      avatarProvider != null ? (_, __) {} : null,
                  child: const Icon(Icons.person_outline_rounded,
                      color: _blue, size: 31),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(
                      _isGuest ? 'أهلاً بك في PartTec' : 'مرحباً بك',
                      style: const TextStyle(
                          color: Color(0xFFB9D7FF),
                          fontSize: 12,
                          fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _isGuest
                          ? 'تصفح كزائر'
                          : (userName?.isNotEmpty == true
                              ? userName!
                              : 'مستخدم PartTec'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          height: 1.25,
                          fontWeight: FontWeight.w800),
                    ),
                  ])),
            ]),
            if (_isGuest) ...[
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const AuthPage()));
                  },
                  icon: const Icon(Icons.login_rounded, size: 20),
                  label: const Text('تسجيل الدخول أو إنشاء حساب',
                      textAlign: TextAlign.center),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: _ink,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 13),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11)),
                  ),
                ),
              ),
            ],
          ]),
        );
      },
    );
  }

  Widget _drawerGroup(List<Widget> children) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: const Color(0xFFF0F3F8),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0)
            const Divider(
                height: 1, indent: 12, endIndent: 12, color: Color(0xFFDCE4EF)),
          children[i],
        ],
      ]),
    );
  }

  Widget _drawerTile({
    required IconData icon,
    required String title,
    String? subtitle,
    Color color = _blue,
    Widget? trailing,
    VoidCallback? onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          child: Row(children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: color.withOpacity(0.11),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 22, color: color),
            ),
            const SizedBox(width: 10),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(title,
                      style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                          color:
                              color == const Color(0xFFB91C1C) ? color : _ink)),
                  if (subtitle != null) ...[
                    const SizedBox(height: 3),
                    Text(subtitle,
                        style: const TextStyle(
                            color: Color(0xFF526078),
                            fontSize: 12,
                            height: 1.35)),
                  ],
                ])),
            const SizedBox(width: 5),
            trailing ??
                const Icon(Icons.chevron_left_rounded,
                    size: 20, color: Color(0xFF64748B)),
          ]),
        ),
      ),
    );
  }

  Future<void> _deleteAccountFromDrawer(BuildContext context) async {
    if (!await AuthGuard.requireLogin(context, action: 'حذف الحساب')) return;
    if (!context.mounted) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('تأكيد حذف الحساب'),
          content: const Text('هل أنت متأكد من حذف الحساب؟'),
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
    if (confirm != true || !context.mounted) return;
    final uid = await SessionStore.userId();
    if (!context.mounted) return;
    if (uid == null || uid.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('لم يتم العثور على معرف المستخدم')));
      return;
    }
    final success = await context.read<UserProvider>().deleteUser(uid);
    if (success) {
      await SessionStore.clear();
      if (!context.mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const AuthPage()),
        (route) => false,
      );
    } else if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('تعذّر حذف الحساب. يرجى المحاولة مرة أخرى.')));
    }
  }

  Widget _buildBottomAppBar() {
    return BottomAppBar(
      elevation: 10,
      color: Colors.white,
      shape: const CircularNotchedRectangle(),
      notchMargin: 8,
      child: SizedBox(
        height: 64,
        child: Row(
          children: [
            Expanded(
              child: _NavAction(
                label: 'الإشعارات',
                icon: Icons.notifications_none_rounded,
                active: _selectedIndex == 0,
                onPressed: () => setState(() => _selectedIndex = 0),
              ),
            ),
            Expanded(
              child: _NavAction(
                label: 'طلباتي',
                icon: Icons.receipt_long_outlined,
                active: _selectedIndex == 1,
                onPressed: () async {
                  if (!await AuthGuard.requireLogin(context,
                      action: 'عرض طلباتك')) {
                    return;
                  }
                  showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: Colors.transparent,
                    builder: (_) => DraggableScrollableSheet(
                      expand: false,
                      initialChildSize: 0.88,
                      maxChildSize: 0.95,
                      minChildSize: 0.6,
                      builder: (ctx, controller) => const ClipRRect(
                        borderRadius:
                            BorderRadius.vertical(top: Radius.circular(24)),
                        child: Material(
                          color: Colors.white,
                          child: MyOrdersDashboard(),
                        ),
                      ),
                    ),
                  ).whenComplete(() => _refresh());
                },
              ),
            ),
            const SizedBox(width: 48),
            Expanded(
              child: _NavAction(
                label: 'المفضلة',
                icon: Icons.favorite_border_rounded,
                active: _selectedIndex == 3,
                onPressed: () async {
                  if (!await AuthGuard.requireLogin(context,
                      action: 'عرض القطع المفضلة')) {
                    return;
                  }
                  Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const FavoritePartsPage()))
                      .then((_) => _refresh());
                  setState(() => _selectedIndex = 3);
                },
              ),
            ),
            Expanded(
              child: _NavAction(
                label: 'السجل',
                icon: Icons.history_rounded,
                active: _selectedIndex == 2,
                onPressed: () async {
                  if (!await AuthGuard.requireLogin(context,
                      action: 'عرض سجل الطلبات')) {
                    return;
                  }
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const UserDeliveredOrdersPage()),
                  ).then((_) => _refresh());
                  setState(() => _selectedIndex = 2);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchBarHeader extends SliverPersistentHeaderDelegate {
  final double _minExtent;
  final double _maxExtent;
  final Widget child;
  _SearchBarHeader({
    required double minExtent,
    required double maxExtent,
    required this.child,
  })  : _minExtent = minExtent,
        _maxExtent = maxExtent;
  @override
  double get minExtent => _minExtent;
  @override
  double get maxExtent => _maxExtent;
  @override
  Widget build(
      BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(
      height: maxExtent,
      color: Colors.white,
      alignment: Alignment.center,
      child: child,
    );
  }

  @override
  bool shouldRebuild(covariant _SearchBarHeader oldDelegate) {
    return oldDelegate._minExtent != _minExtent ||
        oldDelegate._maxExtent != _maxExtent ||
        oldDelegate.child != child;
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  final Widget? trailing;
  const _SectionTitle({required this.title, this.trailing});
  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        const Spacer(),
        if (trailing != null) trailing!,
      ],
    );
  }
}

class _DrawerSectionLabel extends StatelessWidget {
  final String text;
  const _DrawerSectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: Text(text,
          style: const TextStyle(
              color: Color(0xFF526078),
              fontSize: 12,
              fontWeight: FontWeight.w800)),
    );
  }
}
