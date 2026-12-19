import '../../core/services/gallery_order.dart';
import '../../shared/widgets/media_drag_move.dart';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/database/db_helper.dart';
import '../../core/services/media_service.dart';
import '../../core/services/prefs_service.dart';
import '../../core/theme/app_colors.dart';
import '../../shared/widgets/folder_tree_sheet.dart';
import '../../shared/widgets/photo_thumbnail.dart';
import '../../shared/widgets/unlock_helper.dart';
import '../../shared/widgets/folder_thumbnail.dart';
import '../../shared/widgets/design_sheet.dart';
import '../settings/settings_screen.dart';
import '../faces/face_suggest_screen.dart';
import '../photos/photo_viewer_screen.dart';
import '../photos/video_player_screen.dart';
import 'folder_detail_screen.dart';
import '../import/gallery_picker_screen.dart';
import '../../shared/widgets/cover_picker_sheet.dart';

class AlbumsScreen extends StatefulWidget {
  const AlbumsScreen({super.key});

  @override
  State<AlbumsScreen> createState() => _AlbumsScreenState();
}

class _AlbumsScreenState extends State<AlbumsScreen> {
  /// Las cargas y operaciones asíncronas pueden terminar después de que la
  /// pantalla se cierre (por ejemplo, al bloquearse la app). Ignorar esas
  /// actualizaciones evita el error "setState() called after dispose()".
  @override
  void setState(VoidCallback fn) {
    if (mounted) super.setState(fn);
  }

  final _db = DBHelper.instance;
  final _media = MediaService.instance;
  List<Map<String, dynamic>> _folders = [];
  List<Map<String, dynamic>> _photos = [];
  String _search = '';
  bool _showSearch = false;
  GridViewType _viewType = GridViewType.grid5;
  String _currentSort = 'manual';
  final _searchCtrl = TextEditingController();

  bool _selectingFolders = false;
  final Set<int> _selectedFolderIds = {};

  bool _selectingPhotos = false;
  final Set<int> _selectedPhotoIds = {};

  bool _fabOpen = false;

  bool get _isSelecting => _selectingFolders || _selectingPhotos;

  bool _narrowBorders = false;
  bool _showPhotoPreview = true;
  bool _showFolderPreview = true;

  @override
  void initState() {
    super.initState();
    _loadPrefs();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadPrefs() async {
    final gridType = await PrefsService.instance.getGridType();
    final sort = await PrefsService.instance.getSort();
    final narrowBorders = await PrefsService.instance.getNarrowBorders();
    final showPhotoPreview =
        await PrefsService.instance.getShowPhotoPreview();
    final showFolderPreview =
        await PrefsService.instance.getShowFolderPreview();
    setState(() {
      _viewType = gridType;
      _currentSort = sort;
      _narrowBorders = narrowBorders;
      _showPhotoPreview = showPhotoPreview;
      _showFolderPreview = showFolderPreview;
    });
    _applySort(_currentSort);
  }

  Future<void> _load() async {
    final folders = await _db.getRootFolders(
        search: _search.isEmpty ? null : _search);
    final enriched = await Future.wait(folders.map((f) async {
      final count = await _db.getTotalPhotoCount(f['id']);
      final subs = await _db.getSubFolders(f['id']);
      return {...f, 'total_count': count, 'sub_count': subs.length};
    }));

    final photos = _search.isEmpty
        ? await _db.getMainPhotos()
        : <Map<String, dynamic>>[];

    if (!mounted) return;
    setState(() {
      _folders = enriched;
      _photos = List<Map<String, dynamic>>.from(photos);
    });
    if (_currentSort != 'newest') await _applySort(_currentSort);
  }

  Future<int> _fileSize(String path) async {
    final f = File(path);
    return await f.exists() ? await f.length() : 0;
  }

  Future<void> _createFolder() async {
    final ctrl = TextEditingController();
    final String? name;
    try {
      name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).extension<AppColors>()!.surface,
        title: Text('Nueva carpeta',
            style: GoogleFonts.poppins(color: context.colors.textPrimary)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          style: TextStyle(color: context.colors.textPrimary),
          decoration: InputDecoration(
            hintText: 'Nombre de la carpeta',
            hintStyle: TextStyle(color: context.colors.textMuted),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: Color(0xFF3D3D3D)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: Theme.of(context).colorScheme.primary),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Cancelar',
                style: GoogleFonts.poppins(color: context.colors.textMuted)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: Text('Crear',
                style: GoogleFonts.poppins(color: Theme.of(context).colorScheme.primary)),
          ),
        ],
      ),
    );
    } finally {
      ctrl.dispose();
    }
    if (name != null && name.isNotEmpty) {
      final now = DateTime.now().millisecondsSinceEpoch;
      await _attempt(() => _db.insertFolder({
        'name': name,
        'parent_id': null,
        'created_at': now,
        'updated_at': now,
      }));
      if (mounted) _load();
    }
  }

  Future<void> _renameFolder(Map<String, dynamic> folder) async {
    final ctrl = TextEditingController(text: folder['name']);
    final String? name;
    try {
      name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).extension<AppColors>()!.surface,
        title: Text('Renombrar',
            style: GoogleFonts.poppins(color: context.colors.textPrimary)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          style: TextStyle(color: context.colors.textPrimary),
          decoration: InputDecoration(
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: Color(0xFF3D3D3D)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: Theme.of(context).colorScheme.primary),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Cancelar',
                style: GoogleFonts.poppins(color: context.colors.textMuted)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: Text('Guardar',
                style: GoogleFonts.poppins(color: Theme.of(context).colorScheme.primary)),
          ),
        ],
      ),
    );
    } finally {
      ctrl.dispose();
    }
    if (name != null && name.isNotEmpty) {
      await _attempt(() => _db.updateFolder(folder['id'] as int, {
            'name': name,
            'updated_at': DateTime.now().millisecondsSinceEpoch,
          }));
      if (mounted) _load();
    }
  }

  Future<void> _deleteFolder(Map<String, dynamic> folder) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).extension<AppColors>()!.surface,
        title: Text('Enviar carpeta a papelera',
            style: GoogleFonts.poppins(color: context.colors.textPrimary)),
        content: Text(
          '¿Enviar "${folder['name']}" y todo su contenido a la papelera?',
          style: GoogleFonts.poppins(color: context.colors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancelar',
                style: GoogleFonts.poppins(color: context.colors.textMuted)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Enviar a papelera',
                style: GoogleFonts.poppins(color: Colors.redAccent)),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await _attempt(() => _media.deleteFolder(folder['id'] as int));
      if (mounted) _load();
    }
  }

  /// Ejecuta una operación sobre la bóveda. Si falla avisa al usuario en
  /// lugar de fallar en silencio; devuelve si terminó bien.
  Future<bool> _attempt(Future<void> Function() action,
      [String failure = 'No se pudo completar la acción. Inténtalo de nuevo.']) async {
    try {
      await action();
      return true;
    } catch (e) {
      debugPrint('Operación fallida: $e');
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(failure)));
      }
      return false;
    }
  }

  void _endSelection() {
    if (!mounted) return;
    setState(() {
      _selectingFolders = false;
      _selectedFolderIds.clear();
      _selectingPhotos = false;
      _selectedPhotoIds.clear();
    });
  }

  Future<void> _moveSelectedFolders() async {
    final dest = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => FolderTreeSheet(
        excludeFolderIds: _selectedFolderIds.toList(),
      ),
    );
    if (dest == null || !mounted) return;
    final ok = await _attempt(
        () => _db.moveFolders(_selectedFolderIds.toList(),
            dest['is_root'] == true ? null : dest['id'] as int),
        'No se pudo mover: una carpeta no puede ir dentro de sí misma.');
    if (ok) _endSelection();
    if (mounted) _load();
  }

  Future<void> _deleteSelectedFolders() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).extension<AppColors>()!.surface,
        title: Text('Enviar carpetas a papelera',
            style: GoogleFonts.poppins(color: context.colors.textPrimary)),
        content: Text(
          '¿Enviar ${_selectedFolderIds.length} carpeta${_selectedFolderIds.length == 1 ? '' : 's'} y todo su contenido a la papelera?',
          style: GoogleFonts.poppins(color: context.colors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancelar',
                style: GoogleFonts.poppins(color: context.colors.textMuted)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Enviar a papelera',
                style: GoogleFonts.poppins(color: Colors.redAccent)),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    final ids = _selectedFolderIds.toList();
    await _attempt(() async {
      for (final id in ids) {
        await _media.deleteFolder(id);
      }
    });
    _endSelection();
    if (mounted) _load();
  }

  Future<void> _moveSelectedPhotos() async {
    final dest = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const FolderTreeSheet(),
    );
    if (dest == null || !mounted) return;
    final ok = await _attempt(
        () => _db.movePhotos(_selectedPhotoIds.toList(), dest['id'] as int));
    if (ok) _endSelection();
    if (mounted) _load();
  }

  Future<void> _deleteSelectedPhotos() async {
    final noTrash = await PrefsService.instance.getNoTrash();
    if (!mounted) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).extension<AppColors>()!.surface,
        title: Text('Eliminar fotos',
            style: GoogleFonts.poppins(color: context.colors.textPrimary)),
        content: Text(
          noTrash
              ? '¿Eliminar ${_selectedPhotoIds.length} foto${_selectedPhotoIds.length == 1 ? '' : 's'} permanentemente?'
              : '¿Mover ${_selectedPhotoIds.length} foto${_selectedPhotoIds.length == 1 ? '' : 's'} a la papelera?',
          style: GoogleFonts.poppins(color: context.colors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancelar',
                style: GoogleFonts.poppins(color: context.colors.textMuted)),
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

    final toDelete = _photos
        .where((p) => _selectedPhotoIds.contains(p['id']))
        .toList();

    await _attempt(() async {
      for (final p in toDelete) {
        if (noTrash) {
          await _media.deletePhoto(p);
        } else {
          await _db.moveToTrash(p);
        }
      }
    });
    _endSelection();
    if (mounted) _load();
  }

  void _toggleFolderSelect(int id) {
    setState(() {
      if (_selectedFolderIds.contains(id)) {
        _selectedFolderIds.remove(id);
        if (_selectedFolderIds.isEmpty) _selectingFolders = false;
      } else {
        _selectedFolderIds.add(id);
      }
    });
  }

  void _selectAllCurrentMode() {
    setState(() {
      if (_selectingFolders) {
        _selectedFolderIds
          ..clear()
          ..addAll(_folders.map((f) => f['id'] as int));
        return;
      }
      if (_selectingPhotos) {
        _selectedPhotoIds
          ..clear()
          ..addAll(_photos.map((p) => p['id'] as int));
      }
    });
  }

  void _togglePhotoSelect(int id) {
    setState(() {
      if (_selectedPhotoIds.contains(id)) {
        _selectedPhotoIds.remove(id);
        if (_selectedPhotoIds.isEmpty) _selectingPhotos = false;
      } else {
        _selectedPhotoIds.add(id);
      }
    });
  }

  void _showFolderMenu(Map<String, dynamic> folder, Offset offset) async {
    final selected = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
          offset.dx, offset.dy, offset.dx + 1, offset.dy + 1),
      color: context.colors.surfaceHigh,
      items: [
        PopupMenuItem(
          value: 'cover',
          child: Row(children: [
            Icon(Icons.image_outlined,
                color: context.colors.textSecondary, size: 18),
            const SizedBox(width: 10),
            Text('Elegir portada',
                style: GoogleFonts.poppins(
                    color: context.colors.textPrimary, fontSize: 13)),
          ]),
        ),
        const PopupMenuItem(
          value: 'unlock',
          child: Row(children: [
            Icon(Icons.lock_open_outlined, size: 18),
            SizedBox(width: 10),
            Text('Desbloquear todo'),
          ]),
        ),
        PopupMenuItem(
          value: 'rename',
          child: Row(children: [
            Icon(Icons.drive_file_rename_outline,
                color: context.colors.textSecondary, size: 18),
            const SizedBox(width: 10),
            Text('Renombrar',
                style: GoogleFonts.poppins(
                    color: context.colors.textPrimary, fontSize: 13)),
          ]),
        ),
        PopupMenuItem(
          value: 'delete',
          child: Row(children: [
            const Icon(Icons.delete_outline,
                color: Colors.redAccent, size: 18),
            const SizedBox(width: 10),
            Text('Eliminar',
                style: GoogleFonts.poppins(
                    color: Colors.redAccent, fontSize: 13)),
          ]),
        ),
      ],
    );
    if (!mounted) return;
    if (selected == 'cover') {
      final changed = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => CoverPickerSheet(folderId: folder['id']),
      );
      if (changed == true) _load();
    }
    if (selected == 'unlock' && mounted) {
      await confirmUnlockFolders(context, [folder['id'] as int], onDone: _load);
    }
    if (selected == 'rename') _renameFolder(folder);
    if (selected == 'delete') _deleteFolder(folder);
  }

  Future<void> _applySort(String v) async {
    _currentSort = v;

    if (v == 'manual') {
      if (!mounted) return;
      final ordered = galleryItems(_folders, _photos, manual: true);
      setState(() {
        _folders = ordered.where((item) => item['type'] == 'folder')
            .map((item) => item['data'] as Map<String, dynamic>).toList();
        _photos = ordered.where((item) => item['type'] == 'photo')
            .map((item) => item['data'] as Map<String, dynamic>).toList();
      });
      return;
    }
    if (v == 'size_desc') {
      final folderSizes = <int, int>{};
      for (final f in _folders) {
        final paths = await _db.getEncryptedPathsInFolder(f['id'] as int);
        int total = 0;
        for (final path in paths) {
          total += await _fileSize(path);
        }
        folderSizes[f['id'] as int] = total;
      }
      final photoSizes = <String, int>{};
      for (final p in _photos) {
        photoSizes[p['encrypted_path'] as String] =
            await _fileSize(p['encrypted_path'] as String);
      }
      if (!mounted) return;
      setState(() {
        _folders.sort((a, b) => (folderSizes[b['id']] ?? 0)
            .compareTo(folderSizes[a['id']] ?? 0));
        _photos.sort((a, b) => (photoSizes[b['encrypted_path']] ?? 0)
            .compareTo(photoSizes[a['encrypted_path']] ?? 0));
      });
      return;
    }

    setState(() {
      if (v == 'az') {
        _photos.sort((a, b) => compareGalleryNames(a['original_name'] ?? '', b['original_name'] ?? ''));
        _folders.sort((a, b) =>
            compareGalleryNames(a['name'] as String, b['name'] as String));
      } else if (v == 'za') {
        _photos.sort((a, b) => compareGalleryNames(b['original_name'] ?? '', a['original_name'] ?? ''));
        _folders.sort((a, b) =>
            compareGalleryNames(b['name'] as String, a['name'] as String));
      } else if (v == 'newest') {
        _photos.sort((a, b) => (b['date_added'] as int).compareTo(a['date_added'] as int));
        _folders.sort((a, b) =>
            (b['created_at'] as int).compareTo(a['created_at'] as int));
      } else if (v == 'oldest') {
        _photos.sort((a, b) => (a['date_added'] as int).compareTo(b['date_added'] as int));
        _folders.sort((a, b) =>
            (a['created_at'] as int).compareTo(b['created_at'] as int));
      }
    });
  }
void _showDesignSheet() {
  showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => DesignSheet(
      currentViewType: _viewType,
      currentSort: _currentSort,
      currentNarrowBorders: _narrowBorders,
      currentShowPhotoPreview: _showPhotoPreview,
      currentShowFolderPreview: _showFolderPreview,
      onViewChanged: (type) async {
        await PrefsService.instance.saveGridType(type);
        setState(() => _viewType = type);
      },
      onSortChanged: (sort) async {
        await PrefsService.instance.saveSort(sort);
        _applySort(sort);
      },
      onNarrowBordersChanged: (v) {
        PrefsService.instance.saveNarrowBorders(v);
        setState(() => _narrowBorders = v);
      },
      onPhotoPreviewChanged: (v) {
        PrefsService.instance.saveShowPhotoPreview(v);
        setState(() => _showPhotoPreview = v);
      },
      onFolderPreviewChanged: (v) {
        PrefsService.instance.saveShowFolderPreview(v);
        setState(() => _showFolderPreview = v);
      },
    ),
  );
}
  int get _crossAxisCount {
    switch (_viewType) {
      case GridViewType.grid3: return 3;
      case GridViewType.grid4: return 4;
      case GridViewType.grid5: return 5;
      case GridViewType.grid6: return 6;
      default: return 3;
    }
  }

  bool _isVideo(Map<String, dynamic> photo) {
    final name = (photo['original_name'] ?? '') as String;
    final ext = name.split('.').last.toLowerCase();
    return ['mp4', 'mov', 'avi', 'mkv', 'webm', '3gp', 'flv']
        .contains(ext);
  }

  bool _movingByDrag = false;
  List<Map<String, dynamic>>? _pendingOrder;
  bool get _manualOrder => _currentSort == 'manual';
  List<Map<String, dynamic>> _galleryItems() =>
      _pendingOrder ?? galleryItems(_folders, _photos, manual: _manualOrder);

  Widget _dragPhoto(Map<String, dynamic> photo, {required Widget child}) {
    final selected = _selectedPhotoIds.contains(photo['id']);
    final drag = SelectedMediaDrag(
      enabled: !_movingByDrag && !_selectingFolders && _search.isEmpty,
      onSelect: () {
        if (!mounted) return;
        setState(() {
          _selectingFolders = false;
          _selectedFolderIds.clear();
          _selectingPhotos = true;
          _selectedPhotoIds.add(photo['id'] as int);
        });
      },
      ids: selected ? _selectedPhotoIds : [photo['id'] as int],
      photo: photo, showPreview: _showPhotoPreview, child: child);
    return MediaFolderDrop(
      key: ValueKey('photo_${photo['id']}'),
      enabled: !_movingByDrag && _search.isEmpty,
      canAccept: (selection) => selection.folders || !selection.ids.contains(photo['id']),
      onDrop: (_) {},
      onReorder: (selection, after) => _reorderDragged(selection, 'photo:${photo['id']}', after),
      child: drag);
  }

  Widget _dropFolder(Map<String, dynamic> folder, {required Widget child}) {
    final selected = _selectedFolderIds.contains(folder['id']);
    return MediaFolderDrop(
      key: ValueKey('folder_${folder['id']}'),
      enabled: !_movingByDrag && _search.isEmpty,
      canAccept: (selection) => !selection.folders || !selection.ids.contains(folder['id']),
      onDrop: (selection) => _moveDraggedPhotos(selection, folder['id'] as int),
      moveIntoCenter: true,
      onReorder: (selection, after) => _reorderDragged(selection, 'folder:${folder['id']}', after),
      child: SelectedMediaDrag(
        isFolder: true,
        enabled: !_movingByDrag && !_selectingPhotos && _search.isEmpty,
        onSelect: () {
          if (!mounted) return;
          setState(() {
            _selectingPhotos = false;
            _selectedPhotoIds.clear();
            _selectingFolders = true;
            _selectedFolderIds.add(folder['id'] as int);
          });
        },
        ids: selected ? _selectedFolderIds : [folder['id'] as int],
        photo: folder, showPreview: _showFolderPreview, child: child));
  }

  Future<void> _reorderDragged(MediaDragSelection selection, String target, bool after) async {
    if (_movingByDrag || !mounted || _search.isNotEmpty) return;
    setState(() => _movingByDrag = true);
    try {
      final ordered = placeGalleryItemsAtTarget(_galleryItems(), selection.ids.toSet(),
          selection.folders, target);
      setState(() => _pendingOrder = ordered);
      await _db.saveGalleryOrder(0, ordered);
      await PrefsService.instance.saveSort('manual');
      if (mounted) setState(() => _currentSort = 'manual');
      if (mounted) await _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo guardar el orden. Intenta de nuevo.')));
      }
    } finally {
      if (mounted) setState(() { _movingByDrag = false; _pendingOrder = null; });
    }
  }
  Future<void> _moveDraggedPhotos(MediaDragSelection selection, int folderId) async {
    if (_movingByDrag || !mounted) return;
    setState(() => _movingByDrag = true);
    try {
      if (selection.folders) {
        await _db.moveFolders(selection.ids, folderId);
      } else {
        await _db.movePhotos(selection.ids, folderId);
      }
      if (!mounted) return;
      setState(() {
        if (selection.folders) _selectedFolderIds.removeAll(selection.ids);
        _selectingFolders = _selectedFolderIds.isNotEmpty;
        if (!selection.folders) _selectedPhotoIds.removeAll(selection.ids);
        _selectingPhotos = _selectedPhotoIds.isNotEmpty;
      });
      await _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo mover la selección. Revisa que el destino no sea una subcarpeta de la selección.')),
        );
      }
    } finally {
      if (mounted) setState(() { _movingByDrag = false; _pendingOrder = null; });
    }
  }
  Widget _buildGridView() {
    final spacing = _narrowBorders ? 1.0 : 2.0;
    final padding = _narrowBorders ? 1.0 : 2.0;
    final allItems = _galleryItems();

    return GridView.builder(
      padding: EdgeInsets.fromLTRB(padding, padding, padding, 100),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: _crossAxisCount,
        mainAxisSpacing: spacing,
        crossAxisSpacing: spacing,
        childAspectRatio: 0.72,
      ),
      itemCount: allItems.length,
      itemBuilder: (ctx, i) {
        final item = allItems[i];
        if (item['type'] == 'folder') {
          final folder = item['data'] as Map<String, dynamic>;
          final id = folder['id'] as int;
          return _dropFolder(folder, child: FolderThumbnail(
            key: ValueKey('folder_$id'),
            folder: folder,
            showCount: false,
            isSelected: _selectedFolderIds.contains(id),
            showPreview: _showFolderPreview,
            onTap: () {
              if (_selectingFolders) {
                _toggleFolderSelect(id);
              } else {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => FolderDetailScreen(folder: folder,showPhotoPreview: _showPhotoPreview,
      showFolderPreview: _showFolderPreview,),
                  ),
                ).then((_) => _load());
              }
            },
            onLongPress: _search.isEmpty && !_selectingPhotos ? null : () {
              setState(() {
                _selectingPhotos = false;
                _selectedPhotoIds.clear();
                _selectingFolders = true;
                _selectedFolderIds.add(id);
              });
            },
            onMenuTap: (offset) => _showFolderMenu(folder, offset),
          ));
        }

        final photo = item['data'] as Map<String, dynamic>;
        final photoId = photo['id'] as int;

        return _dragPhoto(photo, child: PhotoThumbnail(
          key: ValueKey(photo['encrypted_path']),
          photo: photo,
          isSelected: _selectedPhotoIds.contains(photoId),
          showPreview: _showPhotoPreview,
          onTap: () {
            if (_selectingPhotos) {
              _togglePhotoSelect(photoId);
            } else {
              if (_isVideo(photo)) {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => VideoPlayerScreen(
                        video: photo,
                        videos: _photos.where(_isVideo).toList()),
                  ),
                ).then((_) => _load());
              } else {
                final onlyPhotos =
                    _photos.where((p) => !_isVideo(p)).toList();
                final photoIndex = onlyPhotos.indexWhere((p) =>
                    p['encrypted_path'] == photo['encrypted_path']);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PhotoViewerScreen(
                      photos: onlyPhotos,
                      initialIndex: photoIndex >= 0 ? photoIndex : 0,
                    ),
                  ),
                ).then((_) => _load());
              }
            }
          },
          onLongPress: _search.isEmpty && !_selectingFolders ? null : () {
            setState(() {
              _selectingFolders = false;
              _selectedFolderIds.clear();
              _selectingPhotos = true;
              _selectedPhotoIds.add(photoId);
            });
          },
        ));
      },
    );
  }

  Widget _buildListView() {
    final allItems = _galleryItems();

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(0, 4, 0, 100),
      itemCount: allItems.length,
      itemBuilder: (ctx, i) {
        final item = allItems[i];
        if (item['type'] == 'folder') {
          final folder = item['data'] as Map<String, dynamic>;
          final id = folder['id'] as int;
          final isSelected = _selectedFolderIds.contains(id);
          final subs = (folder['sub_count'] as int?) ?? 0;

          return _dropFolder(folder, child: ListTile(
            tileColor: isSelected
                ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.15)
                : Colors.transparent,
            onTap: () {
              if (_selectingFolders) {
                _toggleFolderSelect(id);
              } else {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => FolderDetailScreen(
                      folder: folder,
                      showPhotoPreview: _showPhotoPreview,
                      showFolderPreview: _showFolderPreview,
                    ),
                  ),
                ).then((_) => _load());
              }
            },
            onLongPress: _search.isEmpty && !_selectingPhotos ? null : () {
              setState(() {
                _selectingPhotos = false;
                _selectedPhotoIds.clear();
                _selectingFolders = true;
                _selectedFolderIds.add(id);
              });
            },
            leading: Stack(
              children: [
                Container(
                  width: 48, height: 48,
                  decoration: BoxDecoration(
                    color: context.colors.surfaceHigh,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    subs > 0 ? Icons.folder_copy : Icons.folder,
                    color: Theme.of(context).colorScheme.primary,
                    size: 28,
                  ),
                ),
                if (isSelected)
                  Positioned.fill(
                    child: Container(
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(Icons.check,
                          color: Colors.white, size: 20),
                    ),
                  ),
              ],
            ),
            title: Text(folder['name'] as String,
                style: GoogleFonts.poppins(
                    color: context.colors.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w500)),
            trailing: GestureDetector(
              onTapDown: (d) =>
                  _showFolderMenu(folder, d.globalPosition),
              child: Icon(Icons.more_vert,
                  color: context.colors.textMuted, size: 20),
            ),
          ));
        }

        final photo = item['data'] as Map<String, dynamic>;
        final photoId = photo['id'] as int;
        final isSelected = _selectedPhotoIds.contains(photoId);

        return _dragPhoto(photo, child: ListTile(
          tileColor: isSelected
              ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.15)
              : Colors.transparent,
          onTap: () {
            if (_selectingPhotos) {
              _togglePhotoSelect(photoId);
            } else {
              if (_isVideo(photo)) {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => VideoPlayerScreen(
                        video: photo,
                        videos: _photos.where(_isVideo).toList()),
                  ),
                ).then((_) => _load());
              } else {
                final onlyPhotos =
                    _photos.where((p) => !_isVideo(p)).toList();
                final photoIndex = onlyPhotos.indexWhere((p) =>
                    p['encrypted_path'] == photo['encrypted_path']);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PhotoViewerScreen(
                      photos: onlyPhotos,
                      initialIndex: photoIndex >= 0 ? photoIndex : 0,
                    ),
                  ),
                ).then((_) => _load());
              }
            }
          },
          onLongPress: _search.isEmpty && !_selectingFolders ? null : () {
            setState(() {
              _selectingFolders = false;
              _selectedFolderIds.clear();
              _selectingPhotos = true;
              _selectedPhotoIds.add(photoId);
            });
          },
          leading: Stack(
            children: [
              _ListPhotoThumb(
                key: ValueKey('list_photo_$photoId'),
                photo: photo,
                showPreview: _showPhotoPreview,
              ),
              if (isSelected)
                Positioned.fill(
                  child: Container(
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.check,
                        color: Colors.white, size: 20),
                  ),
                ),
            ],
          ),
          title: Text(
            photo['original_name'] ?? 'Foto',
            style: GoogleFonts.poppins(color: context.colors.textPrimary, fontSize: 13),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            _formatDate(photo['date_added'] as int),
            style:
                GoogleFonts.poppins(color: context.colors.textMuted, fontSize: 11),
          ),
        ));
      },
    );
  }

  String _formatDate(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${d.day}/${d.month}/${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_isSelecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _isSelecting) {
          setState(() {
            _selectingFolders = false;
            _selectingPhotos = false;
            _selectedFolderIds.clear();
            _selectedPhotoIds.clear();
          });
        }
      },
      child: Scaffold(
        backgroundColor: context.colors.bg,
        appBar: AppBar(
          backgroundColor: context.colors.bg,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          shadowColor: Colors.transparent,
          leading: _isSelecting
              ? IconButton(
                  icon: Icon(Icons.close, color: context.colors.textPrimary),
                  onPressed: () => setState(() {
                    _selectingFolders = false;
                    _selectingPhotos = false;
                    _selectedFolderIds.clear();
                    _selectedPhotoIds.clear();
                  }),
                )
              : Padding(
                  padding: const EdgeInsets.all(12),
                  child: Icon(Icons.lock_rounded,
                      color: context.colors.textPrimary, size: 26),
                ),
          title: _isSelecting
              ? Text(
                  _selectingFolders
                      ? '${_selectedFolderIds.length} carpeta${_selectedFolderIds.length == 1 ? '' : 's'}'
                      : '${_selectedPhotoIds.length} foto${_selectedPhotoIds.length == 1 ? '' : 's'}',
                  style: GoogleFonts.poppins(
                      color: context.colors.textPrimary, fontSize: 16),
                )
              : _showSearch
                  ? TextField(
                      controller: _searchCtrl,
                      autofocus: true,
                      style: TextStyle(color: context.colors.textPrimary),
                      decoration: InputDecoration(
                        hintText: 'Buscar...',
                        hintStyle: TextStyle(color: context.colors.textMuted),
                        border: InputBorder.none,
                      ),
                      onChanged: (v) {
                        _search = v;
                        _load();
                      },
                    )
                  : const SizedBox.shrink(),
          actions: [
            if (_selectingFolders) ...[
              IconButton(
                tooltip: 'Desbloquear todo el contenido',
                icon: const Icon(Icons.lock_open_outlined),
                onPressed: _selectedFolderIds.isEmpty ? null : () =>
                    confirmUnlockFolders(context, _selectedFolderIds.toList(), onDone: () {
                      if (!mounted) return;
                      setState(() { _selectingFolders = false; _selectedFolderIds.clear(); });
                      _load();
                    }),
              ),
              IconButton(
                icon: Icon(Icons.drive_file_move_outline,
                    color: context.colors.textPrimary),
                onPressed: _selectedFolderIds.isEmpty
                    ? null
                    : _moveSelectedFolders,
              ),
              IconButton(
                icon: Icon(Icons.select_all, color: context.colors.textPrimary),
                onPressed: _selectAllCurrentMode,
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline,
                    color: Colors.redAccent),
                onPressed: _selectedFolderIds.isEmpty
                    ? null
                    : _deleteSelectedFolders,
              ),
            ] else if (_selectingPhotos) ...[
              IconButton(
                icon: Icon(Icons.drive_file_move_outline,
                    color: context.colors.textPrimary),
                onPressed: _selectedPhotoIds.isEmpty
                    ? null
                    : _moveSelectedPhotos,
              ),
              IconButton(
                icon: Icon(Icons.lock_open_outlined,
                    color: Theme.of(context).colorScheme.primary),
                onPressed: _selectedPhotoIds.isEmpty
                    ? null
                    : () async {
                        final toUnlock = _photos
                            .where((p) =>
                                _selectedPhotoIds.contains(p['id']))
                            .toList();
                        await confirmUnlock(context, toUnlock,
                            onDone: () {
                          setState(() {
                            _selectingPhotos = false;
                            _selectedPhotoIds.clear();
                          });
                          _load();
                        });
                      },
              ),
              IconButton(
                icon: Icon(Icons.select_all, color: context.colors.textPrimary),
                onPressed: _selectAllCurrentMode,
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline,
                    color: Colors.redAccent),
                onPressed: _selectedPhotoIds.isEmpty
                    ? null
                    : _deleteSelectedPhotos,
              ),
            ] else ...[
              IconButton(
                icon: Icon(Icons.face_retouching_natural,
                    color: context.colors.textPrimary),
                tooltip: 'Sugerir carpetas por rostro',
                onPressed: () {
                  Navigator.push<bool>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const FaceSuggestScreen(),
                    ),
                  ).then((_) => _load());
                },
              ),
              IconButton(
                icon: Icon(
                    _showSearch ? Icons.close : Icons.search,
                    color: context.colors.textPrimary),
                onPressed: () {
                  setState(() {
                    _showSearch = !_showSearch;
                    if (!_showSearch) {
                      _searchCtrl.clear();
                      _search = '';
                      _load();
                    }
                  });
                },
              ),
              IconButton(
                icon: Icon(Icons.tune, color: context.colors.textPrimary),
                tooltip: 'Diseño',
                onPressed: _showDesignSheet,
              ),
              IconButton(
                icon: Icon(Icons.settings, color: context.colors.textPrimary),
                tooltip: 'Configuración',
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const SettingsScreen(),
                    ),
                  ).then((_) => _load());
                },
              ),
            ],
          ],
        ),
        body: _folders.isEmpty && _photos.isEmpty
            ? Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 26),
                  margin: const EdgeInsets.symmetric(horizontal: 28),
                  decoration: BoxDecoration(
                    color: context.colors.surface,
                    border: Border.all(color: context.colors.border, width: 1),
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.06),
                        blurRadius: 18,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 82,
                        height: 82,
                        decoration: BoxDecoration(
                          color: context.colors.surfaceHigh,
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: Icon(Icons.folder_off_outlined,
                            size: 42, color: context.colors.textGhost),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        _search.isEmpty
                            ? 'Sin contenido\nToca + para crear una carpeta'
                            : 'Sin resultados para "$_search"',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.poppins(
                            color: context.colors.textFaint, fontSize: 14),
                      ),
                    ],
                  ),
                ),
              )
            : Container(
                decoration: BoxDecoration(
                  color: context.colors.bg,
                ),
                child: Column(children: [
                  Expanded(child: _viewType == GridViewType.list
                    ? _buildListView() : _buildGridView()),
                ]),
              ),
        floatingActionButton: _isSelecting
            ? null
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (_fabOpen) ...[
                    AnimatedScale(
                      duration: const Duration(milliseconds: 180),
                      scale: 1,
                      curve: Curves.easeOutBack,
                      child: _MiniFab(
                        icon: Icons.create_new_folder_outlined,
                        color: Colors.black,
                        background: Colors.white,
                        label: 'Carpeta',
                        onTap: () {
                          setState(() => _fabOpen = false);
                          _createFolder();
                        },
                      ),
                    ),
                    const SizedBox(height: 12),
                    AnimatedScale(
                      duration: const Duration(milliseconds: 220),
                      scale: 1,
                      curve: Curves.easeOutBack,
                      child: _MiniFab(
                        icon: Icons.add_photo_alternate_outlined,
                        color: Colors.white,
                        background: Theme.of(context).colorScheme.primary,
                        label: 'Foto',
                        onTap: () async {
                          setState(() => _fabOpen = false);
                          final r = await Navigator.push<bool>(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  const GalleryPickerScreen(folderId: 0),
                            ),
                          );
                          if (r == true) _load();
                        },
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: _fabOpen ? 66 : 62,
                    height: _fabOpen ? 66 : 62,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.35),
                          blurRadius: 20,
                          spreadRadius: 0.5,
                        ),
                      ],
                    ),
                    child: FloatingActionButton(
                      heroTag: 'main_fab_toggle',
                      onPressed: () => setState(() => _fabOpen = !_fabOpen),
                      backgroundColor: Theme.of(context).colorScheme.primary,
                      shape: const CircleBorder(),
                      elevation: 0,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 180),
                        transitionBuilder: (child, animation) => ScaleTransition(
                          scale: animation,
                          child: child,
                        ),
                        child: Icon(
                          _fabOpen ? Icons.close : Icons.add,
                          key: ValueKey(_fabOpen),
                          color: Colors.white,
                          size: 30,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _MiniFab extends StatelessWidget {
  final IconData icon;
  final Color color;
  final Color background;
  final String label;
  final VoidCallback onTap;

  const _MiniFab({
    required this.icon,
    required this.color,
    required this.background,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Colors.white.withValues(alpha: 0.14), width: 1),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.12),
                blurRadius: 12,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: color, size: 18),
              const SizedBox(width: 8),
              Text(
                label,
                style: GoogleFonts.poppins(
                  color: color,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Miniatura en lista ───────────────────────────────────────
class _ListPhotoThumb extends StatefulWidget {
  final Map<String, dynamic> photo;
  final bool showPreview;
  const _ListPhotoThumb(
      {super.key, required this.photo, this.showPreview = true});

  @override
  State<_ListPhotoThumb> createState() => _ListPhotoThumbState();
}

class _ListPhotoThumbState extends State<_ListPhotoThumb> {
  Uint8List? _bytes;
  int _version = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_ListPhotoThumb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.photo['encrypted_path'] != widget.photo['encrypted_path'] ||
        oldWidget.showPreview != widget.showPreview) {
      _load();
    }
  }

  void _load() {
    final version = ++_version;
    _bytes = null;
    if (!widget.showPreview) return;
    MediaService.instance
        .getPhotoThumbnail(widget.photo['encrypted_path'])
        .then((b) {
      if (mounted && version == _version) setState(() => _bytes = b);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 48, height: 48,
      decoration: BoxDecoration(
        color: context.colors.surfaceHigh,
        borderRadius: BorderRadius.circular(8),
      ),
      clipBehavior: Clip.antiAlias,
      child: widget.showPreview && _bytes != null
          ? Image.memory(_bytes!, fit: BoxFit.cover)
          : Icon(Icons.photo, color: context.colors.textFaint, size: 24),
    );
  }
}
