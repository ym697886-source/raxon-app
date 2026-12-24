import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raxon/countries.dart';
import 'package:raxon/main_connected.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;

/// Flutter's MaterialIcons face lives in the SDK cache, which a fresh machine
/// or a bare CI runner may not have populated. Resolve it from the running SDK
/// instead of a hardcoded path, and fall back to any icon face on the system so
/// the stills still render.
String? _iconFontPath() {
  final exe = Platform.resolvedExecutable;
  final sdkRoot = File(exe).parent.parent.parent.parent.path;
  final candidates = <String>[
    '$sdkRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    '/tmp/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
  ];
  for (final c in candidates) {
    if (File(c).existsSync()) return c;
  }
  return null;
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
    final iconFace = _iconFontPath();
    if (iconFace != null) {
      await loadFont('MaterialIcons', [iconFace]);
    }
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
