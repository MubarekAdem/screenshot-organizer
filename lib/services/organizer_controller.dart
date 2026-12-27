import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../models/screenshot_item.dart';
import 'metadata_parser.dart';
import 'sample_data.dart';
import 'storage_service.dart';

enum QuickFilter { all, withGps, missingLocation, favorites }

/// Central application state managing screenshots, metadata filters, sorting, and import/export.
class OrganizerController extends ChangeNotifier {
  OrganizerController({StorageService? storage})
      : _storage = storage ?? StorageService();

  final StorageService _storage;

  List<ScreenshotItem> _items = [];
  NamingTemplate _template = const NamingTemplate();
  ThemeMode _themeMode = ThemeMode.system;

  bool _isLoading = true;
  bool _isImporting = false;
  bool _isGridView = true;

  String _searchQuery = '';
  QuickFilter _quickFilter = QuickFilter.all;
  ScreenshotCategory? _selectedCategory;
  String? _selectedApp;
  String? _selectedLocationKey;
  SortOption _sortOption = SortOption.newest;

  final Set<String> _selectedIds = {};

  List<ScreenshotItem> get allItems => List.unmodifiable(_items);
  NamingTemplate get template => _template;
  ThemeMode get themeMode => _themeMode;
  bool get isLoading => _isLoading;
  bool get isImporting => _isImporting;
  bool get isGridView => _isGridView;
  String get searchQuery => _searchQuery;
  QuickFilter get quickFilter => _quickFilter;
  ScreenshotCategory? get selectedCategory => _selectedCategory;
  String? get selectedApp => _selectedApp;
  String? get selectedLocationKey => _selectedLocationKey;
  SortOption get sortOption => _sortOption;
  Set<String> get selectedIds => Set.unmodifiable(_selectedIds);
  bool get isSelectionMode => _selectedIds.isNotEmpty;

  Future<void> initialize() async {
    _isLoading = true;
    notifyListeners();

    _themeMode = await _storage.loadThemeMode();
    _template = await _storage.loadTemplate();

    final saved = await _storage.loadItems();
    final seeded = await _storage.hasSeeded();

    if (saved != null) {
      _items = saved;
    } else if (!seeded) {
      _items = SampleData.build();
      await _storage.saveItems(_items);
    }

    _isLoading = false;
    notifyListeners();
  }

  /// Items matching current search, quick filter, category, app, and location filters.
  List<ScreenshotItem> get filteredItems {
    final query = _searchQuery.trim().toLowerCase();
    final result = _items.where((item) {
      if (_quickFilter == QuickFilter.withGps && !item.hasGps) return false;
      if (_quickFilter == QuickFilter.missingLocation && item.hasLocation) return false;
      if (_quickFilter == QuickFilter.favorites && !item.isFavorite) return false;
      if (_selectedCategory != null && item.category != _selectedCategory) return false;
      if (_selectedApp != null && (item.sourceApp ?? 'Unknown') != _selectedApp) return false;
      if (_selectedLocationKey != null) {
        final key = locationKeyFor(item);
        if (key != _selectedLocationKey) return false;
      }

      if (query.isNotEmpty) {
        final haystack = [
          item.displayTitle,
          item.originalFilename,
          _template.generateFilename(item),
          item.sourceApp ?? '',
          item.deviceLabel,
          item.category.label,
          item.location?.displayLabel ?? '',
          item.location?.decimalString ?? '',
          item.notes,
          ...item.tags,
          ...item.rawMetadata.values,
        ].join(' ').toLowerCase();
        if (!haystack.contains(query)) return false;
      }
      return true;
    }).toList();

    result.sort((a, b) {
      return switch (_sortOption) {
        SortOption.newest => b.takenAt.compareTo(a.takenAt),
        SortOption.oldest => a.takenAt.compareTo(b.takenAt),
        SortOption.name => _template
            .generateFilename(a)
            .toLowerCase()
            .compareTo(_template.generateFilename(b).toLowerCase()),
        SortOption.location => (a.location?.displayLabel ?? 'zzz')
            .toLowerCase()
            .compareTo((b.location?.displayLabel ?? 'zzz').toLowerCase()),
        SortOption.size => b.fileSizeBytes.compareTo(a.fileSizeBytes),
      };
    });

    return result;
  }

  /// Groups screenshots into readable place buckets.
  Map<String, List<ScreenshotItem>> get groupedByLocation {
    final map = <String, List<ScreenshotItem>>{};
    for (final item in _items) {
      final key = locationKeyFor(item);
      map.putIfAbsent(key, () => []).add(item);
    }
    final entries = map.entries.toList()
      ..sort((a, b) {
        if (a.key == noLocationKey) return 1;
        if (b.key == noLocationKey) return -1;
        return b.value.length.compareTo(a.value.length);
      });
    return {for (final e in entries) e.key: e.value};
  }

  static const String noLocationKey = 'No Location Data';

  static String locationKeyFor(ScreenshotItem item) {
    if (!item.hasLocation) return noLocationKey;
    return item.location!.displayLabel;
  }

  Map<ScreenshotCategory, int> get categoryCounts {
    final counts = <ScreenshotCategory, int>{};
    for (final cat in ScreenshotCategory.values) {
      counts[cat] = 0;
    }
    for (final item in _items) {
      counts[item.category] = (counts[item.category] ?? 0) + 1;
    }
    return counts;
  }

  Map<String, int> get appCounts {
    final counts = <String, int>{};
    for (final item in _items) {
      final app = (item.sourceApp != null && item.sourceApp!.trim().isNotEmpty)
          ? item.sourceApp!.trim()
          : 'Unknown App';
      counts[app] = (counts[app] ?? 0) + 1;
    }
    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return {for (final e in sorted) e.key: e.value};
  }

  Map<String, int> get deviceCounts {
    final counts = <String, int>{};
    for (final item in _items) {
      final dev = item.deviceLabel;
      counts[dev] = (counts[dev] ?? 0) + 1;
    }
    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return {for (final e in sorted) e.key: e.value};
  }

  int get totalWithGps => _items.where((i) => i.hasGps).length;
  int get totalMissingLocation => _items.where((i) => !i.hasLocation).length;
  int get totalFavorites => _items.where((i) => i.isFavorite).length;
  int get totalBytes => _items.fold(0, (sum, i) => sum + i.fileSizeBytes);

  String get formattedTotalStorage {
    if (totalBytes < 1024) return '$totalBytes B';
    if (totalBytes < 1024 * 1024) {
      return '${(totalBytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(totalBytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  ScreenshotItem? getById(String id) {
    for (final item in _items) {
      if (item.id == id) return item;
    }
    return null;
  }

  // --- Filters & UI controls ---

  void setSearchQuery(String query) {
    if (_searchQuery == query) return;
    _searchQuery = query;
    notifyListeners();
  }

  void setQuickFilter(QuickFilter filter) {
    _quickFilter = filter;
    notifyListeners();
  }

  void setCategoryFilter(ScreenshotCategory? category) {
    _selectedCategory = category;
    notifyListeners();
  }

  void setAppFilter(String? app) {
    _selectedApp = app;
    notifyListeners();
  }

  void setLocationFilter(String? locationKey) {
    _selectedLocationKey = locationKey;
    notifyListeners();
  }

  void clearFilters() {
    _searchQuery = '';
    _quickFilter = QuickFilter.all;
    _selectedCategory = null;
    _selectedApp = null;
    _selectedLocationKey = null;
    notifyListeners();
  }

  void setSortOption(SortOption option) {
    _sortOption = option;
    notifyListeners();
  }

  void toggleViewMode() {
    _isGridView = !_isGridView;
    notifyListeners();
  }

  void toggleSelection(String id) {
    if (_selectedIds.contains(id)) {
      _selectedIds.remove(id);
    } else {
      _selectedIds.add(id);
    }
    notifyListeners();
  }

  void clearSelection() {
    _selectedIds.clear();
    notifyListeners();
  }

  void selectAllFiltered() {
    _selectedIds
      ..clear()
      ..addAll(filteredItems.map((e) => e.id));
    notifyListeners();
  }

  // --- Import & Mutations ---

  /// Picks real image/screenshot files and extracts their EXIF, header, and filename metadata.
  Future<int> importFromDevice() async {
    if (_isImporting) return 0;
    _isImporting = true;
    notifyListeners();

    var importedCount = 0;
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.image,
        dialogTitle: 'Import Screenshots or Photos',
      );
      if (files.isEmpty) return 0;

      final newlyParsed = <ScreenshotItem>[];
      for (final file in files) {
        final bytes = await file.readAsBytes();
        if (bytes.isEmpty) continue;
        final item = await MetadataParser.fromBytes(
          bytes: bytes,
          filename: file.name,
        );
        newlyParsed.add(item);
      }

      if (newlyParsed.isNotEmpty) {
        _items = [...newlyParsed, ..._items];
        importedCount = newlyParsed.length;
        await _storage.saveItems(_items);
      }
    } finally {
      _isImporting = false;
      notifyListeners();
    }
    return importedCount;
  }

  Future<void> updateItem(ScreenshotItem updated) async {
    final idx = _items.indexWhere((e) => e.id == updated.id);
    if (idx < 0) return;
    _items = [..._items]..[idx] = updated;
    await _storage.saveItems(_items);
    notifyListeners();
  }

  Future<void> toggleFavorite(String id) async {
    final item = getById(id);
    if (item == null) return;
    await updateItem(item.copyWith(isFavorite: !item.isFavorite));
  }

  Future<void> deleteItem(String id) async {
    _items = _items.where((e) => e.id != id).toList();
    _selectedIds.remove(id);
    await _storage.saveItems(_items);
    notifyListeners();
  }

  Future<void> deleteSelected() async {
    if (_selectedIds.isEmpty) return;
    _items = _items.where((e) => !_selectedIds.contains(e.id)).toList();
    _selectedIds.clear();
    await _storage.saveItems(_items);
    notifyListeners();
  }

  Future<void> assignCategoryToSelected(ScreenshotCategory category) async {
    if (_selectedIds.isEmpty) return;
    _items = _items
        .map((e) => _selectedIds.contains(e.id) ? e.copyWith(category: category) : e)
        .toList();
    _selectedIds.clear();
    await _storage.saveItems(_items);
    notifyListeners();
  }

  Future<void> addTagToSelected(String tag) async {
    final cleaned = tag.trim().toLowerCase().replaceAll(' ', '-');
    if (cleaned.isEmpty || _selectedIds.isEmpty) return;
    _items = _items.map((e) {
      if (!_selectedIds.contains(e.id)) return e;
      if (e.tags.contains(cleaned)) return e;
      return e.copyWith(tags: [...e.tags, cleaned]);
    }).toList();
    _selectedIds.clear();
    await _storage.saveItems(_items);
    notifyListeners();
  }

  Future<void> updateTemplate(NamingTemplate next) async {
    _template = next;
    await _storage.saveTemplate(next);
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    await _storage.saveThemeMode(mode);
    notifyListeners();
  }

  Future<void> loadSamples() async {
    final existingIds = _items.map((e) => e.id).toSet();
    final samples = SampleData.build()
        .where((s) => !existingIds.contains(s.id))
        .toList();
    if (samples.isNotEmpty) {
      _items = [..._items, ...samples];
      await _storage.saveItems(_items);
      notifyListeners();
    }
  }

  Future<void> clearAll() async {
    _items = [];
    _selectedIds.clear();
    clearFilters();
    await _storage.saveItems(_items);
    notifyListeners();
  }

  // --- Exports ---

  String exportCatalogJson({List<ScreenshotItem>? subset}) {
    final list = subset ?? _items;
    final payload = {
      'exportedAt': DateTime.now().toIso8601String(),
      'namingTemplate': _template.patternPreview,
      'count': list.length,
      'items': list.map((e) => e.toJson(template: _template)).toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  String generateRenameScript({List<ScreenshotItem>? subset}) {
    final list = subset ?? _items;
    final buffer = StringBuffer()
      ..writeln('#!/usr/bin/env bash')
      ..writeln('# Smart metadata rename script generated by Screenshot Organizer')
      ..writeln('# Template: ${_template.patternPreview}')
      ..writeln();
    for (final item in list) {
      final target = _template.generateFilename(item);
      buffer.writeln(
        'mv -n "${item.originalFilename}" "${item.category.slug}/$target"',
      );
    }
    return buffer.toString();
  }
}
