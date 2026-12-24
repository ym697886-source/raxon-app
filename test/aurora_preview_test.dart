import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raxon/countries.dart';
import 'package:raxon/main_connected.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;

/// Flutter's MaterialIcons face ships in the SDK cache. The SDK is not always
/// at the same path (a CI runner keeps it under the tool cache), so resolve it
/// from FLUTTER_ROOT when the tool sets it, then from the historical path. No
/// substitute face: the goldens compare against Flutter's own icons.
String _iconFontPath() {
  final root = Platform.environment['FLUTTER_ROOT'];
  final candidates = <String>[
    if (root != null) '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    '/tmp/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  ];
  for (final c in candidates) {
    if (File(c).existsSync()) return c;
  }
  throw StateError('MaterialIcons-Regular.otf not found; tried ${candidates.join(", ")}');
}

Future<void> loadFont(String family, List<String> paths) async {
  final loader = FontLoader(family);
  for (final p in paths) {
    loader.addFont(Future.value(ByteData.view(File(p).readAsBytesSync().buffer)));
  }
  await loader.load();
}

// Previews of the sign-in screen with the aurora orb frozen at points on its
// path, for design review. Not an assertion about the shipped pixels.
void main() {
  setUpAll(() async {
    tzdata.initializeTimeZones();
    displayCountry.value = countryByIso('EG');
    await loadFont('AppSans', [
      '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
      '/usr/share/fonts/truetype/noto/NotoKufiArabic-Regular.ttf',
    ]);
    await loadFont('MaterialIcons', [_iconFontPath()]);
  });

  testWidgets('aurora orb at four points on its path', (tester) async {
    SharedPreferences.setMockInitialValues({});
    lang.value = false;
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(fontFamily: 'AppSans'),
      builder: (ctx, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: const AuthScreen(),
    ));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 600)));
    await tester.pump();
    for (final s in <int>[0, 5, 10, 15]) {
      if (s > 0) {
        await tester.pump(Duration(seconds: s == 5 ? 5 : 5));
      }
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/aurora_$s.png'));
    }
  });
}
