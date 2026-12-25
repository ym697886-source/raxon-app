import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raxon/countries.dart';
import 'package:raxon/main_connected.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;

// The sentence under the fields is raised once and read on every build, so the
// language re-letters it instead of leaving the other language's sentence on
// screen. The screen also starts clean when it flips between sign-in and
// sign-up: a failure raised on one is not the next screen's.
//
// The checks drive the screen's own state and callbacks rather than synthetic
// taps: what broke was the state the screen keeps, and the pill's tap already
// has its own test in lang_toggle_test.dart.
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

Future<void> submitEmptyForm(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(FilledButton, 'تسجيل الدخول'), warnIfMissed: false);
  await tester.pump();
}

// The sign-in / sign-up switch and the way back, through the button's own
// callback.
Future<void> pressButton(WidgetTester tester, String label) async {
  final button = tester.widget<TextButton>(find.widgetWithText(TextButton, label));
  button.onPressed!();
  await tester.pump();
}

void main() {
  setUpAll(() {
    tzdata.initializeTimeZones();
    displayCountry.value = countryByIso('EG');
  });

  testWidgets('the empty-form error follows the language both ways', (tester) async {
    await pumpSignIn(tester);
    await submitEmptyForm(tester);
    expect(find.text(arError), findsOneWidget);

    lang.value = true;
    await tester.pump();
    expect(find.text(enError), findsOneWidget);
    expect(find.text(arError), findsNothing);

    lang.value = false;
    await tester.pump();
    expect(find.text(arError), findsOneWidget);
    expect(find.text(enError), findsNothing);
  });

  testWidgets('the sign-up screen starts clean, and so does the way back', (tester) async {
    await pumpSignIn(tester);
    await submitEmptyForm(tester);
    expect(find.text(arError), findsOneWidget);

    await pressButton(tester, 'إنشاء حساب جديد');
    expect(find.text('الاسم الظاهر'), findsOneWidget); // the sign-up screen is up
    expect(find.text(arError), findsNothing);
    expect(find.text(enError), findsNothing);

    await pressButton(tester, 'لديك حساب؟ تسجيل الدخول');
    expect(find.text(arError), findsNothing);
    expect(find.text(enError), findsNothing);
  });
}
