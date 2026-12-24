import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raxon/aurora.dart' show LangPill;
import 'package:raxon/countries.dart';
import 'package:raxon/main_connected.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;

// The language pill on the sign-in has to switch the screen both ways. It broke
// once already: the sign-in is mounted from the first frame and returned as a
// const widget, and the element tree skips an identical const widget, so a flip
// of `lang` never reached the screen. This test pumps the real app root in its
// boot phase, so it fails the same way the app did.
void main() {
  setUpAll(() {
    tzdata.initializeTimeZones();
    displayCountry.value = countryByIso('EG');
  });

  testWidgets('the pill switches the sign-in to English and back', (tester) async {
    SharedPreferences.setMockInitialValues({});
    lang.value = false;
    backendReady.value = false;
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await tester.pumpWidget(const RaxonConnectedApp());
    await tester.pump();

    const arabic = 'أهلاً بيك تاني، كمّل من حيث ما وقفت.';
    const english = 'Pick up where you left off.';
    expect(find.text(arabic), findsOneWidget);

    await tester.tap(find.byType(LangPill), warnIfMissed: false);
    await tester.pump();
    expect(find.text(english), findsOneWidget);
    expect(find.text(arabic), findsNothing);

    await tester.tap(find.byType(LangPill), warnIfMissed: false);
    await tester.pump();
    expect(find.text(arabic), findsOneWidget);
    expect(find.text(english), findsNothing);
  });
}
