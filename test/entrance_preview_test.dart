import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raxon/countries.dart';
import 'package:raxon/entrance.dart';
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

// The entrance, frame by frame, over the sign-in screen it opens onto. These
// are review stills of the real widget, not assertions about the pixels.
void main() {
  setUpAll(() async {
    tzdata.initializeTimeZones();
    displayCountry.value = countryByIso('EG');
    const faces = [
      '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
      '/usr/share/fonts/truetype/noto/NotoKufiArabic-Regular.ttf',
    ];
    // flutter_test's default font is a placeholder that draws every glyph as a
    // box, so both families the screen's styles resolve to get real faces.
    await loadFont('AppSans', faces);
    await loadFont('Roboto', faces);
    // A button whose own text style carries no family falls back to the test
    // font, which draws boxes instead of Arabic. Point that family at the same
    // real faces so the stills show what a phone shows.
    for (final f in ['Ahem', 'FlutterTest']) {
      await loadFont(f, faces);
    }
    await loadFont('SpaceGrotesk', ['assets/fonts/SpaceGrotesk.ttf']);
    final iconFace = _iconFontPath();
    if (iconFace != null) {
      await loadFont('MaterialIcons', [iconFace]);
    }
  });

  testWidgets('entrance frames over the sign-in screen', (tester) async {
    SharedPreferences.setMockInitialValues({});
    lang.value = false;
    await tester.binding.setSurfaceSize(const Size(390, 844));
    for (var ms = 0; ms <= 1900; ms += 50) {
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(fontFamily: 'AppSans'),
        builder: (ctx, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: EntranceStill(ms: ms.toDouble(), child: const AuthScreen()),
      ));
      await tester.pump();
      await expectLater(
        find.byType(EntranceStill),
        matchesGoldenFile('goldens/entrance_${ms.toString().padLeft(4, '0')}.png'),
      );
    }
  });
}
