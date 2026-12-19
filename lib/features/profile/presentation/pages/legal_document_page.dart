import 'package:flutter/material.dart';

import '../../../../core/config/app_config.dart';
import '../../data/published_legal_document_repository.dart';
import '../../data/published_legal_documents_api.dart';
import '../published_legal_document_screen.dart';

enum LegalDocument { terms, privacy, usagePolicy }

class LegalDocumentPage extends StatelessWidget {
  const LegalDocumentPage({super.key, required this.document});
  final LegalDocument document;

  @override
  Widget build(BuildContext context) {
    final (title, kind) = switch (document) {
      LegalDocument.terms => ('Termos de uso', PublishedLegalKind.terms),
      LegalDocument.privacy => (
          'Política de Privacidade',
          PublishedLegalKind.privacyPolicy
        ),
      LegalDocument.usagePolicy => (
          'Política de Uso',
          PublishedLegalKind.usagePolicy
        ),
    };
    final api = PublishedLegalDocumentsApi(
      baseUrl: AppConfig.instance.apiBaseUrl,
      audience: LegalAudience.passenger,
    );
    final repository = PublishedLegalDocumentRepository(
      api: api,
      environment: AppConfig.instance.environment.value,
    );
    return PublishedLegalDocumentScreen(
      key: ValueKey(document),
      title: title,
      load: () => repository.load(kind),
    );
  }
}
