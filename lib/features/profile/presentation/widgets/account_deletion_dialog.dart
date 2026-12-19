import 'package:flutter/material.dart';

class AccountDeletionDialog extends StatelessWidget {
  const AccountDeletionDialog({super.key});

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Solicitar exclusão da conta'),
        content: const SingleChildScrollView(
          child: Text(
            'Após a exclusão, alguns dados pessoais poderão ser mantidos pelo '
            'tempo necessário para cumprir obrigações legais ou regulatórias e '
            'resolver pendências relacionadas à conta.\n\n'
            'Continuar abre o suporte para orientar a solicitação. '
            'Sua conta não é excluída nesta etapa.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Abrir suporte'),
          ),
        ],
      );
}
