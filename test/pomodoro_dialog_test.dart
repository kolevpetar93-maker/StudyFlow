import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/test_app.dart';

void main() {
  testWidgets('»Moj ritem« shrani trajanje brez napake ob zapiranju', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(testApp());
    await tester.pump();
    await tester.tap(find.text('Fokus'));
    await tester.pump();

    await tester.tap(find.text('Po meri'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Učenje (min)'), '1');
    await tester.tap(find.widgetWithText(FilledButton, 'Shrani'));
    // pumpAndSettle odigra celotno animacijo zapiranja dialoga, med katero
    // se je prej uporabil že sproščen TextEditingController.
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Moj ritem'), findsNothing);
    expect(find.text('01:00'), findsOneWidget);
  });
}
