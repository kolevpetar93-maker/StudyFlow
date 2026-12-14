import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/main.dart';

void main() {
  testWidgets('StudyFlow launches successfully', (WidgetTester tester) async {
    await tester.pumpWidget(const StudyFlowApp());
    await tester.pump();

    expect(find.text('StudyFlow'), findsWidgets);
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('User can navigate to Pomodoro', (WidgetTester tester) async {
    await tester.pumpWidget(const StudyFlowApp());
    await tester.pump();

    // Open the Pomodoro screen using the mobile navigation bar.
    await tester.tap(find.text('Fokus'));
    await tester.pump();

    // Verify that the Pomodoro screen is displayed.
    expect(find.text('Čas za fokus'), findsOneWidget);
  });

  testWidgets('Pomodoro stays active when switching tabs', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const StudyFlowApp());
    await tester.pump();

    await tester.tap(find.text('Fokus'));
    await tester.pump();
    expect(find.text('25:00'), findsOneWidget);

    final startButton = find.widgetWithText(FilledButton, 'Začni');
    // The timer button is below the fold on Flutter's 800x600 test surface.
    await tester.ensureVisible(startButton);
    await tester.pump();
    await tester.tap(startButton);
    await tester.pump();
    expect(find.widgetWithText(FilledButton, 'Premor'), findsOneWidget);

    await tester.tap(find.text('Danes'));
    await tester.pump();
    await tester.tap(find.text('Fokus'));
    await tester.pump();

    expect(find.widgetWithText(FilledButton, 'Premor'), findsOneWidget);
    // Cleanup: stop timer before ending the widget test.
    final pauseButton = find.widgetWithText(FilledButton, 'Premor');
    await tester.ensureVisible(pauseButton);
    await tester.pump();
    await tester.tap(pauseButton);
    await tester.pump();
  });

  testWidgets('Guest mode is explicit and no demo statistics are shown', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const StudyFlowApp());
    await tester.pump();
    // On mobile, guest mode is indicated by the profile icon's Tooltip.
    // The full 'Gostujoči način' label is shown in the desktop sidebar.
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Tooltip &&
            (widget.message?.contains('Gostujoči način') ?? false),
      ),
      findsOneWidget,
    );
    expect(find.text('7 dni'), findsNothing);
    expect(find.text('70 %'), findsNothing);
  });

  testWidgets('User can enter a custom study subject', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const StudyFlowApp());
    await tester.pump();
    await tester.tap(find.text('Fokus'));
    await tester.pump();
    final input = find.byKey(const ValueKey('focus-subject-input'));
    await tester.ensureVisible(input);
    await tester.pump();
    await tester.enterText(input, 'Biologija');
    await tester.pump();
    expect(find.text('Biologija'), findsWidgets);
  });
}
