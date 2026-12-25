import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raxon/aurora.dart' show LangPill;
import 'package:raxon/countries.dart';
import 'package:raxon/main_connected.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;

// The sentence under the fields is raised once and read on every build, so the
// language pill re-letters it instead of leaving the other language's sentence
// on screen. The screen also starts clean when it flips between sign-in and
// sign-up: a failure raised on one is not the next screen's.
const arError = 'صيغة البريد الإلكتروني غير صحيحة.';
const enError = 'That email address is not valid.';

Future<void> pumpSignIn(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  lang.value = false;
  backendReady.value = false;
  await tester.binding.setSurfaceSize(const Size(390, 844));
  await tester.pumpWidget(const RaxonConnectedApp());
  await tester.pump();
}

Future<void> tapVisible(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f, warnIfMissed: false);
  await tester.pump();
}

void main() {
  setUpAll(() {
    tzdata.initializeTimeZones();
    displayCountry.value = countryByIso('EG');
  });

  testWidgets('the empty-form error follows the language pill both ways', (tester) async {
    await pumpSignIn(tester);
    await tapVisible(tester, find.widgetWithText(FilledButton, 'تسجيل الدخول'));
    expect(find.text(arError), findsOneWidget);

    await tapVisible(tester, find.byType(LangPill));
    expect(find.text(enError), findsOneWidget);
    expect(find.text(arError), findsNothing);

    await tapVisible(tester, find.byType(LangPill));
    expect(find.text(arError), findsOneWidget);
    expect(find.text(enError), findsNothing);
  });

  testWidgets('the sign-up screen starts clean, and so does the way back', (tester) async {
    await pumpSignIn(tester);
    await tapVisible(tester, find.widgetWithText(FilledButton, 'تسجيل الدخول'));
    expect(find.text(arError), findsOneWidget);

    await tapVisible(tester, find.text('إنشاء حساب جديد'));
    expect(find.text(arError), findsNothing);
    expect(find.text(enError), findsNothing);

    await tapVisible(tester, find.text('لديك حساب؟ تسجيل الدخول'));
    expect(find.text(arError), findsNothing);
    expect(find.text(enError), findsNothing);
  });
}
