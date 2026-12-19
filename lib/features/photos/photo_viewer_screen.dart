import 'dart:io';
import 'package:path/path.dart' as p;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/database/db_helper.dart';
import '../../core/services/media_service.dart';
import '../../core/services/prefs_service.dart';
import '../../core/services/lifecycle_guard.dart';
import '../../shared/widgets/folder_tree_sheet.dart';
import '../../shared/widgets/unlock_helper.dart';
import 'slideshow_screen.dart';
import 'video_player_screen.dart';

class PhotoViewerScreen extends StatefulWidget {
  final List<Map<String, dynamic>> photos;
  final int initialIndex;

  const PhotoViewerScreen({
    super.key,
    required this.photos,
    required this.initialIndex,
  });

  @override
  State<PhotoViewerScreen> createState() => _PhotoViewerScreenState();
}

class _PhotoViewerScreenState extends State<PhotoViewerScreen> {
  late PageController _pageController;
  late int _currentIndex;
  bool _showBars = true;

  /// Copia local: al eliminar o desbloquear una foto el visor se queda abierto
  /// y pasa a la de al lado en lugar de cerrarse.
  late final List<Map<String, dynamic>> _photos =
      List<Map<String, dynamic>>.of(widget.photos);
  late final Object? _initialId = widget.photos.isEmpty
      ? null
      : widget.photos[widget.initialIndex.clamp(0, widget.photos.length - 1)]['id'];
  bool _autoOpenDone = false;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.photos.isEmpty
        ? 0
        : widget.initialIndex.clamp(0, widget.photos.length - 1);
    _pageController = PageController(initialPage: _currentIndex);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  @override
  void dispose() {
    _pageController.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  void _toggleBars() {
    setState(() => _showBars = !_showBars);
    SystemChrome.setEnabledSystemUIMode(
      _showBars ? SystemUiMode.edgeToEdge : SystemUiMode.immersiveSticky,
    );
  }

  bool _isVideo(Map<String, dynamic> photo) {
    final name = (photo['original_name'] ?? '') as String;
    final ext = name.split('.').last.toLowerCase();
    return ['mp4', 'mov', 'avi', 'mkv', 'webm', '3gp', 'flv'].contains(ext);
  }

  /// Quita [photo] del visor y muestra la siguiente (o la anterior si era la
  /// última). Si ya no queda ninguna, cierra el visor.
  void _removeFromViewer(Map<String, dynamic> photo) {
    final index = _photos.indexWhere((p) => p['id'] == photo['id']);
    if (index < 0) return;
    if (_photos.length == 1) {
      Navigator.pop(context);
      return;
    }
    final wasLast = index == _photos.length - 1;
    setState(() {
      _photos.removeAt(index);
      _currentIndex = wasLast ? index - 1 : index;
    });
    // Al quitar la última, la página visible deja de existir.
    if (wasLast && _pageController.hasClients) {
      _pageController.jumpToPage(_currentIndex);
    }
  }

  void _openVideoPlayer(Map<String, dynamic> photo) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => VideoPlayerScreen(video: photo),
      ),
    );
  }

  /// Abre la presentación automática desde la foto actual y, al salir,
  /// deja el visor en el último elemento mostrado.
  Future<void> _startSlideshow() async {
    final lastId = await Navigator.push<Object?>(
      context,
      MaterialPageRoute(
        builder: (_) => SlideshowScreen(
          items: List<Map<String, dynamic>>.of(_photos),
          initialIndex: _currentIndex,
        ),
      ),
    );
    if (!mounted) return;
    SystemChrome.setEnabledSystemUIMode(
      _showBars ? SystemUiMode.edgeToEdge : SystemUiMode.immersiveSticky,
    );
    final index = _photos.indexWhere((p) => p['id'] == lastId);
    if (index >= 0 && index != _currentIndex && _pageController.hasClients) {
      _pageController.jumpToPage(index);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_photos.isEmpty) {
      return Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          iconTheme: const IconThemeData(color: Colors.white),
        ),
        body: const Center(
          child: Icon(Icons.broken_image, color: Colors.white24, size: 64),
        ),
      );
    }
    final currentPhoto = _photos[_currentIndex];
    final currentIsVideo = _isVideo(currentPhoto);

    // La foto ocupa toda la pantalla desde el primer momento; los controles
    // flotan encima y se ocultan con un toque.
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _toggleBars,
              child: PageView.builder(
                controller: _pageController,
                itemCount: _photos.length,
                onPageChanged: (i) => setState(() => _currentIndex = i),
                itemBuilder: (_, i) {
                  final photo = _photos[i];
                  if (_isVideo(photo)) {
                    final autoOpen =
                        !_autoOpenDone && photo['id'] == _initialId;
                    if (autoOpen) _autoOpenDone = true;
                    return _VideoThumbPage(
                      key: ValueKey('v${photo['id']}'),
                      photo: photo,
                      onPlayTap: () => _openVideoPlayer(photo),
                      autoOpen: autoOpen,
                    );
                  }
                  return _ZoomablePhoto(
                      key: ValueKey('p${photo['id']}'), photo: photo);
                },
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: _fade(_buildTopBar(currentIsVideo, currentPhoto)),
          ),
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: _fade(_buildBottomBar(currentPhoto)),
          ),
        ],
      ),
    );
  }

  Widget _fade(Widget child) => IgnorePointer(
        ignoring: !_showBars,
        child: AnimatedOpacity(
          opacity: _showBars ? 1 : 0,
          duration: const Duration(milliseconds: 180),
          child: child,
        ),
      );

  Widget _pill({required Widget child, EdgeInsets? padding}) => Container(
        padding: padding,
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(28),
        ),
        child: child,
      );

  // ── Barra superior flotante ──────────────────────────────
  Widget _buildTopBar(bool isVideo, Map<String, dynamic> photo) {
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: Row(
          children: [
            _pill(
              child: IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.white),
                onPressed: () => Navigator.pop(context),
              ),
            ),
            const Spacer(),
            if (isVideo) ...[
              _pill(
                child: IconButton(
                  icon: const Icon(Icons.play_arrow_rounded,
                      color: Colors.white),
                  tooltip: 'Reproducir',
                  onPressed: () => _openVideoPlayer(photo),
                ),
              ),
              const SizedBox(width: 8),
            ],
            _pill(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Text(
                '${_currentIndex + 1} / ${_photos.length}',
                style: GoogleFonts.poppins(color: Colors.white, fontSize: 13),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Barra de acciones inferior flotante ──────────────────
  Widget _buildBottomBar(Map<String, dynamic> photo) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        child: _pill(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Row(
            children: [
              Expanded(
                  child: _barAction(Icons.slideshow_rounded, 'Presentación',
                      _startSlideshow)),
              Expanded(
                  child: _barAction(Icons.share_outlined, 'Compartir',
                      () => _sharePhoto(photo))),
              Expanded(
                  child: _barAction(Icons.drive_file_move_outline, 'Mover',
                      () => _movePhoto(photo))),
              Expanded(
                  child: _barAction(Icons.lock_open_outlined, 'Desbloquear',
                      () => _unlockPhoto(photo))),
              Expanded(
                  child: _barAction(Icons.delete_outline, 'Eliminar',
                      () => _deletePhoto(photo))),
              Expanded(
                  child: _barAction(Icons.info_outline, 'Información',
                      () => _showInfo(photo))),
            ],
          ),
        ),
      ),
    );
  }

  Widget _barAction(IconData icon, String label, VoidCallback onTap) {
    return IconButton(
      onPressed: onTap,
      tooltip: label,
      icon: Icon(icon, color: Colors.white, size: 24),
    );
  }

  // ── Compartir ─────────────────────────────────────────────
  Future<void> _sharePhoto(Map<String, dynamic> photo) async {
    final directory =
        await (await getTemporaryDirectory()).createTemp('sg_share_');
    try {
      final name = p.basename(photo['original_name'] as String? ?? 'archivo');
      final tempFile = File(p.join(directory.path, name));
      await MediaService.instance.preparePrivateVideo(
          photo['encrypted_path'] as String, tempFile.path);
      if (!mounted) return;
      await LifecycleGuard.run(() => Share.shareXFiles([XFile(tempFile.path)]));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('No se pudo preparar el archivo para compartir.')));
      }
    } finally {
      if (await directory.exists()) await directory.delete(recursive: true);
    }
  }

  // ── Mover a carpeta ───────────────────────────────────────
  Future<void> _movePhoto(Map<String, dynamic> photo) async {
    final dest = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) =>
          FolderTreeSheet(currentFolderId: photo['folder_id'] as int?),
    );
    if (dest == null || !mounted) return;
    try {
      await DBHelper.instance
          .movePhoto(photo['id'] as int, dest['id'] as int);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('No se pudo completar la acción. Inténtalo de nuevo.')));
      }
      return;
    }
    if (mounted) Navigator.pop(context);
  }

  // ── Desbloquear ───────────────────────────────────────────
  Future<void> _unlockPhoto(Map<String, dynamic> photo) async {
    // Pregunta si eliminarla de la bóveda o que se quede.
    final removed = await confirmUnlock(context, [photo]);
    if (removed && mounted) _removeFromViewer(photo);
  }

  // ── Eliminar / papelera ───────────────────────────────────
  Future<void> _deletePhoto(Map<String, dynamic> photo) async {
    final noTrash = await PrefsService.instance.getNoTrash();
    if (!mounted) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E1E),
        title:
            Text('Eliminar', style: GoogleFonts.poppins(color: Colors.white)),
        content: Text(
          noTrash
              ? '¿Eliminar este archivo permanentemente?'
              : '¿Mover este archivo a la papelera?',
          style: GoogleFonts.poppins(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancelar',
                style: GoogleFonts.poppins(color: Colors.white38)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              noTrash ? 'Eliminar' : 'Mover a papelera',
              style: GoogleFonts.poppins(
                  color: noTrash ? Colors.redAccent : Colors.orange),
            ),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    try {
      if (noTrash) {
        await MediaService.instance.deletePhoto(photo);
      } else {
        await DBHelper.instance.moveToTrash(photo);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('No se pudo completar la acción. Inténtalo de nuevo.')));
      }
      return;
    }
    if (mounted) _removeFromViewer(photo);
  }

  // ── Información ───────────────────────────────────────────
  Future<void> _showInfo(Map<String, dynamic> photo) async {
    int sizeBytes = 0;
    try {
      sizeBytes = await File(photo['encrypted_path'] as String).length();
    } catch (_) {}
    final sizeText = sizeBytes > 1024 * 1024
        ? '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB'
        : '${(sizeBytes / 1024).toStringAsFixed(0)} KB';
    final date =
        DateTime.fromMillisecondsSinceEpoch(photo['date_added'] as int);
    final dateText =
        '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year} '
        '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';

    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1A1A1A),
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Información',
                style: GoogleFonts.poppins(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w600)),
            const SizedBox(height: 16),
            _infoRow(Icons.description_outlined, 'Nombre',
                (photo['original_name'] as String?) ?? '—'),
            _infoRow(Icons.calendar_today_outlined, 'Fecha', dateText),
            _infoRow(Icons.sd_storage_outlined, 'Tamaño', sizeText),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _infoRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(icon, color: Colors.white38, size: 18),
          const SizedBox(width: 12),
          Text(label,
              style: GoogleFonts.poppins(color: Colors.white38, fontSize: 12)),
          const Spacer(),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(color: Colors.white, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Página thumbnail de video ────────────────────────────────
class _VideoThumbPage extends StatefulWidget {
  final Map<String, dynamic> photo;
  final VoidCallback onPlayTap;
  final bool autoOpen;

  const _VideoThumbPage({
    super.key,
    required this.photo,
    required this.onPlayTap,
    this.autoOpen = false,
  });

  @override
  State<_VideoThumbPage> createState() => _VideoThumbPageState();
}

class _VideoThumbPageState extends State<_VideoThumbPage> {
  Uint8List? _thumbBytes;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadThumb();
    if (widget.autoOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onPlayTap();
      });
    }
  }

  Future<void> _loadThumb() async {
    final bytes = await MediaService.instance.getVideoThumbnail(
      widget.photo['encrypted_path'],
      widget.photo['original_name'] ?? 'video.mp4',
    );
    if (mounted) {
      setState(() {
        _thumbBytes = bytes;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = (widget.photo['original_name'] ?? 'Video') as String;
    final maxDim = MediaQuery.sizeOf(context).shortestSide *
        MediaQuery.devicePixelRatioOf(context);

    return GestureDetector(
      onTap: widget.onPlayTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Miniatura del video
          _loading
              ? const ColoredBox(color: Colors.black)
              : _thumbBytes != null
                  ? Image.memory(
                      _thumbBytes!,
                      fit: BoxFit.contain,
                      cacheWidth: maxDim > 1200 ? 1200 : maxDim.round(),
                      cacheHeight: maxDim > 1200 ? 1200 : maxDim.round(),
                      filterQuality: FilterQuality.low,
                      gaplessPlayback: true,
                    )
                  : Container(
                      color: const Color(0xFF1A1A2E),
                      child: const Center(
                        child: Icon(Icons.videocam_rounded,
                            color: Colors.white24, size: 64),
                      ),
                    ),

          // Overlay oscuro
          Container(color: Colors.black.withValues(alpha: 0.25)),

          // Botón play central
          Center(
            child: Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.black.withValues(alpha: 0.6),
                border: Border.all(color: Colors.white70, width: 2),
              ),
              child: const Icon(
                Icons.play_arrow_rounded,
                color: Colors.white,
                size: 50,
              ),
            ),
          ),

          // Nombre del video
          Positioned(
            bottom: 60,
            left: 16,
            right: 16,
            child: Text(
              name,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 13,
                shadows: [Shadow(color: Colors.black, blurRadius: 4)],
              ),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Foto con zoom ────────────────────────────────────────────
class _ZoomablePhoto extends StatefulWidget {
  final Map<String, dynamic> photo;
  const _ZoomablePhoto({super.key, required this.photo});

  @override
  State<_ZoomablePhoto> createState() => _ZoomablePhotoState();
}

class _ZoomablePhotoState extends State<_ZoomablePhoto> {
  Uint8List? _bytes;
  bool _loading = true;
  double _aspectRatio = 1.0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final bytes = await MediaService.instance
        .getPhotoBytes(widget.photo['encrypted_path']);

    if (!mounted || bytes == null) {
      if (mounted) {
        setState(() {
          _bytes = null;
          _loading = false;
        });
      }
      return;
    }

    ui.Codec? codec;
    ui.Image? image;
    try {
      codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      image = frame.image;
      final width = image.width;
      final height = image.height;
      if (width > 0 && height > 0) {
        _aspectRatio = width / height;
      }
    } catch (_) {
      _aspectRatio = 1.0;
    } finally {
      image?.dispose();
      codec?.dispose();
    }

    if (mounted) {
      setState(() {
        _bytes = bytes;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(
          child: CircularProgressIndicator(color: Colors.white30));
    }
    if (_bytes == null) {
      return const Center(
          child: Icon(Icons.broken_image, color: Colors.white24, size: 64));
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final screenRatio = constraints.maxWidth / constraints.maxHeight;
        final imageAspect = _aspectRatio > 0 ? _aspectRatio : screenRatio;

        return InteractiveViewer(
          minScale: 1.0,
          maxScale: 5.0,
          child: Center(
            child: AspectRatio(
              aspectRatio: imageAspect,
              child: RepaintBoundary(
                child: Image.memory(
                  _bytes!,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.high,
                  gaplessPlayback: true,
                  errorBuilder: (_, __, ___) => const Center(
                    child: Icon(Icons.broken_image,
                        color: Colors.white24, size: 64),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
