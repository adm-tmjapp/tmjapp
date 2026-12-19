import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:tmjapp/core/config/app_config.dart';
import 'package:tmjapp/core/config/app_environment.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tmjapp/features/chat/button_chat.dart';

void main() {
  setUpAll(() {
    dotenv.testLoad(
        fileInput:
            'API_BASE_URL=https://example.invalid/api/\nGOOGLE_PLACES_API_KEY=test');
    AppConfig.initialize(AppEnvironment.dev);
  });
  testWidgets('offers in-app chat without a rider-to-driver dialer action',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ChatScreen()));
    expect(find.text('Chat com motorista'), findsOneWidget);
    expect(find.byIcon(Icons.phone_outlined), findsNothing);
    expect(find.text('Chat disponível após o motorista aceitar a corrida.'),
        findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
