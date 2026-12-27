import 'dart:async';

import 'package:dropdown_search/dropdown_search.dart';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../constants/car_data.dart';
import '../../providers/car_provider.dart';
import '../../providers/home_provider.dart';
import '../../providers/order_provider.dart';
import '../../services/form_draft_store.dart';
import '../../theme/app_theme.dart';
import '../../utils/session_store.dart';

class RequestRecommendationPage extends StatefulWidget {
  const RequestRecommendationPage({super.key});

  @override
  State<RequestRecommendationPage> createState() =>
      _RequestRecommendationPageState();
}

class _RequestRecommendationPageState extends State<RequestRecommendationPage>
    with WidgetsBindingObserver {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _vinController = TextEditingController();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();

  String? name;
  String? note;

  Uint8List? _pickedImageBytes;
  String? _pickedImageName;
  bool _isDraggingImage = false;

  bool _useSavedCar = true;
  Map<String, dynamic>? _selectedSavedCar;
  Map<String, dynamic>? _savedCarDraft;

  String? selectedBrandCode;
  String? selectedBrandName;
  String? selectedModel;
  String? year;
  String? serialNumber;
  String? _draftKey;
  Timer? _draftSaveTimer;
  bool _draftReady = false;
  bool _draftImageDirty = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final carProvider = context.read<CarProvider>();
      final homeProvider = context.read<HomeProvider>();
      var failedToLoadReferenceData = false;
      try {
        await _restoreDraft();
      } catch (_) {
        if (!mounted) return;
        _showAppSnackBar(
          'تعذر استعادة مسودة الطلب',
          isError: true,
        );
      }
      if (!mounted) return;
      try {
        await carProvider.fetchBrands();
        if (mounted && !_useSavedCar && selectedBrandCode != null) {
          await carProvider.fetchModels(selectedBrandCode!);
        }
      } catch (_) {
        failedToLoadReferenceData = true;
      }
      if (!mounted) return;
      try {
        await homeProvider.fetchUserCars();
        if (mounted) _restoreSavedCarSelection();
      } catch (_) {
        failedToLoadReferenceData = true;
      }
      if (failedToLoadReferenceData && mounted) {
        _showAppSnackBar(
          'تعذر تحميل بعض بيانات السيارات؛ بقيت المسودة محفوظة',
          isError: true,
        );
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _draftSaveTimer?.cancel();
    if (_draftReady) unawaited(_saveDraft());
    _vinController.dispose();
    _nameController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && _draftReady) {
      _draftSaveTimer?.cancel();
      unawaited(_saveDraft());
    }
  }

  Future<void> _restoreDraft() async {
    final userId = await SessionStore.userId();
    _draftKey = 'recommendation_order_${userId ?? 'anonymous'}';
    final values = await FormDraftStore.loadFields(_draftKey!);
    final images = await FormDraftStore.loadImages(_draftKey!);
    if (!mounted) return;

    final savedCarData = values['savedCar'];
    _savedCarDraft =
        savedCarData is Map ? Map<String, dynamic>.from(savedCarData) : null;

    setState(() {
      _useSavedCar = values['useSavedCar'] as bool? ?? true;
      _selectedSavedCar = null;
      selectedBrandCode = values['brandCode'] as String?;
      selectedBrandName = values['brandName'] as String?;
      selectedModel = values['model'] as String?;
      year = values['year'] as String?;
      _vinController.text = values['vin'] as String? ?? '';
      serialNumber = _vinController.text.isEmpty ? null : _vinController.text;
      _nameController.text = values['name'] as String? ?? '';
      _noteController.text = values['note'] as String? ?? '';
      name = _nameController.text;
      note = _noteController.text;
      _pickedImageBytes = images.isEmpty ? null : images.first.bytes;
      _pickedImageName = images.isEmpty ? null : images.first.name;
      _draftReady = true;
      _draftImageDirty = false;
    });

    _vinController.addListener(_scheduleDraftSave);
    _nameController.addListener(_scheduleDraftSave);
    _noteController.addListener(_scheduleDraftSave);
  }

  void _restoreSavedCarSelection() {
    final saved = _savedCarDraft;
    if (saved == null) return;
    for (final car in context.read<HomeProvider>().userCars) {
      if (car is Map &&
          car['manufacturer']?.toString() ==
              saved['manufacturer']?.toString() &&
          car['model']?.toString() == saved['model']?.toString() &&
          car['year']?.toString() == saved['year']?.toString()) {
        setState(() {
          _selectedSavedCar = Map<String, dynamic>.from(car);
          _useSavedCar = true;
        });
        return;
      }
    }
    setState(() => _useSavedCar = false);
  }

  void _scheduleDraftSave() {
    if (!_draftReady || _draftKey == null) return;
    _draftSaveTimer?.cancel();
    _draftSaveTimer = Timer(const Duration(milliseconds: 350), _saveDraft);
  }

  Future<void> _saveDraft() async {
    final key = _draftKey;
    if (!_draftReady || key == null) return;
    try {
      await FormDraftStore.saveFields(key, {
        'name': _nameController.text,
        'note': _noteController.text,
        'useSavedCar': _useSavedCar,
        'savedCar': (_selectedSavedCar ?? _savedCarDraft) == null
            ? null
            : {
                'manufacturer':
                    (_selectedSavedCar ?? _savedCarDraft)!['manufacturer'],
                'model': (_selectedSavedCar ?? _savedCarDraft)!['model'],
                'year': (_selectedSavedCar ?? _savedCarDraft)!['year'],
              },
        'brandCode': selectedBrandCode,
        'brandName': selectedBrandName,
        'model': selectedModel,
        'year': year,
        'vin': _vinController.text,
      });
      if (_draftImageDirty) {
        final imageBytes = _pickedImageBytes == null
            ? <Uint8List>[]
            : <Uint8List>[_pickedImageBytes!];
        await FormDraftStore.saveImages(
          key,
          imageBytes,
          _pickedImageBytes == null
              ? const []
              : [_pickedImageName ?? 'request_image.jpg'],
        );
        _draftImageDirty = false;
      }
    } catch (_) {
      // Draft persistence must not interrupt editing or submission.
    }
  }

  void _showAppSnackBar(String message, {bool isError = false}) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();

    messenger.showSnackBar(
      SnackBar(
        content: Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 14,
            color: Colors.white,
          ),
        ),
        behavior: SnackBarBehavior.floating,
        backgroundColor: isError ? Colors.redAccent : AppColors.primary,
        elevation: 10,
        margin: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Future<void> _pickImage() async {
    try {
      if (kIsWeb) {
        final file = await FilePicker.pickFile(
          type: FileType.custom,
          allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp', 'gif'],
        );
        if (file == null) return;

        final bytes = await file.readAsBytes();
        if (bytes.isEmpty) {
          _showAppSnackBar('تعذر قراءة الصورة المحددة', isError: true);
          return;
        }

        final name = _resolveDroppedImageName(file.name, null);
        if (name == null) {
          _showAppSnackBar(
            'اختر صورة بصيغة JPG أو PNG أو WEBP',
            isError: true,
          );
          return;
        }

        setState(() {
          _pickedImageBytes = bytes;
          _pickedImageName = name;
        });
        _draftImageDirty = true;
        _scheduleDraftSave();
        return;
      }

      final picker = ImagePicker();
      final f = await picker.pickImage(source: ImageSource.gallery);

      if (f != null) {
        final bytes = await f.readAsBytes();
        if (bytes.isEmpty) return;
        setState(() {
          _pickedImageBytes = bytes;
          _pickedImageName = f.name;
        });
        _draftImageDirty = true;
        _scheduleDraftSave();
      }
    } catch (_) {
      if (!mounted) return;
      _showAppSnackBar(
        'تعذر اختيار الصورة',
        isError: true,
      );
    }
  }

  String? _resolveDroppedImageName(String name, String? mimeType) {
    final trimmedName = name.trim();
    final extension = trimmedName.contains('.')
        ? trimmedName.split('.').last.toLowerCase()
        : '';
    if (const {'jpg', 'jpeg', 'png', 'webp', 'gif'}.contains(extension)) {
      return trimmedName;
    }

    final mimeExtension = switch (mimeType?.toLowerCase()) {
      'image/jpeg' => 'jpg',
      'image/png' => 'png',
      'image/webp' => 'webp',
      'image/gif' => 'gif',
      _ => null,
    };
    if (mimeExtension == null) return null;
    final baseName = trimmedName.isEmpty ? 'request_image' : trimmedName;
    return '$baseName.$mimeExtension';
  }

  Future<void> _handleDroppedImages(List<dynamic> files) async {
    for (final file in files) {
      final name = _resolveDroppedImageName(
        file.name?.toString() ?? '',
        file.mimeType?.toString(),
      );
      if (name == null) continue;

      try {
        final bytes = await file.readAsBytes() as Uint8List;
        if (bytes.isEmpty || !mounted) continue;
        setState(() {
          _pickedImageBytes = bytes;
          _pickedImageName = name;
          _isDraggingImage = false;
        });
        _draftImageDirty = true;
        _scheduleDraftSave();
        return;
      } catch (_) {
        if (!mounted) return;
        _showAppSnackBar(
          'تعذرت قراءة الصورة المسقطة؛ جرّب اختيارها من المعرض',
          isError: true,
        );
        return;
      }
    }

    if (mounted) {
      setState(() => _isDraggingImage = false);
      _showAppSnackBar('اختر صورة بصيغة JPG أو PNG أو WEBP', isError: true);
    }
  }

  String _normalize(dynamic value) {
    return (value ?? '').toString().trim().toLowerCase();
  }

  String? _resolveBrandCode(
    CarProvider carProvider,
    String? manufacturer,
  ) {
    if (manufacturer == null || manufacturer.trim().isEmpty) return null;

    final target = _normalize(manufacturer);

    for (final brand in carProvider.brands) {
      final code = (brand['code'] ?? '').toString();
      final name = (brand['name'] ?? '').toString();

      if (_normalize(code) == target || _normalize(name) == target) {
        return code;
      }
    }

    return null;
  }

  void _setVin(String? value) {
    final v = (value ?? '').trim().toUpperCase();
    _vinController.value = TextEditingValue(
      text: v,
      selection: TextSelection.collapsed(offset: v.length),
    );
    serialNumber = v.isEmpty ? null : v;
  }

  bool _isValidVin(String? value) {
    final v = (value ?? '').trim().toUpperCase();
    if (v.isEmpty) return true;
    return RegExp(r'^[A-HJ-NPR-Z0-9]{17}$').hasMatch(v);
  }

  InputDecoration _inputDecoration({
    required String label,
    required IconData icon,
    String? hint,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 22,
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            title,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _card({required Widget child}) {
    return Card(
      elevation: 3,
      shadowColor: Colors.black12,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: child,
      ),
    );
  }

  Widget _modeSelector(bool hasSavedCars) {
    if (!hasSavedCars) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(
            child: _modeButton(
              label: 'سياراتي',
              icon: Icons.directions_car,
              selected: _useSavedCar,
              onTap: () {
                setState(() {
                  _useSavedCar = true;
                  selectedBrandCode = null;
                  selectedBrandName = null;
                  selectedModel = null;
                  year = null;
                });
                _scheduleDraftSave();
              },
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: _modeButton(
              label: 'إدخال يدوي',
              icon: Icons.edit_note,
              selected: !_useSavedCar,
              onTap: () {
                setState(() {
                  _useSavedCar = false;
                  _selectedSavedCar = null;
                  _savedCarDraft = null;
                  selectedBrandCode = null;
                  selectedBrandName = null;
                  selectedModel = null;
                  year = null;
                  _setVin(null);
                });
                _scheduleDraftSave();
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _modeButton({
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 18,
              color: selected ? Colors.white : Colors.black54,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: selected ? Colors.white : Colors.black87,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _selectedCarPreview() {
    if (_selectedSavedCar == null) return const SizedBox.shrink();

    final manufacturer = _selectedSavedCar?['manufacturer']?.toString() ?? '';
    final model = _selectedSavedCar?['model']?.toString() ?? '';
    final carYear = _selectedSavedCar?['year']?.toString() ?? '';
    final vin = _vinController.text.trim();

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: const LinearGradient(
          colors: [Color(0xFF2196F3), Color(0xFF3949AB)],
          begin: Alignment.centerRight,
          end: Alignment.centerLeft,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: const BoxDecoration(
              color: Colors.white24,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.directions_car,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$manufacturer $model',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'سنة الصنع: $carYear',
                  style: const TextStyle(
                    color: Colors.white70,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (vin.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    'VIN: $vin',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _vinField() {
    return TextFormField(
      controller: _vinController,
      textCapitalization: TextCapitalization.characters,
      maxLength: 17,
      decoration: _inputDecoration(
        label: 'الرقم التسلسلي (VIN)',
        icon: Icons.confirmation_number,
        hint: 'مثال: 1HGCM82633A123456',
      ).copyWith(counterText: ''),
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9]')),
        TextInputFormatter.withFunction((oldValue, newValue) {
          final upper = newValue.text.toUpperCase();

          if (upper.contains('I') ||
              upper.contains('O') ||
              upper.contains('Q')) {
            return oldValue;
          }

          if (upper.length > 17) {
            return oldValue;
          }

          return TextEditingValue(
            text: upper,
            selection: TextSelection.collapsed(offset: upper.length),
          );
        }),
      ],
      validator: (value) {
        final v = (value ?? '').trim().toUpperCase();

        if (v.isEmpty) return null;
        if (v.length != 17) {
          return 'يجب أن يكون VIN من 17 خانة';
        }
        if (!_isValidVin(v)) {
          return 'VIN غير صالح. استخدم أرقامًا وحروفًا كبيرة بدون I أو O أو Q';
        }
        return null;
      },
      onChanged: (v) {
        serialNumber = v.toUpperCase().trim();
        setState(() {});
        _scheduleDraftSave();
      },
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    _draftSaveTimer?.cancel();
    await _saveDraft();
    if (!mounted) return;

    final homeProvider = context.read<HomeProvider>();
    final carProvider = context.read<CarProvider>();
    final orderProvider = context.read<OrderProvider>();

    final savedCars = homeProvider.userCars
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();

    final useSavedCar = _useSavedCar && savedCars.isNotEmpty;
    final vin = _vinController.text.trim().toUpperCase();

    if (useSavedCar) {
      if (_selectedSavedCar == null) {
        _showAppSnackBar(
          'يرجى اختيار سيارة من سياراتك المحفوظة',
          isError: true,
        );
        return;
      }

      final manufacturer = _selectedSavedCar?['manufacturer']?.toString();
      final resolvedCode = _resolveBrandCode(carProvider, manufacturer);

      if (resolvedCode == null) {
        _showAppSnackBar(
          'تعذر مطابقة الشركة المصنعة للسيارة المختارة',
          isError: true,
        );
        return;
      }

      selectedBrandCode = resolvedCode;
      selectedBrandName = manufacturer;
      selectedModel = _selectedSavedCar?['model']?.toString();
      year = _selectedSavedCar?['year']?.toString();
    }

    if (selectedBrandCode == null || selectedModel == null || year == null) {
      _showAppSnackBar(
        'يرجى إكمال بيانات السيارة أولاً',
        isError: true,
      );
      return;
    }

    _formKey.currentState!.save();

    try {
      final ok = await orderProvider.createSpecificOrder(
        brandCode: selectedBrandCode!,
        name: (name == null || name!.trim().isEmpty)
            ? 'unspecified'
            : name!.trim(),
        carModel: selectedModel!,
        carYear: year!,
        notes: (note ?? '').trim().isEmpty ? null : note!.trim(),
        imageBytes: _pickedImageBytes,
        imageName: _pickedImageName,
        serialNumber: vin,
      );

      if (!mounted) return;

      if (ok) {
        await FormDraftStore.clear(_draftKey!);
        if (!mounted) return;
        _draftReady = false;
        _showAppSnackBar(
          'تم إرسال الطلب${orderProvider.lastOrderId != null ? " (#${orderProvider.lastOrderId})" : ""}',
        );
        Navigator.pop(context, true);
      } else {
        _showAppSnackBar(
          orderProvider.lastError ?? 'فشل الإرسال',
          isError: true,
        );
      }
    } catch (e) {
      if (!mounted) return;
      _showAppSnackBar(
        'حدث خطأ غير متوقع أثناء إرسال الطلب',
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isSubmitting = context.watch<OrderProvider>().isSubmitting;
    final carProvider = context.watch<CarProvider>();
    final homeProvider = context.watch<HomeProvider>();

    final savedCars = homeProvider.userCars
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();

    final hasSavedCars = savedCars.isNotEmpty;
    final useSavedCar = hasSavedCars && _useSavedCar;

    final selectedBrandItem = selectedBrandCode == null
        ? null
        : (carProvider.brands.any((e) => e['code'] == selectedBrandCode)
            ? carProvider.brands.firstWhere(
                (e) => e['code'] == selectedBrandCode,
              )
            : null);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('طلب توصية قطعة'),
          centerTitle: true,
          elevation: 1,
        ),
        body: AbsorbPointer(
          absorbing: !_draftReady || isSubmitting,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Form(
              key: _formKey,
              child: Column(
                children: [
                  _card(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _sectionTitle("معلومات القطعة"),
                        TextFormField(
                          controller: _nameController,
                          decoration: _inputDecoration(
                            label: 'اسم القطعة',
                            icon: Icons.build,
                          ),
                          onChanged: (v) => name = v,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  _card(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _sectionTitle("بيانات السيارة"),
                        _modeSelector(hasSavedCars),
                        if (hasSavedCars) const SizedBox(height: 16),
                        if (useSavedCar) ...[
                          DropdownSearch<Map<String, dynamic>>(
                            items: savedCars,
                            selectedItem: _selectedSavedCar,
                            itemAsString: (item) {
                              final manufacturer =
                                  item['manufacturer']?.toString() ?? '';
                              final model = item['model']?.toString() ?? '';
                              final carYear = item['year']?.toString() ?? '';
                              return '$manufacturer $model - $carYear';
                            },
                            dropdownDecoratorProps: DropDownDecoratorProps(
                              dropdownSearchDecoration: _inputDecoration(
                                label: 'اختر سيارة محفوظة',
                                icon: Icons.directions_car,
                              ),
                            ),
                            popupProps: const PopupProps.menu(
                              showSearchBox: true,
                              searchFieldProps: TextFieldProps(
                                decoration: InputDecoration(
                                  hintText: 'ابحث ضمن سياراتك...',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                            ),
                            validator: (v) => useSavedCar && v == null
                                ? 'مطلوب اختيار سيارة'
                                : null,
                            onChanged: (value) {
                              final vin = (value?['serialNumber'] ??
                                      value?['vin'] ??
                                      '')
                                  .toString();

                              final manufacturer =
                                  value?['manufacturer']?.toString();
                              final resolvedCode =
                                  _resolveBrandCode(carProvider, manufacturer);

                              setState(() {
                                _selectedSavedCar = value;
                                _savedCarDraft = value == null
                                    ? null
                                    : Map<String, dynamic>.from(value);
                                selectedBrandCode = resolvedCode;
                                selectedBrandName = manufacturer;
                                selectedModel = value?['model']?.toString();
                                year = value?['year']?.toString();
                              });

                              _setVin(vin);
                              _scheduleDraftSave();
                            },
                          ),
                          _selectedCarPreview(),
                          const SizedBox(height: 16),
                          _vinField(),
                        ] else ...[
                          DropdownSearch<Map<String, dynamic>>(
                            items: carProvider.brands,
                            itemAsString: (item) =>
                                item['name']?.toString() ?? '',
                            selectedItem: selectedBrandItem,
                            dropdownDecoratorProps: DropDownDecoratorProps(
                              dropdownSearchDecoration: _inputDecoration(
                                label: 'الشركة المصنعة',
                                icon: Icons.car_rental,
                              ),
                            ),
                            popupProps: const PopupProps.menu(
                              showSearchBox: true,
                              searchFieldProps: TextFieldProps(
                                decoration: InputDecoration(
                                  hintText: 'ابحث عن الشركة...',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                            ),
                            validator: (v) => !useSavedCar && v == null
                                ? 'مطلوب اختيار الشركة'
                                : null,
                            onChanged: (value) async {
                              final code = value?['code']?.toString();
                              final brandName = value?['name']?.toString();

                              setState(() {
                                selectedBrandCode = code;
                                selectedBrandName = brandName;
                                selectedModel = null;
                                year = null;
                              });
                              _setVin(null);
                              _scheduleDraftSave();

                              if (code == null || code.isEmpty) return;

                              try {
                                await context
                                    .read<CarProvider>()
                                    .fetchModels(code);
                              } catch (e) {
                                if (!mounted) return;
                                _showAppSnackBar(
                                  'تعذر تحميل الموديلات',
                                  isError: true,
                                );
                              }
                            },
                          ),
                          const SizedBox(height: 16),
                          if (selectedBrandCode != null)
                            carProvider.isLoadingModels
                                ? const Center(
                                    child: Padding(
                                      padding: EdgeInsets.all(12),
                                      child: CircularProgressIndicator(),
                                    ),
                                  )
                                : DropdownSearch<String>(
                                    items: carProvider.models,
                                    selectedItem: selectedModel,
                                    dropdownDecoratorProps:
                                        DropDownDecoratorProps(
                                      dropdownSearchDecoration:
                                          _inputDecoration(
                                        label: 'موديل السيارة',
                                        icon: Icons.directions_car,
                                      ),
                                    ),
                                    popupProps: const PopupProps.menu(
                                      showSearchBox: true,
                                      searchFieldProps: TextFieldProps(
                                        decoration: InputDecoration(
                                          hintText: 'ابحث عن الموديل...',
                                          border: OutlineInputBorder(),
                                        ),
                                      ),
                                    ),
                                    onChanged: (value) {
                                      setState(() => selectedModel = value);
                                      _scheduleDraftSave();
                                    },
                                    validator: (v) =>
                                        !useSavedCar && (v == null || v.isEmpty)
                                            ? 'مطلوب اختيار الموديل'
                                            : null,
                                  ),
                          if (!carProvider.isLoadingModels &&
                              selectedBrandCode != null &&
                              carProvider.models.isEmpty)
                            const Padding(
                              padding: EdgeInsets.only(top: 8),
                              child: Text(
                                'لا توجد موديلات متاحة',
                                style: TextStyle(color: Colors.redAccent),
                              ),
                            ),
                          const SizedBox(height: 16),
                          DropdownButtonFormField<String>(
                            decoration: _inputDecoration(
                              label: 'سنة الصنع',
                              icon: Icons.calendar_month,
                            ),
                            items: CarData.years
                                .map(
                                  (y) => DropdownMenuItem<String>(
                                    value: y,
                                    child: Text(y),
                                  ),
                                )
                                .toList(),
                            initialValue: year,
                            onChanged: (v) {
                              setState(() => year = v);
                              _scheduleDraftSave();
                            },
                            validator: (v) => !useSavedCar && v == null
                                ? 'مطلوب اختيار السنة'
                                : null,
                          ),
                          if (year != null) ...[
                            const SizedBox(height: 16),
                            _vinField(),
                          ],
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  _card(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _sectionTitle("صورة القطعة (اختياري)"),
                        DropTarget(
                          enable: _draftReady && !isSubmitting,
                          onDragEntered: (_) {
                            if (mounted) {
                              setState(() => _isDraggingImage = true);
                            }
                          },
                          onDragExited: (_) {
                            if (mounted) {
                              setState(() => _isDraggingImage = false);
                            }
                          },
                          onDragDone: (detail) async {
                            if (mounted) {
                              setState(() => _isDraggingImage = false);
                            }
                            await _handleDroppedImages(detail.files);
                          },
                          child: GestureDetector(
                            onTap: _pickImage,
                            child: Container(
                              height: 170,
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: _isDraggingImage
                                      ? AppColors.primary
                                      : Colors.grey.shade300,
                                  width: _isDraggingImage ? 2 : 1,
                                ),
                                borderRadius: BorderRadius.circular(12),
                                color: _isDraggingImage
                                    ? AppColors.primary.withOpacity(0.08)
                                    : null,
                              ),
                              child: _pickedImageBytes != null
                                  ? ClipRRect(
                                      borderRadius: BorderRadius.circular(12),
                                      child: Image.memory(
                                        _pickedImageBytes!,
                                        fit: BoxFit.cover,
                                        width: double.infinity,
                                      ),
                                    )
                                  : Center(
                                      child: Text(
                                        _isDraggingImage
                                            ? 'أفلت الصورة هنا'
                                            : 'اضغط لاختيار صورة أو اسحبها هنا',
                                        style: const TextStyle(
                                          color: Colors.grey,
                                        ),
                                      ),
                                    ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  _card(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _sectionTitle("ملاحظات (اختياري)"),
                        TextFormField(
                          controller: _noteController,
                          maxLines: 4,
                          decoration: _inputDecoration(
                            label: 'اكتب ملاحظاتك هنا',
                            icon: Icons.notes,
                          ).copyWith(alignLabelWithHint: true),
                          onChanged: (v) => note = v,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: isSubmitting || !_draftReady ? null : _submit,
                      icon: const Icon(Icons.send),
                      label: Text(
                        isSubmitting ? 'جارٍ الإرسال...' : 'إرسال الطلب',
                        style: const TextStyle(fontSize: 16),
                      ),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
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
}
