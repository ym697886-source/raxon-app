import 'package:flutter/material.dart';
import 'package:raxon/aurora.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raxon/countries.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:raxon/main_connected.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _authApp() => ValueListenableBuilder<bool>(
  valueListenable: lang,
  builder: (c, en, _) => MaterialApp(
    builder: (ctx, child) => Directionality(
      textDirection: en ? TextDirection.ltr : TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: ValueListenableBuilder<bool>(
      valueListenable: lang,
      builder: (c, en, _) => LockGate(child: AuthScreen()),
    ),
  ),
);

void main() {
  testWidgets('first frame is the boot screen', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: BootScreen()));
    expect(find.text('RAXON'), findsOneWidget);
  });

  testWidgets('lock off by default: auth screen renders with Supabase uninitialized', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MaterialApp(home: LockGate(child: AuthScreen())));
    await tester.pump();
    expect(find.text('RAXON'), findsOneWidget);
    expect(find.byType(TextField), findsWidgets);
  });

  testWidgets('lock flag on never leaves a blank frame', (tester) async {
    SharedPreferences.setMockInitialValues({'bio_lock': true});
    await tester.pumpWidget(const MaterialApp(home: LockGate(child: AuthScreen())));
    await tester.pump();
    expect(find.byType(Scaffold), findsWidgets);
    expect(find.textContaining('RAXON'), findsWidgets);
  });

  testWidgets('failure screen shows the sentence and no technical detail', (tester) async {
    lang.value = true;
    await tester.pumpWidget(const MaterialApp(home: BootFailure(message: 'The email or password is not correct.')));
    expect(find.textContaining('not correct'), findsOneWidget);
    expect(find.textContaining('Network path'), findsNothing);
  });

  group('new password rules', () {
    test('short, mismatch, and a good pair', () {
      expect(passwordProblem('short1', 'short1'), 'short');
      expect(passwordProblem('longenough1', 'longenough2'), 'mismatch');
      expect(passwordProblem('longenough1', 'longenough1'), isNull);
    });
    test('the rule messages exist in both languages', () {
      lang.value = false;
      expect(passwordProblemText('short'), contains('\u0642\u0635\u064a\u0631\u0629'));
      lang.value = true;
      expect(passwordProblemText('mismatch'), 'The two passwords do not match.');
    });
  });

  group('errors read as sentences, never as backend text', () {
    test('the rate limit the user saw is a sentence in Arabic', () {
      lang.value = false;
      final out = humanError(const DemoFailure('email rate limit exceeded'));
      expect(out, contains('\u0645\u062d\u0627\u0648\u0644\u0627\u062a'));
      expect(out.contains('rate limit'), isFalse);
    });
    test('a 429 AuthApiException maps the same way', () {
      lang.value = true;
      final out = humanError(AuthException('email rate limit exceeded', statusCode: '429', code: 'over_email_send_rate_limit'));
      expect(out, 'Too many attempts in a short time. Wait a minute, then try again.');
    });
    test('each known failure has its own sentence in both languages', () {
      const cases = {
        'Invalid login credentials': ['\u0627\u0644\u0628\u0631\u064a\u062f', 'not correct'],
        'Email not confirmed': ['\u0644\u0645 \u064a\u064f\u0641\u0639\u0651\u0644', 'not confirmed'],
        'User already registered': ['\u0645\u0633\u062c\u0651\u0644 \u0628\u0627\u0644\u0641\u0639\u0644', 'already has an account'],
        'Password should be at least 6 characters': ['\u0636\u0639\u064a\u0641\u0629', 'too weak'],
        'Unable to validate email address: invalid format': ['\u063a\u064a\u0631 \u0635\u062d\u064a\u062d\u0629', 'not valid'],
        'SocketException: Failed host lookup': ['\u0627\u0644\u0634\u0628\u0643\u0629', 'network'],
      };
      for (final c in cases.entries) {
        lang.value = false;
        expect(humanError(DemoFailure(c.key)), contains(c.value[0]), reason: c.key);
        lang.value = true;
        expect(humanError(DemoFailure(c.key)), contains(c.value[1]), reason: c.key);
      }
    });
    test('a wrong or expired code says so instead of falling back', () {
      lang.value = true;
      expect(humanError(DemoFailure('Token has expired or is invalid')), 'That code is wrong or has expired. Ask for a new one.');
      lang.value = false;
      expect(humanError(DemoFailure('invalid otp')), contains('\u0627\u0644\u0631\u0645\u0632'));
    });
    test('anything unrecognised still gets a plain fallback', () {
      lang.value = true;
      expect(humanError(DemoFailure('kaboom 500')), 'Something went wrong. Try again in a moment.');
      lang.value = false;
      expect(humanError(null), contains('\u062e\u0637\u0623'));
    });
    test('no backend text or class name survives the mapping', () {
      for (final raw in ['email rate limit exceeded', 'AuthApiException(message: x, statusCode: 429)', 'PostgrestException: permission denied for table']) {
        for (final ar in [true, false]) {
          lang.value = ar;
          final out = humanError(DemoFailure(raw));
          expect(out.contains('Exception'), isFalse, reason: raw);
          expect(out.contains('statusCode'), isFalse, reason: raw);
          expect(out.contains('permission denied'), isFalse, reason: raw);
        }
      }
    });
  });

  testWidgets('auth screen toggles language, direction and saves the choice', (tester) async {
    SharedPreferences.setMockInitialValues({});
    lang.value = false;
    await tester.pumpWidget(_authApp());
    await tester.pump();
    expect(find.text('\u062a\u0633\u062c\u064a\u0644 \u0627\u0644\u062f\u062e\u0648\u0644'), findsWidgets);
    expect(Directionality.of(tester.element(find.byType(Scaffold).first)), TextDirection.rtl);
    await tester.tap(find.byType(LangPill));
    await tester.pump();
    expect(lang.value, true);
    expect(find.text('Sign in'), findsWidgets);
    expect(Directionality.of(tester.element(find.byType(Scaffold).first)), TextDirection.ltr);
    expect((await SharedPreferences.getInstance()).getBool('lang_en'), true);
  });

  testWidgets('English mode renders no Arabic copy on the auth screen', (tester) async {
    SharedPreferences.setMockInitialValues({});
    lang.value = true;
    await tester.pumpWidget(_authApp());
    await tester.pump();
    final texts = tester
        .widgetList<Text>(find.byType(Text))
        .map((w) => w.data ?? w.textSpan?.toPlainText() ?? '')
        .where((t) => t.isNotEmpty)
        .toList();
    final arabic = RegExp(r'[\u0600-\u06FF]');
    // the language pill names the other language on purpose (both words always show)
    final leftovers = texts.where((t) => arabic.hasMatch(t) && t != '\u0627\u0644\u0639\u0631\u0628\u064a\u0629' && t != '\u0639\u0631\u0628\u064a').toList();
    expect(leftovers, isEmpty, reason: 'Arabic left in English mode: $leftovers');
    expect(find.text('Sign in'), findsWidgets);
    lang.value = false;
  });

  test('pick() follows the chosen language for real data rows', () {
    final arabic = RegExp(r'[\u0600-\u06FF]');
    final rows = <Map<String, String>>[
      {'name_ar': 'كرة السرعة', 'name_en': 'Speedball'},
      {'name_ar': 'التنس', 'name_en': 'Tennis'},
      {'name_ar': 'دوري التنس الشتوي', 'name_en': 'Winter Tennis League'},
    ];
    lang.value = true;
    for (final r in rows) {
      final v = pick(r['name_ar'], r['name_en']);
      expect(arabic.hasMatch(v), isFalse, reason: 'English mode showed Arabic: $v');
      expect(v, r['name_en']);
    }
    lang.value = false;
    for (final r in rows) {
      expect(pick(r['name_ar'], r['name_en']), r['name_ar']);
    }
    // a row with only one language must still show something in either mode
    lang.value = true;
    expect(pick('بادل', null), 'بادل');
    lang.value = false;
    expect(pick(null, 'Padel'), 'Padel');
    lang.value = false;
  });

  group('name change rules match the database', () {
    test('validation accepts real names and rejects junk', () {
      expect(validateDisplayName('يوسف الجيار'), isNull);
      expect(validateDisplayName('Yousef Elgaiar'), isNull);
      expect(validateDisplayName("O'Brien-Smith"), isNull);
      expect(validateDisplayName('  Yousef   Elgaiar '), isNull);
      expect(validateDisplayName('a'), 'short');
      expect(validateDisplayName('   '), 'short');
      expect(validateDisplayName('x' * 41), 'long');
      expect(validateDisplayName('name123'), 'chars');
      expect(validateDisplayName('<script>'), 'chars');
    });
    test('cleanDisplayName collapses spacing', () {
      expect(cleanDisplayName('  Yousef   Elgaiar  '), 'Yousef Elgaiar');
    });
    test('the next allowed date is six calendar months later', () {
      final changed = DateTime(2026, 12, 24, 22, 0);
      expect(nextNameChangeAt(changed), DateTime(2027, 6, 24));
      expect(fmtDay(nextNameChangeAt(changed)!), '2027-06-24');
      expect(nextNameChangeAt(null), isNull);
      expect(fmtDay(DateTime(2027, 1, 5)), '2027-01-05');
    });
  });

  group('country picker', () {
    test('every country has both names and a dial code', () {
      expect(kCountries.length, greaterThan(200));
      final missing = kCountries.where((c) => c.nameEn.trim().isEmpty || c.nameAr.trim().isEmpty || c.dial.trim().isEmpty).toList();
      expect(missing.map((c) => c.iso).toList(), isEmpty);
      final dupes = <String>{};
      final repeated = kCountries.where((c) => !dupes.add(c.iso)).toList();
      expect(repeated, isEmpty);
    });
    test('lookup is case-insensitive and falls back to null', () {
      expect(countryByIso('eg')?.nameEn, 'Egypt');
      expect(countryByIso('EG')?.nameAr, 'مصر');
      expect(countryByIso('zz'), isNull);
      expect(countryByIso(null), isNull);
    });
    test('search matches English, Arabic, code and dial code', () {
      expect(searchCountries('egypt', true).first.iso, 'EG');
      expect(searchCountries('مصر', false).first.iso, 'EG');
      expect(searchCountries('EG', true).map((c) => c.iso), contains('EG'));
      expect(searchCountries('+20', true).map((c) => c.iso), contains('EG'));
      expect(searchCountries('', true).length, kCountries.length);
      expect(searchCountries('zzzzz', true), isEmpty);
    });
    test('the flag is the regional indicator for the code', () {
      expect(countryByIso('EG')!.flag, '\u{1F1EA}\u{1F1EC}');
    });
  });

  group('times follow the chosen country and use a 12-hour clock', () {
    setUpAll(() { tzdata.initializeTimeZones(); });
    test('Egypt and the UK show different hours for the same instant', () {
      displayCountry.value = countryByIso('EG');
      final egypt = fmtWhen('2026-12-24T21:05:00Z');
      displayCountry.value = countryByIso('GB');
      final uk = fmtWhen('2026-12-24T21:05:00Z');
      expect(egypt, '2026-12-24 11:05 م');
      expect(uk, '2026-12-24 9:05 م');
    });
    test('daylight saving is handled by the zone, not a fixed offset', () {
      displayCountry.value = countryByIso('GB');
      expect(fmtWhen('2026-07-01T12:00:00Z'), '2026-07-01 1:00 م');
      expect(fmtWhen('2026-12-01T12:00:00Z'), '2026-12-01 12:00 م');
    });
    test('English uses AM and PM with the same zone', () {
      lang.value = true;
      displayCountry.value = countryByIso('SA');
      expect(fmtWhen('2026-12-24T19:30:00Z'), '2026-12-24 10:30 PM');
      lang.value = false;
    });
    test('midnight and noon read correctly', () {
      displayCountry.value = countryByIso('EG');
      expect(fmtWhen('2026-12-24T22:00:00Z'), '2026-12-25 12:00 ص');
      expect(fmtWhen('2026-12-24T10:00:00Z'), '2026-12-24 12:00 م');
    });
    test('a missing timestamp shows a dash, never a 1970 date', () {
      expect(fmtWhen(null), '—');
      expect(fmtWhen('not a date'), '—');
    });
  });

  group('the country list is complete and searchable in both languages', () {
    test('it covers every region of the world', () {
      expect(kCountries.length, greaterThanOrEqualTo(249));
      for (final iso in ['EG', 'SA', 'AE', 'GB', 'US', 'FR', 'DE', 'IN', 'CN', 'JP', 'BR', 'ZA', 'AU', 'AQ']) {
        expect(countryByIso(iso), isNotNull, reason: '$iso missing');
      }
      expect(kCountries.where((c) => c.tz.isEmpty), isEmpty);
    });
    test('search works by Arabic name, English name, code and dial code', () {
      expect(searchCountries('السعودية', false).map((c) => c.iso), contains('SA'));
      expect(searchCountries('saudi', true).map((c) => c.iso), contains('SA'));
      expect(searchCountries('الإمارات', false).map((c) => c.iso), contains('AE'));
      expect(searchCountries('united', true).map((c) => c.iso), containsAll(['AE', 'GB', 'US']));
      expect(searchCountries('966', true).map((c) => c.iso), contains('SA'));
      expect(searchCountries('+44', true).map((c) => c.iso), contains('GB'));
    });
  });

  group('sport cards follow the language', () {
    final sport = <String, dynamic>{
      'name_ar': 'كرة السرعة', 'name_en': 'Speedball', 'slug': 'speedball',
      'level_key': 'intermediate', 'score': 7.4,
    };
    testWidgets('English mode shows the English sport name and level', (tester) async {
      lang.value = true;
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: SportTile(sport: sport))));
      await tester.pump();
      final texts = tester.widgetList<Text>(find.byType(Text)).map((w) => w.data ?? '').toList();
      expect(texts, contains('Speedball'));
      expect(texts, contains('Intermediate'));
      final arabic = RegExp(r'[\u0600-\u06FF]');
      expect(texts.where(arabic.hasMatch), isEmpty, reason: 'Arabic left in English mode: $texts');
      lang.value = false;
    });
    testWidgets('Arabic mode shows the Arabic sport name and level', (tester) async {
      lang.value = false;
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: SportTile(sport: sport))));
      await tester.pump();
      final texts = tester.widgetList<Text>(find.byType(Text)).map((w) => w.data ?? '').toList();
      expect(texts, contains('كرة السرعة'));
      expect(texts, contains('متوسط'));
    });
  });
}
