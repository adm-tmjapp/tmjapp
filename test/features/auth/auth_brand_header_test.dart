import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
// Google Fonts' documented test seam lets us supply bundled font data offline.
// ignore: implementation_imports
import 'package:google_fonts/src/google_fonts_base.dart' as fonts;
import 'package:tmjapp/features/auth/presentation/widgets/auth_brand_header.dart';

class _FontManifest implements AssetManifest {
  @override
  List<String> listAssets() => const [
        'qa/PlusJakartaSans-ExtraBold.ttf',
        'qa/PlusJakartaSans-Bold.ttf',
      ];

  @override
  List<AssetMetadata>? getAssetVariants(String key) => null;
}

void main() {
  testWidgets('login header renders the official branded PNG', (tester) async {
    const logo = 'assets/branding/tmj_logo_correct.png';
    final assets = await tester.runAsync(() async => {
          logo: await rootBundle.load(logo),
          'font': await rootBundle.load('fonts/MaterialIcons-Regular.otf'),
          'AssetManifest.bin': await rootBundle.load('AssetManifest.bin'),
        });
    expect(assets, isNotNull);
    final original = fonts.assetManifest;
    final runtime = GoogleFonts.config.allowRuntimeFetching;
    fonts.assetManifest = _FontManifest();
    GoogleFonts.config.allowRuntimeFetching = false;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMessageHandler('flutter/assets', (message) async {
      final path = const StringCodec().decodeMessage(message);
      return assets![path?.startsWith('qa/') == true ? 'font' : path];
    });
    addTearDown(() {
      messenger.setMockMessageHandler('flutter/assets', null);
      fonts.assetManifest = original;
      fonts.clearCache();
      GoogleFonts.config.allowRuntimeFetching = runtime;
    });
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: AuthBrandHeader())),
    );
    final image = tester.widget<Image>(find.byWidgetPredicate(
      (widget) =>
          widget is Image && widget.semanticLabel == 'Logo TMJApp passageiro',
    ));
    expect((image.image as AssetImage).assetName, logo);
    expect(image.fit, BoxFit.contain);
    expect(tester.takeException(), isNull);
  });
}
