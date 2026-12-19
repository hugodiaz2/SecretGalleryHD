import 'dart:io';

import 'about_screen.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/database/db_helper.dart';
import '../../core/services/prefs_service.dart';
import '../../core/services/theme_service.dart';
import '../../core/services/security_channel.dart';
import '../../core/theme/app_colors.dart';
import 'package:screen_brightness/screen_brightness.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import '../trash/trash_screen.dart';
import '../intruders/intruder_screen.dart';
import '../lock/access_method_screen.dart';
import '../backup/backup_screen.dart';
import '../tutorial/tutorial_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  /// Las cargas y operaciones asíncronas pueden terminar después de que la
  /// pantalla se cierre (por ejemplo, al bloquearse la app). Ignorar esas
  /// actualizaciones evita el error "setState() called after dispose()".
  @override
  void setState(VoidCallback fn) {
    if (mounted) super.setState(fn);
  }

  bool _loading = true;

  // Toggles
  bool _closeOnMinimize = false;
  bool _intruderSelfie = false;
  bool _preventScreenshot = false;
  bool _keepScreenOn = false;
  bool _maximizeBrightness = false;
  bool _maximizeImages = false;
  bool _noTrash = false;
  bool _darkMode = true;
  bool _camouflageMode = false;
  AuthMethod _authMethod = AuthMethod.pin;

  // Stats
  int _totalPhotos = 0;
  int _totalVideos = 0;
  int _vaultSizeBytes = 0;
  bool _vaultSizeLoading = true;
  bool _vaultSizeError = false;
  int _trashCount = 0;
  int _intruderCount = 0;

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    final prefs = await PrefsService.instance.loadAll();
    final db = DBHelper.instance;

    // Stats reales
    final allPhotos = await db.getAllPhotos();
    final trash = await db.getTrashCount();
    final intruders = await db.getIntruderCount();
    final authMethod = await PrefsService.instance.getAuthMethod();
    int photos = 0;
    int videos = 0;
    for (final p in allPhotos) {
      final name = (p['original_name'] ?? '') as String;
      final ext = name.split('.').last.toLowerCase();
      if (['mp4', 'mov', 'avi', 'mkv', 'webm', '3gp', 'flv'].contains(ext)) {
        videos++;
      } else {
        photos++;
      }
    }

    if (!mounted) return;
    setState(() {
      _closeOnMinimize = prefs['closeOnMinimize'] as bool;
      _intruderSelfie = prefs['intruderSelfie'] as bool;
      _preventScreenshot = prefs['preventScreenshot'] as bool;
      _keepScreenOn = prefs['keepScreenOn'] as bool;
      _maximizeBrightness = prefs['maxBrightness'] as bool;
      _maximizeImages = prefs['maximizeImages'] as bool;
      _noTrash = prefs['noTrash'] as bool;
      _darkMode = prefs['darkMode'] as bool;
      _camouflageMode = prefs['camouflageMode'] as bool;
      _authMethod = authMethod;
      _totalPhotos = photos;
      _totalVideos = videos;
      _intruderCount = intruders;
      _trashCount = trash;
      _loading = false;
    });
    await _calculateVaultSize(allPhotos);
  }

  Future<void> _calculateVaultSize(
      List<Map<String, dynamic>> photos) async {
    if (mounted) {
      setState(() {
        _vaultSizeLoading = true;
        _vaultSizeError = false;
      });
    }

    try {
      var totalBytes = 0;
      for (final photo in photos) {
        final file = File(photo['encrypted_path'] as String);
        if (await file.exists()) totalBytes += await file.length();
      }
      if (!mounted) return;
      setState(() {
        _vaultSizeBytes = totalBytes;
        _vaultSizeLoading = false;
      });
    } catch (e) {
      debugPrint('No se pudo calcular el peso de fotos y videos: $e');
      if (!mounted) return;
      setState(() {
        _vaultSizeLoading = false;
        _vaultSizeError = true;
      });
    }
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    const units = ['KB', 'MB', 'GB', 'TB', 'PB'];
    var size = bytes.toDouble();
    var unitIndex = -1;
    do {
      size /= 1024;
      unitIndex++;
    } while (size >= 1024 && unitIndex < units.length - 1);
    return '${size.toStringAsFixed(1)} ${units[unitIndex]}';
  }

  Future<void> _toggle(String key, bool value) async {
    try {
      await _applyToggle(key, value);
    } catch (e) {
      debugPrint('No se pudo cambiar el ajuste $key: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('No se pudo guardar el ajuste. Inténtalo de nuevo.')));
      }
    }
  }

  Future<void> _applyToggle(String key, bool value) async {
    switch (key) {
      case 'closeOnMinimize':
        await PrefsService.instance.saveCloseOnMinimize(value);
        setState(() => _closeOnMinimize = value);
        break;
      case 'intruderSelfie':
        if (value) {
          final status = await Permission.camera.request();
          if (!status.isGranted) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  backgroundColor: Theme.of(context)
                      .extension<AppColors>()!
                      .surface,
                  content: Text(
                    'Se necesita permiso de cámara para esta función',
                    style: GoogleFonts.poppins(color: context.colors.textPrimary),
                  ),
                ),
              );
            }
            return;
          }
        }
        await PrefsService.instance.saveIntruderSelfie(value);
        setState(() => _intruderSelfie = value);
        break;
      case 'preventScreenshot':
  await PrefsService.instance.savePreventScreenshot(value);
  await SecurityChannel.setSecure(value);
  setState(() => _preventScreenshot = value);
  break;
      case 'keepScreenOn':
  await PrefsService.instance.saveKeepScreenOn(value);
  if (value) {
    await WakelockPlus.enable();
  } else {
    await WakelockPlus.disable();
  }
  setState(() => _keepScreenOn = value);
  break;
      case 'maxBrightness':
  await PrefsService.instance.saveMaxBrightness(value);
  if (value) {
    await ScreenBrightness().setApplicationScreenBrightness(1.0);
  } else {
    await ScreenBrightness().resetApplicationScreenBrightness();
  }
  setState(() => _maximizeBrightness = value);
  break;
      case 'maximizeImages':
        await PrefsService.instance.saveMaximizeImages(value);
        setState(() => _maximizeImages = value);
        break;
      case 'noTrash':
        await PrefsService.instance.saveNoTrash(value);
        setState(() => _noTrash = value);
        break;
      case 'darkMode':
        await ThemeService.instance.setDarkMode(value);
        setState(() => _darkMode = value);
        break;
      case 'camouflageMode':
        await PrefsService.instance.saveCamouflageMode(value);
        setState(() => _camouflageMode = value);
        break;
    }
  }

  String _authMethodLabel(AuthMethod m) {
    switch (m) {
      case AuthMethod.pin:
        return 'PIN · toca para cambiar';
      case AuthMethod.password:
        return 'Contraseña · toca para cambiar';
      case AuthMethod.fingerprint:
        return 'Huella dactilar · toca para cambiar';
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        backgroundColor: context.colors.bg,
        body: Center(
            child: CircularProgressIndicator(color: Theme.of(context).colorScheme.primary)),
      );
    }

    return Scaffold(
      backgroundColor: context.colors.bg,
      appBar: AppBar(
        backgroundColor: context.colors.bg,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: context.colors.textPrimary),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text('Configuración',
            style: GoogleFonts.poppins(
                color: context.colors.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w600)),
      ),
      body: ListView(
        children: [
          // ── ESTADÍSTICAS ──────────────────────────────
          _buildStatsCard(),
          const SizedBox(height: 8),

          // ── PAPELERA ──────────────────────────────────
          _buildSectionHeader('Papelera'),
          _buildTile(
            icon: Icons.delete_outline,
            iconColor: Colors.redAccent,
            title: 'Papelera',
            subtitle: '$_trashCount archivos eliminados',
            trailing: Icon(Icons.chevron_right,
                color: context.colors.textMuted),
            onTap: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => const TrashScreen()),
              );
              _loadAll(); // recargar stats al volver
            },
          ),
          const SizedBox(height: 8),

          // ── RESPALDO ───────────────────────────────────
          _buildSectionHeader('Respaldo'),
          _buildTile(
            icon: Icons.cloud_upload_outlined,
            iconColor: Colors.teal,
            title: 'Exportar / restaurar respaldo',
            subtitle: 'Guarda tu bóveda en Drive, tu PC, etc.',
            trailing: Icon(Icons.chevron_right,
                color: context.colors.textMuted),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const BackupScreen()),
              );
            },
          ),
          const SizedBox(height: 8),

          // ── SEGURIDAD ─────────────────────────────────
          _buildSectionHeader('Seguridad'),
          _buildTile(
            icon: Icons.security,
            iconColor: Colors.blue,
            title: 'Métodos de acceso',
            subtitle: _authMethodLabel(_authMethod),
            trailing: Icon(Icons.chevron_right,
                color: context.colors.textMuted),
            onTap: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => const AccessMethodScreen(
                        mode: AccessMethodScreenMode.manage)),
              );
              _loadAll();
            },
          ),
          _buildSwitchTile(
            icon: Icons.minimize,
            iconColor: Colors.orange,
            title: 'Cerrar al minimizar',
            subtitle: 'Termina la app por completo al minimizarse',
            value: _closeOnMinimize,
            onChanged: (v) => _toggle('closeOnMinimize', v),
          ),
          _buildSwitchTile(
            icon: Icons.camera_front_outlined,
            iconColor: Colors.green,
            title: 'Selfie para intrusos',
            subtitle: 'Toma foto al ingresar PIN incorrecto 3 veces',
            value: _intruderSelfie,
            onChanged: (v) => _toggle('intruderSelfie', v),
          ),
          _buildTile(
            icon: Icons.photo_camera_back_outlined,
            iconColor: Colors.green,
            title: 'Selfies capturadas',
            subtitle: '$_intruderCount captura${_intruderCount == 1 ? '' : 's'}',
            trailing:
                Icon(Icons.chevron_right, color: context.colors.textMuted),
            onTap: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const IntruderScreen()),
              );
              _loadAll();
            },
          ),
          const SizedBox(height: 8),

          // ── CAMUFLAJE ─────────────────────────────────
          _buildSectionHeader('Camuflaje'),
          _buildSwitchTile(
            icon: Icons.calculate_outlined,
            iconColor: Colors.indigo,
            title: 'Modo camuflaje',
            subtitle: 'La app se abre como una calculadora',
            value: _camouflageMode,
            onChanged: (v) async {
              if (v) {
                final confirm = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    backgroundColor:
                        Theme.of(context).extension<AppColors>()!.surface,
                    title: Text('¿Activar modo camuflaje?',
                        style: GoogleFonts.poppins(
                            color: context.colors.textPrimary)),
                    content: Text(
                      'La app se mostrará como una calculadora normal. '
                      'Para entrar a la galería, escribe tu PIN en la '
                      'calculadora como si fuera un número y presiona "=".',
                      style: GoogleFonts.poppins(
                          color: context.colors.textSecondary),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: Text('Cancelar',
                            style: GoogleFonts.poppins(
                                color: context.colors.textMuted)),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: Text('Activar',
                            style: GoogleFonts.poppins(
                                color: Theme.of(context)
                                    .colorScheme
                                    .primary)),
                      ),
                    ],
                  ),
                );
                if (confirm == true) _toggle('camouflageMode', true);
              } else {
                _toggle('camouflageMode', false);
              }
            },
          ),
          const SizedBox(height: 8),

          // ── DISEÑO ────────────────────────────────────
          _buildSectionHeader('Diseño y estilo'),
          _buildSwitchTile(
            icon: Icons.dark_mode_outlined,
            iconColor: Colors.blueGrey,
            title: 'Modo oscuro',
            subtitle: 'Interfaz con fondo oscuro',
            value: _darkMode,
            onChanged: (v) => _toggle('darkMode', v),
          ),
          _buildTile(
            icon: Icons.palette_outlined,
            iconColor: Colors.pink,
            title: 'Paleta de colores',
            subtitle: 'Personaliza los colores de la app',
            trailing: Icon(Icons.chevron_right,
                color: context.colors.textMuted),
            onTap: _showColorPicker,
          ),
          const SizedBox(height: 8),

          // ── AJUSTES AVANZADOS ─────────────────────────
          _buildSectionHeader('Ajustes avanzados'),
          _buildSwitchTile(
            icon: Icons.security,
            iconColor: Colors.red,
            title: 'Evitar espionaje',
            subtitle: 'Bloquea capturas de pantalla',
            value: _preventScreenshot,
            onChanged: (v) => _toggle('preventScreenshot', v),
          ),
          _buildSwitchTile(
            icon: Icons.screen_lock_rotation,
            iconColor: Colors.teal,
            title: 'Mantener pantalla encendida',
            subtitle: 'No apaga la pantalla al ver fotos/videos',
            value: _keepScreenOn,
            onChanged: (v) => _toggle('keepScreenOn', v),
          ),
          _buildSwitchTile(
            icon: Icons.brightness_high_outlined,
            iconColor: Colors.amber,
            title: 'Maximizar brillo',
            subtitle: 'Brillo al máximo al abrir la app',
            value: _maximizeBrightness,
            onChanged: (v) => _toggle('maxBrightness', v),
          ),
          _buildSwitchTile(
            icon: Icons.fit_screen,
            iconColor: Colors.cyan,
            title: 'Maximizar visualización',
            subtitle:
                'Ajusta imágenes de baja resolución a pantalla completa',
            value: _maximizeImages,
            onChanged: (v) => _toggle('maximizeImages', v),
          ),
          _buildSwitchTile(
            icon: Icons.delete_forever_outlined,
            iconColor: Colors.deepOrange,
            title: 'Sin papelera',
            subtitle: 'Elimina archivos permanentemente sin papelera',
            value: _noTrash,
            onChanged: (v) async {
              if (v) {
                final confirm = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    backgroundColor: Theme.of(context).extension<AppColors>()!.surface,
                    title: Text('¿Sin papelera?',
                        style:
                            GoogleFonts.poppins(color: context.colors.textPrimary)),
                    content: Text(
                      'Los archivos eliminados no podrán recuperarse.',
                      style: GoogleFonts.poppins(
                          color: context.colors.textSecondary),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: Text('Cancelar',
                            style: GoogleFonts.poppins(
                                color: context.colors.textMuted)),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: Text('Activar',
                            style: GoogleFonts.poppins(
                                color: Colors.deepOrange)),
                      ),
                    ],
                  ),
                );
                if (confirm == true) _toggle('noTrash', v);
              } else {
                _toggle('noTrash', v);
              }
            },
          ),

          _buildSectionHeader('Información'),
          _buildTile(
            icon: Icons.play_circle_outline,
            iconColor: Colors.cyan,
            title: 'Tutorial de uso',
            subtitle: 'Cómo agregar, seleccionar y proteger archivos',
            trailing: Icon(Icons.chevron_right,
                color: context.colors.textMuted),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const TutorialScreen(),
              ),
            ),
          ),
          _buildTile(
            icon: Icons.info_outline,
            iconColor: Theme.of(context).colorScheme.primary,
            title: 'Acerca de',
            subtitle: 'Privacidad y cómo protegemos tus archivos',
            trailing: Icon(Icons.chevron_right, color: context.colors.textMuted),
            onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const AboutScreen())),
          ),
          const SizedBox(height: 40),
          Center(
            child: Text('Secret Gallery HD v1.0.0',
                style: GoogleFonts.poppins(
                    color: context.colors.textGhost, fontSize: 11)),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _buildStatsCard() {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Theme.of(context).colorScheme.primary, Theme.of(context).colorScheme.secondary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Archivos protegidos',
              style: GoogleFonts.poppins(
                  color: context.colors.textSecondary, fontSize: 12)),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                  child: _statItem(
                      Icons.photo_outlined, '$_totalPhotos', 'Fotos')),
              Expanded(
                  child: _statItem(Icons.videocam_outlined,
                      '$_totalVideos', 'Videos')),
              Expanded(
                  child: _statItem(Icons.delete_outline,
                      '$_trashCount', 'Papelera')),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(color: Colors.white24, height: 1),
          const SizedBox(height: 12),
          Row(
            children: [
              Icon(Icons.storage_outlined,
                  color: context.colors.textPrimary, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text('Peso de fotos y videos',
                    style: GoogleFonts.poppins(
                        color: context.colors.textSecondary, fontSize: 11)),
              ),
              if (_vaultSizeLoading)
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: context.colors.textPrimary),
                )
              else
                Text(
                  _vaultSizeError
                      ? 'No disponible'
                      : _formatBytes(_vaultSizeBytes),
                  style: GoogleFonts.poppins(
                      color: context.colors.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statItem(IconData icon, String value, String label) {
    return Column(
      children: [
        Icon(icon, color: context.colors.textPrimary, size: 24),
        const SizedBox(height: 4),
        Text(value,
            style: GoogleFonts.poppins(
                color: context.colors.textPrimary,
                fontSize: 20,
                fontWeight: FontWeight.w700)),
        Text(label,
            style: GoogleFonts.poppins(
                color: context.colors.textSecondary, fontSize: 11)),
      ],
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(title.toUpperCase(),
          style: GoogleFonts.poppins(
              color: context.colors.textMuted,
              fontSize: 10,
              fontWeight: FontWeight.w600,
              letterSpacing: 1.5)),
    );
  }

  Widget _buildTile({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required Widget trailing,
    required VoidCallback onTap,
  }) {
    return ListTile(
      tileColor: context.colors.surface,
      onTap: onTap,
      leading: Container(
        width: 38, height: 38,
        decoration: BoxDecoration(
          color: iconColor.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: iconColor, size: 20),
      ),
      title: Text(title,
          style: GoogleFonts.poppins(
              color: context.colors.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w500)),
      subtitle: Text(subtitle,
          style: GoogleFonts.poppins(
              color: context.colors.textMuted, fontSize: 11)),
      trailing: trailing,
    );
  }

  Widget _buildSwitchTile({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required bool value,
    required void Function(bool) onChanged,
  }) {
    return ListTile(
      tileColor: context.colors.surface,
      leading: Container(
        width: 38, height: 38,
        decoration: BoxDecoration(
          color: iconColor.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: iconColor, size: 20),
      ),
      title: Text(title,
          style: GoogleFonts.poppins(
              color: context.colors.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w500)),
      subtitle: Text(subtitle,
          style: GoogleFonts.poppins(
              color: context.colors.textMuted, fontSize: 11)),
      trailing: Switch(
        value: value,
        onChanged: onChanged,
        activeThumbColor: Theme.of(context).colorScheme.primary,
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return Theme.of(context).colorScheme.primary.withValues(alpha: 0.3);
          }
          return context.colors.textGhost;
        }),
      ),
    );
  }

  void _showColorPicker() {
    final colors = [
      Colors.blue, Colors.purple, Colors.teal,
      Colors.green, Colors.orange, Colors.red,
      Colors.pink, Colors.indigo,
    ];

    showModalBottomSheet(
      context: context,
      backgroundColor: context.colors.surface,
      shape: const RoundedRectangleBorder(
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          final selected = ThemeService.instance.accentColor;
          return Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Paleta de colores',
                    style: GoogleFonts.poppins(
                        color: context.colors.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text('Se aplica a toda la app al instante',
                    style: GoogleFonts.poppins(
                        color: context.colors.textMuted, fontSize: 11)),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: colors.map((color) {
                    final isSelected =
                        color.toARGB32() == selected.toARGB32();
                    return GestureDetector(
                      onTap: () async {
                        await ThemeService.instance.setAccentColor(color);
                        setSheetState(() {});
                      },
                      child: Container(
                        width: 48, height: 48,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                          border: Border.all(
                              color: isSelected
                                  ? context.colors.textPrimary
                                  : context.colors.textFaint,
                              width: isSelected ? 3 : 2),
                        ),
                        child: isSelected
                            ? const Icon(Icons.check,
                                color: Colors.white, size: 20)
                            : null,
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
              ],
            ),
          );
        },
      ),
    );
  }
}