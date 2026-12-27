import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class DraftImage {
  const DraftImage({required this.bytes, required this.name, this.path});

  final Uint8List bytes;
  final String name;
  final String? path;
}

class FormDraftStore {
  FormDraftStore._();

  static const _prefix = 'parttec_form_draft_v1';

  static Future<Map<String, dynamic>> loadFields(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('${_prefix}_${_safeKey(key)}_fields');
    if (raw == null) return <String, dynamic>{};
    try {
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  static Future<void> saveFields(
    String key,
    Map<String, dynamic> values,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      '${_prefix}_${_safeKey(key)}_fields',
      jsonEncode(values),
    );
  }

  static Future<bool> hasDraft(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('${_prefix}_${_safeKey(key)}_fields');
    if (raw == null) return false;
    try {
      return (jsonDecode(raw) as Map).isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  static Future<List<DraftImage>> loadImages(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final manifestKey = '${_prefix}_${_safeKey(key)}_images';
    final raw = prefs.getString(manifestKey);
    if (raw == null) return const [];

    try {
      final entries = jsonDecode(raw) as List<dynamic>;
      final images = <DraftImage>[];
      for (final entry in entries) {
        if (entry is! Map) continue;
        final item = Map<String, dynamic>.from(entry);
        final name = item['name']?.toString() ?? 'image.jpg';
        if (kIsWeb) {
          final encoded = item['data']?.toString();
          if (encoded != null) {
            images.add(DraftImage(
              bytes: Uint8List.fromList(base64Decode(encoded)),
              name: name,
            ));
          }
        } else {
          final path = item['path']?.toString();
          if (path == null) continue;
          final file = File(path);
          if (await file.exists()) {
            images.add(DraftImage(
              bytes: await file.readAsBytes(),
              name: name,
              path: path,
            ));
          }
        }
      }
      return images;
    } catch (_) {
      return const [];
    }
  }

  static Future<void> saveImages(
    String key,
    List<Uint8List> images,
    List<String> names,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final safeKey = _safeKey(key);
    final manifestKey = '${_prefix}_${safeKey}_images';
    final oldManifest = prefs.getString(manifestKey);
    final entries = <Map<String, String>>[];

    if (kIsWeb) {
      for (var index = 0; index < images.length; index++) {
        entries.add({
          'name': index < names.length ? names[index] : 'image_$index.jpg',
          'data': base64Encode(images[index]),
        });
      }
    } else if (images.isNotEmpty) {
      final root = await getApplicationSupportDirectory();
      final directory = Directory(
        '${root.path}${Platform.pathSeparator}form_drafts${Platform.pathSeparator}${safeKey}_${DateTime.now().microsecondsSinceEpoch}',
      );
      await directory.create(recursive: true);
      for (var index = 0; index < images.length; index++) {
        final name = index < names.length ? names[index] : 'image_$index.jpg';
        final extension =
            name.contains('.') ? name.split('.').last.toLowerCase() : 'jpg';
        final safeExtension =
            const {'jpg', 'jpeg', 'png', 'webp'}.contains(extension)
                ? extension
                : 'jpg';
        final file = File(
          '${directory.path}${Platform.pathSeparator}$index.$safeExtension',
        );
        await file.writeAsBytes(images[index], flush: true);
        entries.add({
          'name': name,
          'path': file.path,
        });
      }
    }

    await prefs.setString(manifestKey, jsonEncode(entries));
    if (!kIsWeb && oldManifest != null) {
      _deleteOldImageDirectory(oldManifest);
    }
  }

  static Future<void> clear(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final manifestKey = '${_prefix}_${_safeKey(key)}_images';
    final oldManifest = prefs.getString(manifestKey);
    await prefs.remove('${_prefix}_${_safeKey(key)}_fields');
    await prefs.remove(manifestKey);
    if (!kIsWeb && oldManifest != null) {
      _deleteOldImageDirectory(oldManifest);
    }
  }

  static void _deleteOldImageDirectory(String manifest) {
    try {
      final entries = jsonDecode(manifest) as List<dynamic>;
      if (entries.isEmpty || entries.first is! Map) return;
      final path = (entries.first as Map)['path']?.toString();
      if (path == null) return;
      final directory = File(path).parent;
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    } catch (_) {
      // Stale draft images can be removed later by the operating system.
    }
  }

  static String _safeKey(String key) =>
      key.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
}
