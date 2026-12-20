part of 'home_page.dart';

const _ink = Color(0xFF0A1933);
const _blue = Color(0xFF1462EB);
const _ice = Color(0xFFEEF3FA);
const _border = Color(0xFFDDE5F1);

class _HomeSearch extends StatelessWidget {
  final TextEditingController controller;
  final VoidCallback search, clear, filter;
  const _HomeSearch({required this.controller, required this.search,
    required this.clear, required this.filter});

  @override
  Widget build(BuildContext context) {
    final edge = OutlineInputBorder(borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(color: _border));
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(children: [
        Expanded(child: TextField(
          controller: controller,
          textInputAction: TextInputAction.search,
          onChanged: (_) => search(),
          onSubmitted: (_) => search(),
          style: const TextStyle(fontSize: 14, color: _ink),
          decoration: InputDecoration(
            filled: true, fillColor: const Color(0xFFF8FAFD),
            contentPadding: const EdgeInsets.symmetric(vertical: 12),
            enabledBorder: edge, border: edge,
            focusedBorder: edge.copyWith(borderSide: const BorderSide(color: _blue)),
            hintText: 'ابحث بالاسم أو الرقم التسلسلي',
            hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF56637A)),
            prefixIcon: IconButton(tooltip: 'بحث', onPressed: search,
                icon: const Icon(Icons.search_rounded, color: _ink)),
            suffixIcon: controller.text.isEmpty ? null : IconButton(
                tooltip: 'مسح', onPressed: clear, icon: const Icon(Icons.close)),
          ),
        )),
        const SizedBox(width: 10),
        Material(color: _blue, borderRadius: BorderRadius.circular(13),
          child: IconButton(tooltip: 'اختيار الفئة', onPressed: filter,
              icon: const Icon(Icons.tune_rounded, color: Colors.white))),
      ]),
    );
  }
}

class _GarageBanner extends StatelessWidget {
  final List<dynamic> cars;
  final VoidCallback manage;
  final bool isPrivate;
  final ValueChanged<bool> onChanged;
  const _GarageBanner({required this.cars, required this.manage,
    required this.isPrivate, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final car = cars.isEmpty ? const <String, dynamic>{}
        : Map<String, dynamic>.from(cars.first as Map);
    final name = [car['manufacturer'], car['model'], car['year']]
        .where((v) => v != null && v.toString().trim().isNotEmpty).join(' ');
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFF16457F), Color(0xFF071D40)]),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(children: [
        Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(cars.length > 1 ? 'سياراتي (${cars.length})' : 'سيارتي',
                style: const TextStyle(color: Color(0xFFB9D7FF), fontWeight: FontWeight.w600)),
            const SizedBox(height: 3),
            Text(name.isEmpty ? 'أضف بيانات سيارتك' : name,
                maxLines: 2, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 17, height: 1.25,
                    color: Colors.white, fontWeight: FontWeight.w800)),
            const SizedBox(height: 5),
            OutlinedButton(
              onPressed: manage,
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white, side: const BorderSide(color: Colors.white70),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: Text(cars.isEmpty ? 'إضافة سيارة' : 'إدارة السيارات'),
            ),
          ])),
          const SizedBox(width: 6),
          Expanded(child: Image.asset('assets/images/garage_car.png',
            height: 94, fit: BoxFit.contain, excludeFromSemantics: true,
            errorBuilder: (_, __, ___) => const Icon(Icons.directions_car_outlined,
                size: 70, color: Colors.white70))),
        ]),
        const SizedBox(height: 6),
        Row(children: [
          for (final private in [false, true])
            Expanded(child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Semantics(selected: private == isPrivate,
                child: Material(
                  color: private == isPrivate ? Colors.white : Colors.white10,
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => onChanged(private),
                    child: Padding(padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Text(private ? 'قطع لسيارتي' : 'كل القطع',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13,
                              color: private == isPrivate ? _ink : Colors.white))),
                  ),
                ),
              ),
            )),
        ]),
      ]),
    );
  }
}

class _Categories extends StatelessWidget {
  final List<Map<String, dynamic>> items;
  final int index;
  final ValueChanged<int> select;
  const _Categories({required this.items, required this.index, required this.select});

  @override
  Widget build(BuildContext context) {
    final width = ((MediaQuery.sizeOf(context).width - 56) / 4).clamp(74.0, 110.0).toDouble();
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(children: [
        for (var i = 0; i < items.length; i++)
          Builder(builder: (ctx) {
            final selected = i == index;
            final color = selected ? Colors.white : _ink;
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Semantics(selected: selected, child: Material(
                color: selected ? _blue : _ice,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => select(i),
                  child: SizedBox(width: width, height: 72,
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(items[i]['icon'] as IconData, size: 26, color: color),
                      const SizedBox(height: 5),
                      Flexible(child: FittedBox(fit: BoxFit.scaleDown,
                        child: Text(items[i]['label'] as String,
                          style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w700)))),
                    ])),
                ),
              )),
            );
          }),
      ]),
    );
  }
}

class _NavAction extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback onPressed;
  const _NavAction({required this.label, required this.icon, required this.active,
    required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final color = active ? _blue : const Color(0xFF46536B);
    return InkWell(onTap: onPressed,
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(icon, color: color),
        const SizedBox(height: 3),
        Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(label,
          style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)))),
      ]),
    );
  }
}

class _HomePartCard extends StatelessWidget {
  final Part part;
  const _HomePartCard({required this.part});

  @override
  Widget build(BuildContext context) {
    final favorites = context.watch<FavoritesProvider>();
    final favorite = favorites.isFavorite(part.id);
    final price = context.watch<CurrencyProvider>().formatPrice(part.price);
    final photo = part.imageUrl.isNotEmpty ? part.imageUrl
        : (part.images.isEmpty ? AppImages.defaultPart : part.images.first);
    final vehicle = [part.manufacturer ?? '', part.model,
      if (part.year != 0) part.year.toString()]
        .where((s) => s.trim().isNotEmpty).join(' • ');

    Future<void> toggleFavorite() async {
      if (!await AuthGuard.requireLogin(context, action: 'إضافة القطع إلى المفضلة')) return;
      if (!context.mounted) return;
      await favorites.toggleFavorite(part);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(favorites.isFavorite(part.id)
            ? 'تمت الإضافة إلى المفضلة' : 'تمت الإزالة من المفضلة'),
        duration: const Duration(seconds: 1),
      ));
    }

    Future<void> addToCart() async {
      if (!await AuthGuard.requireLogin(context, action: 'إضافة القطعة إلى السلة')) return;
      if (!context.mounted) return;
      final success = await context.read<CartProvider>().addToCartToServer(part, 1);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(success ? 'تمت إضافة القطعة إلى السلة' : 'فشل إضافة القطعة'),
        duration: const Duration(seconds: 1),
      ));
    }

    return Padding(
      padding: const EdgeInsets.all(4),
      child: Material(
        color: const Color(0xFFE2E8F0), clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: Color(0xFFCBD5E1))),
        child: InkWell(
          onTap: () => Navigator.push(context, MaterialPageRoute(
            builder: (_) => ChangeNotifierProvider(
              create: (_) => PartRatingProvider()..fetchRating(part.id),
              child: PartDetailsPage(part: part),
            ),
          )),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: Stack(fit: StackFit.expand, children: [
              ColoredBox(color: const Color(0xFFCBD5E1), child: Image.network(
                photo, fit: BoxFit.contain, cacheWidth: 640,
                errorBuilder: (_, __, ___) => const Icon(Icons.image_not_supported_outlined,
                    color: Colors.blueGrey, size: 36),
              )),
              Positioned(top: 4, left: 4, child: Material(
                color: Colors.white, shape: const CircleBorder(),
                child: IconButton(
                  constraints: const BoxConstraints.tightFor(width: 40, height: 40),
                  tooltip: favorite ? 'إزالة من المفضلة' : 'إضافة إلى المفضلة',
                  onPressed: toggleFavorite, iconSize: 21,
                  icon: Icon(favorite ? Icons.favorite : Icons.favorite_border,
                      color: favorite ? AppColors.error : _ink),
                ),
              )),
            ])),
            Padding(padding: const EdgeInsets.fromLTRB(9, 7, 9, 6),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(height: 36, child: Align(alignment: AlignmentDirectional.centerStart,
                  child: Text(part.name, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14, height: 1.25,
                        color: _ink, fontWeight: FontWeight.w800)))),
                SizedBox(height: 20, child: Text(vehicle, maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Color(0xFF526078), fontSize: 12))),
                Row(children: [
                  Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight,
                    child: Text(price, style: const TextStyle(fontSize: 18,
                        fontWeight: FontWeight.w900, color: _ink)))),
                  const SizedBox(width: 4),
                  Material(color: _blue, borderRadius: BorderRadius.circular(10),
                    child: IconButton(
                      constraints: const BoxConstraints.tightFor(width: 40, height: 40),
                      tooltip: 'إضافة إلى السلة', onPressed: addToCart,
                      icon: const Icon(Icons.add_shopping_cart_rounded, size: 20, color: Colors.white),
                    )),
                ]),
              ])),
          ]),
        ),
      ),
    );
  }
}
