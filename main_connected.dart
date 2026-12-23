
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:image_picker/image_picker.dart';

const navy = Color(0xFF071C2A), panel = Color(0xFF102B38);
const green = Color(0xFF9ABF83), mint = Color(0xFFC2D8B5), muted = Color(0xFF9FB1B7);
final db = Supabase.instance.client;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  const url = String.fromEnvironment('SUPABASE_URL');
  const key = String.fromEnvironment('SUPABASE_ANON_KEY');

  if (url.isEmpty || key.isEmpty) {
    runApp(const MaterialApp(home: ConfigScreen()));
    return;
  }

  await Supabase.initialize(url: url, anonKey: key);
  runApp(const RaxonConnectedApp());
}

class ConfigScreen extends StatelessWidget {
  const ConfigScreen({super.key});

  @override
  Widget build(BuildContext c) => const Scaffold(
    backgroundColor: navy,
    body: Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          'RAXON\nSet SUPABASE_URL and SUPABASE_ANON_KEY using --dart-define.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white, fontSize: 20),
        ),
      ),
    ),
  );
}

class RaxonConnectedApp extends StatelessWidget {
  const RaxonConnectedApp({super.key});

  @override
  Widget build(BuildContext c) => MaterialApp(
    title: 'RAXON',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: navy,
      colorScheme: const ColorScheme.dark(
        primary: green,
        secondary: mint,
        surface: panel,
      ),
      useMaterial3: true,
    ),
    home: StreamBuilder<AuthState>(
      stream: db.auth.onAuthStateChange,
      builder: (c, s) => db.auth.currentSession == null
          ? const AuthScreen()
          : const MainShell(),
    ),
  );
}

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final email = TextEditingController();
  final password = TextEditingController();
  final name = TextEditingController();

  bool signup = false, busy = false;
  String? error;

  Future<void> submit() async {
    setState(() {
      busy = true;
      error = null;
    });

    try {
      if (signup) {
        await db.auth.signUp(
          email: email.text.trim(),
          password: password.text,
          data: {'display_name': name.text.trim()},
        );
      } else {
        await db.auth.signInWithPassword(
          email: email.text.trim(),
          password: password.text,
        );
      }
    } on AuthException catch (e) {
      error = e.message;
    } catch (e) {
      error = e.toString();
    }

    if (mounted) {
      setState(() {
        busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext c) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 430),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(Icons.sports_tennis, color: green, size: 58),
                const SizedBox(height: 8),
                const Text(
                  'RAXON',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 2,
                  ),
                ),
                const SizedBox(height: 28),
                if (signup) field(name, 'الاسم الظاهر'),
                field(email, 'البريد الإلكتروني'),
                field(password, 'كلمة المرور', obscure: true),
                if (error != null)
                  Text(error!, style: const TextStyle(color: Colors.redAccent)),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: busy ? null : submit,
                  child: Text(busy ? '...' : signup ? 'إنشاء حساب' : 'تسجيل الدخول'),
                ),
                TextButton(
                  onPressed: () => setState(() => signup = !signup),
                  child: Text(
                    signup ? 'لديك حساب؟ تسجيل الدخول' : 'إنشاء حساب جديد',
                  ),
                ),
                TextButton(
                  onPressed: () async {
                    if (email.text.trim().isEmpty) {
                      setState(() => error = 'اكتب البريد الإلكتروني أولاً');
                      return;
                    }

                    try {
                      await db.auth.resetPasswordForEmail(email.text.trim());
                      setState(() {
                        error = 'إذا كان البريد مسجلاً، سيصلك رابط الاستعادة.';
                      });
                    } catch (e) {
                      setState(() => error = e.toString());
                    }
                  },
                  child: const Text('نسيت كلمة المرور؟'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget field(
    TextEditingController x,
    String label, {
    bool obscure = false,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: x,
          obscureText: obscure,
          decoration: InputDecoration(
            labelText: label,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
      );
}

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int tab = 0;

  final pages = const [
    Dashboard(),
    SportsScreen(),
    MatchesScreen(),
    StoreScreen(),
    ProfileScreen(),
  ];

  @override
  Widget build(BuildContext c) => Scaffold(
    body: pages[tab],
    bottomNavigationBar: NavigationBar(
      selectedIndex: tab,
      onDestinationSelected: (i) => setState(() => tab = i),
      destinations: const [
        NavigationDestination(icon: Icon(Icons.home_outlined), label: 'الرئيسية'),
        NavigationDestination(icon: Icon(Icons.sports_tennis), label: 'الرياضات'),
        NavigationDestination(icon: Icon(Icons.event_note), label: 'المباريات'),
        NavigationDestination(icon: Icon(Icons.storefront), label: 'المتجر'),
        NavigationDestination(icon: Icon(Icons.person_outline), label: 'حسابي'),
      ],
    ),
  );
}

class Frame extends StatelessWidget {
  final String title;
  final Widget child;

  const Frame(this.title, this.child, {super.key});

  @override
  Widget build(BuildContext c) => SafeArea(
    child: CustomScrollView(
      slivers: [
        SliverAppBar(
          pinned: true,
          title: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          actions: [
            IconButton(
              onPressed: () => db.auth.signOut(),
              icon: const Icon(Icons.logout),
            ),
          ],
        ),
        SliverPadding(
          padding: const EdgeInsets.all(16),
          sliver: SliverToBoxAdapter(child: child),
        ),
      ],
    ),
  );
}

class Dashboard extends StatelessWidget {
  const Dashboard({super.key});

  @override
  Widget build(BuildContext c) {
    final user = db.auth.currentUser;

    return Frame(
      'RAXON',
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: const LinearGradient(
                colors: [Color(0xFF173B43), Color(0xFF0B2635)],
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'أهلاً ${user?.userMetadata?['display_name'] ?? user?.email ?? ''}',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'تقييم مستقل لكل رياضة. نقاط المكافآت منفصلة عن تقييمك الفني.',
                  style: TextStyle(color: mint),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const _PointsCard(),
          const SizedBox(height: 14),
          const Text(
            'ملفك الرياضي',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: db
                .from('player_sport_ratings')
                .select('*')
                .eq('player_id', user!.id),
            builder: (c, s) {
              if (s.hasError) return ErrorBox(s.error.toString());
              if (!s.hasData) return const Busy();

              if (s.data!.isEmpty) {
                return const InfoCard(
                  'لا توجد تقييمات فنية مسجلة حتى الآن. ستظهر هنا بعد اعتماد تقييمك.',
                );
              }

              return Column(
                children: s.data!
                    .map(
                      (r) => InfoCard(
                        'تقييم رياضي: ${r['rating'] ?? r['score'] ?? 'بانتظار الاعتماد'}',
                      ),
                    )
                    .toList(),
              );
            },
          ),
          const SizedBox(height: 12),
          const InfoCard(
            'RAXON Exchange: الترتيب الفعلي يظهر عند توفر نتائج معتمدة ولاعبين مشاركين.',
          ),
        ],
      ),
    );
  }
}

class _PointsCard extends StatelessWidget {
  const _PointsCard();

  @override
  Widget build(BuildContext c) => FutureBuilder<List<Map<String, dynamic>>>(
    future: db.from('player_points_balances').select('*'),
    builder: (c, s) {
      if (s.hasError) {
        return const InfoCard('رصيد النقاط غير متاح حاليًا.');
      }
      if (!s.hasData) return const Busy();

      final row = s.data!.firstWhere(
        (x) => x.values.any((v) => v == db.auth.currentUser?.id),
        orElse: () => {},
      );

      final value = row['balance'] ?? row['points_balance'] ?? '—';
      return InfoCard('رصيد RAXON Points: $value');
    },
  );
}

class SportsScreen extends StatelessWidget {
  const SportsScreen({super.key});

  @override
  Widget build(BuildContext c) => Frame(
    'رياضاتك',
    FutureBuilder<List<Map<String, dynamic>>>(
      future: db.from('sports').select('*').eq('is_active', true),
      builder: (c, s) {
        if (s.hasError) return ErrorBox(s.error.toString());
        if (!s.hasData) return const Busy();

        return Column(
          children: s.data!
              .map(
                (x) => Card(
                  child: ListTile(
                    leading: const Icon(Icons.sports_tennis, color: mint),
                    title: Text('${x['name_ar'] ?? x['name_en'] ?? x['slug']}'),
                    subtitle: Text('${x['name_en'] ?? ''}'),
                    trailing: const Icon(Icons.chevron_left),
                    onTap: () => Navigator.push(
                      c,
                      MaterialPageRoute(
                        builder: (_) => SportSkills(
                          id: '${x['id']}',
                          name: '${x['name_ar'] ?? x['name_en'] ?? ''}',
                        ),
                      ),
                    ),
                  ),
                ),
              )
              .toList(),
        );
      },
    ),
  );
}

class SportSkills extends StatelessWidget {
  final String id, name;

  const SportSkills({
    super.key,
    required this.id,
    required this.name,
  });

  @override
  Widget build(BuildContext c) => Scaffold(
    appBar: AppBar(title: Text(name)),
    body: FutureBuilder<List<Map<String, dynamic>>>(
      future: db.from('skill_catalog').select('*').eq('sport_id', id),
      builder: (c, s) {
        if (s.hasError) return ErrorBox(s.error.toString());
        if (!s.hasData) return const Busy();

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            ...s.data!.map(
              (x) => InfoCard(
                '${x['name_ar'] ?? x['name_en'] ?? x['slug']}',
              ),
            ),
            const InfoCard(
              'مستويات التقييم الحالية مسودات، وليست معيارًا رسميًا معتمدًا.',
            ),
          ],
        );
      },
    ),
  );
}

class MatchesScreen extends StatelessWidget {
  const MatchesScreen({super.key});

  @override
  Widget build(BuildContext c) => Frame(
    'المباريات',
    FutureBuilder<List<Map<String, dynamic>>>(
      future: db
          .from('matches')
          .select('*')
          .order('starts_at', ascending: false)
          .limit(50),
      builder: (c, s) {
        if (s.hasError) return ErrorBox(s.error.toString());
        if (!s.hasData) return const Busy();
        if (s.data!.isEmpty) {
          return const InfoCard('لا توجد مباريات مسجلة بعد.');
        }

        return Column(
          children: s.data!
              .map(
                (m) => InfoCard(
                  'الموعد: ${m['starts_at'] ?? 'غير محدد'}\n'
                  'المكان: ${m['venue'] ?? '—'}\n'
                  'الحالة: ${m['status'] ?? '—'}',
                ),
              )
              .toList(),
        );
      },
    ),
  );
}

class StoreScreen extends StatelessWidget {
  const StoreScreen({super.key});

  @override
  Widget build(BuildContext c) => Frame(
    'متجر RAXON',
    FutureBuilder<List<Map<String, dynamic>>>(
      future: db.from('store_items').select('*').eq('is_active', true),
      builder: (c, s) {
        if (s.hasError) return ErrorBox(s.error.toString());
        if (!s.hasData) return const Busy();
        if (s.data!.isEmpty) {
          return const InfoCard('المتجر لا يحتوي منتجات متاحة حاليًا.');
        }

        return Column(
          children: s.data!
              .map(
                (item) => Card(
                  child: ListTile(
                    title: Text('${item['name'] ?? item['title'] ?? 'منتج'}'),
                    subtitle: Text(
                      'السعر: ${item['points_price'] ?? item['price_points'] ?? '—'} نقطة',
                    ),
                    trailing: FilledButton(
                      onPressed: () => _redeem(c, '${item['id']}'),
                      child: const Text('استبدال'),
                    ),
                  ),
                ),
              )
              .toList(),
        );
      },
    ),
  );
}

Future<void> _redeem(BuildContext c, String id) async {
  try {
    final result = await db.functions.invoke(
      'raxon-redeem-store-item',
      body: {'item_id': id},
    );

    if (c.mounted) {
      ScaffoldMessenger.of(c).showSnackBar(
        SnackBar(
          content: Text(
            result.status == 200
                ? 'تم إرسال طلب الاستبدال بنجاح'
                : 'تعذر إتمام الاستبدال: ${result.data}',
          ),
        ),
      );
    }
  } catch (e) {
    if (c.mounted) {
      ScaffoldMessenger.of(c).showSnackBar(
        SnackBar(content: Text('فشل الاستبدال: $e')),
      );
    }
  }
}

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext c) {
    final u = db.auth.currentUser;

    return Frame(
      'حسابي',
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InfoCard('البريد الإلكتروني: ${u?.email ?? '—'}'),
          const SizedBox(height: 12),
          const VideoUploadCard(),
          const SizedBox(height: 12),
          FilledButton.tonal(
            onPressed: () => db.auth.signOut(),
            child: const Text('تسجيل الخروج'),
          ),
        ],
      ),
    );
  }
}

class VideoUploadCard extends StatefulWidget {
  const VideoUploadCard({super.key});

  @override
  State<VideoUploadCard> createState() => _VideoUploadCardState();
}

class _VideoUploadCardState extends State<VideoUploadCard> {
  bool busy = false;
  String message = 'الفيديوهات تحفظ في مساحة خاصة بحسابك.';

  Future<void> pick() async {
    final file = await ImagePicker().pickVideo(
      source: ImageSource.gallery,
    );

    if (file == null) return;

    setState(() => busy = true);

    try {
      final uid = db.auth.currentUser!.id;
      final ext = file.name.contains('.')
          ? file.name.split('.').last
          : 'mp4';

      final path = '$uid/${DateTime.now().millisecondsSinceEpoch}.$ext';

      await db.storage.from('player-videos').upload(
        path,
        File(file.path),
        fileOptions: const FileOptions(upsert: false),
      );

      setState(() {
        message = 'تم رفع الفيديو إلى التخزين الخاص. التحليل الآلي غير مفعّل بعد.';
      });
    } catch (e) {
      setState(() => message = 'تعذر رفع الفيديو: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext c) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'فيديوهات التدريب',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(message),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: busy ? null : pick,
            icon: const Icon(Icons.upload_file),
            label: Text(busy ? 'جارٍ الرفع...' : 'اختيار فيديو ورفعه'),
          ),
        ],
      ),
    ),
  );
}

class InfoCard extends StatelessWidget {
  final String text;

  const InfoCard(this.text, {super.key});

  @override
  Widget build(BuildContext c) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Text(text),
    ),
  );
}

class Busy extends StatelessWidget {
  const Busy({super.key});

  @override
  Widget build(BuildContext c) => const Padding(
    padding: EdgeInsets.all(24),
    child: Center(child: CircularProgressIndicator()),
  );
}

class ErrorBox extends StatelessWidget {
  final String error;

  const ErrorBox(this.error, {super.key});

  @override
  Widget build(BuildContext c) => InfoCard(
    'تعذر تحميل البيانات. تحقق من الاتصال والصلاحيات.\n$error',
  );
}
