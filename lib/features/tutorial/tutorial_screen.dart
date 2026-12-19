import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/services/prefs_service.dart';
import '../../core/theme/app_colors.dart';

class TutorialScreen extends StatefulWidget {
  final bool automatic;
  const TutorialScreen({super.key, this.automatic = false});

  @override
  State<TutorialScreen> createState() => _TutorialScreenState();
}

class _TutorialScreenState extends State<TutorialScreen>
    with TickerProviderStateMixin {
  final _pageController = PageController();
  Timer? _timer;
  late final AnimationController _floatController;
  late final Animation<double> _floatAnimation;
  int _page = 0;

  static const _pages = [
    (
      icon: Icons.add_photo_alternate_rounded,
      title: 'Agrega fotos y videos',
      detail:
          'Abre +, elige Fotos o Videos y entra a un álbum para proteger lo que quieras.',
      accent: Color(0xFF3B82F6),
    ),
    (
      icon: Icons.select_all_rounded,
      title: 'Selecciona rápido',
      detail:
          'Toca varios archivos o mantén presionado y arrastra para elegir muchos a la vez.',
      accent: Color(0xFF8B5CF6),
    ),
    (
      icon: Icons.drive_file_move_outline,
      title: 'Organiza por carpetas',
      detail:
          'Crea carpetas y mueve fotos dentro. También puedes pedir sugerencias inteligentes.',
      accent: Color(0xFF14B8A6),
    ),
    (
      icon: Icons.lock_outline_rounded,
      title: 'Oculta y protege',
      detail:
          'Pulsa Ocultar. Los archivos originales pueden eliminarse y quedarán cifrados en tu bóveda.',
      accent: Color(0xFFEC4899),
    ),
  ];

  @override
  void initState() {
    super.initState();
    _floatController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    )..repeat(reverse: true);
    _floatAnimation =
        CurvedAnimation(parent: _floatController, curve: Curves.easeInOut);
    _timer = Timer.periodic(const Duration(milliseconds: 2600), (_) {
      if (!mounted) return;
      final next = (_page + 1) % _pages.length;
      _pageController.animateToPage(
        next,
        duration: const Duration(milliseconds: 520),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _floatController.dispose();
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    await PrefsService.instance.markTutorialCompleted();
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _finish();
      },
      child: Scaffold(
        backgroundColor: colors.bg,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Cerrar',
                      onPressed: _finish,
                      icon: Icon(Icons.close, color: colors.textPrimary),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: _finish,
                      child: Text(
                        'Omitir',
                        style: GoogleFonts.poppins(
                          color: colors.textSecondary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: _pages.length,
                  onPageChanged: (index) {
                    setState(() => _page = index);
                  },
                  itemBuilder: (context, index) =>
                      _buildPage(context, _pages[index], index),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(
                        _pages.length,
                        (index) => AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          width: _page == index ? 24 : 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: _page == index
                                ? _pages[index].accent
                                : colors.textGhost,
                            borderRadius: BorderRadius.circular(20),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: FilledButton(
                        onPressed: _page == _pages.length - 1
                            ? _finish
                            : () => _pageController.nextPage(
                                  duration: const Duration(milliseconds: 420),
                                  curve: Curves.easeOutCubic,
                                ),
                        style: FilledButton.styleFrom(
                          backgroundColor: _pages[_page].accent,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: Text(
                          _page == _pages.length - 1 ? 'Empezar' : 'Siguiente',
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPage(
      BuildContext context,
      ({IconData icon, String title, String detail, Color accent}) page,
      int index) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AnimatedBuilder(
            animation: _floatAnimation,
            builder: (context, child) {
              final offset = (_floatAnimation.value - 0.5) * 10;
              return Transform.translate(
                offset: Offset(0, offset),
                child: child,
              );
            },
            child: _TutorialIllustration(
              icon: page.icon,
              accent: page.accent,
              page: index,
            ),
          ),
          const SizedBox(height: 28),
          Text(
            page.title,
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(
              color: colors.textPrimary,
              fontSize: 23,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            page.detail,
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(
              color: colors.textSecondary,
              fontSize: 14,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _TutorialIllustration extends StatelessWidget {
  final IconData icon;
  final Color accent;
  final int page;

  const _TutorialIllustration({
    required this.icon,
    required this.accent,
    required this.page,
  });

  @override
  Widget build(BuildContext context) {
    final surface = context.colors.surface;
    return Container(
      width: 260,
      height: 260,
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(36),
        border: Border.all(color: accent.withValues(alpha: 0.35), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: 0.18),
            blurRadius: 28,
            spreadRadius: 2,
          ),
        ],
      ),
      padding: const EdgeInsets.all(18),
      child: Stack(
        alignment: Alignment.center,
        children: [
          GridView.builder(
            physics: const NeverScrollableScrollPhysics(),
            itemCount: 9,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
            ),
            itemBuilder: (_, index) => AnimatedContainer(
              duration: Duration(milliseconds: 380 + index * 35),
              decoration: BoxDecoration(
                color: page == 1 && index % 3 != 1
                    ? accent.withValues(alpha: 0.25)
                    : accent.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: page == 1 && index % 3 != 1
                      ? accent
                      : accent.withValues(alpha: 0.25),
                ),
              ),
              child: index == 4 ? Icon(icon, color: accent, size: 34) : null,
            ),
          ),
          if (page == 1)
            Positioned(
              bottom: 8,
              right: 8,
              child: Container(
                width: 42,
                height: 42,
                decoration: const BoxDecoration(
                  color: Color(0xFF2563EB),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.check, color: Colors.white),
              ),
            ),
          if (page == 2)
            Positioned(
              bottom: 10,
              right: 10,
              child: Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: accent,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.folder, color: Colors.white),
              ),
            ),
          if (page == 3)
            Positioned(
              bottom: 12,
              right: 12,
              child: Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: accent,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.lock, color: Colors.white),
              ),
            ),
        ],
      ),
    );
  }
}
