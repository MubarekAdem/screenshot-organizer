import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../models/screenshot_item.dart';
import 'gallery_loader.dart';
import 'metadata_parser.dart';
import 'sample_data.dart';
import 'storage_service.dart';

enum QuickFilter { all, screenshots, withGps, missingLocation, favorites }

/// Central application state that automatically indexes the device gallery,
/// merges user metadata edits, and supports filtering, sorting, and export.
class OrganizerController extends ChangeNotifier {
  OrganizerController({
    StorageService? storage,
    GalleryLoader? galleryLoader,
  })  : _storage = storage ?? StorageService(),
        _gallery = galleryLoader ?? GalleryLoader();

  final StorageService _storage;
  final GalleryLoader _gallery;

  List<ScreenshotItem> _items = [];
  final Map<String, ScreenshotItem> _savedEditsById = {};
  NamingTemplate _template = const NamingTemplate();
  ThemeMode _themeMode = ThemeMode.system;

  bool _isLoading = true;
  bool _isImporting = false;
  bool _isLoadingMore = false;
  bool _isScanningGps = false;
  bool _isGridView = true;

  GalleryAccessState _galleryAccess = GalleryAccessState.unsupported;
  int _galleryPage = 0;
  int _totalDevicePhotos = 0;
  bool _hasMoreGallery = false;

  String _searchQuery = '';
  QuickFilter _quickFilter = QuickFilter.all;
  ScreenshotCategory? _selectedCategory;
  String? _selectedApp;
  String? _selectedAlbum;
  String? _selectedLocationKey;
  SortOption _sortOption = SortOption.newest;

  final Set<String> _selectedIds = {};
  final Set<String> _enrichingIds = {};

  List<ScreenshotItem> get allItems => List.unmodifiable(_items);
  NamingTemplate get template => _template;
  ThemeMode get themeMode => _themeMode;
  bool get isLoading => _isLoading;
  bool get isImporting => _isImporting;
  bool get isLoadingMore => _isLoadingMore;
  bool get isScanningGps => _isScanningGps;
  bool get isGridView => _isGridView;
  GalleryAccessState get galleryAccess => _galleryAccess;
  bool get isGallerySupported => _gallery.isSupported;
  int get totalDevicePhotos => _totalDevicePhotos;
  bool get hasMoreGallery => _hasMoreGallery;

  String get searchQuery => _searchQuery;
  QuickFilter get quickFilter => _quickFilter;
  ScreenshotCategory? get selectedCategory => _selectedCategory;
  String? get selectedApp => _selectedApp;
  String? get selectedAlbum => _selectedAlbum;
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
    if (saved != null) {
      for (final item in saved) {
        _savedEditsById[item.id] = item;
      }
    }

    if (_gallery.isSupported) {
      await _loadDeviceGallery(requestPermission: true);
    } else {
      _galleryAccess = GalleryAccessState.unsupported;
      final seeded = await _storage.hasSeeded();
      if (saved != null) {
        _items = saved;
      } else if (!seeded) {
        _items = SampleData.build();
        await _storage.saveItems(_items);
      }
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<void> _loadDeviceGallery({required bool requestPermission}) async {
    if (requestPermission) {
      _galleryAccess = await _gallery.requestPermission();
    }
    if (_galleryAccess == GalleryAccessState.denied) {
      _items = [];
      _hasMoreGallery = false;
      _totalDevicePhotos = 0;
      return;
    }

    _galleryPage = 0;
    final pageResult = await _gallery.loadPage(
      page: 0,
      pageSize: 200,
      refreshAlbums: true,
    );
    _totalDevicePhotos = pageResult.totalCount;
    _hasMoreGallery = pageResult.hasMore;
    _items = pageResult.items.map(_mergeWithSaved).toList();

    // Also keep any manually imported non-gallery items (e.g. from Files picker).
    final importedOnly = _savedEditsById.values
        .where((s) => s.id.startsWith('imp_') && !_items.any((i) => i.id == s.id))
        .toList();
    if (importedOnly.isNotEmpty) {
      _items = [...importedOnly, ..._items];
    }

    // Background GPS scan so Places & With GPS populate automatically.
    _scanGpsInBackground(pageResult.items.take(80).toList());
  }

  ScreenshotItem _mergeWithSaved(ScreenshotItem live) {
    final saved = _savedEditsById[live.id];
    if (saved == null) return live;
    return live.copyWith(
      displayTitle: saved.displayTitle,
      category: saved.category,
      location: saved.location ?? live.location,
      sourceApp: saved.sourceApp ?? live.sourceApp,
      tags: saved.tags.isNotEmpty ? saved.tags : live.tags,
      notes: saved.notes,
      isFavorite: saved.isFavorite || live.isFavorite,
    );
  }

  Future<void> _scanGpsInBackground(List<ScreenshotItem> candidates) async {
    if (_isScanningGps || candidates.isEmpty) return;
    _isScanningGps = true;
    notifyListeners();

    var changed = false;
    try {
      for (var i = 0; i < candidates.length; i += 6) {
        final batch = candidates.skip(i).take(6).toList();
        await Future.wait(batch.map((candidate) async {
          if (candidate.hasGps || candidate.asset == null) return;
          final gps = await _gallery.fetchQuickGps(candidate.asset!);
          if (gps == null) return;
          final idx = _items.indexWhere((e) => e.id == candidate.id);
          if (idx >= 0 && !_items[idx].hasGps) {
            _items[idx] = _items[idx].copyWith(location: gps);
            changed = true;
          }
        }));
        if (changed) {
          changed = false;
          notifyListeners();
        }
      }
    } finally {
      _isScanningGps = false;
      notifyListeners();
    }
  }

  Future<void> requestGalleryAccessAndLoad() async {
    _isLoading = true;
    notifyListeners();
    await _loadDeviceGallery(requestPermission: true);
    _isLoading = false;
    notifyListeners();
  }

  Future<void> openAppSettings() => _gallery.openSettings();

  Future<void> refreshGallery() async {
    if (!_gallery.isSupported) return;
    await _loadDeviceGallery(requestPermission: true);
    notifyListeners();
  }

  Future<void> loadMoreFromGallery() async {
    if (!_gallery.isSupported || _isLoadingMore || !_hasMoreGallery) return;
    _isLoadingMore = true;
    notifyListeners();

    try {
      final nextPage = _galleryPage + 1;
      final res = await _gallery.loadPage(page: nextPage, pageSize: 200);
      _galleryPage = nextPage;
      _totalDevicePhotos = res.totalCount;
      _hasMoreGallery = res.hasMore;

      final existingIds = _items.map((e) => e.id).toSet();
      final additions = res.items
          .where((e) => !existingIds.contains(e.id))
          .map(_mergeWithSaved)
          .toList();
      _items = [..._items, ...additions];
      _scanGpsInBackground(additions.take(60).toList());
    } finally {
      _isLoadingMore = false;
      notifyListeners();
    }
  }

  /// Lazily parses full EXIF tags, GPS altitude, device make/model, and exact byte size.
  Future<void> ensureEnriched(String id) async {
    final item = getById(id);
    if (item == null || item.asset == null || item.metadataEnriched) return;
    if (_enrichingIds.contains(id)) return;
    _enrichingIds.add(id);

    try {
      final enriched = await _gallery.enrichMetadata(item);
      final idx = _items.indexWhere((e) => e.id == id);
      if (idx >= 0) {
        _items = [..._items]..[idx] = enriched;
        notifyListeners();
      }
    } finally {
      _enrichingIds.remove(id);
    }
  }

  /// Items matching current search, quick filter, category, album, app, and location filters.
  List<ScreenshotItem> get filteredItems {
    final query = _searchQuery.trim().toLowerCase();
    final result = _items.where((item) {
      if (_quickFilter == QuickFilter.screenshots && !item.isScreenshot) {
        return false;
      }
      if (_quickFilter == QuickFilter.withGps && !item.hasGps) return false;
      if (_quickFilter == QuickFilter.missingLocation && item.hasLocation) {
        return false;
      }
      if (_quickFilter == QuickFilter.favorites && !item.isFavorite) {
        return false;
      }
      if (_selectedCategory != null && item.category != _selectedCategory) {
        return false;
      }
      if (_selectedApp != null &&
          (item.sourceApp ?? 'Unknown') != _selectedApp) {
        return false;
      }
      if (_selectedAlbum != null &&
          (item.albumName ?? 'Other') != _selectedAlbum) {
        return false;
      }
      if (_selectedLocationKey != null) {
        final key = locationKeyFor(item);
        if (key != _selectedLocationKey) return false;
      }

      if (query.isNotEmpty) {
        final haystack = [
          item.displayTitle,
          item.originalFilename,
          _template.generateFilename(item),
          item.albumName ?? '',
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

  Map<String, int> get albumCounts {
    final counts = <String, int>{};
    for (final item in _items) {
      final album = (item.albumName != null && item.albumName!.trim().isNotEmpty)
          ? item.albumName!.trim()
          : 'Other';
      counts[album] = (counts[album] ?? 0) + 1;
    }
    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return {for (final e in sorted) e.key: e.value};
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

  /// Smart folders grouped by detected source app (with latest items first for thumbnail previews).
  Map<String, List<ScreenshotItem>> get groupedByApp {
    final map = <String, List<ScreenshotItem>>{};
    for (final item in _items) {
      final app = (item.sourceApp != null && item.sourceApp!.trim().isNotEmpty)
          ? item.sourceApp!.trim()
          : 'Other';
      map.putIfAbsent(app, () => []).add(item);
    }
    for (final list in map.values) {
      list.sort((a, b) => b.takenAt.compareTo(a.takenAt));
    }
    final sorted = map.entries.toList()
      ..sort((a, b) {
        if (a.key == 'Other') return 1;
        if (b.key == 'Other') return -1;
        return b.value.length.compareTo(a.value.length);
      });
    return {for (final e in sorted) e.key: e.value};
  }

  Map<String, int> get namingPatternCounts {
    final counts = <String, int>{};
    for (final item in _items) {
      final pat = item.namingPattern;
      if (pat == null || pat.trim().isEmpty) continue;
      counts[pat] = (counts[pat] ?? 0) + 1;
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

  int get totalScreenshots => _items.where((i) => i.isScreenshot).length;
  int get totalWithGps => _items.where((i) => i.hasGps).length;
  int get totalMissingLocation => _items.where((i) => !i.hasLocation).length;
  int get totalFavorites => _items.where((i) => i.isFavorite).length;
  int get totalBytes => _items.fold(0, (sum, i) => sum + i.fileSizeBytes);

  String get formattedTotalStorage {
    if (totalBytes <= 0) return 'On demand';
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

  void setAlbumFilter(String? album) {
    _selectedAlbum = album;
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
    _selectedAlbum = null;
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
        _savedEditsById[item.id] = item;
      }

      if (newlyParsed.isNotEmpty) {
        _items = [...newlyParsed, ..._items];
        importedCount = newlyParsed.length;
        await _persistEdits();
      }
    } finally {
      _isImporting = false;
      notifyListeners();
    }
    return importedCount;
  }

  Future<void> _persistEdits() async {
    if (_gallery.isSupported) {
      await _storage.saveItems(_savedEditsById.values.toList());
    } else {
      await _storage.saveItems(_items);
    }
  }

  Future<void> updateItem(ScreenshotItem updated) async {
    final idx = _items.indexWhere((e) => e.id == updated.id);
    if (idx < 0) return;
    _items = [..._items]..[idx] = updated;
    _savedEditsById[updated.id] = updated;
    await _persistEdits();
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
    _savedEditsById.remove(id);
    await _persistEdits();
    notifyListeners();
  }

  Future<void> deleteSelected() async {
    if (_selectedIds.isEmpty) return;
    for (final id in _selectedIds) {
      _savedEditsById.remove(id);
    }
    _items = _items.where((e) => !_selectedIds.contains(e.id)).toList();
    _selectedIds.clear();
    await _persistEdits();
    notifyListeners();
  }

  Future<void> assignCategoryToSelected(ScreenshotCategory category) async {
    if (_selectedIds.isEmpty) return;
    _items = _items.map((e) {
      if (!_selectedIds.contains(e.id)) return e;
      final next = e.copyWith(category: category);
      _savedEditsById[next.id] = next;
      return next;
    }).toList();
    _selectedIds.clear();
    await _persistEdits();
    notifyListeners();
  }

  Future<void> addTagToSelected(String tag) async {
    final cleaned = tag.trim().toLowerCase().replaceAll(' ', '-');
    if (cleaned.isEmpty || _selectedIds.isEmpty) return;
    _items = _items.map((e) {
      if (!_selectedIds.contains(e.id)) return e;
      if (e.tags.contains(cleaned)) return e;
      final next = e.copyWith(tags: [...e.tags, cleaned]);
      _savedEditsById[next.id] = next;
      return next;
    }).toList();
    _selectedIds.clear();
    await _persistEdits();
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
      for (final s in samples) {
        _savedEditsById[s.id] = s;
      }
      await _persistEdits();
      notifyListeners();
    }
  }

  Future<void> clearAll() async {
    _items = [];
    _selectedIds.clear();
    _savedEditsById.clear();
    clearFilters();
    await _storage.saveItems([]);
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
      ..writeln('# Auto-organize screenshots into App folders (Samsung / Xiaomi / Huawei / OPPO / Vivo / Tecno / Pixel)')
      ..writeln('# Run inside your Screenshots folder (e.g. /sdcard/DCIM/Screenshots on Samsung)')
      ..writeln('# Naming template: ${_template.patternPreview}')
      ..writeln();
    final createdDirs = <String>{};
    for (final item in list) {
      final appFolder = (item.sourceApp != null && item.sourceApp!.trim().isNotEmpty)
          ? item.sourceApp!.trim().replaceAll(RegExp(r'[^a-zA-Z0-9_\- ]+'), '').trim()
          : item.category.label;
      final dir = appFolder.isEmpty ? 'Unsorted' : appFolder;
      if (createdDirs.add(dir)) {
        buffer.writeln('mkdir -p "$dir"');
      }
      final target = _template.generateFilename(item);
      buffer.writeln('mv -n "${item.originalFilename}" "$dir/$target"');
    }
    return buffer.toString();
  }
}
