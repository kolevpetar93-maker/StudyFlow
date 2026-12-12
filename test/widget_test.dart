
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
}
