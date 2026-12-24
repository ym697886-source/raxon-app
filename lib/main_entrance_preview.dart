// Review only. Not an app entry point and not shipped: it shows the real
// entrance overlay over the real sign-in screen so the widget can be filmed
// frame by frame with --dart-define=ENTRANCE_PREVIEW=true, which freezes it at
// ?entranceMs=<ms>&variant=3.
import 'package:flutter/material.dart';

import 'aurora.dart' show kMidnight, kPanel, kLime, kMint;
import 'entrance.dart';
import 'main_connected.dart' show AuthScreen;

void main() => runApp(const _PreviewApp());

class _PreviewApp extends StatelessWidget {
  const _PreviewApp();
  @override
  Widget build(BuildContext context) => EntranceOverlay(
        child: MaterialApp(
          title: 'RAXON',
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            brightness: Brightness.dark,
            scaffoldBackgroundColor: kMidnight,
            colorScheme: ColorScheme.dark(primary: kLime, secondary: kMint, surface: kPanel),
            useMaterial3: true,
          ),
          builder: _rtl,
          home: const AuthScreen(),
        ),
      );
}

Widget _rtl(BuildContext c, Widget? child) =>
    Directionality(textDirection: TextDirection.rtl, child: child ?? const SizedBox.shrink());
