import 'package:firestore_tasks/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Порожня назва не закриває форму', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: TaskDialog())),
    );
    await tester.tap(find.text('Зберегти'));
    await tester.pumpAndSettle();
    expect(find.text('Уведіть назву завдання'), findsOneWidget);
    expect(find.text('Нове завдання'), findsOneWidget);
  });
}
