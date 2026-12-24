import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raxon/main_connected.dart';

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
    final bytes = File(p).readAsBytesSync();
    loader.addFont(Future.value(ByteData.view(bytes.buffer)));
  }
  await loader.load();
}

final _sports = <Map<String, dynamic>>[
  {'id': 's1', 'name_ar': 'التنس', 'name_en': 'Tennis', 'score': 8.1, 'level_key': 'advanced'},
  {'id': 's2', 'name_ar': 'البادل', 'name_en': 'Padel', 'score': 7.4, 'level_key': 'intermediate'},
  {'id': 's3', 'name_ar': 'الاسكواش', 'name_en': 'Squash', 'score': 6.2, 'level_key': 'novice'},
  {'id': 's4', 'name_ar': 'تنس الطاولة', 'name_en': 'Table Tennis', 'score': 7.0, 'level_key': 'intermediate'},
  {'id': 's5', 'name_ar': 'الريشة الطائرة', 'name_en': 'Badminton', 'score': 5.8, 'level_key': 'beginner'},
  {'id': 's6', 'name_ar': 'البيكل بول', 'name_en': 'Pickleball', 'score': 6.6, 'level_key': 'novice'},
  {'id': 's7', 'name_ar': 'كرة السرعة', 'name_en': 'Speedball', 'score': 7.9, 'level_key': 'advanced'},
];

Widget body({
  String selId = 's1',
  List<double> trend = const [7.4, 7.6, 7.5, 7.9, 8.1],
  int? rank = 42,
  double? rankScore = 8.1,
}) =>
    DashboardBody(
      loading: false, name: 'yousef', overall: 7.2, points: 0, sportCount: 7,
      openTournaments: 3, sports: _sports, trend: trend,
      rank: rank, rankScore: rankScore,
      selectedSportId: selId, onSelectSport: (_) {},
      onTournaments: () {},
    );

void main() {
  setUpAll(() async {
    EditableText.debugDeterministicCursor = true;
    await loadFont('AppSans', [
      '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
      '/usr/share/fonts/truetype/noto/NotoKufiArabic-Regular.ttf',
    ]);
    final iconFace = _iconFontPath();
    if (iconFace != null) {
      await loadFont('MaterialIcons', [iconFace]);
    }
  });

  Widget harness({required bool english, String selId = 's1',
          List<double> trend = const [7.4, 7.6, 7.5, 7.9, 8.1],
          int? rank = 42, double? rankScore = 8.1}) =>
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          fontFamily: 'AppSans', brightness: Brightness.dark, useMaterial3: true,
          scaffoldBackgroundColor: navy,
          colorScheme: const ColorScheme.dark(primary: green, secondary: mint, surface: panel),
        ),
        home: Directionality(
          textDirection: english ? TextDirection.ltr : TextDirection.rtl,
          child: Scaffold(
            backgroundColor: const Color(0xFF07080B),
            body: SafeArea(
              bottom: false,
              child: Column(children: [
                RaxonTopBar(onHome: () {}, onSettings: () {}),
                Expanded(child: body(selId: selId, trend: trend, rank: rank, rankScore: rankScore)),
              ]),
            ),
            bottomNavigationBar: RaxonNavBar(index: -1, onChanged: (_) {}),
          ),
        ),
      );

  testWidgets('chrome english', (tester) async {
    lang.value = true;
    await tester.binding.setSurfaceSize(const Size(390, 1560));
    await tester.pumpWidget(harness(english: true));
    await tester.pump();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/chrome_en.png'));
    lang.value = false;
  });

  testWidgets('chrome arabic', (tester) async {
    lang.value = false;
    await tester.binding.setSurfaceSize(const Size(390, 1560));
    await tester.pumpWidget(harness(english: false));
    await tester.pump();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/chrome_ar.png'));
  });

  testWidgets('chrome english padel selected', (tester) async {
    lang.value = true;
    await tester.binding.setSurfaceSize(const Size(390, 1560));
    await tester.pumpWidget(harness(
        english: true, selId: 's2',
        trend: const [7.0, 7.1, 7.0, 7.2, 7.3, 7.4], rank: 57, rankScore: 7.4));
    await tester.pump();
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('goldens/chrome_en_padel.png'));
    lang.value = false;
  });

  for (final size in const [
    ['phone', Size(390, 844)],
    ['tablet', Size(834, 1112)],
    ['landscape', Size(844, 390)],
  ]) {
    testWidgets('responsive ${size[0]}', (tester) async {
      lang.value = true;
      await tester.binding.setSurfaceSize(size[1] as Size);
      await tester.pumpWidget(harness(english: true));
      await tester.pump();
      await expectLater(find.byType(MaterialApp),
          matchesGoldenFile('goldens/chrome_${size[0]}.png'));
      lang.value = false;
    });
  }
}
