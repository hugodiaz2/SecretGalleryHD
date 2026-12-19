import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:secret_gallery/features/import/gallery_picker_screen.dart';

void main() {
  testWidgets('import overlay stays centered on small screens', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 480));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      const MaterialApp(
        home: ImportingOverlay(current: 7, total: 120),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    final icon = find.byIcon(Icons.shield_outlined);
    expect(icon, findsOneWidget);
    expect(tester.getCenter(icon).dx, closeTo(160, 1));

    final block = find.byWidgetPredicate(
      (widget) => widget is Column && widget.mainAxisSize == MainAxisSize.min,
    );
    expect(block, findsOneWidget);
    final center = tester.getCenter(block);
    expect(center.dx, closeTo(160, 1));
    expect(center.dy, closeTo(240, 1));
    expect(find.text('Ocultando 7 de 120'), findsOneWidget);
  });

  testWidgets('import overlay handles a very short screen', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 320));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      const MaterialApp(
        home: ImportingOverlay(current: 12, total: 120),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.byIcon(Icons.shield_outlined), findsOneWidget);
  });

  testWidgets('import overlay can be disposed without a Flutter error',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: ImportingOverlay(current: 3, total: 10),
      ),
    );
    await tester.pump();
    await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
