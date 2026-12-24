import 'package:flutter/material.dart';

void main() => runApp(const RaxonApp());

const navy = Color(0xFF07080B);
const panel = Color(0xFF101218);
const green = Color(0xFFE9FF41);
const mint = Color(0xFFD5DAE1);
const muted = Color(0xFF8B9099);

class RaxonApp extends StatefulWidget {
  const RaxonApp({super.key});
  @override
  State<RaxonApp> createState() => _RaxonAppState();
}

class _RaxonAppState extends State<RaxonApp> {
  bool arabic = true;
  int selected = 0;

  String tr(String ar, String en) => arabic ? ar : en;

  @override
  Widget build(BuildContext context) {
    final titles = [
      tr('الرئيسية', 'Home'),
      tr('المباريات', 'Matches'),
      tr('التحليل', 'Analyze'),
      tr('البطولات', 'Tournaments'),
      tr('المتجر', 'Store'),
    ];
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'RAXON',
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: navy,
        colorScheme: const ColorScheme.dark(
          primary: green, secondary: mint, surface: panel,
        ),
        fontFamily: 'Roboto',
        useMaterial3: true,
      ),
      home: Directionality(
        textDirection: arabic ? TextDirection.rtl : TextDirection.ltr,
        child: Scaffold(
          appBar: AppBar(
            backgroundColor: navy,
            elevation: 0,
            titleSpacing: 20,
            title: const Row(
              children: [
                Text('R', style: TextStyle(color: green, fontSize: 30, fontWeight: FontWeight.w900)),
                SizedBox(width: 5),
                Text('RAXON', style: TextStyle(letterSpacing: 2.2, fontWeight: FontWeight.w800)),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => setState(() => arabic = !arabic),
                child: Text(arabic ? 'EN' : 'عربي', style: const TextStyle(color: mint, fontWeight: FontWeight.bold)),
              ),
              IconButton(onPressed: () {}, icon: const Icon(Icons.notifications_none_rounded)),
              const SizedBox(width: 8),
            ],
          ),
          body: SafeArea(
            child: LayoutBuilder(builder: (context, c) {
              final wide = c.maxWidth >= 760;
              return Row(
                children: [
                  if (wide)
                    NavigationRail(
                      backgroundColor: const Color(0xFF0A0C11),
                      selectedIndex: selected,
                      onDestinationSelected: (v) => setState(() => selected = v),
                      labelType: NavigationRailLabelType.all,
                      destinations: [
                        _rail(Icons.home_rounded, titles[0]),
                        _rail(Icons.sports_tennis_rounded, titles[1]),
                        _rail(Icons.analytics_rounded, titles[2]),
                        _rail(Icons.emoji_events_rounded, titles[3]),
                        _rail(Icons.shopping_bag_outlined, titles[4]),
                      ],
                    ),
                  Expanded(
                    child: selected == 0
                        ? _home(context, wide, tr)
                        : _section(context, selected, titles[selected], tr),
                  ),
                ],
              );
            }),
          ),
          bottomNavigationBar: LayoutBuilder(builder: (context, c) {
            if (c.maxWidth >= 760) return const SizedBox.shrink();
            return NavigationBar(
              backgroundColor: const Color(0xFF0A0C11),
              selectedIndex: selected,
              onDestinationSelected: (v) => setState(() => selected = v),
              indicatorColor: green.withOpacity(.18),
              destinations: [
                _nav(Icons.home_rounded, titles[0]),
                _nav(Icons.sports_tennis_rounded, titles[1]),
                _nav(Icons.analytics_rounded, titles[2]),
                _nav(Icons.emoji_events_rounded, titles[3]),
                _nav(Icons.shopping_bag_outlined, titles[4]),
              ],
            );
          }),
        ),
      ),
    );
  }

  NavigationRailDestination _rail(IconData icon, String label) =>
      NavigationRailDestination(icon: Icon(icon), label: Text(label));
  NavigationDestination _nav(IconData icon, String label) =>
      NavigationDestination(icon: Icon(icon), label: label);

  Widget _home(BuildContext context, bool wide, String Function(String, String) tr) {
    final sports = [
      ('🎾', 'Padel', 'بادل', '8.7', 'Advanced'),
      ('🎾', 'Tennis', 'تنس', '8.2', 'Advanced'),
      ('🏸', 'Badminton', 'ريشة طائرة', '7.8', 'Intermediate'),
      ('🏓', 'Table Tennis', 'تنس الطاولة', '8.0', 'Advanced'),
      ('🥎', 'Squash', 'اسكواش', '7.5', 'Intermediate'),
      ('🏓', 'Pickleball', 'بيكل بول', '—', 'Not rated'),
    ];
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(wide ? 28 : 16, 12, wide ? 28 : 16, 28),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _hero(tr),
              const SizedBox(height: 18),
              LayoutBuilder(builder: (context, box) {
                final two = box.maxWidth > 650;
                return two
                    ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Expanded(child: _progressCard(tr)),
                        const SizedBox(width: 14),
                        Expanded(child: _pointsCard(tr)),
                      ])
                    : Column(children: [_progressCard(tr), const SizedBox(height: 12), _pointsCard(tr)]);
              }),
              const SizedBox(height: 24),
              _heading(tr('رياضاتك', 'Your sports'), tr('عرض المستويات لكل رياضة', 'Independent level for each sport')),
              const SizedBox(height: 12),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: sports.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: wide ? 3 : 2,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: wide ? 2.25 : 1.45,
                ),
                itemBuilder: (context, i) {
                  final s = sports[i];
                  return Container(
                    padding: const EdgeInsets.all(14),
                    decoration: _decoration(),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      Row(children: [
                        Text(s.$1, style: const TextStyle(fontSize: 23)),
                        const SizedBox(width: 7),
                        Expanded(child: Text(tr(s.$3, s.$2), style: const TextStyle(fontWeight: FontWeight.bold))),
                      ]),
                      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                        Text(s.$5, style: const TextStyle(color: muted, fontSize: 11)),
                        Text(s.$4 == '—' ? '—' : '${s.$4}/10', style: const TextStyle(color: mint, fontSize: 17, fontWeight: FontWeight.bold)),
                      ]),
                    ]),
                  );
                },
              ),
              const SizedBox(height: 24),
              _heading(tr('تطور مستواك', 'Your progress'), tr('مقارنة آخر تقييم بالسابق', 'Latest rating compared with previous')),
              const SizedBox(height: 12),
              _progressChart(tr),
              const SizedBox(height: 18),
              _heading(tr('RAXON Exchange', 'RAXON Exchange'), tr('ترتيب منفصل لكل رياضة', 'Separate ranking by sport')),
              const SizedBox(height: 10),
              _exchangeCard(tr),
            ],
          ),
        ),
      ),
    );
  }

  Widget _hero(String Function(String, String) tr) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(24),
      gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF141720), Color(0xFF0F1116)]),
      border: Border.all(color: const Color(0xFF23272F)),
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(color: green, borderRadius: BorderRadius.circular(999)),
          child: Text(tr('محترف', 'Pro'), style: const TextStyle(color: Color(0xFF06070A), fontSize: 11, fontWeight: FontWeight.w800)),
        ),
        const Spacer(),
        Container(width: 40, height: 40, decoration: BoxDecoration(color: const Color(0xFF1B1F26), shape: BoxShape.circle, border: Border.all(color: const Color(0xFF2A2F38))), child: const Icon(Icons.person_rounded, color: mint, size: 22)),
      ]),
      const SizedBox(height: 12),
      Text(tr('لاعب RAXON', 'RAXON Player'), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
      const SizedBox(height: 3),
      Text(tr('عضو منذ 2023 · 128 مباراة', 'Member since 2023 · 128 matches'), style: const TextStyle(color: muted, fontSize: 11)),
      const SizedBox(height: 16),
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('التقييم العام', 'Overall rating'), style: const TextStyle(color: muted, fontSize: 11)),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            const Text('8.7', style: TextStyle(fontSize: 44, fontWeight: FontWeight.w900, color: green, height: 1)),
            const Padding(padding: EdgeInsets.only(bottom: 6, left: 3), child: Text('/10', style: TextStyle(color: muted, fontSize: 13))),
          ]),
        ]),
        const Spacer(),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(tr('نقاطك', 'Your points'), style: const TextStyle(color: muted, fontSize: 11)),
          const Text('2,850', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, height: 1.2)),
        ]),
      ]),
      const SizedBox(height: 14),
      ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: const LinearProgressIndicator(value: .87, minHeight: 4, backgroundColor: Color(0xFF23272F), valueColor: AlwaysStoppedAnimation(green)),
      ),
    ]),
  );

  Widget _progressCard(String Function(String, String) tr) => _card(
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(tr('التقييم العام', 'Overall rating'), style: const TextStyle(color: muted)),
      const SizedBox(height: 8),
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        const Text('8.7', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w800)),
        Padding(padding: const EdgeInsets.only(bottom: 6), child: Text('/10', style: const TextStyle(color: muted))),
        const Spacer(),
        const Icon(Icons.trending_up, color: green),
        const Text('+0.3', style: TextStyle(color: green, fontWeight: FontWeight.bold)),
      ]),
      const SizedBox(height: 5),
      Text(tr('مقارنة بآخر تقييم', 'Compared with last assessment'), style: const TextStyle(color: muted, fontSize: 11)),
    ]),
  );

  Widget _pointsCard(String Function(String, String) tr) => _card(
    child: Row(children: [
      const Icon(Icons.stars_rounded, color: mint, size: 36),
      const SizedBox(width: 12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(tr('رصيد نقاطك', 'Your points balance'), style: const TextStyle(color: muted, fontSize: 12)),
        const Text('2,850', style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800)),
      ])),
      OutlinedButton(onPressed: () {}, style: OutlinedButton.styleFrom(foregroundColor: mint, side: const BorderSide(color: green)), child: Text(tr('المتجر', 'Store'))),
    ]),
  );

  Widget _progressChart(String Function(String, String) tr) => _card(
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text(tr('آخر 6 تقييمات', 'Last 6 assessments'), style: const TextStyle(fontWeight: FontWeight.bold)),
        const Text('+0.8', style: TextStyle(color: green, fontWeight: FontWeight.bold)),
      ]),
      const SizedBox(height: 18),
      SizedBox(height: 92, width: double.infinity, child: CustomPaint(painter: _LinePainter())),
      const Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text('01', style: TextStyle(color: muted, fontSize: 10)),
        Text('02', style: TextStyle(color: muted, fontSize: 10)),
        Text('03', style: TextStyle(color: muted, fontSize: 10)),
        Text('04', style: TextStyle(color: muted, fontSize: 10)),
        Text('05', style: TextStyle(color: muted, fontSize: 10)),
        Text('06', style: TextStyle(color: muted, fontSize: 10)),
      ]),
    ]),
  );

  Widget _exchangeCard(String Function(String, String) tr) => _card(
    child: Row(children: [
      const CircleAvatar(backgroundColor: Color(0xFF1B1F26), child: Icon(Icons.leaderboard_rounded, color: mint)),
      const SizedBox(width: 12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(tr('ترتيبك في البادل', 'Your Padel ranking'), style: const TextStyle(fontWeight: FontWeight.bold)),
        Text(tr('مثال تجريبي – الترتيب الفعلي يتطلب بيانات لاعبين', 'Demo only – live ranking requires player data'), style: const TextStyle(color: muted, fontSize: 10)),
      ])),
      const Text('#124', style: TextStyle(color: mint, fontSize: 22, fontWeight: FontWeight.w800)),
    ]),
  );

  Widget _heading(String title, String subtitle) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
    const SizedBox(height: 3),
    Text(subtitle, style: const TextStyle(color: muted, fontSize: 11)),
  ]);

  Widget _card({required Widget child}) => Container(
    width: double.infinity, padding: const EdgeInsets.all(16),
    decoration: _decoration(), child: child,
  );

  BoxDecoration _decoration() => BoxDecoration(
    color: panel, borderRadius: BorderRadius.circular(20),
    border: Border.all(color: const Color(0xFF23272F).withOpacity(.75)),
  );

  Widget _section(BuildContext context, int index, String title, String Function(String, String) tr) {
    final details = [
      (Icons.sports_tennis_rounded, tr('المباريات القادمة وسجل المباريات سيظهر هنا.', 'Upcoming matches and match history will appear here.'), tr('أنشئ مباراة أو أضف نتيجة.', 'Create a match or add a result.')),
      (Icons.analytics_rounded, tr('ارفع فيديو المباراة لتحليل الضربات والحركات.', 'Upload a match video to analyze shots and movement.'), tr('تحليل الفيديو الذكي يحتاج ربط خدمة تحليل وتدريب نموذج.', 'AI video analysis requires an integrated analysis service and trained model.')),
      (Icons.emoji_events_rounded, tr('اكتشف البطولات وسجّل نتائجك.', 'Discover tournaments and record results.'), tr('البطولات والتصنيفات ستُربط بقاعدة بيانات.', 'Tournaments and rankings will be connected to a backend.')),
      (Icons.shopping_bag_outlined, tr('استخدم نقاط RAXON لاستبدال المكافآت.', 'Use RAXON Points to redeem rewards.'), tr('النقاط التجريبية هنا غير قابلة للاستبدال حاليًا.', 'Demo points are not redeemable yet.')),
    ];
    final d = details[index - 1];
    return Center(child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 760),
      child: Padding(padding: const EdgeInsets.all(20), child: _card(child: Column(
        mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(d.$1, color: mint, size: 38),
          const SizedBox(height: 14),
          Text(title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text(d.$2, style: const TextStyle(fontSize: 15)),
          const SizedBox(height: 8),
          Text(d.$3, style: const TextStyle(color: muted, fontSize: 12)),
          const SizedBox(height: 18),
          FilledButton.icon(onPressed: () {}, icon: const Icon(Icons.add), label: Text(tr('قريبًا', 'Coming soon'))),
        ],
      ))),
    ));
  }
}

class _LinePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()..color = const Color(0xFF23272F)..strokeWidth = 1;
    for (int i = 1; i <= 3; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    final points = [
      Offset(0, size.height * .78), Offset(size.width * .19, size.height * .68),
      Offset(size.width * .38, size.height * .72), Offset(size.width * .57, size.height * .48),
      Offset(size.width * .78, size.height * .38), Offset(size.width, size.height * .18),
    ];
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final p in points.skip(1)) { path.lineTo(p.dx, p.dy); }
    final line = Paint()..color = green..strokeWidth = 3..style = PaintingStyle.stroke..strokeCap = StrokeCap.round;
    canvas.drawPath(path, line);
    final dot = Paint()..color = mint;
    for (final p in points) { canvas.drawCircle(p, 4, dot); }
  }
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
