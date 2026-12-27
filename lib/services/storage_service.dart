import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/screenshot_item.dart';

/// Persists screenshot metadata catalog, naming template, and theme preferences.
class StorageService {
  static const _itemsKey = 'screenshot_organizer.items.v1';
  static const _templateKey = 'screenshot_organizer.template.v1';
  static const _themeKey = 'screenshot_organizer.theme.v1';
  static const _seededKey = 'screenshot_organizer.seeded.v1';

  Future<List<ScreenshotItem>?> loadItems() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_itemsKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map<String, dynamic>>()
          .map(ScreenshotItem.fromJson)
          .toList();
    } catch (_) {
      return null;
    }
  }

  Future<void> saveItems(List<ScreenshotItem> items) async {
    final prefs = await SharedPreferences.getInstance();
    // Persist metadata records (skipping raw binary bytes to stay within storage limits).
    final encoded = jsonEncode(items.map((e) => e.toJson()).toList());
    await prefs.setString(_itemsKey, encoded);
    await prefs.setBool(_seededKey, true);
  }

  Future<bool> hasSeeded() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_seededKey) ?? false;
  }

  Future<NamingTemplate> loadTemplate() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_templateKey);
    if (raw == null) return const NamingTemplate();
    try {
      return NamingTemplate.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const NamingTemplate();
    }
  }

  Future<void> saveTemplate(NamingTemplate template) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_templateKey, jsonEncode(template.toJson()));
  }

  Future<ThemeMode> loadThemeMode() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_themeKey);
    return switch (raw) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  Future<void> saveThemeMode(ThemeMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    final value = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    await prefs.setString(_themeKey, value);
  }
}
