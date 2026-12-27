import 'package:flutter_test/flutter_test.dart';
import 'package:parttec/services/form_draft_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('saves, restores, and clears form fields', () async {
    const key = 'supplier_part_test-user';
    final values = <String, dynamic>{
      'name': 'فلتر هواء',
      'price': '25',
      'selectedYear': '2024',
    };

    await FormDraftStore.saveFields(key, values);

    expect(await FormDraftStore.hasDraft(key), isTrue);
    expect(await FormDraftStore.loadFields(key), values);

    await FormDraftStore.clear(key);

    expect(await FormDraftStore.hasDraft(key), isFalse);
    expect(await FormDraftStore.loadFields(key), isEmpty);
  });
}
