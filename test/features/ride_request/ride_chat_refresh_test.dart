import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:tmjapp/api/base_api.dart';
import 'package:tmjapp/features/chat/button_chat.dart';
import 'package:tmjapp/features/chat/data/ride_chat_api.dart';

RideChatMessage _message(int number, {String? content, bool mine = false}) =>
    RideChatMessage(
        id: 'message-$number',
        content: content ?? 'Mensagem $number',
        senderId: mine ? 'qa-passenger' : 'qa-driver',
        senderRole: mine ? 'passenger' : 'driver',
        createdAt: DateTime.utc(2026, 12, 19, 10, number),
        isMine: mine);

class _FakeChat extends RideChatApi {
  _FakeChat(this.responses)
      : super(
            api: BaseApi(
                baseUrl: 'https://example.invalid/api/',
                client: MockClient((_) async =>
                    throw StateError('No real HTTP is used in this test'))));

  final List<Future<List<RideChatMessage>> Function()> responses;
  int loads = 0;
  int sends = 0;

  @override
  Future<List<RideChatMessage>> list(String rideId) => responses[loads++]();

  @override
  Future<void> markRead(String rideId) async {}

  @override
  Future<RideChatMessage> send(String rideId, String content) async {
    sends++;
    return _message(3, content: content, mine: true);
  }
}

void main() {
  testWidgets('a atualização não move quem lê mensagens antigas',
      (tester) async {
    final initial = List.generate(30, _message);
    final api = _FakeChat([
      () async => initial,
      () async => [...initial, _message(30)],
      () async => [...initial, _message(30), _message(31)],
    ]);
    await tester.pumpWidget(
        MaterialApp(home: ChatScreen(rideId: 'fake-ride', api: api)));
    await tester.pumpAndSettle();
    final scroller = tester.widget<ListView>(find.byType(ListView)).controller!;
    scroller.jumpTo(40);
    await tester.pumpAndSettle();
    final position = scroller.position.pixels;

    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(api.loads, 2);
    expect(scroller.position.pixels, closeTo(position, 1),
        reason: 'reading position should survive refresh');

    await tester.scrollUntilVisible(find.text('Mensagem 30'), 200,
        scrollable: find.descendant(
            of: find.byType(ListView), matching: find.byType(Scrollable)));
    scroller.jumpTo(scroller.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(scroller.position.extentAfter, closeTo(0, 1));
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(api.loads, 3);
    expect(scroller.position.pixels,
        closeTo(scroller.position.maxScrollExtent, 12));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('uma lista atrasada não apaga nem duplica o envio confirmado',
      (tester) async {
    final initial = [_message(1), _message(2)];
    final stale = Completer<List<RideChatMessage>>();
    final sent = _message(3, content: 'Cheguei', mine: true);
    final api = _FakeChat([
      () async => initial,
      () => stale.future,
      () async => [...initial, sent, sent],
    ]);
    await tester.pumpWidget(
        MaterialApp(home: ChatScreen(rideId: 'fake-ride', api: api)));
    await tester.pumpAndSettle();

    await tester.pump(const Duration(seconds: 4));
    await tester.tap(find.widgetWithText(ActionChip, 'Cheguei'));
    await tester.pumpAndSettle();
    expect(api.sends, 1);
    Finder bubble() => find.descendant(
        of: find.byType(ListView), matching: find.text('Cheguei'));
    expect(bubble(), findsOneWidget);

    await tester.pump(const Duration(seconds: 4));
    expect(api.loads, 2, reason: 'only one refresh may be in flight');
    stale.complete(initial);
    await tester.pumpAndSettle();
    expect(bubble(), findsOneWidget,
        reason: 'a stale refresh must retain the confirmed send');

    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(bubble(), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
