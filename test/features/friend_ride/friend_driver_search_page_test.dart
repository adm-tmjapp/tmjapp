import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tmjapp/api/base_api.dart';
import 'package:tmjapp/features/friend_ride/data/datasources/friend_driver_remote_datasource.dart';
import 'package:tmjapp/features/friend_ride/domain/entities/friend_driver.dart';
import 'package:tmjapp/features/friend_ride/presentation/pages/friend_driver_search_page.dart';

const _input = '81900000000';

class _PendingFriendDriverSource extends FriendDriverRemoteDataSource {
  _PendingFriendDriverSource()
      : super(
            baseApi: BaseApi(
                baseUrl: 'https://example.invalid/api/',
                client: MockClient((_) async =>
                    throw StateError('Pending fixture needs no HTTP'))));

  final result = Completer<FriendDriver?>();
  final phones = <String>[];

  @override
  Future<FriendDriver?> findActiveDriverByPhone(String phone) {
    phones.add(phone);
    return result.future;
  }
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  FriendDriverRemoteDataSource source(MockClient client) =>
      FriendDriverRemoteDataSource(
          baseApi:
              BaseApi(baseUrl: 'https://example.invalid/api/', client: client));

  testWidgets('ignores a repeat submit while the same lookup is pending',
      (tester) async {
    final dataSource = _PendingFriendDriverSource();

    await tester.pumpWidget(
        MaterialApp(home: FriendDriverSearchPage(dataSource: dataSource)));
    final field = find.byType(TextField);
    await tester.enterText(field, _input);
    final keyboardSubmit = tester.widget<TextField>(field).onSubmitted!;
    keyboardSubmit(_input);
    keyboardSubmit(_input); // Both keyboard actions before the next frame.
    expect(dataSource.phones, [_input],
        reason: 'one pending lookup per screen');
    await tester.pump();
    expect(tester.widget<TextField>(field).readOnly, isTrue);

    dataSource.result.complete(const FriendDriver(
        selection: 'private-test-selection', name: 'Motorista de teste'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field).readOnly, isFalse);
    expect(find.text('Motorista de teste'), findsOneWidget);
    expect(find.text('Continuar com este motorista'), findsOneWidget);
  });

  testWidgets('keeps a missing driver generic and allows a new lookup',
      (tester) async {
    final phones = <String>[];
    final endpoints = <String>[];
    final dataSource = source(MockClient((request) async {
      endpoints.add('${request.method} ${request.url.path}');
      phones.add(jsonDecode(request.body)['phone'] as String);
      return phones.length == 1
          ? http.Response('{}', 404)
          : http.Response(
              '{"driver":{"selection":"another-test-selection","name":"Motorista disponível"}}',
              200);
    }));

    await tester.pumpWidget(
        MaterialApp(home: FriendDriverSearchPage(dataSource: dataSource)));
    final field = find.byType(TextField);
    await tester.enterText(field, _input);
    await tester.tap(find.text('Buscar motorista'));
    await tester.pumpAndSettle();
    expect(find.text('Motorista não encontrado ou indisponível no momento.'),
        findsOneWidget);
    expect(find.text('Continuar com este motorista'), findsNothing);

    const secondPhone = '81911111111';
    await tester.enterText(field, secondPhone);
    await tester.tap(find.text('Buscar motorista'));
    await tester.pumpAndSettle();
    expect(phones, [_input, secondPhone]);
    expect(
        endpoints, List.filled(2, 'POST /api/v2/passenger/friend-ride/lookup'));
    expect(find.text('Motorista disponível'), findsOneWidget);
  });

  testWidgets('normaliza colagem +55 e preserva DDD 55 e edição nacional',
      (tester) async {
    final submitted = <String>[];
    final dataSource = source(MockClient((request) async {
      submitted.add(jsonDecode(request.body)['phone'] as String);
      return http.Response('{}', 404);
    }));
    await tester.pumpWidget(
        MaterialApp(home: FriendDriverSearchPage(dataSource: dataSource)));
    final field = find.byType(TextField);
    String displayed() => tester.widget<TextField>(field).controller!.text;

    await tester.enterText(field, '+55 (81) 90000-0000');
    expect(displayed(), '(81) 90000-0000');
    await tester.tap(find.text('Buscar motorista'));
    await tester.pumpAndSettle();
    expect(submitted, ['81900000000']);

    await tester.enterText(field, '55911111111');
    expect(displayed(), '(55) 91111-1111');
    await tester.tap(find.text('Buscar motorista'));
    await tester.pumpAndSettle();
    expect(submitted, ['81900000000', '55911111111']);

    await tester.showKeyboard(field);
    tester.testTextInput.updateEditingValue(const TextEditingValue(
      text: '(55) 91111-111',
      selection: TextSelection.collapsed(offset: 14),
    ));
    await tester.pump();
    expect(displayed(), '(55) 91111-111');
    tester.testTextInput.updateEditingValue(const TextEditingValue(
      text: '(55) 91111-1112',
      selection: TextSelection.collapsed(offset: 15),
    ));
    await tester.pump();
    expect(displayed(), '(55) 91111-1112');
    await tester.tap(find.text('Buscar motorista'));
    await tester.pumpAndSettle();
    expect(submitted, ['81900000000', '55911111111', '55911111112']);
  });
}
