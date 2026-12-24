import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raxon/countries.dart';
import 'package:raxon/main_connected.dart';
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

final sports = <Map<String, dynamic>>[
  {'id': 'padel', 'name_ar': 'البادل', 'name_en': 'Padel'},
  {'id': 'tennis', 'name_ar': 'التنس', 'name_en': 'Tennis'},
];
final rows = <Map<String, dynamic>>[
  {
    'starts_at': '2026-12-27T17:00:00Z', 'venue': 'ملاعب كومباوند الشيخ زايد',
    'venue_en': 'Sheikh Zayed Compound Courts', 'players_needed': 4, 'visibility': 'public',
    'sport': {'name_ar': 'البادل', 'name_en': 'Padel'},
    'players': [1, 2].map((i) => {'display_name': 'Player $i'}).toList(),
  },
  {
    'starts_at': '2026-12-28T19:30:00Z', 'venue': 'ملاعب نادي المعادي',
    'venue_en': 'Maadi Club Courts', 'players_needed': 4, 'visibility': 'private',
    'sport': {'name_ar': 'البادل', 'name_en': 'Padel'},
    'players': [{'display_name': 'Yousef'}],
  },
];

Widget frame({required bool english, required String title, required Widget body, int tab = 1, bool pushed = false}) =>
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        fontFamily: 'AppSans', brightness: Brightness.dark, useMaterial3: true,
        scaffoldBackgroundColor: navy,
        colorScheme: const ColorScheme.dark(primary: green, secondary: mint, surface: panel),
      ),
      home: Directionality(
        textDirection: english ? TextDirection.ltr : TextDirection.rtl,
        child: pushed
            ? Navigator(
                onGenerateRoute: (_) => MaterialPageRoute(
                  builder: (_) => Scaffold(
                    backgroundColor: const Color(0xFF07080B),
                    body: SafeArea(bottom: false, child: Frame(title, body)),
                  ),
                ),
                onGenerateInitialRoutes: (nav, _) => [
                  MaterialPageRoute(builder: (_) => const Scaffold()),
                  MaterialPageRoute(
                    builder: (_) => Scaffold(
                      backgroundColor: const Color(0xFF07080B),
                      body: SafeArea(bottom: false, child: Frame(title, body)),
                    ),
                  ),
                ],
              )
            : Scaffold(
                backgroundColor: const Color(0xFF07080B),
                body: SafeArea(
                  bottom: false,
                  child: Column(children: [
                    RaxonTopBar(onHome: () {}, onSettings: () {}),
                    Expanded(child: Frame(title, body)),
                  ]),
                ),
                bottomNavigationBar: RaxonNavBar(index: tab, onChanged: (_) {}),
              ),
      ),
    );

void main() {
  setUpAll(() async {
    EditableText.debugDeterministicCursor = true;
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

  Future<void> shot(WidgetTester tester, String name, Widget w, {double height = 820}) async {
    await tester.binding.setSurfaceSize(Size(390, height));
    await tester.pumpWidget(w);
    await tester.pump();
    // Bundled flag images decode off the main isolate; give the asset I/O a
    // real window and then repaint, otherwise the golden catches empty frames.
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 600)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));
  }

  for (final english in [false, true]) {
    final tag = english ? 'en' : 'ar';
    testWidgets('matches list $tag', (t) async {
      lang.value = english;
      await shot(t, 'md_list_$tag', frame(
        english: english,
        title: tr('المباريات', 'Matches'),
        body: MatchDatesView(rows: rows, onCreate: () {}, onOpen: (_) {}),
      ));
      lang.value = false;
    });
    testWidgets('create $tag', (t) async {
      lang.value = english;
      await shot(t, 'md_create_$tag', frame(
        english: english,
        title: tr('ماتش ديت جديد', 'New match date'),
        body: CreateMatchDateView(sports: sports, initialSport: 'padel', now: DateTime(2026, 1, 15, 9, 30)),
      ));
      lang.value = false;
    });
    testWidgets('detail $tag', (t) async {
      lang.value = english;
      await shot(t, 'md_detail_$tag', frame(
        english: english,
        title: tr('ماتش ديت', 'Match date'),
        body: MatchDateDetailView(
          md: rows.first, players: List<Map<String,dynamic>>.from(rows.first['players'] as List), joined: false,
          onJoin: () {}, shareLink: 'https://raxon.app/md/9f3c1a7b2e', onCopy: () {},
        ),
      ));
      lang.value = false;
    });
    testWidgets('settings $tag', (t) async {
      lang.value = english;
      await shot(t, 'settings_$tag', height: 1000, frame(
        english: english, tab: 0, pushed: true,
        title: tr('الإعدادات', 'Settings'),
        body: SettingsView(
          name: 'yousef', country: countryByIso('EG'), nameChangedAt: null, bioLock: true,
          videoMessage: tr('الفيديوهات تحفظ في مساحة خاصة بحسابك.', 'Videos are kept in a private space on your account.'),
          onEditName: () {}, onChangeCountry: () {}, onToggleBio: () {}, onSignOut: () {},
          onUpload: () {}, onMfa: () {},
        ),
      ));
      lang.value = false;
    });

    testWidgets('change password $tag', (t) async {
      lang.value = english;
      await shot(t, 'changepw_$tag', height: 900, MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(fontFamily: 'AppSans', brightness: Brightness.dark, useMaterial3: true,
          scaffoldBackgroundColor: navy,
          colorScheme: const ColorScheme.dark(primary: green, secondary: mint, surface: panel)),
        home: Directionality(
          textDirection: english ? TextDirection.ltr : TextDirection.rtl,
          child: const ChangePasswordScreen(),
        ),
      ));
      lang.value = false;
    });
    testWidgets('picker $tag', (t) async {
      lang.value = english;
      await t.binding.setSurfaceSize(const Size(390, 820));
      await t.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          fontFamily: 'AppSans', brightness: Brightness.dark, useMaterial3: true,
          scaffoldBackgroundColor: panel,
          colorScheme: const ColorScheme.dark(primary: green, secondary: mint, surface: panel),
        ),
        home: Directionality(
          textDirection: english ? TextDirection.ltr : TextDirection.rtl,
          child: Scaffold(backgroundColor: panel, body: CountryPickerSheet(selected: countryByIso('EG')!)),
        ),
      ));
      await t.pump();
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 600)));
      await t.pump();
      await t.pump(const Duration(milliseconds: 60));
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/picker_$tag.png'));
      lang.value = false;
    });
  }
}
