import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tmjapp/features/profile/presentation/widgets/profile_app_version.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('tmjapp/app_version');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  Future<void> openProfileFooter(WidgetTester tester) async {
    await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: ProfileAppVersion())));
    await tester.pumpAndSettle();
  }

  testWidgets('Perfil mostra a versão e o build reportados pelo sistema',
      (tester) async {
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return {'version': '7.2.3', 'buildNumber': '415'};
    });
    await openProfileFooter(tester);

    expect(calls, ['readVersion']);
    expect(find.text('v7.2.3 (build 415)'), findsOneWidget);
    expect(find.text('v1.0.2'), findsNothing);
  });

  testWidgets('Perfil não inventa o build se o sistema não o informou',
      (tester) async {
    messenger.setMockMethodCallHandler(
        channel, (_) async => {'version': '2.4.6', 'buildNumber': ''});
    await openProfileFooter(tester);

    expect(find.text('v2.4.6 (build indisponível)'), findsOneWidget);
  });

  testWidgets('Perfil não inventa a versão se a leitura nativa falhar',
      (tester) async {
    messenger.setMockMethodCallHandler(
        channel, (_) async => throw PlatformException(code: 'UNAVAILABLE'));
    await openProfileFooter(tester);

    expect(find.text('Versão indisponível'), findsOneWidget);
    expect(find.text('v1.0.2'), findsNothing);
  });
}
