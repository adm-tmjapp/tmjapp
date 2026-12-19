import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:tmjapp/core/config/app_config.dart';
import 'package:tmjapp/core/config/app_environment.dart';
import 'package:tmjapp/features/profile/presentation/pages/legal_document_page.dart';
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tmjapp/features/profile/data/published_legal_documents_api.dart';
import 'package:tmjapp/features/profile/data/published_legal_document_repository.dart';
import 'package:tmjapp/features/profile/presentation/published_legal_document_screen.dart';

final _published = {
  'document': {
    'version': 2,
    'publishedAt': '2026-12-12T10:00:00Z',
    'blocks': [
      {
        'kind': 'h1',
        'align': 'center',
        'runs': [
          {
            'text': 'Teste documento',
            'bold': true,
            'font': 'serif',
            'size': 21
          },
          {
            'text': ' Link',
            'italic': true,
            'underline': true,
            'href': 'https://example.com/info'
          },
        ],
      },
      {
        'kind': 'ol',
        'runs': [
          {'text': 'Item publicado'}
        ],
      },
    ],
  },
};

class _TestDisk implements PublishedLegalDocumentStore {
  final data = <String, String>{};
  int writes = 0;

  @override
  Future<String?> read(String key) async => data[key];

  @override
  Future<void> write(String key, String value) async {
    data[key] = value;
    writes++;
  }
}

http.Response _response([int version = 2, String? text]) => http.Response(
      jsonEncode({
        'document': {
          'version': version,
          'publishedAt': '2026-12-12T10:00:00Z',
          'blocks': [
            {
              'kind': 'p',
              'runs': [
                {'text': text ?? 'Conteúdo publicado $version', 'bold': true},
              ]
            }
          ]
        }
      }),
      200,
      headers: const {'content-type': 'application/json; charset=utf-8'},
    );

PublishedLegalDocumentRepository _repository(
  _TestDisk disk,
  FutureOr<http.Response> Function() respond, {
  String environment = 'dev',
  String endpoint = 'https://example.test/api/',
  LegalAudience audience = LegalAudience.passenger,
}) =>
    PublishedLegalDocumentRepository(
      environment: environment,
      api: PublishedLegalDocumentsApi(
        baseUrl: endpoint,
        audience: audience,
        clientFactory: () => MockClient((_) async => respond()),
      ),
      store: disk,
    );

void main() {
  setUpAll(() {
    dotenv.testLoad(
        fileInput:
            'API_BASE_URL=https://example.test/api/\nGOOGLE_PLACES_API_KEY=not-a-real-key');
    AppConfig.initialize(AppEnvironment.dev);
  });

  test('usa rota pública por app e por tipo sem mandar token', () async {
    var calls = 0;
    final api = PublishedLegalDocumentsApi(
      baseUrl: 'https://example.test/api/v2/',
      audience: LegalAudience.passenger,
      clientFactory: () => MockClient((request) async {
        calls++;
        expect(request.method, 'GET');
        expect(request.url.toString(),
            'https://example.test/api/v2/legal-documents/passenger/usage-policy');
        expect(request.headers.keys.map((key) => key.toLowerCase()),
            isNot(contains('authorization')));
        expect(request.followRedirects, isFalse);
        return http.Response(jsonEncode(_published), 200);
      }),
    );
    expect(api.uriFor(PublishedLegalKind.terms).pathSegments.last, 'terms');
    final value = await api.fetch(PublishedLegalKind.usagePolicy);
    expect(value?.version, 2);
    expect(value?.blocks.first.runs.first.bold, true);
    expect(value?.blocks.first.runs.first.size, 21);
    expect(value?.blocks.first.runs.last.href?.host, 'example.com');
    expect(calls, 1);
  });

  test(
      'não confunde indisponibilidade, documento não publicado e resposta inválida',
      () async {
    PublishedLegalDocumentsApi forResponse(int status, String body) =>
        PublishedLegalDocumentsApi(
          baseUrl: 'https://example.test/api/',
          audience: LegalAudience.passenger,
          clientFactory: () =>
              MockClient((_) async => http.Response(body, status)),
        );
    expect(await forResponse(404, '').fetch(PublishedLegalKind.terms), isNull);
    expect(
        await forResponse(200, '{"document":null}')
            .fetch(PublishedLegalKind.terms),
        isNull);
    await expectLater(forResponse(503, '').fetch(PublishedLegalKind.terms),
        throwsFormatException);
    await expectLater(
        forResponse(200, '{"draft":{}}').fetch(PublishedLegalKind.terms),
        throwsFormatException);
    await expectLater(
        forResponse(200, 'x' * (97 * 1024)).fetch(PublishedLegalKind.terms),
        throwsFormatException);
  });

  test('recupera uma cópia válida mesmo após recriar o repositório', () async {
    final disk = _TestDisk();
    const kind = PublishedLegalKind.usagePolicy;
    final original = await _repository(disk, _response).load(kind);
    expect(original?.isCached, isFalse);
    final reopened =
        await _repository(disk, () => throw http.ClientException('offline'))
            .load(kind);
    expect(reopened?.isCached, isTrue);
    expect(reopened?.version, 2);
    expect(reopened?.publishedAt, original?.publishedAt);
    expect(reopened?.blocks.single.runs.single.text, 'Conteúdo publicado 2');
    expect(reopened?.blocks.single.runs.single.bold, isTrue);
    expect(disk.writes, 1);
  });

  test('cópia isolada por tipo, público, origem e ambiente', () async {
    final disk = _TestDisk();
    const kind = PublishedLegalKind.usagePolicy;
    http.Response offline() => http.Response('', 503);
    await _repository(disk, _response).load(kind);
    expect(await _repository(disk, offline).load(PublishedLegalKind.terms),
        isNull);
    expect(
        await _repository(disk, offline, audience: LegalAudience.driver)
            .load(kind),
        isNull);
    expect(
        await _repository(disk, offline, endpoint: 'https://other.test/api')
            .load(kind),
        isNull);
    expect(await _repository(disk, offline, environment: 'prod').load(kind),
        isNull);
    final original = disk.data.values.single;
    disk.data[disk.data.keys.single] =
        original.replaceFirst('example.test', 'foreign.test');
    expect(await _repository(disk, offline).load(kind), isNull);
  });

  test(
      'respostas ausentes ou inválidas nunca apagam a cópia e um cache '
      'corrompido é ignorado', () async {
    final disk = _TestDisk();
    const kind = PublishedLegalKind.terms;
    await _repository(disk, _response).load(kind);
    final raw = disk.data.values.single;
    for (final invalid in [
      http.Response('{"document":null}', 200),
      http.Response('{"document":{"version":3}}', 200),
      _response(2, 'Conteúdo alterado na mesma versão'),
      _response(3, '\u200B\uFEFF'),
      http.Response('x' * (97 * 1024), 200),
      http.Response('', 404),
    ]) {
      final result = await _repository(disk, () => invalid).load(kind);
      expect(result?.isCached, isTrue);
      expect(result?.version, 2);
      expect(disk.data.values.single, raw);
    }
    disk.data[disk.data.keys.single] = '{truncado';
    expect(await _repository(disk, () => http.Response('', 503)).load(kind),
        isNull);
    expect((await _repository(disk, _response).load(kind))?.version, 2);
    expect(disk.writes, 2);
  });

  test(
      'texto longo e diferenciado por versão é preservado sem regressão '
      'quando a resposta antiga termina por último', () async {
    final disk = _TestDisk();
    const kind = PublishedLegalKind.terms;
    final waiting = Completer<http.Response>();
    final original = _repository(disk, () => waiting.future).load(kind);
    final long = 'a' * 79000;
    final newer = await _repository(disk, () => _response(4, long)).load(kind);
    waiting.complete(_response(3));
    final late = await original;
    expect(newer?.version, 4);
    expect(late?.version, 4);
    expect(late?.isCached, isTrue);
    expect(disk.writes, 1);
    final cached =
        await _repository(disk, () => http.Response('', 503)).load(kind);
    expect(cached?.blocks.single.runs.single.text, long);
  });

  testWidgets('offline mantém corpo e data, e retry carrega a versão nova',
      (tester) async {
    final disk = _TestDisk();
    const kind = PublishedLegalKind.terms;
    await _repository(disk, _response).load(kind);
    var responding = false;
    final repository = _repository(
        disk, () => responding ? _response(3) : http.Response('', 503));
    await tester.pumpWidget(MaterialApp(
      home: PublishedLegalDocumentScreen(
        title: 'Termos de uso',
        load: () => repository.load(kind),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('Revisão técnica 2 · Publicado em'),
        findsOneWidget);
    expect(find.textContaining('Cópia salva no aparelho'), findsOneWidget);
    expect(find.text('Termos embarcados'), findsNothing);
    responding = true;
    await tester.tap(find.text('Tentar novamente'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Revisão técnica 3 · Publicado em'),
        findsOneWidget);
    expect(find.textContaining('Cópia salva no aparelho'), findsNothing);
  });

  test('não abre ligações não HTTPS', () {
    final run = PublishedLegalRun.fromJson(
        {'text': 'Exemplo', 'href': 'http://example.com'});
    expect(run.href, isNull);
  });

  testWidgets('exibe a versão e a formatação publicada', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: PublishedLegalDocumentScreen(
        title: 'Política de Uso',
        load: () async =>
            PublishedLegalVersion.fromJson(_published['document']),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('Revisão técnica 2'), findsOneWidget);
    final rows =
        tester.widgetList<SelectableText>(find.byType(SelectableText)).toList();
    final children = rows.first.textSpan!.children!.cast<TextSpan>();
    expect(rows.first.textAlign, TextAlign.center);
    expect(children.first.text, 'Teste documento');
    expect(children.first.style?.fontWeight, FontWeight.bold);
    expect(children.first.style?.fontFamily, 'serif');
    expect(children.last.style?.fontStyle, FontStyle.italic);
    expect(children.last.recognizer, isNotNull);
    expect(rows.last.textSpan?.toPlainText(), '1.  Item publicado');
  });

  testWidgets(
      'termos sem cache mostram indisponibilidade e podem tentar de novo',
      (tester) async {
    var calls = 0;
    await tester.pumpWidget(MaterialApp(
      home: PublishedLegalDocumentScreen(
        title: 'Termos de uso',
        load: () async {
          if (++calls == 1) throw const FormatException();
          return PublishedLegalVersion.fromJson(_published['document']);
        },
      ),
    ));
    await tester.pumpAndSettle();
    expect(
        find.text('Este documento não está disponível agora.'), findsOneWidget);
    await tester.tap(find.text('Tentar novamente'));
    await tester.pumpAndSettle();
    expect(find.text('Termos embarcados'), findsNothing);
    expect(find.textContaining('Revisão técnica 2'), findsOneWidget);
  });

  testWidgets('política sem versão não exibe termos ou privacidade no lugar',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: PublishedLegalDocumentScreen(
          title: 'Política de Uso', load: () async => null),
    ));
    await tester.pumpAndSettle();
    expect(
        find.text('Este documento não está disponível agora.'), findsOneWidget);
    expect(find.text('Tentar novamente'), findsOneWidget);
    expect(find.byType(SelectableText), findsNothing);
  });
  testWidgets(
      'telas consultam termos próprios, privacidade comum e política de uso separada',
      (tester) async {
    final paths = <String>[];
    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(
          home: LegalDocumentPage(
              key: ValueKey("terms"), document: LegalDocument.terms)));
      await tester.pumpAndSettle();
      expect(find.textContaining('Revisão técnica 2'), findsOneWidget);
      await tester.pumpWidget(const MaterialApp(
          home: LegalDocumentPage(
              key: ValueKey("privacy-policy"),
              document: LegalDocument.privacy)));
      await tester.pumpAndSettle();
      expect(find.textContaining('Revisão técnica 2'), findsOneWidget);
      await tester.pumpWidget(const MaterialApp(
          home: LegalDocumentPage(
              key: ValueKey("usage-policy"),
              document: LegalDocument.usagePolicy)));
      await tester.pumpAndSettle();
      expect(find.textContaining('Revisão técnica 2'), findsOneWidget);
    },
        () => MockClient((request) async {
              paths.add(request.url.path);
              return http.Response(jsonEncode(_published), 200);
            }));
    expect(paths, [
      '/api/v2/legal-documents/passenger/terms',
      '/api/v2/legal-documents/all/privacy-policy',
      '/api/v2/legal-documents/passenger/usage-policy',
    ]);
  });
}
