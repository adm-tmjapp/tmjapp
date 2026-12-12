import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tmjapp/features/profile/presentation/widgets/account_deletion_dialog.dart';

void main() {
  testWidgets('shows retention before directing the user to support',
      (tester) async {
    bool? result;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
          builder: (context) => Scaffold(
                  body: TextButton(
                onPressed: () async {
                  result = await showDialog<bool>(
                      context: context,
                      builder: (_) => const AccountDeletionDialog());
                },
                child: const Text('Solicitar'),
              ))),
    ));
    await tester.tap(find.text('Solicitar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('alguns dados pessoais poderão ser mantidos'),
        findsOneWidget);
    expect(find.textContaining('Sua conta não é excluída nesta etapa.'),
        findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(result, false);
    await tester.tap(find.text('Solicitar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Abrir suporte'));
    await tester.pumpAndSettle();
    expect(result, true);
  });
}
