import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

enum GridViewType { grid3, grid4, grid5, grid6, list }

enum AuthMethod { pin, password, fingerprint }

class PrefsService {
  static final PrefsService instance = PrefsService._();
  PrefsService._();

  final _storage = const FlutterSecureStorage(
    aOptions: AndroidOptions(resetOnError: false),
  );

  // Keys
  static const _keyGrid = 'grid_view_type';
  static const _keySort = 'sort_type';
  static const _keyNarrowBorders = 'narrow_borders';
  static const _keyShowPhotoPreview = 'show_photo_preview';
  static const _keyShowFolderPreview = 'show_folder_preview';
  static const _keyCloseOnMinimize = 'close_on_minimize';
  static const _keyIntruderSelfie = 'intruder_selfie';
  static const _keyPreventScreenshot = 'prevent_screenshot';
  static const _keyKeepScreenOn = 'keep_screen_on';
  static const _keyMaxBrightness = 'max_brightness';
  static const _keyMaximizeImages = 'maximize_images';
  static const _keyNoTrash = 'no_trash';
  static const _keyDarkMode = 'dark_mode';
  static const _keyAccentColor = 'accent_color';
  static const _keyCamouflageMode = 'camouflage_mode';
  static const _keyAuthMethod = 'auth_method';
  static const _keySlideshowSeconds = 'slideshow_seconds';
  static const _keyTutorialCompleted = 'tutorial_completed';
  static const _keyTutorialVersion = 'tutorial_version';
  static const _currentTutorialVersion = 'v1';

  Future<bool> shouldShowFirstRunTutorial() async {
    final completed = await _storage.read(key: _keyTutorialCompleted);
    final version = await _storage.read(key: _keyTutorialVersion);
    return completed != 'true' || version != _currentTutorialVersion;
  }

  Future<void> markTutorialCompleted() async {
    await _storage.write(key: _keyTutorialCompleted, value: 'true');
    await _storage.write(
        key: _keyTutorialVersion, value: _currentTutorialVersion);
  }

  // ── Grid ────────────────────────────────────────────────
  Future<GridViewType> getGridType() async {
    final val = await _storage.read(key: _keyGrid);
    return GridViewType.values.firstWhere(
      (e) => e.name == val,
      orElse: () => GridViewType.grid5,
    );
  }

  Future<void> saveGridType(GridViewType type) async {
    await _storage.write(key: _keyGrid, value: type.name);
  }

  // ── Sort ────────────────────────────────────────────────
  Future<String> getSort() async {
    // Adopt the new default once, including existing installations.
    if (await _storage.read(key: 'manual_sort_default_v1') != 'true') {
      await _storage.write(key: _keySort, value: 'manual');
      await _storage.write(key: 'manual_sort_default_v1', value: 'true');
    }
    return await _storage.read(key: _keySort) ?? 'manual';
  }

  Future<void> saveSort(String sort) async {
    await _storage.write(key: _keySort, value: sort);
  }

  // ── Presentación (slideshow) ────────────────────────────
  Future<int> getSlideshowSeconds() async {
    final val = int.tryParse(await _storage.read(key: _keySlideshowSeconds) ?? '');
    return (val == null || val < 1) ? 4 : val;
  }

  Future<void> saveSlideshowSeconds(int seconds) =>
      _storage.write(key: _keySlideshowSeconds, value: seconds.toString());

  // ── Booleans ────────────────────────────────────────────
  Future<bool> _getBool(String key, {bool defaultValue = false}) async {
    final val = await _storage.read(key: key);
    if (val == null) return defaultValue;
    return val == 'true';
  }

  Future<void> _setBool(String key, bool value) async {
    await _storage.write(key: key, value: value.toString());
  }

  Future<bool> getNarrowBorders() => _getBool(_keyNarrowBorders);
  Future<void> saveNarrowBorders(bool v) => _setBool(_keyNarrowBorders, v);

  Future<bool> getShowPhotoPreview() =>
      _getBool(_keyShowPhotoPreview, defaultValue: true);
  Future<void> saveShowPhotoPreview(bool v) =>
      _setBool(_keyShowPhotoPreview, v);

  Future<bool> getShowFolderPreview() =>
      _getBool(_keyShowFolderPreview, defaultValue: true);
  Future<void> saveShowFolderPreview(bool v) =>
      _setBool(_keyShowFolderPreview, v);

  Future<bool> getCloseOnMinimize() => _getBool(_keyCloseOnMinimize);
  Future<void> saveCloseOnMinimize(bool v) =>
      _setBool(_keyCloseOnMinimize, v);

  Future<bool> getIntruderSelfie() => _getBool(_keyIntruderSelfie);
  Future<void> saveIntruderSelfie(bool v) =>
      _setBool(_keyIntruderSelfie, v);

  Future<bool> getPreventScreenshot() =>
      _getBool(_keyPreventScreenshot, defaultValue: false);
  Future<void> savePreventScreenshot(bool v) =>
      _setBool(_keyPreventScreenshot, v);

  Future<bool> getKeepScreenOn() => _getBool(_keyKeepScreenOn);
  Future<void> saveKeepScreenOn(bool v) => _setBool(_keyKeepScreenOn, v);

  Future<bool> getMaxBrightness() => _getBool(_keyMaxBrightness);
  Future<void> saveMaxBrightness(bool v) => _setBool(_keyMaxBrightness, v);

  Future<bool> getMaximizeImages() => _getBool(_keyMaximizeImages);
  Future<void> saveMaximizeImages(bool v) =>
      _setBool(_keyMaximizeImages, v);

  Future<bool> getNoTrash() => _getBool(_keyNoTrash);
  Future<void> saveNoTrash(bool v) => _setBool(_keyNoTrash, v);

  Future<bool> getDarkMode() =>
      _getBool(_keyDarkMode, defaultValue: true);
  Future<void> saveDarkMode(bool v) => _setBool(_keyDarkMode, v);

  Future<Color> getAccentColor() async {
    final val = await _storage.read(key: _keyAccentColor);
    if (val == null) return const Color(0xFF1565C0);
    return Color(int.parse(val));
  }

  Future<void> saveAccentColor(Color color) async {
    await _storage.write(
        key: _keyAccentColor, value: color.toARGB32().toString());
  }

  Future<bool> getCamouflageMode() => _getBool(_keyCamouflageMode);
  Future<void> saveCamouflageMode(bool v) =>
      _setBool(_keyCamouflageMode, v);

  Future<AuthMethod> getAuthMethod() async {
    final val = await _storage.read(key: _keyAuthMethod);
    return AuthMethod.values.firstWhere(
      (e) => e.name == val,
      orElse: () => AuthMethod.pin,
    );
  }

  Future<void> saveAuthMethod(AuthMethod method) async {
    await _storage.write(key: _keyAuthMethod, value: method.name);
  }

  // ── Cargar todos de una vez ──────────────────────────────
  Future<Map<String, dynamic>> loadAll() async {
    return {
      'gridType': await getGridType(),
      'sort': await getSort(),
      'narrowBorders': await getNarrowBorders(),
      'showPhotoPreview': await getShowPhotoPreview(),
      'showFolderPreview': await getShowFolderPreview(),
      'closeOnMinimize': await getCloseOnMinimize(),
      'intruderSelfie': await getIntruderSelfie(),
      'preventScreenshot': await getPreventScreenshot(),
      'keepScreenOn': await getKeepScreenOn(),
      'maxBrightness': await getMaxBrightness(),
      'maximizeImages': await getMaximizeImages(),
      'noTrash': await getNoTrash(),
      'darkMode': await getDarkMode(),
      'camouflageMode': await getCamouflageMode(),
    };
  }
}