import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:secret_gallery/shared/widgets/unlock_helper.dart';

void main() {
  testWidgets('folder unlock dialog fits a narrow screen', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 480));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    late Future<bool> unlock;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () {
                unlock = confirmUnlock(
                  context,
                  const [
                    {'id': 1},
                  ],
                  preserveFolders: true,
                );
              },
              child: const Text('Abrir'),
            ),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Desbloquear carpetas'), findsOneWidget);
    expect(find.text('Cancelar'), findsOneWidget);
    expect(find.text('Que se quede'), findsOneWidget);
    expect(find.text('Eliminar'), findsOneWidget);

    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(await unlock, isFalse);
  });
}
