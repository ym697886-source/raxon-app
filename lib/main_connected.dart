
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'countries.dart';
import 'flags.dart';
import 'doh_web.dart' if (dart.library.io) 'doh_io.dart';
import 'aurora.dart';
import 'entrance.dart';

const navy = kMidnight, panel = kPanel;
// Content settles at this width on tablets and in landscape instead of stretching.
const kMaxContentWidth = 760.0;

// Flags are bundled PNG assets: Android ships no flag glyphs, so an emoji flag
// renders as two empty boxes there, and a text badge is not a flag. The asset
// always draws, on the phone and in the browser alike.
class FlagBadge extends StatelessWidget{
 final String iso;final double size;
 const FlagBadge(this.iso,{super.key,this.size=22});
 @override Widget build(BuildContext c){
  final code=iso.toLowerCase();
  final fallback=Center(child:Text(iso.toUpperCase(),maxLines:1,style:TextStyle(fontSize:size*0.42,fontWeight:FontWeight.w800,color:mint,letterSpacing:.4)));
  return Container(
   width:size*1.5,height:size,clipBehavior:Clip.antiAlias,
   decoration:BoxDecoration(color:const Color(0xFF161A22),border:Border.all(color:const Color(0xFF2A3040)),borderRadius:BorderRadius.circular(3)),
   child:kFlagAssets.contains(code)
    ? Image.asset(flagAsset(code),fit:BoxFit.cover,filterQuality:FilterQuality.medium,errorBuilder:(_,__,___)=>fallback)
    : fallback,
  );
 }
}
const green = kLime, mint = kMint, muted = kMutedText;
SupabaseClient get db => Supabase.instance.client;

// The sign-in is mounted behind the entrance from the first frame, before the
// backend is up, so clearing the overlay reveals a screen that already exists.
// This flips once Supabase.initialize has returned.
//
// The sign-in it returns must stay a fresh AuthScreen() rather than a const
// one: an identical const widget is skipped by the element tree, so the screen
// would never rebuild when the language pill flips `lang`, and the toggle would
// look dead. One rebuild of an already-built subtree is the price of it
// working.
final ValueNotifier<bool> backendReady = ValueNotifier<bool>(false);
final lang = ValueNotifier<bool>(false); // false = Arabic, true = English
// Name changes are limited by the database, not by the button: the app shows the
// same rules here so the user sees them before tapping save.
String cleanDisplayName(String raw)=>raw.trim().replaceAll(RegExp(r'\s+'),' ');
String? validateDisplayName(String raw){
  final v=cleanDisplayName(raw);
  if(v.length<2)return 'short';
  if(v.length>40)return 'long';
  if(!RegExp(r"^[\p{L}][\p{L} .'\-]*$",unicode:true).hasMatch(v))return 'chars';
  return null;
}
String nameErrorText(String code)=>switch(code){
  'short'=>tr('الاسم قصير جدًا.','That name is too short.'),
  'long'=>tr('الاسم طويل جدًا.','That name is too long.'),
  'chars'=>tr('استخدم حروفًا ومسافات فقط.','Use letters and spaces only.'),
  'locked'=>tr('لا يمكن تغيير الاسم الآن.','The name cannot be changed yet.'),
  'not_signed_in'=>tr('سجّل الدخول أولاً.','Sign in first.'),
  _=>tr('تعذر تحديث الاسم.','Could not update the name.'),
};
String two(int v)=>v.toString().padLeft(2,'0');
Future<bool> confirmBiometric()async{
 try{
  final auth=LocalAuthentication();
  final can=(await auth.canCheckBiometrics)||(await auth.isDeviceSupported());
  if(!can)return false;
  return await auth.authenticate(localizedReason:tr('تأكيد تفعيل القفل','Confirm biometric lock'),options:const AuthenticationOptions(biometricOnly:false,stickyAuth:false)).timeout(const Duration(seconds:45));
 }catch(e){logError(e);return false;}
}

// The country picked at sign-up decides which zone times are shown in. It is
// only a display concern: stored timestamps stay UTC.
final displayCountry=ValueNotifier<Country?>(null);
DateTime parseWhen(Object? v){
  final d=DateTime.tryParse('$v');
  if(d==null)return DateTime.fromMillisecondsSinceEpoch(0);
  return d;
}
DateTime localWhen(Object? v){
  final d=parseWhen(v);
  final c=displayCountry.value;
  if(c==null)return d.toLocal();
  try{return tz.TZDateTime.from(d.isUtc?d:d.toUtc(),tz.getLocation(c.tz));}
  catch(_){return d.toLocal();}
}
// Times are always shown on a 12-hour clock: ص/م in Arabic, AM/PM in English.
String formatTime12(DateTime d){
  final h12=d.hour%12==0?12:d.hour%12;
  final suffix=d.hour<12?tr('ص','AM'):tr('م','PM');
  return '$h12:${two(d.minute)} $suffix';
}
String formatDateTime12(DateTime d)=>'${d.year}-${two(d.month)}-${two(d.day)} ${formatTime12(d)}';
String fmtWhen(Object? v){
  if(v==null)return '—';
  final raw='$v'.trim();
  if(raw.isEmpty)return '—';
  if(DateTime.tryParse(raw)==null)return '—';
  return formatDateTime12(localWhen(v));
}
String fmtDay(DateTime d)=>'${d.year}-${two(d.month)}-${two(d.day)}';
DateTime? nextNameChangeAt(DateTime? changedAt)=>changedAt==null?null:DateTime(changedAt.year,changedAt.month+6,changedAt.day);
String tr(String ar,String en)=>lang.value?en:ar;
// ---- user-facing errors -----------------------------------------------------
// Every failure reaches the screen through humanError(): one short sentence in
// the language the app is showing. Class names, status codes and backend text
// never reach the UI; the raw error and stack go to the log instead, so
// debugging keeps its detail.
const bool kErrorDemo = bool.fromEnvironment('ERROR_DEMO');

// ---- demo build -------------------------------------------------------------
// --dart-define=DEMO=true builds the review copy: it opens straight into the app
// as a demo player, with no sign-in, and a ranking that reads without an
// account. Every screen that shows sample numbers says so on the screen.
const bool kDemo = bool.fromEnvironment('DEMO');
const String demoPlayerAr = 'لاعب تجريبي';
const String demoPlayerEn = 'Demo Player';
const int demoPoints = 1250;

class DemoSport { final String slug, ar, en; const DemoSport(this.slug, this.ar, this.en); }
const List<DemoSport> demoSports = <DemoSport>[
 DemoSport('tennis', 'التنس', 'Tennis'),
 DemoSport('padel', 'البادل', 'Padel'),
 DemoSport('squash', 'الاسكواش', 'Squash'),
 DemoSport('table-tennis', 'تنس الطاولة', 'Table Tennis'),
 DemoSport('badminton', 'الريشة الطائرة', 'Badminton'),
 DemoSport('pickleball', 'البيكل بول', 'Pickleball'),
 DemoSport('speedball', 'كرة السرعة', 'Speedball'),
];
// The demo player's own analysis scores, one per sport.
const Map<String, double> demoMyScores = <String, double>{
 'tennis': 7.8, 'padel': 9.1, 'squash': 6.4, 'table-tennis': 5.9,
 'badminton': 7.2, 'pickleball': 8.3, 'speedball': 6.8,
};
String demoLevelKey(double s) => s >= 9 ? 'elite' : s >= 8 ? 'expert' : s >= 7 ? 'advanced' : s >= 6 ? 'upper_intermediate' : s >= 5 ? 'intermediate' : s >= 4 ? 'novice' : 'beginner';
// The seeded players each sport shows while the project has no publicly readable
// analysis scores: a fixed spread, so the order is visible with 9.5 at the top.
const Map<String, List<List<String>>> demoSeedNames = <String, List<List<String>>>{
 'tennis': [['عمر سليم', 'Omar Selim'], ['كريم عادل', 'Karim Adel'], ['هنا فتحي', 'Hana Fathy'], ['طارق نبيل', 'Tarek Nabil'], ['نور حسن', 'Nour Hassan']],
 'padel': [['ليلى مراد', 'Layla Mourad'], ['سيف الدين', 'Seif Eldin'], ['مروان فؤاد', 'Marwan Fouad'], ['دينا سمير', 'Dina Samir'], ['أحمد رامي', 'Ahmed Rami']],
 'squash': [['ياسمين علي', 'Yasmin Ali'], ['حسام الدين', 'Hossam Eldin'], ['رامي صبري', 'Ramy Sabry'], ['سلمى نبيل', 'Salma Nabil'], ['شريف عاطف', 'Sherif Atef']],
 'table-tennis': [['محمد عادل', 'Mohamed Adel'], ['إيمان حسن', 'Eman Hassan'], ['عادل كمال', 'Adel Kamal'], ['فرح ياسر', 'Farah Yasser'], ['باسم سامي', 'Bassem Samy']],
 'badminton': [['أمينة رشدي', 'Amina Roshdy'], ['زياد ماهر', 'Ziad Maher'], ['نادين فؤاد', 'Nadine Fouad'], ['خالد منير', 'Khaled Mounir'], ['روان طارق', 'Rawan Tarek']],
 'pickleball': [['طارق حسن', 'Tarek Hassan'], ['مي عبد الله', 'Mai Abdallah'], ['يوسف عادل', 'Youssef Adel'], ['سارة نبيل', 'Sara Nabil'], ['حسن عمر', 'Hassan Omar']],
 'speedball': [['مصطفى كامل', 'Mostafa Kamel'], ['نورهان سامي', 'Nourhan Samy'], ['عمر فتحي', 'Omar Fathy'], ['هبة مجدي', 'Heba Magdy'], ['أيمن رفعت', 'Ayman Refaat']],
};
const List<double> demoSeedScores = <double>[9.5, 8.4, 7.3, 6.1, 5.2];
// One row per player: rank, both names, the analysis score, and whether the row
// is seeded demo data instead of a real account.
List<Map<String, dynamic>> demoBoard(String slug) {
 final mine = demoMyScores[slug] ?? 6.5;
 final names = demoSeedNames[slug] ?? const <List<String>>[];
 final rows = <Map<String, dynamic>>[];
 for (var i = 0; i < names.length && i < demoSeedScores.length; i++) {
  rows.add(<String, dynamic>{'ar': names[i][0], 'en': names[i][1], 'score': demoSeedScores[i], 'demo': true});
 }
 rows.add(<String, dynamic>{'ar': demoPlayerAr, 'en': demoPlayerEn, 'score': mine, 'demo': true, 'me': true});
 rows.sort((a, b) => (b['score'] as double).compareTo(a['score'] as double));
 for (var i = 0; i < rows.length; i++) { rows[i]['rank'] = i + 1; }
 return rows;
}
// The demo player's own position in a sport's board.
int demoRankFor(String slug) {
 for (final r in demoBoard(slug)) { if (r['me'] == true) return (r['rank'] as num).toInt(); }
 return 0;
}
// A marker on every screen whose numbers are samples, so nothing on the demo
// build can be mistaken for the live product.
class DemoBanner extends StatelessWidget {
 const DemoBanner({super.key});
 @override Widget build(BuildContext c) => Container(
  margin: const EdgeInsets.only(bottom: 12),
  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
  decoration: BoxDecoration(color: const Color(0x1AE9FF41), border: Border.all(color: const Color(0x33E9FF41)), borderRadius: BorderRadius.circular(14)),
  child: Row(children: [
   Container(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2), decoration: BoxDecoration(color: green, borderRadius: BorderRadius.circular(999)), child: const Text('DEMO', style: TextStyle(color: Color(0xFF07080B), fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: .6))),
   const SizedBox(width: 8),
   Expanded(child: Text(tr('نسخة تجريبية بدون تسجيل دخول. الأرقام تجريبية.', 'Demo build with no sign-in. The numbers are sample data.'), style: const TextStyle(fontSize: 11.5, color: mint))),
  ]),
 );
}
void logError(Object? e, [StackTrace? st]) {
  debugPrint('[raxon] error ${e.runtimeType}: $e');
  if (st != null) debugPrint('[raxon] $st');
}
bool looksLikeEmail(String s) => RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$').hasMatch(s.trim());
String humanError(Object? e) {
  final msg = e is AuthException ? e.message : '$e';
  final code = e is AuthException ? (e.code ?? '') : (e is PostgrestException ? (e.code ?? '') : '');
  final status = e is AuthException ? (e.statusCode ?? '') : '';
  final s = '$code $msg'.toLowerCase();
  if (s.contains('over_email_send_rate_limit') || s.contains('rate limit') || s.contains('too many requests') || status == '429') {
    return tr('محاولات كثيرة في وقت قصير. انتظر دقيقة ثم أعد المحاولة.', 'Too many attempts in a short time. Wait a minute, then try again.');
  }
  if (s.contains('invalid login credentials') || s.contains('invalid_credentials')) {
    return tr('البريد الإلكتروني أو كلمة المرور غير صحيحة.', 'That email or password is not correct.');
  }
  if (s.contains('email not confirmed') || s.contains('email_not_confirmed')) {
    return tr('الحساب لم يُفعّل بعد. افتح رابط التأكيد في بريدك ثم سجّل الدخول.', 'This account is not confirmed yet. Open the confirmation link in your email, then sign in.');
  }
  if (s.contains('already registered') || s.contains('user_already_exists')) {
    return tr('هذا البريد مسجّل بالفعل. سجّل الدخول أو استعد كلمة المرور.', 'That email already has an account. Sign in, or reset the password.');
  }
  if (s.contains('weak_password') || (s.contains('password') && (s.contains('weak') || s.contains('at least') || s.contains('should be')))) {
    return tr('كلمة المرور ضعيفة. استخدم 10 أحرف على الأقل مع أرقام أو رموز.', 'That password is too weak. Use at least 10 characters, with numbers or symbols.');
  }
  if (s.contains('email_address_invalid') || s.contains('unable to validate email') || s.contains('invalid email') || (s.contains('email') && s.contains('invalid')) || s.contains('validation_failed')) {
    return tr('صيغة البريد الإلكتروني غير صحيحة.', 'That email address is not valid.');
  }
  if (s.contains('failed host lookup') || s.contains('socketexception') || s.contains('clientexception') || s.contains('connection refused') || s.contains('connection closed') || s.contains('network is unreachable') || s.contains('timed out') || s.contains('timeout') || s.contains('handshake') || s.contains('xmlhttprequest') || s.contains('failed to fetch')) {
    return tr('تعذر الاتصال بالشبكة. تحقق من اتصالك ثم أعد المحاولة.', 'Could not reach the network. Check your connection, then try again.');
  }
  if (s.contains('token has expired') || s.contains('otp_expired') || s.contains('invalid otp') || s.contains('token is invalid') || s.contains('invalid token')) {
    return tr('الرمز غير صحيح أو انتهت صلاحيته. اطلب رمزًا جديدًا.', 'That code is wrong or has expired. Ask for a new one.');
  }
  if (e is PostgrestException && (e.code == '42501' || e.code == '42P01' || e.code == 'PGRST301')) {
    return tr('ليس لديك صلاحية لهذا الإجراء.', 'You do not have access to that.');
  }
  return tr('حدث خطأ غير متوقع. أعد المحاولة بعد قليل.', 'Something went wrong. Try again in a moment.');
}
// A stand-in failure for the demo build only, so each error state can be looked
// at on screen without waiting for the real backend to produce it.
class DemoFailure implements Exception { final String m; const DemoFailure(this.m); @override String toString() => m; }
// A failure the app raises itself (a field that is empty, say). It is kept as a
// cause like any thrown error and resolved by humanError() when the screen
// builds, so the sentence is in the language the pill is showing right now.
class LocalFailure implements Exception { final String m; const LocalFailure(this.m); @override String toString() => m; }

// chevron_right is mirrored by the text direction, so it points forward in both
IconData get fwdIcon=>Icons.chevron_right;
// Rows carry both languages. Pick the chosen one, and fall back to whatever the
// row has so a missing translation still shows something readable.
String pick(Object? ar,Object? en){
  final a=(ar??'').toString().trim(),e=(en??'').toString().trim();
  return lang.value?(e.isNotEmpty?e:a):(a.isNotEmpty?a:e);
}
// Store rows keep the Arabic name in title and the English one in description.
String _storeTitle(Map<String,dynamic> item){
  final ar=(item['title']??item['name']??'').toString().trim();
  final en=(item['description']??'').toString().trim();
  return lang.value?(en.isNotEmpty?en:ar):(ar.isNotEmpty?ar:en);
}
String _storeSub(Map<String,dynamic> item){
  final en=(item['description']??'').toString().trim();
  return lang.value?'':en;
}
String levelLabel(String key)=>switch(key){
  'beginner'=>tr('مبتدئ','Beginner'),
  'novice'=>tr('مبتدئ متقدم','Novice'),
  'intermediate'=>tr('متوسط','Intermediate'),
  'upper_intermediate'=>tr('متوسط متقدم','Upper Intermediate'),
  'advanced'=>tr('متقدم','Advanced'),
  'expert'=>tr('خبير','Expert'),
  'elite'=>tr('نخبة','Elite'),
  _=>key,
};
// The language choice is made once and kept: the auth screen can set it before
// sign-in, and the rest of the app reads the same value after login.
Future<void> setLang(bool en) async {
  lang.value = en;
  try { final p = await SharedPreferences.getInstance(); await p.setBool('lang_en', en); } catch (_) {}
}
Future<void> loadLang() async {
  try {
    final p = await SharedPreferences.getInstance().timeout(const Duration(seconds: 2));
    final v = p.getBool('lang_en');
    if (v != null) lang.value = v;
  } catch (_) {}
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  tzdata.initializeTimeZones();
  await loadLang();
  // A build error must never leave a blank or grey screen, and the person in
  // front of it must not read an exception. The detail goes to the log.
  ErrorWidget.builder = (details) {
    logError(details.exception, details.stack);
    return const _ErrorScreen();
  };
  runApp(const RaxonRoot());
}

// One root widget owns the boot phases, so nothing depends on a second runApp
// and every await is capped.
class RaxonRoot extends StatefulWidget {
  const RaxonRoot({super.key});
  @override State<RaxonRoot> createState() => _RaxonRootState();
}

class _RaxonRootState extends State<RaxonRoot> {
  String phase = 'boot';
  String? error;
  @override void initState() { super.initState(); _start(); }

  Future<void> _start() async {
    final url = const String.fromEnvironment('SUPABASE_URL').trim();
    final key = const String.fromEnvironment('SUPABASE_ANON_KEY').trim();
    if (url.isEmpty || key.isEmpty) { if (mounted) setState(() => phase = 'config'); return; }
    try {
      final client = await dohFallbackClient(Uri.parse(url).host, (v)=>resolverStatus=v).timeout(const Duration(seconds: 6), onTimeout: () => null);
      await Supabase.initialize(url: url, anonKey: key, httpClient: client).timeout(const Duration(seconds: 15));
      // The profile's country decides the zone times are shown in, so load it
      // before the first screen rather than waiting for the account tab.
      try {
        final uid = db.auth.currentUser?.id;
        if (uid != null) {
          final rows = await db.from('profiles').select('country_code').eq('id', uid) as List;
          final iso = rows.isEmpty ? null : (rows.first as Map)['country_code'];
          final c = countryByIso('$iso');
          if (c != null) displayCountry.value = c;
        }
      } catch (_) {}
      backendReady.value = true;
      if (mounted) setState(() => phase = 'ready');
    } catch (e) {
      logError(e);
      // The demo build opens without the backend: nothing it shows needs an account,
      // and a failed boot screen would block the review.
      if (kDemo) { backendReady.value = true; if (mounted) setState(() => phase = 'ready'); return; }
      if (mounted) setState(() { phase = 'failed'; error = humanError(e); });
    }
  }

  @override Widget build(BuildContext c) {
    // The entrance wraps every phase, so it is over the first real frame the app
    // paints and dissolves onto whatever comes next. The boot phase already
    // builds the sign-in (see _phaseApp), so what the overlay opens onto is
    // laid out and painted before the timeline has moved.
    return EntranceOverlay(child: _phaseApp(), warmUp: _warmSignIn);
  }

  /// The sign-in is built from the first frame, so its layout and paints are
  /// already paid for by the time the entrance plays. What a first build still
  /// costs on a weak phone is the text: Arabic shaping, and the font load behind
  /// it. Shaping the strings the sign-in shows, in the styles it shows them,
  /// moves that work off the visible frames.
  Future<void> _warmSignIn() async {
    // Each string is shaped once, at the size it is drawn at on the sign-in.
    const samples = <List<Object>>[
      ['تسجيل الدخول', 27.0], ['Welcome back', 27.0],
      ['أهلاً بيك تاني، كمّل من حيث ما وقفت.', 13.0], ['Pick up where you left off.', 13.0],
      ['الدولة', 11.0], ['Country', 11.0],
      ['البريد الإلكتروني', 13.5], ['Email', 13.5],
      ['كلمة المرور', 13.5], ['Password', 13.5],
      ['إنشاء حساب جديد', 14.0], ['Create a new account', 14.0],
      ['نسيت كلمة المرور؟', 14.0], ['Forgot password?', 14.0],
      ['مصر · +20', 14.0], ['Egypt · +20', 14.0],
    ];
    final rtl = !lang.value;
    for (final row in samples) {
      final p = TextPainter(
        text: TextSpan(text: row[0] as String, style: TextStyle(fontSize: row[1] as double)),
        textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
      )..layout();
      p.dispose();
    }
  }

  Widget _phaseApp() {
    switch (phase) {
      case 'config': return const MaterialApp(home: ConfigScreen());
      case 'failed': return MaterialApp(home: BootFailure(message: error ?? 'unknown error', onRetry: () { setState(() { phase = 'boot'; error = null; }); _start(); }));
      // The boot phase builds the same sign-in the ready phase does, so the
      // screen the entrance clears onto is already mounted, laid out and
      // painted. RaxonConnectedApp reads the backend only through
      // backendReady, and AuthScreen needs no backend to build.
      default: return const RaxonConnectedApp();
    }
  }
}

class _ErrorScreen extends StatelessWidget {
  const _ErrorScreen();
  @override Widget build(BuildContext c) => Material(color: navy, child: SafeArea(child: SingleChildScrollView(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    const Text('RAXON', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
    const SizedBox(height: 8),
    Text(tr('تعذر عرض هذه الشاشة. ارجع للرئيسية وحاول مرة أخرى.', 'This screen could not be shown. Go back and try again.'), style: const TextStyle(color: muted, fontSize: 13)),
  ]))));
}

class BootScreen extends StatelessWidget {
 const BootScreen({super.key});
 @override Widget build(BuildContext c)=>Scaffold(backgroundColor:navy,body:Center(child:Column(mainAxisAlignment:MainAxisAlignment.center,children:[
  Image.asset('assets/raxon_mark.png',width:42,height:42,fit:BoxFit.contain),SizedBox(height:20),Text('RAXON',style:TextStyle(fontSize:26,fontWeight:FontWeight.w900,letterSpacing:2,color:Colors.white)),
  SizedBox(height:18),SizedBox(width:26,height:26,child:CircularProgressIndicator(strokeWidth:2.5,color:mint)),
 ])));
}

class BootFailure extends StatelessWidget {
 final String message;final VoidCallback? onRetry;
 const BootFailure({required this.message,this.onRetry,super.key});
 @override Widget build(BuildContext c)=>Scaffold(backgroundColor:navy,body:SafeArea(child:Padding(padding:const EdgeInsets.all(24),child:Center(child:Column(mainAxisAlignment:MainAxisAlignment.center,children:[
  const Icon(Icons.wifi_off,color:muted,size:44),const SizedBox(height:12),
  Text(tr('تعذر الاتصال بالخادم','Could not reach the server'),style:const TextStyle(fontSize:17,fontWeight:FontWeight.bold)),
  const SizedBox(height:8),Text(message,textAlign:TextAlign.center,style:const TextStyle(color:muted,fontSize:12)),
  const SizedBox(height:16),FilledButton(onPressed:onRetry,child:Text(tr('إعادة المحاولة','Try again'))),
 ])))));
}

String resolverStatus = 'system DNS';

class ConfigScreen extends StatelessWidget {
 const ConfigScreen({super.key});
 // Reached only if a build shipped without its configuration. The person in
 // front of it gets a sentence, never a developer instruction.
 @override Widget build(BuildContext c)=>Scaffold(backgroundColor:navy,body:Center(child:Padding(padding:const EdgeInsets.all(24),child:Column(mainAxisSize:MainAxisSize.min,children:[
  const Text('RAXON',style:TextStyle(color:Colors.white,fontSize:22,fontWeight:FontWeight.w900,letterSpacing:2)),
  const SizedBox(height:10),
  Text(tr('التطبيق غير مهيأ على هذا الجهاز. حدّث التطبيق لآخر إصدار.', 'This copy of the app is not set up. Update it to the latest version.'),textAlign:TextAlign.center,style:const TextStyle(color:muted,fontSize:14,height:1.6)),
 ]))));
}
class RaxonConnectedApp extends StatelessWidget {
 const RaxonConnectedApp({super.key});
 @override Widget build(BuildContext c)=>ValueListenableBuilder<bool>(valueListenable:lang,builder:(c,en,_)=>MaterialApp(title:tr('راكسون','RAXON'),debugShowCheckedModeBanner:false,
 theme:ThemeData(brightness:Brightness.dark,scaffoldBackgroundColor:navy,colorScheme:const ColorScheme.dark(primary:green,secondary:mint,surface:panel),useMaterial3:true,
 // No text selection paint anywhere in the demo: the app's accent is lime, so a
 // stray selection on a name or a score reads as a yellow underline across the
 // row instead of a highlight.
 textSelectionTheme:const TextSelectionThemeData(selectionColor:Colors.transparent,selectionHandleColor:Colors.transparent,cursorColor:green)),
 // Direction lives inside MaterialApp: an outer Directionality is overridden by
 // the app's own locale direction, so the toggle would change words but not flow.
 builder:(ctx,child)=>ValueListenableBuilder<Country?>(valueListenable:displayCountry,builder:(ctx,_,__)=>Directionality(textDirection:en?TextDirection.ltr:TextDirection.rtl,child:child??const SizedBox.shrink())),
 // The demo shell must sit inside the same language listener the signed-in
 // shell uses. A const MainShell here is the same widget instance on every
 // rebuild, so the demo never relocalized its sport names when the language
 // changed; a fresh instance inside the builder rebuilds the tree.
 home:kDemo?ValueListenableBuilder<bool>(valueListenable:lang,builder:(c,en,_)=>MainShell()):ValueListenableBuilder<bool>(valueListenable:lang,builder:(c,en,_)=>ValueListenableBuilder<bool>(valueListenable:backendReady,builder:(c,ready,_)=>StreamBuilder<AuthState>(stream:ready?db.auth.onAuthStateChange:null,builder:(c,s)=>ready&&db.auth.currentSession!=null?LockGate(child:MainShell()):AuthScreen())))));
}
// Country is picked once at sign-up, stored on the profile, and reused when the
// account is shown again.
class CountryPickerSheet extends StatefulWidget{
 final Country selected;const CountryPickerSheet({super.key,required this.selected});
 @override State<CountryPickerSheet> createState()=>_CountryPickerSheetState();
}
class _CountryPickerSheetState extends State<CountryPickerSheet>{
 String q='';
 @override Widget build(BuildContext c){
  final list=searchCountries(q,lang.value);
  return Padding(padding:EdgeInsets.only(bottom:MediaQuery.of(c).viewInsets.bottom),child:Column(mainAxisSize:MainAxisSize.min,children:[
   Padding(padding:const EdgeInsets.fromLTRB(16,14,16,6),child:TextField(autofocus:true,onChanged:(v)=>setState(()=>q=v),decoration:InputDecoration(prefixIcon:const Icon(Icons.search),labelText:tr('ابحث عن الدولة','Search countries'),border:const OutlineInputBorder()))),
   Flexible(child:list.isEmpty?Padding(padding:const EdgeInsets.all(24),child:Text(tr('لا توجد نتائج','No matches'),style:const TextStyle(color:muted))):ListView.builder(shrinkWrap:true,itemCount:list.length,itemBuilder:(c,i){final k=list[i];return ListTile(
    leading:FlagBadge(k.iso,size:24),
    title:Text(k.name(lang.value)),
    subtitle:lang.value?Text(k.nameAr):Text(k.nameEn),
    trailing:Text(k.dial,style:const TextStyle(color:muted)),
    onTap:()=>Navigator.pop(c,k),
   );})),
  ]));
 }
}
Country defaultCountry(){
  // RAXON is an Egyptian app: sign-in opens on Egypt +20 for everyone, whatever
  // the device locale says. The picker is right there to change it.
  return countryByIso('EG')??kCountries.first;
}
class AuthScreen extends StatefulWidget {const AuthScreen({super.key});@override State<AuthScreen> createState()=>_AuthScreenState();}
class _AuthScreenState extends State<AuthScreen>{
 final email=TextEditingController(),password=TextEditingController(),name=TextEditingController();
 bool signup=false,busy=false;Object? error;bool needMfa=false;final mfaCode=TextEditingController();
 late Country country=defaultCountry();
 @override void initState(){super.initState();if(displayCountry.value==null)displayCountry.value=country;
  if(kErrorDemo){const m={'rate':'email rate limit exceeded','creds':'Invalid login credentials','unconfirmed':'Email not confirmed','registered':'User already registered','weak':'Password should be at least 6 characters','email':'Unable to validate email address: invalid format','network':'SocketException: Failed host lookup: ftxwzrnfbkvqoxndicmj.supabase.co','generic':'Unexpected backend failure 500'};final k=Uri.base.queryParameters['demoError']??'rate';error=DemoFailure(m[k]??m['generic']!);
   final sc=Uri.base.queryParameters['demoScreen'];final em=Uri.base.queryParameters['email']??'qa@example.com';
   if(sc=='code'||sc=='newpass'){WidgetsBinding.instance.addPostFrameCallback((_){if(!mounted)return;Navigator.push(context,MaterialPageRoute(builder:(_)=>sc=='code'?ResetCodeScreen(email:em):const NewPasswordScreen()));});}}
 }
 Future<void> pickCountry()async{
  final chosen=await showModalBottomSheet<Country>(context:context,isScrollControlled:true,backgroundColor:panel,shape:const RoundedRectangleBorder(borderRadius:BorderRadius.vertical(top:Radius.circular(20))),builder:(c)=>CountryPickerSheet(selected:country));
  if(chosen!=null&&mounted){setState(()=>country=chosen);displayCountry.value=chosen;}
 }
 Future<void> submit() async {setState(() { busy = true; error = null; });if(!looksLikeEmail(email.text)){setState(() { busy = false; error = const LocalFailure('validation_failed'); });return;}try{
 if(signup){await db.auth.signUp(email:email.text.trim(),password:password.text,data:{'display_name':name.text.trim(),'country_code':country.iso,'preferred_language':lang.value?'en':'ar'});}
 else{await db.auth.signInWithPassword(email:email.text.trim(),password:password.text);
  final aal=await db.auth.mfa.getAuthenticatorAssuranceLevel();
  if(aal.nextLevel=='aal2'&&aal.currentLevel!='aal2'){if(mounted)setState(()=>needMfa=true);}}
  final uidNow=db.auth.currentUser?.id;
  if(uidNow!=null){
   try{
    final rows=await db.from('profiles').select('country_code').eq('id',uidNow) as List;
    final cur=rows.isEmpty?null:(rows.first as Map)['country_code'];
    if(cur==null||'$cur'.isEmpty){await db.from('profiles').update({'country_code':country.iso}).eq('id',uidNow);}
   }catch(_){}
  }
 }on AuthException catch(e){logError(e);error=e;}catch(e){logError(e);error=e;}if(mounted)setState(() { busy = false; });}
 Future<void> _enableBiometricLock()async{
  try{
   final auth=LocalAuthentication();
   final can=(await auth.canCheckBiometrics)||(await auth.isDeviceSupported());
   if(!can)return;
   final prefs=await SharedPreferences.getInstance();
   await prefs.setBool('bio_lock',true);
  }catch(_){}
 }
 @override Widget build(BuildContext c){
  final heading=signup?tr('إنشاء حساب','Create account'):tr('تسجيل الدخول','Welcome back');
  final sub=signup?tr('اسمك وبريدك، وبعدها تبدأ.','Your name and email, then you start.'):tr('أهلاً بيك تاني، كمّل من حيث ما وقفت.','Pick up where you left off.');
  final form=Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
   const SizedBox(height:46),
   // The mark sits on a lime tile, the way the approved screen draws it, and
   // carries a soft lime bloom so it reads as the light source of the screen.
   Center(child:Container(width:40,height:40,decoration:BoxDecoration(color:green,borderRadius:BorderRadius.circular(13),boxShadow:[BoxShadow(color:green.withValues(alpha:0.45),blurRadius:30,spreadRadius:-8,offset:const Offset(0,10))]),child:Image.asset('assets/raxon_mark_dark.png',width:24,height:24,fit:BoxFit.contain))),
   const SizedBox(height:11),
   Text('RAXON',textAlign:TextAlign.center,style:TextStyle(fontSize:10,fontWeight:FontWeight.w800,letterSpacing:4.2,color:green.withValues(alpha:0.85))),
   const SizedBox(height:56),
   Text(heading,style:const TextStyle(fontSize:27,fontWeight:FontWeight.w800,letterSpacing:-0.2)),
   const SizedBox(height:7),
   Text(sub,style:const TextStyle(fontSize:13,color:muted)),
   const SizedBox(height:30),
   InkWell(onTap:busy?null:pickCountry,borderRadius:BorderRadius.circular(26),child:Container(
    // The country label sits inside the box, above the value: a floating label
    // drawn on the border gets clipped at the top of the field.
    padding:const EdgeInsets.fromLTRB(20,10,20,12),
    decoration:BoxDecoration(color:Colors.white.withValues(alpha:0.05),border:Border.all(color:Colors.white.withValues(alpha:0.085)),borderRadius:BorderRadius.circular(26)),
    child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
     Text(tr('الدولة','Country'),style:TextStyle(fontSize:11,color:muted,height:1.3)),
     const SizedBox(height:6),
     Row(children:[FlagBadge(country.iso,size:20),const SizedBox(width:8),Expanded(child:Text('${country.name(lang.value)} · ${country.dial}',style:const TextStyle(fontSize:14))),const Icon(Icons.expand_more,size:18,color:muted)]),
    ]),
   )),
   const SizedBox(height:13),
   if(signup)field(name,tr('الاسم الظاهر','Display name')),field(email,tr('البريد الإلكتروني','Email')),field(password,tr('كلمة المرور','Password'),obscure:true),
   if(needMfa)...[Padding(padding:const EdgeInsets.only(bottom:12),child:TextField(controller:mfaCode,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:tr('رمز التحقق بخطوتين','Two-step code'),border:const OutlineInputBorder()))),
    FilledButton(onPressed:busy?null:verifyMfa,child:Text(tr('تأكيد الرمز','Confirm code'))),const SizedBox(height:8)],
   if(error!=null)Padding(padding:const EdgeInsets.only(bottom:8),child:Text(humanError(error),style:const TextStyle(color:Colors.redAccent))),
   const SizedBox(height:9),
   SizedBox(height:58,child:FilledButton(onPressed:busy?null:submit,style:FilledButton.styleFrom(backgroundColor:green,foregroundColor:kMidnight,shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(29)),textStyle:const TextStyle(fontSize:15.5,fontWeight:FontWeight.w800),elevation:0),child:Text(busy?'...':signup?tr('إنشاء حساب','Create account'):tr('تسجيل الدخول','Sign in')))),
   const SizedBox(height:4),
   TextButton(onPressed:()=>setState((){signup=!signup;error=null;needMfa=false;}),child:Text(signup?tr('لديك حساب؟ تسجيل الدخول','Have an account? Sign in'):tr('إنشاء حساب جديد','Create a new account'))),
   TextButton(onPressed:()=>Navigator.push(c,MaterialPageRoute(builder:(_)=>ForgotPasswordScreen(initialEmail:email.text.trim()))),child:Text(tr('نسيت كلمة المرور؟','Forgot password?')))
  ]);
  final body=Center(child:SingleChildScrollView(padding:const EdgeInsets.fromLTRB(26,20,26,30),child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:430),child:form)));
  // The pill is positioned rather than being the first row of the form: it sits
  // in the corner over the aurora and must not move when sign-up adds a field.
  return AuroraBackdrop(child:Scaffold(backgroundColor:Colors.transparent,body:SafeArea(child:Stack(children:[
   PositionedDirectional(top:4,end:10,child:LangPill(english:lang.value,onTap:()=>setLang(!lang.value))),
   Positioned.fill(child:Padding(padding:const EdgeInsets.only(top:34),child:body)),
  ]))));
 }
 Future<void> verifyMfa()async{
  setState((){busy=true;error=null;});
  try{
   final f=await db.auth.mfa.listFactors();
   final id=f.totp.firstWhere((x)=>x.status=='verified').id;
   final ch=await db.auth.mfa.challenge(factorId:id);
   await db.auth.mfa.verify(factorId:id,challengeId:ch.id,code:mfaCode.text.trim());
   if(mounted)setState(()=>needMfa=false);
  }catch(e){logError(e);if(mounted)setState(()=>error=e);}
  finally{if(mounted)setState(()=>busy=false);}
 }
 Widget field(TextEditingController x,String label,{bool obscure=false})=>Padding(
  padding:const EdgeInsets.only(bottom:12),
  child:TextField(
   controller:x,obscureText:obscure,
   style:const TextStyle(fontSize:15),
   decoration:InputDecoration(
    labelText:label,
    labelStyle:const TextStyle(fontSize:13.5,color:muted),
    filled:true,
    fillColor:Colors.white.withValues(alpha:0.05),
    contentPadding:const EdgeInsets.fromLTRB(20,19,20,19),
    enabledBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(26),borderSide:BorderSide(color:Colors.white.withValues(alpha:0.085))),
    focusedBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(26),borderSide:BorderSide(color:green.withValues(alpha:0.55))),
    border:OutlineInputBorder(borderRadius:BorderRadius.circular(26)),
   ),
  ),
 );
}
class MainShell extends StatefulWidget{const MainShell({super.key});@override State<MainShell> createState()=>_MainShellState();}
class _MainShellState extends State<MainShell>{
 // -1 is home: it lives in the top bar, not the bottom bar, so the bar keeps its
 // five items. 0..4 are the bar items in order.
 int view=-1;
 final Set<int> visited={-1};
 // These are built without const on purpose: a const widget is the same
 // instance on every rebuild, so its subtree never rebuilds and the screen
 // keeps the old language after a switch.
 Widget _page(int i)=>switch(i){
  -1=>Dashboard(),0=>SportsScreen(),1=>MatchDatesScreen(),
  2=>AnalyzeScreen(),3=>TournamentsScreen(),_=>StoreScreen()};
 void _go(int i){setState((){view=i;visited.add(i);});}
 // Pushed pages get the same treatment: the route listens to the language and
 // builds a fresh page each time, so a screen opened before a switch relocalizes.
 void _push(Widget Function() build){Navigator.push(context,MaterialPageRoute(builder:(_)=>ValueListenableBuilder<bool>(valueListenable:lang,builder:(c,en,_)=>build())));}
 @override Widget build(BuildContext c)=>Scaffold(
  body:SafeArea(bottom:false,child:Column(children:[
   RaxonTopBar(
    onHome:()=>_go(-1),
    onRanking:()=>_push(()=>RankingScreen()),
    onSettings:()=>_push(()=>ProfileScreen()),
   ),
   Expanded(child:IndexedStack(index:view+1,children:List.generate(6,(i)=>visited.contains(i-1)?_page(i-1):const SizedBox.shrink()))),
  ])),
  bottomNavigationBar:RaxonNavBar(index:view,onChanged:(i)=>_go(i)),
 );
}
// Home on one side, Settings on the other; the pair mirrors with the language.
class RaxonTopBar extends StatelessWidget{
 final VoidCallback onHome;final VoidCallback onRanking;final VoidCallback onSettings;
 const RaxonTopBar({super.key,required this.onHome,required this.onRanking,required this.onSettings});
 @override Widget build(BuildContext c)=>Container(
  height:56,padding:const EdgeInsets.symmetric(horizontal:4),
  child:Stack(alignment:Alignment.center,children:[
   const Text('RAXON',style:TextStyle(fontWeight:FontWeight.w900,letterSpacing:2.5,fontSize:16)),
   Row(children:[
    IconButton(tooltip:tr('الرئيسية','Home'),onPressed:onHome,icon:const Icon(Icons.home_rounded,color:mint,size:22)),
    IconButton(tooltip:tr('الترتيب','Ranking'),onPressed:onRanking,icon:const Icon(Icons.leaderboard_outlined,color:mint,size:22)),
    const Spacer(),
    IconButton(tooltip:tr('الإعدادات','Settings'),onPressed:onSettings,icon:const Icon(Icons.settings_outlined,color:mint,size:22)),
    IconButton(tooltip:tr('English','العربية'),onPressed:()=>setLang(!lang.value),icon:const Icon(Icons.translate,color:mint,size:22)),
   ]),
  ]),
 );
}
// Five flat tabs. The selected one carries a lime pill with midnight ink; on the
// dashboard nothing is selected, so the bar sits evenly muted.
class RaxonNavBar extends StatelessWidget{
 final int index;final ValueChanged<int> onChanged;
 const RaxonNavBar({super.key,required this.index,required this.onChanged});
 static const List<List<String>> labels=<List<String>>[
  ['الرياضات','Sports'],['المباريات','Matches'],['التحليل','Analyze'],['البطولات','Tournaments'],['المتجر','Store'],
 ];
 static const List<IconData> icons=<IconData>[
  Icons.grid_view_rounded,Icons.sports_tennis,Icons.analytics_rounded,Icons.emoji_events_outlined,Icons.storefront,
 ];
 static const Color _ink=Color(0xFF07080B);
 @override Widget build(BuildContext c)=>Container(
  decoration:const BoxDecoration(color:kPanel,border:Border(top:BorderSide(color:Color(0xFF1B2434)))),
  child:SafeArea(top:false,child:SizedBox(height:72,child:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:kMaxContentWidth),child:Row(children:List.generate(labels.length,(i)=>Expanded(child:_slot(i)))))))),
 );
 Widget _slot(int i){
  final selected=index==i;
  final ink=selected?_ink:muted;
  return GestureDetector(behavior:HitTestBehavior.opaque,onTap:()=>onChanged(i),child:Center(
   child:AnimatedContainer(
    duration:const Duration(milliseconds:180),curve:Curves.easeOut,
    margin:const EdgeInsets.symmetric(horizontal:3,vertical:9),
    padding:const EdgeInsets.symmetric(horizontal:6,vertical:7),
    decoration:BoxDecoration(color:selected?green:Colors.transparent,borderRadius:BorderRadius.circular(18)),
    child:Column(mainAxisSize:MainAxisSize.min,children:[
     Icon(icons[i],size:20,color:ink),
     const SizedBox(height:4),
     SizedBox(width:60,height:12,child:FittedBox(fit:BoxFit.scaleDown,child:Text(tr(labels[i][0],labels[i][1]),maxLines:1,style:TextStyle(fontSize:10,height:1,fontWeight:selected?FontWeight.w800:FontWeight.w500,color:ink)))),
    ]),
   ),
  ));
 }
}
class Frame extends StatelessWidget{
 final String title;final Widget child;
 const Frame(this.title,this.child,{super.key});
 @override Widget build(BuildContext c){
  // Pushed pages need a way back; tab pages already sit under the top bar, which
  // carries the language and the gear, so they get the title alone.
  final pushed=ModalRoute.of(c)?.canPop??false;
  return SafeArea(top:false,child:CustomScrollView(slivers:[
   SliverPadding(padding:EdgeInsets.fromLTRB(pushed?6:16,pushed?6:14,16,0),sliver:SliverToBoxAdapter(child:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:kMaxContentWidth),child:Row(children:[
    if(pushed)IconButton(onPressed:()=>Navigator.maybePop(c),icon:const Icon(Icons.arrow_back),color:mint),
    Expanded(child:Text(title,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:22,fontWeight:FontWeight.w800))),
   ]))))),
   SliverPadding(padding:const EdgeInsets.fromLTRB(16,12,16,16),sliver:SliverToBoxAdapter(child:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:kMaxContentWidth),child:child)))),
  ]));
 }
}
class Dashboard extends StatefulWidget{const Dashboard({super.key});@override State<Dashboard> createState()=>_DashboardState();}
class _DashboardState extends State<Dashboard>{
 String name='';double? overall;int points=0;int sportCount=0;
 List<Map<String,dynamic>> sports=const [];bool loading=true;
 // The sport chosen on the dashboard. Its numbers drive the hero rating, the level,
 // the trend chart and the Exchange rank; the overall figure stays its own value.
 String? selId;
 Map<String,List<double>> trends=<String,List<double>>{};
 Map<String,Map<String,dynamic>> latest=<String,Map<String,dynamic>>{};
 static const _prefsKey='dash_sport_id';
 // The demo build has no account behind it, so the dashboard reads these values
 // instead of the player's own rows. Every one of them is labelled demo on screen.
 void demoState(){
  setState((){
   name=tr(demoPlayerAr,demoPlayerEn);
   points=demoPoints;
   sports=demoSports.map((s)=><String,dynamic>{'id':s.slug,'slug':s.slug,'name_ar':s.ar,'name_en':s.en,'score':demoMyScores[s.slug],'level_key':demoLevelKey(demoMyScores[s.slug]??0)}).toList();
   sportCount=sports.length;
   overall=demoMyScores.values.reduce((a,b)=>a+b)/demoMyScores.length;
   selId=demoSports.first.slug;
   trends={for(final s in demoSports) s.slug:<double>[(demoMyScores[s.slug]??0)-1.2,(demoMyScores[s.slug]??0)-0.8,(demoMyScores[s.slug]??0)-0.5,(demoMyScores[s.slug]??0)-0.2,demoMyScores[s.slug]??0]};
   latest={for(final s in demoSports) s.slug:<String,dynamic>{'rank':demoRankFor(s.slug),'rating_score':demoMyScores[s.slug]}};
   loading=false;
  });
 }
 @override void initState(){super.initState();load();}
 Future<void> load()async{
  if(kDemo){demoState();return;}
  final uid=db.auth.currentUser?.id;
  try{
   final profile=await db.from('profiles').select('display_name, username').eq('id',uid??'').maybeSingle();
   final bal=await db.from('player_points_balances').select('points_balance').eq('player_id',uid??'').maybeSingle();
   final ratings=List<Map<String,dynamic>>.from(await db.from('player_sport_ratings').select('sport_id, score, level_key').eq('player_id',uid??''));
   final sp=List<Map<String,dynamic>>.from(await db.from('sports').select('*').eq('is_active',true));
   final byId=<String,Map<String,dynamic>>{for(final r in ratings) '${r['sport_id']}':r};
   final rows=<Map<String,dynamic>>[];
   for(final s in sp){final r=byId['${s['id']}'];rows.add({...s,'score':r?['score'],'level_key':r?['level_key']});}
   List<Map<String,dynamic>> latestRows=const [];
   List<Map<String,dynamic>> snaps=const [];
   if(uid!=null){
    latestRows=List<Map<String,dynamic>>.from(await db.from('exchange_latest').select('sport_id, rank, rating_score, region').eq('player_id',uid));
    snaps=List<Map<String,dynamic>>.from(await db.from('exchange_snapshots').select('sport_id, rating_score, captured_at').eq('player_id',uid).order('captured_at').limit(500));
   }
   final bySportLatest=<String,Map<String,dynamic>>{};
   for(final r in latestRows){
    final k='${r['sport_id']}';final cur=bySportLatest[k];
    final nr=(r['rank'] as num?)?.toInt();final cr=(cur?['rank'] as num?)?.toInt();
    if(cur==null||(cr==null&&nr!=null)||(nr!=null&&cr!=null&&nr<cr))bySportLatest[k]=r;
   }
   final bySportTrend=<String,List<double>>{};
   for(final x in snaps){final k='${x['sport_id']}';bySportTrend.putIfAbsent(k,()=><double>[]).add((x['rating_score'] as num?)?.toDouble()??0);}
   final scores=ratings.map((r)=>(r['score'] as num?)?.toDouble()??0).where((v)=>v>0).toList();
   String? best;double bestScore=-1;
   for(final r in rows){final sc=(r['score'] as num?)?.toDouble()??0;if(sc>bestScore){bestScore=sc;best='${r['id']}';}}
   String? keep;
   try{final p=await SharedPreferences.getInstance();keep=p.getString(_prefsKey);}catch(_){}
   final valid=keep!=null&&rows.any((r)=>'${r['id']}'==keep);
   if(mounted)setState((){
    name='${profile?['display_name']??profile?['username']??db.auth.currentUser?.email??''}';
    points=(bal?['points_balance'] as num?)?.toInt()??0;
    sports=rows;sportCount=ratings.length;
    overall=scores.isEmpty?null:scores.reduce((a,b)=>a+b)/scores.length;
    latest=bySportLatest;trends=bySportTrend;
    selId=valid?keep:(bestScore>0?best:null);
    loading=false;
   });
  }catch(_){if(mounted)setState(()=>loading=false);}
 }
 Future<void> _select(String id)async{
  setState(()=>selId=id);
  try{final p=await SharedPreferences.getInstance();await p.setString(_prefsKey,id);}catch(_){}
 }
 @override Widget build(BuildContext c){
  final sel=selId;
  final row=sel==null?null:latest[sel];
  return DashboardBody(
   loading:loading,name:name,overall:overall,points:points,sportCount:sportCount,
   sports:sports,
   selectedSportId:sel,onSelectSport:_select,
   trend:sel==null?const <double>[]:(trends[sel]??const <double>[]),
   rank:(row?['rank'] as num?)?.toInt(),rankScore:(row?['rating_score'] as num?)?.toDouble(),
   onRanking:()=>Navigator.push(c,MaterialPageRoute(builder:(_)=>const RankingScreen())),
  );
 }
}
class DashboardBody extends StatelessWidget{
 final bool loading;final String name;final double? overall;final int points,sportCount;
 final List<Map<String,dynamic>> sports;final List<double> trend;final int? rank;final double? rankScore;
 final String? selectedSportId;final ValueChanged<String> onSelectSport;
 final VoidCallback onRanking;
 const DashboardBody({super.key,required this.loading,required this.name,required this.overall,required this.points,
  required this.sportCount,required this.sports,required this.trend,
  required this.rank,required this.rankScore,required this.selectedSportId,required this.onSelectSport,
  required this.onRanking});
 @override Widget build(BuildContext c){
  Map<String,dynamic> sel=<String,dynamic>{};
  if(sports.isNotEmpty){
   final id=selectedSportId;
   final match=sports.where((s)=>'${s['id']}'==id).toList();
   sel=match.isNotEmpty?match.first:sports.reduce((a,b)=>((a['score'] as num?)??0)>=((b['score'] as num?)??0)?a:b);
  }
  final selName=sel.isEmpty?'':pick(sel['name_ar'],sel['name_en']);
  final selLevel='${sel['level_key']??''}';
  final selKey=sel.isEmpty?'':'${sel['id']}';
  return LayoutBuilder(builder:(c,cons){
   // Phone in portrait keeps two columns; tablets and landscape get more, and the
   // whole column stops growing at kMaxContentWidth so it stays readable.
   final w=cons.maxWidth;
   final cols=w>=980?4:(w>=680?3:2);
   return ListView(padding:const EdgeInsets.all(16),children:[
    Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:kMaxContentWidth),child:
     loading?const Busy():Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      if(kDemo)const DemoBanner(),
      _HeroCard(name:name,overall:overall,points:points,sportName:selName,
       compact:cons.maxHeight<520,
       sportScore:(sel['score'] as num?)?.toDouble(),
       levelText:selLevel.isEmpty?tr('بدون مستوى','No level yet'):levelLabel(selLevel)),
      const SizedBox(height:14),
      if(sports.isNotEmpty)_SportChips(sports:sports,selectedId:selKey,onSelect:onSelectSport),
      const SizedBox(height:14),
      Row(children:[
       Expanded(child:_StatCard(label:tr('الرياضات','Sports'),value:'$sportCount',icon:Icons.sports_tennis)),
       const SizedBox(width:12),
       Expanded(child:_StatCard(label:tr('مركزك','Your rank'),value:rank==null?'—':'#$rank',icon:Icons.leaderboard_outlined)),
      ]),
      const SizedBox(height:12),
      _SectionTitle(tr('رياضاتك وتقييمك','Your sports and ratings')),
      GridView.count(crossAxisCount:cols,shrinkWrap:true,physics:const NeverScrollableScrollPhysics(),mainAxisSpacing:12,crossAxisSpacing:12,childAspectRatio:cols>2?1.9:1.55,children:sports.map((s)=>SportTile(sport:s,selected:'${s['id']}'==selKey,onTap:()=>onSelectSport('${s['id']}'))).toList()),
      const SizedBox(height:12),
      _TrendCard(values:trend,sportName:selName),
      const SizedBox(height:12),
      _RankCard(rank:rank,score:rankScore,sportName:selName),
      const SizedBox(height:12),
      Card(child:ListTile(leading:const Icon(Icons.leaderboard,color:green),title:Text(tr('الترتيب','Ranking'),style:const TextStyle(fontWeight:FontWeight.bold)),subtitle:Text(tr('ترتيب اللاعبين بحسب درجة التحليل','Players ranked by their analysis score')),trailing:Icon(fwdIcon),onTap:onRanking)),
     ]),
    )),
   ]);
  });
 }
}
// The sport picker: one chip per sport, the chosen one in lime. It wraps instead
// of scrolling, so a chip is never cut in half at the screen edge in either language.
class _SportChips extends StatelessWidget{
 final List<Map<String,dynamic>> sports;final String selectedId;final ValueChanged<String> onSelect;
 const _SportChips({required this.sports,required this.selectedId,required this.onSelect});
 @override Widget build(BuildContext c)=>Wrap(
  spacing:8,runSpacing:8,
  children:sports.map((s){
   final id='${s['id']}';final on=id==selectedId;
   return GestureDetector(behavior:HitTestBehavior.opaque,onTap:()=>onSelect(id),child:AnimatedContainer(
    duration:const Duration(milliseconds:160),
    height:34,padding:const EdgeInsets.symmetric(horizontal:14),
    decoration:BoxDecoration(color:on?green:panel,border:Border.all(color:on?green:const Color(0xFF1E222A)),borderRadius:BorderRadius.circular(999)),
    child:Text(pick(s['name_ar'],s['name_en']),style:TextStyle(fontSize:13,fontWeight:on?FontWeight.w800:FontWeight.w600,color:on?const Color(0xFF07080B):mint)),
   ));
  }).toList(),
 );
}
class _HeroCard extends StatelessWidget{
 final String name;final double? overall;final int points;
 final String sportName;final double? sportScore;final String levelText;final bool compact;
 const _HeroCard({required this.name,required this.overall,required this.points,
  required this.sportName,required this.sportScore,required this.levelText,this.compact=false});
 @override Widget build(BuildContext c)=>Container(padding:EdgeInsets.all(compact?14:20),decoration:BoxDecoration(borderRadius:BorderRadius.circular(24),gradient:const LinearGradient(colors:[Color(0xFF141720),Color(0xFF0F1116)])),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
  Row(children:[const CircleAvatar(radius:24,backgroundColor:Color(0xFF0F1116),child:Icon(Icons.person,color:mint)),const SizedBox(width:12),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(name.isEmpty?tr('مرحبًا','Welcome'):name,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:18,fontWeight:FontWeight.bold)),Text(tr('لاعب RAXON','RAXON player'),style:const TextStyle(color:muted,fontSize:12))]))]),
  SizedBox(height:compact?10:18),
  Row(crossAxisAlignment:CrossAxisAlignment.end,children:[
   Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Text(sportName.isEmpty?tr('التقييم العام','Overall rating'):sportName,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(color:muted,fontSize:12)),
    const SizedBox(height:4),
    Directionality(textDirection:TextDirection.ltr,child:Row(crossAxisAlignment:CrossAxisAlignment.end,children:[
     Text(sportScore==null?'—':sportScore!.toStringAsFixed(1),style:TextStyle(fontSize:compact?28:38,fontWeight:FontWeight.w900,color:green,height:1)),
     const Padding(padding:EdgeInsets.only(bottom:6,left:4),child:Text('/10',style:TextStyle(color:muted,fontSize:13))),
    ])),
    const SizedBox(height:8),
    Row(children:[
     Container(padding:const EdgeInsets.symmetric(horizontal:8,vertical:3),decoration:BoxDecoration(color:Color(0x1AE9FF41),borderRadius:BorderRadius.circular(999)),child:Text(levelText,style:const TextStyle(color:mint,fontSize:11,fontWeight:FontWeight.w700))),
     const SizedBox(width:8),
     Flexible(child:Text('${tr('العام','Overall')} ${overall==null?'—':overall!.toStringAsFixed(1)}',maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(color:muted,fontSize:12))),
    ]),
   ])),
   const SizedBox(width:12),
   Column(crossAxisAlignment:CrossAxisAlignment.end,children:[
    Text(tr('النقاط','Points'),style:const TextStyle(color:muted,fontSize:12)),
    const SizedBox(height:4),
    Text('$points',style:const TextStyle(fontSize:30,fontWeight:FontWeight.w900,color:green,height:1)),
   ]),
  ]),
  SizedBox(height:compact?10:14),
  ClipRRect(borderRadius:BorderRadius.circular(999),child:LinearProgressIndicator(value:(sportScore??0)/10,minHeight:4,backgroundColor:Color(0xFF23272F),valueColor:AlwaysStoppedAnimation(green))),
 ]));
}
class _StatCard extends StatelessWidget{
 final String label,value;final IconData icon;
 const _StatCard({required this.label,required this.value,required this.icon});
 @override Widget build(BuildContext c)=>Container(padding:const EdgeInsets.all(16),decoration:BoxDecoration(color:panel,borderRadius:BorderRadius.circular(20)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
  Icon(icon,color:green,size:20),const SizedBox(height:10),
  Text(value,style:const TextStyle(fontSize:24,fontWeight:FontWeight.w900)),
  Text(label,style:const TextStyle(color:muted,fontSize:12)),
 ]));
}
class _SectionTitle extends StatelessWidget{final String text;const _SectionTitle(this.text);@override Widget build(BuildContext c)=>Padding(padding:const EdgeInsets.only(bottom:8),child:Text(text,style:const TextStyle(fontSize:16,fontWeight:FontWeight.bold)));}
class SportTile extends StatelessWidget{
 final Map<String,dynamic> sport;final bool selected;final VoidCallback? onTap;
 const SportTile({required this.sport,super.key,this.selected=false,this.onTap});
 @override Widget build(BuildContext c){
  final score=(sport['score'] as num?)?.toDouble();
  final level='${sport['level_key']??''}';
  return GestureDetector(behavior:HitTestBehavior.opaque,onTap:onTap,child:Container(padding:const EdgeInsets.all(14),decoration:BoxDecoration(color:panel,border:Border.all(color:selected?green:Colors.transparent),borderRadius:BorderRadius.circular(20)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[
   Row(children:[const Icon(Icons.sports_tennis,color:green,size:18),const SizedBox(width:6),Expanded(child:Text(pick(sport['name_ar'],sport['name_en']).isEmpty?'${sport['slug']??''}':pick(sport['name_ar'],sport['name_en']),maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(fontWeight:selected?FontWeight.w800:FontWeight.w600,fontSize:13)))]),
   Directionality(textDirection:TextDirection.ltr,child:Row(crossAxisAlignment:CrossAxisAlignment.end,children:[
    Text(score==null?'—':score.toStringAsFixed(1),style:const TextStyle(fontSize:22,fontWeight:FontWeight.w900,color:mint)),
    const Padding(padding:EdgeInsets.only(bottom:3,left:3),child:Text('/10',style:TextStyle(color:muted,fontSize:11))),
   ])),
   Text(level.isEmpty?tr('بدون مستوى','No level yet'):levelLabel(level),style:const TextStyle(color:muted,fontSize:11)),
  ])));
 }
}
class _TrendCard extends StatelessWidget{
 final List<double> values;final String sportName;
 const _TrendCard({required this.values,this.sportName=''});
 @override Widget build(BuildContext c)=>Container(padding:const EdgeInsets.all(16),decoration:BoxDecoration(color:panel,borderRadius:BorderRadius.circular(20)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
  Row(children:[const Icon(Icons.show_chart,color:green,size:18),const SizedBox(width:8),Flexible(child:Text(tr('تطور التقييم','Rating trend')+(sportName.isEmpty?'':' · $sportName'),maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontWeight:FontWeight.bold)))]),
  const SizedBox(height:10),
  if(values.length<2)Text(tr('لا يوجد سجل كافٍ لرسم المنحنى بعد.','Not enough history to draw the curve yet.'),style:const TextStyle(color:muted,fontSize:12))
  else SizedBox(height:90,child:CustomPaint(size:Size.infinite,painter:_RatingSpark(values:values))),
 ]));
}
class _RankCard extends StatelessWidget{
 final int? rank;final double? score;final String sportName;
 const _RankCard({required this.rank,required this.score,this.sportName=''});
 @override Widget build(BuildContext c)=>Container(padding:const EdgeInsets.all(16),decoration:BoxDecoration(color:panel,borderRadius:BorderRadius.circular(20)),child:Row(children:[
  const Icon(Icons.leaderboard,color:green,size:22),const SizedBox(width:12),
  Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
   Text('RAXON Exchange',style:const TextStyle(fontWeight:FontWeight.bold)),
   Text(rank==null?tr('لا يوجد ترتيب معتمد بعد','No approved ranking yet'):tr('مركزك الحالي','Your current rank')+(sportName.isEmpty?'':' · $sportName'),maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(color:muted,fontSize:12)),
  ])),
  if(rank!=null)Column(crossAxisAlignment:CrossAxisAlignment.end,children:[
   Text('#$rank',style:const TextStyle(fontSize:24,fontWeight:FontWeight.w900,color:mint)),
   if(score!=null)Text(score!.toStringAsFixed(1),style:const TextStyle(color:muted,fontSize:12)),
  ]),
 ]));
}
// The sports list, with a search box that filters as he types. It matches the
// Arabic name, the English name and the slug, so "تنس" and "tennis" both find
// the same sport. The bar and the ranking are untouched by it.
class SportsScreen extends StatefulWidget{const SportsScreen({super.key});@override State<SportsScreen> createState()=>_SportsScreenState();}
class _SportsScreenState extends State<SportsScreen>{
 String query='';
 bool _matches(Map<String,dynamic> x){
  final q=query.trim().toLowerCase();
  if(q.isEmpty)return true;
  final ar='${x['name_ar']??''}'.toLowerCase();
  final en='${x['name_en']??''}'.toLowerCase();
  final slug='${x['slug']??''}'.toLowerCase();
  return ar.contains(q)||en.contains(q)||slug.contains(q);
 }
 @override Widget build(BuildContext c)=>Frame(tr('رياضاتك','Your sports'),Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
  TextField(
   onChanged:(v)=>setState(()=>query=v),
   textInputAction:TextInputAction.search,
   style:const TextStyle(fontSize:14),
   decoration:InputDecoration(
    isDense:true,
    hintText:tr('ابحث عن رياضة','Search sports'),
    hintStyle:const TextStyle(color:muted,fontSize:13),
    prefixIcon:const Icon(Icons.search,color:muted,size:20),
    filled:true,fillColor:panel,
    contentPadding:const EdgeInsets.symmetric(horizontal:12,vertical:14),
    border:OutlineInputBorder(borderRadius:BorderRadius.circular(16),borderSide:BorderSide.none),
    enabledBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(16),borderSide:const BorderSide(color:Color(0xFF1B2434))),
    focusedBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(16),borderSide:const BorderSide(color:green)),
   ),
  ),
  const SizedBox(height:12),
  FutureBuilder<List<Map<String,dynamic>>>(future:db.from('sports').select('*').eq('is_active',true),builder:(c,s){
   if(s.hasError)return ErrorBox(s.error);
   if(!s.hasData)return const Busy();
   final rows=s.data!.where(_matches).toList();
   if(rows.isEmpty)return InfoCard(tr('لا توجد رياضة بهذا الاسم.','No sport matches that name.'));
   return Column(children:rows.map((x)=>Card(child:ListTile(leading:const Icon(Icons.sports_tennis,color:mint),title:Text(pick(x['name_ar'],x['name_en']).isEmpty?'${x['slug']}':pick(x['name_ar'],x['name_en'])),subtitle:Text(lang.value?'':'${x['name_en']??''}'),trailing:Icon(fwdIcon),onTap:()=>Navigator.push(c,MaterialPageRoute(builder:(_)=>SportSkills(id:'${x['id']}',name:pick(x['name_ar'],x['name_en']))))))).toList());
  }),
 ]));
}
class SportSkills extends StatelessWidget{final String id,name;const SportSkills({super.key,required this.id,required this.name});@override Widget build(BuildContext c)=>Scaffold(appBar:AppBar(title:Text(name)),body:FutureBuilder<List<Map<String,dynamic>>>(future:db.from('skill_catalog').select('*').eq('sport_id',id),builder:(c,s){if(s.hasError)return ErrorBox(s.error);if(!s.hasData)return const Busy();return ListView(padding:const EdgeInsets.all(16),children:[...s.data!.map((x)=>InfoCard(pick(x['name_ar'],x['name_en']).isEmpty?'${x['slug']}':pick(x['name_ar'],x['name_en']))),InfoCard(tr('مستويات التقييم الحالية مسودات، وليست معيارًا رسميًا معتمدًا.','Current rating levels are drafts, not an official standard.'))]);}));}
class MatchDatesScreen extends StatefulWidget{const MatchDatesScreen({super.key});@override State<MatchDatesScreen> createState()=>_MatchDatesScreenState();}
class _MatchDatesScreenState extends State<MatchDatesScreen>{
 List<Map<String,dynamic>> sports=const [];List<Map<String,dynamic>> rows=const [];
 bool loading=true;String? error;
 @override void initState(){super.initState();load();}
 Future<void> load()async{
  try{
   final sp=List<Map<String,dynamic>>.from(await db.from('sports').select('id,name_ar,name_en,slug').eq('is_active',true));
   // One call returns everything this user may see, with the player count and the
   // sport attached, so the list never has to embed across the row policies.
   final raw=await db.rpc('match_dates_for_me');
   final list=<Map<String,dynamic>>[];
   if(raw is List){for(final x in raw){if(x is Map)list.add(Map<String,dynamic>.from(x));}}
   if(mounted)setState((){sports=sp;rows=list;loading=false;error=null;});
  }catch(e){if(mounted)setState((){loading=false;error=humanError(e);});}
 }
 Future<void> create()async{
  final created=await Navigator.push<Map<String,dynamic>>(context,MaterialPageRoute(builder:(_)=>_CreateMatchDatePage(sports:sports)));
  if(created==null||!mounted)return;
  await load();
  final token='${created['share_token']??''}';
  if(!mounted)return;
  if(token.isNotEmpty)await Navigator.push(context,MaterialPageRoute(builder:(_)=>_MatchDateDetailPage(token:token)));
  if(mounted)await load();
 }
 Future<void> openRow(Map<String,dynamic> row)async{
  final token='${row['share_token']??''}';
  if(token.isEmpty)return;
  await Navigator.push(context,MaterialPageRoute(builder:(_)=>_MatchDateDetailPage(token:token)));
  if(mounted)await load();
 }
 Future<void> openLink()async{
  final ctl=TextEditingController();
  final text=await showDialog<String>(context:context,builder:(c)=>AlertDialog(
   title:Text(tr('افتح رابط مشاركة','Open a shared link')),
   content:TextField(controller:ctl,autofocus:true,decoration:InputDecoration(hintText:tr('الصق الرابط هنا','Paste the link here'),border:const OutlineInputBorder())),
   actions:[
    TextButton(onPressed:()=>Navigator.pop(c),child:Text(tr('إلغاء','Cancel'))),
    FilledButton(onPressed:()=>Navigator.pop(c,ctl.text.trim()),child:Text(tr('افتح','Open'))),
   ],
  ));
  if(text==null||text.isEmpty||!mounted)return;
  final parts=text.split('/').where((x)=>x.isNotEmpty).toList();
  if(parts.isEmpty)return;
  await Navigator.push(context,MaterialPageRoute(builder:(_)=>_MatchDateDetailPage(token:parts.last)));
  if(mounted)await load();
 }
 @override Widget build(BuildContext c)=>kDemo?const DemoMatchDates():Frame(tr('المباريات','Matches'),loading?const Busy():error!=null?ErrorBox(error!):Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
  MatchDatesView(rows:rows,onCreate:create,onOpen:openRow),
  const SizedBox(height:6),
  TextButton.icon(onPressed:openLink,icon:const Icon(Icons.link,size:18),label:Text(tr('فتح رابط مشاركة','Open a shared link'))),
 ]));
}
class _CreateMatchDatePage extends StatelessWidget{
 final List<Map<String,dynamic>> sports;const _CreateMatchDatePage({required this.sports});
 @override Widget build(BuildContext c)=>Scaffold(
  appBar:AppBar(title:Text(tr('ماتش ديت جديد','New match date'))),
  body:SingleChildScrollView(padding:const EdgeInsets.all(16),child:CreateMatchDateView(sports:sports,onSubmit:(v)async{
   final uid=db.auth.currentUser?.id;
   if(uid==null)throw tr('لا توجد جلسة','no session');
   final row=Map<String,dynamic>.from(await db.from('match_dates').insert({...v,'creator_id':uid}).select().single());
   // The database adds the creator to the players list in a trigger, so the
   // count starts at one and seats are counted from a single table.
   if(c.mounted)Navigator.pop(c,row);
  })),
 );
}
class _MatchDateDetailPage extends StatefulWidget{
 final String token;const _MatchDateDetailPage({required this.token});@override State<_MatchDateDetailPage> createState()=>_MatchDateDetailPageState();
}
class _MatchDateDetailPageState extends State<_MatchDateDetailPage>{
 bool loading=true;String? error;Map<String,dynamic>? md;Map<String,dynamic> sport=const {};
 List<Map<String,dynamic>> players=const [];bool busy=false;
 String get link=>'https://raxon.app/md/${widget.token}';
 @override void initState(){super.initState();load();}
 Future<void> load()async{
  try{
   final data=await db.rpc('match_date_by_token',params:{'p_token':widget.token});
   final map=data is Map?Map<String,dynamic>.from(data):<String,dynamic>{};
   if(map['match_date']==null){if(mounted)setState((){loading=false;error=tr('هذا الرابط غير صالح أو الماتش محذوف.','That link is not valid, or the match date is gone.');});return;}
   final m=Map<String,dynamic>.from(map['match_date'] as Map);
   final sp=map['sport']==null?<String,dynamic>{}:Map<String,dynamic>.from(map['sport'] as Map);
   final pl=List<Map<String,dynamic>>.from((map['players'] as List?)??const []);
   if(mounted)setState((){md=m;sport=sp;players=pl;loading=false;error=null;});
  }catch(e){if(mounted)setState((){loading=false;error=humanError(e);});}
 }
 Future<void> join()async{
  setState(()=>busy=true);
  try{
   final res=await db.rpc('match_date_join',params:{'p_token':widget.token});
   final map=res is Map?Map<String,dynamic>.from(res):<String,dynamic>{};
   final err=map['error'];
   if(mounted){
    final msg=err==null?tr('تم الانضمام.','You are in.'):err=='full'?tr('هذا الماتش مكتمل.','That match date is full.'):err=='not_found'?tr('الرابط غير صالح.','That link is not valid.'):tr('تعذر الانضمام','Could not join');
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(msg)));
   }
   await load();
  }catch(e){
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('تعذر الانضمام','Could not join')+': '+humanError(e))));
  }finally{if(mounted)setState(()=>busy=false);}
 }
 @override Widget build(BuildContext c){
  final m=md;
  return Scaffold(
   appBar:AppBar(title:Text(tr('ماتش ديت','Match date'))),
   body:loading?const Busy():error!=null?Padding(padding:const EdgeInsets.all(16),child:ErrorBox(error!)):SingleChildScrollView(padding:const EdgeInsets.all(16),child:MatchDateDetailView(
    md:<String,dynamic>{...?m,'sport':sport},
    players:players,
    joined:players.any((p)=>'${p['player_id']}'==db.auth.currentUser?.id),
    onJoin:busy?(){}:join,
    shareLink:link,
    onCopy:()async{
     await Clipboard.setData(ClipboardData(text:link));
     if(c.mounted)ScaffoldMessenger.of(c).showSnackBar(SnackBar(content:Text(tr('تم نسخ الرابط.','Link copied.'))));
    },
   )),
  );
 }
}
class StoreScreen extends StatelessWidget{const StoreScreen({super.key});@override Widget build(BuildContext c)=>Frame(tr('متجر RAXON','RAXON Store'),Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
 const SizedBox(height:10),
 const Icon(Icons.storefront_outlined,size:56,color:Color(0xFF4A5262)),
 const SizedBox(height:14),
 Text(tr('المتجر فاضي حاليًا','The store is empty'),textAlign:TextAlign.center,style:const TextStyle(fontSize:18,fontWeight:FontWeight.w800)),
 const SizedBox(height:8),
 Text(tr('لا توجد منتجات معروضة الآن.','No products are listed right now.'),textAlign:TextAlign.center,style:const TextStyle(color:muted,fontSize:13)),
 const SizedBox(height:16),
 InfoCard(tr('نقاطك محفوظة، وتُستخدم في المتجر عند إضافة المنتجات.','Your points are kept and can be spent in the store once products are added.')),
]));
}
// The Matches tab in the demo build: the real list needs an account, so the demo
// shows sample match dates and says they are samples.
class DemoMatchDates extends StatelessWidget{
 const DemoMatchDates({super.key});
 @override Widget build(BuildContext c)=>Frame(tr('المباريات','Matches'),Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
  const DemoBanner(),
  InfoCard(tr('قائمة المباريات تحتاج حسابًا. هذه أمثلة لعرض الشكل فقط.','The match list needs an account. These are samples that only show the layout.')),
  const SizedBox(height:10),
  _row(tr('البادل','Padel'),'2026-12-27 18:30',tr('نادي الجزيرة','Gezira Club'),'4/8'),
  _row(tr('التنس','Tennis'),'2026-12-28 19:00',tr('نادي وادي دجلة','Wadi Degla Club'),'2/4'),
  _row(tr('الاسكواش','Squash'),'2026-12-29 17:00',tr('مركز شباب المعادي','Maadi Youth Center'),'3/4'),
 ]));
 Widget _row(String sport,String when,String venue,String players)=>Padding(padding:const EdgeInsets.only(bottom:10),child:Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
  Row(children:[const Icon(Icons.event_available,color:green,size:20),const SizedBox(width:8),Expanded(child:Text(sport,style:const TextStyle(fontWeight:FontWeight.bold,fontSize:15))),Container(padding:const EdgeInsets.symmetric(horizontal:8,vertical:3),decoration:BoxDecoration(color:Color(0x26E9FF41),borderRadius:BorderRadius.circular(999)),child:Text(tr('عامة','Public'),style:const TextStyle(fontSize:10,color:green)))]),
  const SizedBox(height:8),
  Text(fmtWhen(when),style:const TextStyle(color:mint,fontSize:13)),
  const SizedBox(height:4),
  Row(children:[const Icon(Icons.place_outlined,size:14,color:muted),const SizedBox(width:4),Expanded(child:Text(venue,style:const TextStyle(color:muted,fontSize:12)))]),
  const SizedBox(height:6),
  Row(children:[const Icon(Icons.group_outlined,size:14,color:muted),const SizedBox(width:4),Text('$players ${tr('لاعب','players')}',style:const TextStyle(color:muted,fontSize:12))]),
 ]))));
}
String _fmtDate(Object? v)=>fmtWhen(v);

class ProfileScreen extends StatefulWidget{const ProfileScreen({super.key});@override State<ProfileScreen> createState()=>_ProfileScreenState();}
class _ProfileScreenState extends State<ProfileScreen>{
 String name='';DateTime? changedAt;Country? country;bool bioLock=false;
 String videoMessage=tr('الفيديوهات تحفظ في مساحة خاصة بحسابك.','Videos are kept in a private space on your account.');
 bool loading=true,busy=false;String? error;
 @override void initState(){super.initState();load();}
 Future<void> load()async{
  try{
   final uid=db.auth.currentUser?.id;
   if(uid!=null){
    final rows=await db.from('profiles').select('display_name, display_name_changed_at, country_code').eq('id',uid) as List;
    final row=rows.isEmpty?const <String,dynamic>{}:Map<String,dynamic>.from(rows.first as Map);
    name='${row['display_name']??''}';
    changedAt=DateTime.tryParse('${row['display_name_changed_at']??''}');
    final c=countryByIso('${row['country_code']??''}');
    if(c!=null){country=c;displayCountry.value=c;}
   }
   final p=await SharedPreferences.getInstance();
   bioLock=p.getBool('bio_lock')??false;
  }catch(e){error=humanError(e);}
  if(mounted)setState(()=>loading=false);
 }
 Future<void> editName()async{
  final ctrl=TextEditingController(text:name);
  final formKey=GlobalKey<FormState>();
  final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
   title:Text(tr('تعديل الاسم','Edit name')),
   content:Form(key:formKey,child:Column(mainAxisSize:MainAxisSize.min,children:[
    TextFormField(controller:ctrl,autofocus:true,textInputAction:TextInputAction.done,decoration:InputDecoration(labelText:tr('الاسم الظاهر','Display name')),validator:(v){final e=validateDisplayName(v??'');return e==null?null:nameErrorText(e);}),
    const SizedBox(height:10),
    Text(tr('يمكنك تغيير الاسم مرة واحدة كل ستة أشهر.','You can change your name once every six months.'),style:const TextStyle(color:muted,fontSize:11)),
   ])),
   actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:Text(tr('إلغاء','Cancel'))),
    FilledButton(onPressed:(){if(formKey.currentState?.validate()==true)Navigator.pop(c,true);},child:Text(tr('حفظ','Save')))],
  ));
  if(ok!=true||!mounted)return;
  setState(()=>busy=true);
  try{
   final uid=db.auth.currentUser?.id;
   final now=DateTime.now();
   if(uid!=null){await db.from('profiles').update({'display_name':ctrl.text.trim(),'display_name_changed_at':now.toIso8601String()}).eq('id',uid);}
   if(mounted){
    setState((){name=ctrl.text.trim();changedAt=now;busy=false;});
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('تم تحديث الاسم.','Name updated.'))));
   }
  }catch(e){
   if(mounted){setState(()=>busy=false);ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('تعذر تحديث الاسم','Could not update the name')+': '+humanError(e))));}
  }
 }
 Future<void> changeCountry()async{
  final chosen=await showModalBottomSheet<Country>(context:context,isScrollControlled:true,backgroundColor:panel,shape:const RoundedRectangleBorder(borderRadius:BorderRadius.vertical(top:Radius.circular(20))),builder:(c)=>CountryPickerSheet(selected:country??defaultCountry()));
  if(chosen==null||!mounted)return;
  setState(()=>busy=true);
  try{
   final uid=db.auth.currentUser?.id;
   if(uid!=null){await db.from('profiles').update({'country_code':chosen.iso}).eq('id',uid);}
   if(mounted){
    setState((){country=chosen;busy=false;});
    displayCountry.value=chosen;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('تم تحديث الدولة.','Country updated.'))));
   }
  }catch(e){
   if(mounted){setState(()=>busy=false);ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('تعذر تحديث الدولة','Could not update the country')+': '+humanError(e))));}
  }
 }
 Future<void> toggleBio()async{
  final v=!bioLock;
  if(v&&!await confirmBiometric()){
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('لم يتم تأكيد البصمة، وبقي القفل متوقفًا.','The fingerprint was not confirmed, so the lock stays off.'))));
   return;
  }
  final p=await SharedPreferences.getInstance();
  await p.setBool('bio_lock',v);
  if(mounted)setState(()=>bioLock=v);
 }
 Future<void> upload()async{
  final file=await ImagePicker().pickVideo(source:ImageSource.gallery);
  if(file==null)return;
  setState(()=>busy=true);
  try{
   final uid=db.auth.currentUser!.id;
   final ext=file.name.contains('.')?file.name.split('.').last:'mp4';
   final path='$uid/${DateTime.now().millisecondsSinceEpoch}.$ext';
   await db.storage.from('player-videos').uploadBinary(path,await file.readAsBytes(),fileOptions:const FileOptions(upsert:false));
   if(mounted)setState(()=>videoMessage=tr('تم رفع الفيديو إلى التخزين الخاص.','Video uploaded to your private storage.'));
  }catch(e){
   if(mounted)setState(()=>videoMessage=tr('تعذر رفع الفيديو','Could not upload the video')+': '+humanError(e));
  }finally{if(mounted)setState(()=>busy=false);}
 }
 void mfa()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>Scaffold(appBar:AppBar(title:Text(tr('التحقق بخطوتين','Two-step verification'))),body:const SingleChildScrollView(padding:EdgeInsets.all(16),child:MfaCard()))));
 @override Widget build(BuildContext c)=>Frame(tr('الإعدادات','Settings'),loading?const Busy():error!=null?ErrorBox(error!):SettingsView(
  name:name,country:country,nameChangedAt:changedAt,bioLock:bioLock,
  onEditName:editName,onChangeCountry:changeCountry,onToggleBio:toggleBio,
  onSignOut:()=>db.auth.signOut(),onUpload:upload,onMfa:mfa,videoMessage:videoMessage));
}
class VideoUploadCard extends StatefulWidget{const VideoUploadCard({super.key});@override State<VideoUploadCard> createState()=>_VideoUploadCardState();}
class _VideoUploadCardState extends State<VideoUploadCard>{bool busy=false;String? message;Future<void> pick()async{final file=await ImagePicker().pickVideo(source:ImageSource.gallery);if(file==null)return;setState(()=>busy=true);try{final uid=db.auth.currentUser!.id;final ext=file.name.contains('.')?file.name.split('.').last:'mp4';final path='$uid/${DateTime.now().millisecondsSinceEpoch}.$ext';await db.storage.from('player-videos').uploadBinary(path,await file.readAsBytes(),fileOptions:const FileOptions(upsert:false));setState(()=>message=tr('تم رفع الفيديو إلى التخزين الخاص. التحليل الآلي غير مفعّل بعد.','Video uploaded to your private storage. Automatic analysis is not enabled here.'));}catch(e){setState(()=>message=tr('تعذر رفع الفيديو','Could not upload the video')+': '+humanError(e));}finally{if(mounted)setState(() { busy = false; });}}
@override Widget build(BuildContext c)=>Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(tr('فيديوهات التدريب','Training videos'),style:const TextStyle(fontWeight:FontWeight.bold)),const SizedBox(height:8),Text(message??tr('الفيديوهات تحفظ في مساحة خاصة بحسابك.','Videos are kept in a private space on your account.')),const SizedBox(height:8),FilledButton.icon(onPressed:busy?null:pick,icon:const Icon(Icons.upload_file),label:Text(busy?tr('جارٍ الرفع...','Uploading...'):tr('اختيار فيديو ورفعه','Pick a video and upload')))])));}
class AnalyzeScreen extends StatefulWidget{const AnalyzeScreen({super.key});@override State<AnalyzeScreen> createState()=>_AnalyzeScreenState();}
class _AnalyzeScreenState extends State<AnalyzeScreen>{
 String? sportId;bool busy=false;String step='';String? error;Map<String,dynamic>? current;List<Map<String,dynamic>> history=const [];
 @override void initState(){super.initState();loadHistory();}
 Future<void> loadHistory()async{try{final rows=await db.from('video_analyses').select('*').order('created_at',ascending:false).limit(20);if(mounted)setState(()=>history=List<Map<String,dynamic>>.from(rows));}catch(_){}}
 Future<void> analyse()async{
  final user=db.auth.currentUser;if(user==null)return;
  if(sportId==null){setState(()=>error=tr('اختر الرياضة أولاً.','Pick a sport first.'));return;}
  final picked=await ImagePicker().pickVideo(source:ImageSource.gallery);if(picked==null)return;
  setState((){busy=true;error=null;current=null;step=tr('جارٍ رفع الفيديو...','Uploading the video...');});
  try{
   final ext=picked.name.contains('.')?picked.name.split('.').last.toLowerCase():'mp4';
   final path='${user.id}/${DateTime.now().millisecondsSinceEpoch}.$ext';
   await db.storage.from('player-videos').uploadBinary(path,await picked.readAsBytes(),fileOptions:const FileOptions(upsert:false));
   if(mounted)setState(()=>step=tr('جارٍ إنشاء التحليل...','Creating the analysis...'));
   final row=await db.from('video_analyses').insert({'player_id':user.id,'sport_id':sportId,'storage_path':path}).select().single();
   if(mounted)setState(()=>step=tr('يحلل Gemini الفيديو... قد يستغرق حتى دقيقة.','Gemini is analysing the video... this can take up to a minute.'));
   final res=await db.functions.invoke('raxon-analyze-video',body:{'analysis_id':row['id']});
   final data=res.data;
   if(data is Map&&data['analysis'] is Map){
    if(mounted)setState((){current=Map<String,dynamic>.from(data['analysis'] as Map);step='';});
   }else{
    if(mounted)setState((){step='';error=tr('لم يصل تحليل من الخادم. حاول مرة أخرى.','No analysis came back from the server. Try again.');});
   }
   await loadHistory();
  }catch(e){
   if(mounted)setState((){step='';error=tr('تعذر التحليل','Could not analyse')+': '+humanError(e);});
  }finally{if(mounted)setState(()=>busy=false);}
 }
 @override Widget build(BuildContext c)=>Frame(tr('تحليل الفيديو','Video analysis'),Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
  InfoCard(tr('اختر رياضة ثم فيديو من معرضك. يحلل Gemini الأداء ويعطيك تقييمًا لكل ضربة ونقاطًا تُضاف إلى رصيدك.','Pick a sport, then a video from your gallery. Gemini scores your performance, rates each shot and adds points to your balance.')),
  const SizedBox(height:12),
  FutureBuilder<List<Map<String,dynamic>>>(future:db.from('sports').select('*').eq('is_active',true),builder:(c,s){
   if(s.hasError)return ErrorBox(s.error);
   if(!s.hasData)return const Busy();
   final list=s.data!;
   return DropdownButtonFormField<String>(initialValue:sportId,decoration:InputDecoration(labelText:tr('الرياضة','Sport'),border:const OutlineInputBorder()),items:list.map((x)=>DropdownMenuItem(value:'${x['id']}',child:Text(pick(x['name_ar'],x['name_en']).isEmpty?'${x['slug']}':pick(x['name_ar'],x['name_en'])))).toList(),onChanged:busy?null:(v)=>setState(()=>sportId=v));
  }),
  const SizedBox(height:12),
  if(kDemo)InfoCard(tr('التحليل بالفيديو غير مفعّل في النسخة التجريبية.','Video analysis is off in the demo build.')) else FilledButton.icon(onPressed:busy?null:analyse,icon:const Icon(Icons.video_library_outlined),label:Text(busy?tr('جارٍ التحليل...','Analyzing...'):tr('اختر فيديو وحلّل','Pick a video and analyze'))),
  if(busy)Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(children:[const LinearProgressIndicator(),const SizedBox(height:10),Text(step,textAlign:TextAlign.center)]))),
  if(error!=null)InfoCard(error!),
  if(current!=null)_AnalysisResult(row:current!),
  const SizedBox(height:12),
  Text(tr('تحليلاتك السابقة','Your previous analyses'),style:TextStyle(fontSize:16,fontWeight:FontWeight.bold)),
  const SizedBox(height:8),
  if(history.isEmpty)InfoCard(tr('لا توجد تحليلات بعد.','No analyses yet.'))
  else ...history.map((r)=>InfoCard('${_status(r['status'])} • ${r['overall_score']??'—'}/10 • ${r['points_awarded']??0} ${tr('نقطة','pts')}${r['created_at']==null?'':' • ${_fmtDate(r['created_at'])}'}',ltrNumbers:true)),
 ]));
}
String _status(Object? s)=>switch('$s'){'completed'=>tr('مكتمل','Completed'),'processing'=>tr('قيد المعالجة','Processing'),'queued'=>tr('في الانتظار','Queued'),'failed'=>tr('فشل','Failed'),_=>tr('مرفوع','Uploaded')};
// The analysis stores stroke names in English. The Arabic screen shows them in
// Arabic; anything not in the map is shown as it was stored.
String _strokeName(String s){
 final k=s.toLowerCase().trim();
 if(!lang.value)return s;
 const m=<String,String>{
  'forehand':'ضربة أمامية','backhand':'ضربة خلفية','serve':'إرسال','volley':'ضربة هوائية',
  'smash':'ضربة ساحقة','movement/footwork':'الحركة وقدم العمل','footwork':'قدم العمل','movement':'الحركة',
 };
 return m[k]??s;
}
class _AnalysisResult extends StatelessWidget{
 final Map<String,dynamic> row;const _AnalysisResult({required this.row});
 @override Widget build(BuildContext c){
  final result=(row['result'] as Map?)??const {};
  final shots=(result['shots'] as List?)??const [];
  final overall=row['overall_score'];
  final points=row['points_awarded']??0;
  // The stored analysis carries both languages, and the screen shows whichever
  // one the app is in now, so an analysis made in Arabic reads in English after
  // a switch instead of being stuck in the language it was generated in.
  final summary=pick(result['summary'],result['summary_en']);
  final noPlay = shots.isEmpty && ((overall is num) ? overall <= 0 : true);
  if(noPlay){
   return Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Text(tr('لم يتعرف Gemini على لعب حقيقي في هذا المقطع','Gemini found no real play in this clip'),style:const TextStyle(fontSize:16,fontWeight:FontWeight.bold,color:green)),
    const SizedBox(height:8),
    Text(summary.isEmpty?tr('لم يُحتسب تقييم لأن الفيديو لا يظهر فيه أداء رياضي واضح. صوّر مقطعًا تظهر فيه الضربات من مسافة قريبة وأعد المحاولة.','No rating was counted because the video does not show clear sporting action. Record a clip with the shots visible up close and try again.'):summary),
    const SizedBox(height:8),
    Text(tr('لم تُضف نقاط لهذا المقطع.','No points were added for this clip.'),style:const TextStyle(color:muted,fontSize:12)),
   ])));
  }
  return Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
   Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[
    Text('${overall??'—'} / 10',style:const TextStyle(fontSize:26,fontWeight:FontWeight.bold,color:mint)),
    Chip(label:Text('+$points ${tr('نقطة','pts')}')),
   ]),
   const SizedBox(height:8),
   if(shots.isNotEmpty)...shots.map((s){final m=(s as Map);return Padding(padding:const EdgeInsets.symmetric(vertical:4),child:Row(children:[
    SizedBox(width:110,child:Text(_strokeName('${m['stroke']??''}'),style:const TextStyle(fontWeight:FontWeight.w600))),
    Directionality(textDirection:TextDirection.ltr,child:Text('${m['score']??'—'}/10',style:const TextStyle(color:green))),
    const SizedBox(width:8),
    Expanded(child:Text(pick(m['note'],m['note_en']),style:const TextStyle(color:muted,fontSize:12))),
   ]));}),
   if(summary.isNotEmpty)...[const SizedBox(height:8),Text(summary)],
   const SizedBox(height:8),
   Text('${tr('النموذج','Model')}: ${row['model_version']??'—'}',style:const TextStyle(color:muted,fontSize:11)),
  ])));
 }
}


// ---------------------------------------------------------------- ranking
// The per-sport ranking: players ordered by the score the app's own video
// analysis produced for them, highest first. It reads the project's public
// ranking table (exchange_latest, which is fed from the analyses); until that
// table holds rows it shows seeded demo players and says so on screen.
class RankingScreen extends StatefulWidget { const RankingScreen({super.key}); @override State<RankingScreen> createState() => _RankingScreenState(); }
class _RankingScreenState extends State<RankingScreen> {
 List<Map<String, dynamic>> sports = const [];
 String? sportId;
 List<Map<String, dynamic>> rows = const [];
 bool seeded = false; bool loading = true;
 @override void initState() { super.initState(); init(); }
 Future<void> init() async {
  var list = <Map<String, dynamic>>[];
  try {
   list = List<Map<String, dynamic>>.from(await db.from('sports').select('id, slug, name_ar, name_en').eq('is_active', true));
  } catch (e) { logError(e); }
  if (list.isEmpty) {
   list = demoSports.map((s) => <String, dynamic>{'id': s.slug, 'slug': s.slug, 'name_ar': s.ar, 'name_en': s.en}).toList();
  }
  if (!mounted) return;
  setState(() { sports = list; sportId = '${list.first['id']}'; });
  await load('${list.first['id']}', '${list.first['slug']}');
 }
 // Two sources, both the app's own analysis output. analysis_leaderboard is a
 // read-only view over the completed analyses: one row per player per sport
 // holding their best score, so the list is ordered by the score the analysis
 // produced, highest first. exchange_latest is the older public ranking table
 // and stays as a fallback.
 Future<void> load(String id, String slug) async {
  setState(() { loading = true; });
  final uid = db.auth.currentUser?.id;
  var board = <Map<String, dynamic>>[];
  try {
   final b = List<Map<String, dynamic>>.from(await db.from('analysis_leaderboard').select('player_id, display_name, score, completed_at').eq('sport_id', id).order('score', ascending: false).limit(20));
   for (var i = 0; i < b.length; i++) {
    final r = b[i];
    final n = '${r['display_name'] ?? ''}'.trim();
    board.add(<String, dynamic>{'rank': i + 1, 'ar': n, 'en': n, 'score': r['score'], 'demo': false, 'me': uid != null && '${r['player_id']}' == uid});
   }
  } catch (e) { logError(e); }
  if (board.isEmpty) {
   try {
    final b = List<Map<String, dynamic>>.from(await db.from('exchange_latest').select('player_id, rank, rating_score').eq('sport_id', id).order('rank').limit(20));
    if (b.isNotEmpty) {
     final ids = b.map((r) => '${r['player_id']}').toList();
     var byId = <String, Map<String, dynamic>>{};
     try {
      final p = await db.from('profiles').select('id, display_name, username').inFilter('id', ids);
      byId = {for (final row in p) '${row['id']}': Map<String, dynamic>.from(row)};
     } catch (e) { logError(e); }
     for (final r in b) {
      final p = byId['${r['player_id']}'] ?? const <String, dynamic>{};
      final n = '${p['display_name'] ?? p['username'] ?? ''}'.trim();
      board.add(<String, dynamic>{'rank': r['rank'], 'ar': n, 'en': n, 'score': r['rating_score'], 'demo': false, 'me': uid != null && '${r['player_id']}' == uid});
     }
    }
   } catch (e) { logError(e); }
  }
  // Seeded players exist only in the demo build. The real app shows the honest
  // empty state instead of inventing players.
  var demo = false;
  if (board.isEmpty && kDemo) { demo = true; board = demoBoard(slug); }
  if (mounted) setState(() { rows = board; seeded = demo; loading = false; });
 }
 // The text style is set here rather than inherited: a pushed route inherits a
 // style that paints the title and the player names in red with a double
 // underline, which reads as an error mark across the board.
 @override Widget build(BuildContext c) => DefaultTextStyle.merge(
  style: const TextStyle(color: Colors.white, decoration: TextDecoration.none, decorationStyle: TextDecorationStyle.solid),
  child: Frame(tr('الترتيب', 'Ranking'), SelectionContainer.disabled(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
  InfoCard(tr('ترتيب اللاعبين بحسب درجة التحليل التي أنتجها التطبيق لكل رياضة، من الأعلى إلى الأقل.', 'Players ranked by the analysis score the app produced for them, per sport, highest first.')),
  const SizedBox(height: 12),
  if (sports.isNotEmpty) _SportChips(sports: sports, selectedId: sportId ?? '', onSelect: (v) { final s = sports.where((x) => '${x['id']}' == v).toList(); setState(() => sportId = v); load(v, s.isEmpty ? v : '${s.first['slug']}'); }),
  const SizedBox(height: 12),
  if (loading) const Busy()
  else ...[
   if (seeded) InfoCard(tr('بيانات تجريبية: هؤلاء لاعبون نموذجيون لعرض الترتيب فقط، وليسوا حسابات حقيقية. الترتيب الحقيقي يظهر عندما تحتوي قاعدة البيانات على درجات التحليل.', 'Demo data: these are sample players that only show the order, not real accounts. The real ranking appears once the database holds analysis scores.')),
   if (!seeded && rows.isEmpty) InfoCard(tr('لا توجد تحليلات بعد. حلّل فيديو لأي رياضة وسيظهر ترتيبك هنا، مرتّبًا بدرجة التحليل من الأعلى إلى الأقل.', 'No analyses yet. Analyse a video in any sport and your ranking appears here, ordered by the analysis score, highest first.')),
   const SizedBox(height: 10),
   ...rows.map((r) => _RankRow(row: r)),
  ],
 ]))));
}
class _RankRow extends StatelessWidget {
 final Map<String, dynamic> row; const _RankRow({required this.row});
 @override Widget build(BuildContext c) {
  final rank = (row['rank'] as num?)?.toInt() ?? 0;
  final score = (row['score'] as num?)?.toDouble();
  final mine = row['me'] == true;
  final medal = rank == 1 ? green : rank == 2 ? const Color(0xFFC9D3E0) : rank == 3 ? const Color(0xFFC08A5A) : muted;
  final name = pick(row['ar'], row['en']);
  return Container(
   margin: const EdgeInsets.only(bottom: 8),
   padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
   decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(18), border: Border.all(color: mine ? green : Colors.transparent)),
   child: Row(children: [
    SizedBox(width: 34, child: Text('#$rank', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: medal))),
    CircleAvatar(radius: 16, backgroundColor: const Color(0xFF0F1116), child: Text(_initials(name), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: mint))),
    const SizedBox(width: 10),
    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
     Row(children: [
      Flexible(child: Text(name.isEmpty ? tr('لاعب', 'Player') : name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: mine ? FontWeight.w900 : FontWeight.w600, fontSize: 14))),
      if (row['demo'] == true) ...[const SizedBox(width: 6), Container(padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1), decoration: BoxDecoration(color: const Color(0x33E9FF41), borderRadius: BorderRadius.circular(999)), child: const Text('demo', style: TextStyle(fontSize: 9, color: mint, fontWeight: FontWeight.w700)))],
     ]),
     Text(score == null ? '—' : levelLabel(demoLevelKey(score)), style: const TextStyle(color: muted, fontSize: 11)),
    ])),
    Directionality(textDirection: TextDirection.ltr, child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
     Text(score == null ? '—' : score.toStringAsFixed(1), style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: mine ? green : mint)),
     const Padding(padding: EdgeInsets.only(bottom: 2, left: 2), child: Text('/10', style: TextStyle(color: muted, fontSize: 10))),
    ])),
   ]),
  );
 }
}
String _initials(String name) {
 final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
 if (parts.isEmpty) return '?';
 return parts.first.substring(0, 1);
}


class TournamentsScreen extends StatelessWidget{const TournamentsScreen({super.key});@override Widget build(BuildContext c)=>Frame(tr('البطولات','Tournaments'),Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
 const SizedBox(height:10),
 const Icon(Icons.emoji_events_outlined,size:56,color:Color(0xFF4A5262)),
 const SizedBox(height:14),
 Text(tr('لا توجد بطولات','No tournaments'),textAlign:TextAlign.center,style:const TextStyle(fontSize:18,fontWeight:FontWeight.w800)),
 const SizedBox(height:8),
 Text(tr('لا توجد بطولات معروضة الآن.','There are no tournaments listed right now.'),textAlign:TextAlign.center,style:const TextStyle(color:muted,fontSize:13)),
]));
}
class ExchangeSection extends StatefulWidget{const ExchangeSection({super.key});@override State<ExchangeSection> createState()=>_ExchangeSectionState();}
class _ExchangeSectionState extends State<ExchangeSection>{
 List<Map<String,dynamic>> sports=const [];String? sportId;List<Map<String,dynamic>> board=const [];List<Map<String,dynamic>> history=const [];bool loading=true;String? error;
 @override void initState(){super.initState();init();}
 Future<void> init()async{
  try{
   final sp=await db.from('sports').select('*').eq('is_active',true);
   final list=List<Map<String,dynamic>>.from(sp);
   if(mounted)setState((){sports=list;sportId=list.isEmpty?null:'${list.first['id']}';});
   if(sportId!=null)await load(sportId!);
  }catch(e){if(mounted)setState((){error=humanError(e);loading=false;});}
 }
 Future<void> load(String id)async{
  setState((){loading=true;error=null;});
  try{
   final b=List<Map<String,dynamic>>.from(await db.from('exchange_latest').select('player_id, rank, rating_score, captured_at').eq('sport_id',id).order('rank').limit(10));
   final ids=b.map((r)=>'${r['player_id']}').toList();
   if(ids.isNotEmpty){
    final p=await db.from('profiles').select('id, display_name, username').inFilter('id',ids);
    final byId=<String,Map<String,dynamic>>{for(final row in p) '${row['id']}':Map<String,dynamic>.from(row)};
    for(final r in b){r['profile']=byId['${r['player_id']}'];}
   }
   final uid=db.auth.currentUser?.id;
   final h=await db.from('exchange_snapshots').select('rating_score, captured_at').eq('sport_id',id).eq('player_id',uid??'00000000-0000-0000-0000-000000000000').order('captured_at').limit(60);
   if(mounted)setState((){board=b;history=List<Map<String,dynamic>>.from(h);loading=false;});
  }catch(e){if(mounted)setState((){error=humanError(e);loading=false;});}
 }
 @override Widget build(BuildContext c)=>Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
  Row(children:[const Icon(Icons.leaderboard,color:green,size:18),const SizedBox(width:8),const Text('RAXON Exchange',style:TextStyle(fontWeight:FontWeight.bold,fontSize:16))]),
  const SizedBox(height:10),
  if(sports.isNotEmpty)DropdownButtonFormField<String>(initialValue:sportId,isDense:true,decoration:InputDecoration(labelText:tr('الرياضة','Sport'),border:const OutlineInputBorder(),isDense:true),items:sports.map((x)=>DropdownMenuItem(value:'${x['id']}',child:Text(pick(x['name_ar'],x['name_en']).isEmpty?'${x['slug']}':pick(x['name_ar'],x['name_en'])))).toList(),onChanged:(v){setState(()=>sportId=v);if(v!=null)load(v);}),
  const SizedBox(height:10),
  if(loading)const Padding(padding:EdgeInsets.all(12),child:Center(child:CircularProgressIndicator()))
  else if(error!=null)Text(tr('تعذر تحميل الترتيب.','Could not load the ranking.'),style:const TextStyle(color:muted))
  else ...[
   if(board.isEmpty)Text(tr('لا يوجد ترتيب معتمد لهذه الرياضة بعد. يظهر الترتيب بعد اعتماد نتائج البطولات.','No approved ranking for this sport yet. Rankings appear once tournament results are approved.'),style:const TextStyle(color:muted))
   else ...board.map((r){final p=(r['profile'] as Map?)??const {};return Padding(padding:const EdgeInsets.symmetric(vertical:3),child:Row(children:[
    SizedBox(width:28,child:Text('#${r['rank']}',style:const TextStyle(color:green,fontWeight:FontWeight.bold))),
    Expanded(child:Text('${p['display_name']??p['username']??tr('لاعب','Player')}')),
    Text('${r['rating_score']??'—'}',style:const TextStyle(fontWeight:FontWeight.w600)),
   ]));}),
   const SizedBox(height:12),
   Text(tr('سجل تقييمك','Your rating history'),style:TextStyle(fontWeight:FontWeight.bold)),
   const SizedBox(height:6),
   if(history.length<2)Text(tr('لا يوجد سجل تقييم كافٍ لرسم المنحنى بعد.','Not enough rating history to draw the curve yet.'),style:const TextStyle(color:muted,fontSize:12))
   else SizedBox(height:80,child:CustomPaint(size:Size.infinite,painter:_RatingSpark(values:history.map((e)=>(e['rating_score'] as num?)?.toDouble()??0).toList()))),
  ],
 ])));
}
class _RatingSpark extends CustomPainter{
 final List<double> values;const _RatingSpark({required this.values});
 @override void paint(Canvas canvas,Size size){
  if(values.length<2)return;
  final minV=values.reduce((a,b)=>a<b?a:b),maxV=values.reduce((a,b)=>a>b?a:b);
  final span=(maxV-minV).abs()<0.001?1.0:(maxV-minV);
  final path=Path();
  for(var i=0;i<values.length;i++){
   final x=size.width*i/(values.length-1);
   final y=size.height-(values[i]-minV)/span*size.height;
   if(i==0){path.moveTo(x,y);}else{path.lineTo(x,y);}
  }
  canvas.drawPath(path,Paint()..color=green..style=PaintingStyle.stroke..strokeWidth=2);
  canvas.drawCircle(Offset(size.width,size.height-(values.last-minV)/span*size.height),3,Paint()..color=mint);
 }
 @override bool shouldRepaint(covariant _RatingSpark oldDelegate)=>oldDelegate.values!=values;
}

class MfaCard extends StatefulWidget{const MfaCard({super.key});@override State<MfaCard> createState()=>_MfaCardState();}
class _MfaCardState extends State<MfaCard>{
 bool busy=false,verified=false;String? secret,factorId,msg;final code=TextEditingController();
 @override void initState(){super.initState();load();}
 Future<void> load()async{try{final f=await db.auth.mfa.listFactors();final v=f.totp.where((x)=>x.status=='verified').toList();if(mounted)setState(()=>verified=v.isNotEmpty);}catch(_){}}
 Future<void> enroll()async{
  setState((){busy=true;msg=null;});
  try{final r=await db.auth.mfa.enroll(factorType:FactorType.totp);setState((){factorId=r.id;secret=r.totp?.secret;});}
  catch(e){setState(()=>msg=humanError(e));}finally{if(mounted)setState(()=>busy=false);}
 }
 Future<void> confirm()async{
  setState((){busy=true;msg=null;});
  try{
   final ch=await db.auth.mfa.challenge(factorId:factorId!);
   await db.auth.mfa.verify(factorId:factorId!,challengeId:ch.id,code:code.text.trim());
   setState((){verified=true;secret=null;factorId=null;msg=tr('تم تفعيل التحقق بخطوتين.','Two-step verification is on.');});
  }catch(e){setState(()=>msg=humanError(e));}finally{if(mounted)setState(()=>busy=false);}
 }
 Future<void> disable()async{
  setState((){busy=true;msg=null;});
  try{
   final f=await db.auth.mfa.listFactors();
   for(final x in f.totp.where((x)=>x.status=='verified')){await db.auth.mfa.unenroll(x.id);}
   setState((){verified=false;msg=tr('تم إيقاف التحقق بخطوتين.','Two-step verification is off.');});
  }catch(e){setState(()=>msg=humanError(e));}finally{if(mounted)setState(()=>busy=false);}
 }
 @override Widget build(BuildContext c)=>Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
  Row(children:[const Icon(Icons.security,color:green,size:18),const SizedBox(width:8),Text(tr('التحقق بخطوتين (Google Authenticator)','Two-step verification (Google Authenticator)'),style:const TextStyle(fontWeight:FontWeight.bold))]),
  const SizedBox(height:10),
  if(verified)Text(tr('مفعّل على هذا الحساب.','Enabled on this account.'),style:const TextStyle(color:mint))
  else if(secret!=null)...[
   Text(tr('أضف هذا المفتاح في تطبيق المصادقة ثم أدخل الرمز:','Add this key to your authenticator app, then enter the code:'),style:const TextStyle(fontSize:12)),
   const SizedBox(height:6),
   SelectableText(secret!,style:const TextStyle(fontFamily:'monospace',fontSize:14,color:mint)),
   const SizedBox(height:8),
   TextField(controller:code,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:tr('الرمز المكوّن من 6 أرقام','6-digit code'),border:const OutlineInputBorder())),
   const SizedBox(height:8),
   FilledButton(onPressed:busy?null:confirm,child:Text(tr('تأكيد وتفعيل','Confirm and enable'))),
  ] else FilledButton.tonal(onPressed:busy?null:enroll,child:Text(tr('تفعيل التحقق بخطوتين','Enable two-step verification'))),
  if(verified)...[const SizedBox(height:8),TextButton(onPressed:busy?null:disable,child:Text(tr('إيقاف','Turn off')))],
  if(msg!=null)...[const SizedBox(height:8),Text(msg!,style:const TextStyle(color:muted,fontSize:12))],
 ])));
}

class LockGate extends StatefulWidget{final Widget child;const LockGate({required this.child,super.key});@override State<LockGate> createState()=>_LockGateState();}
class _LockGateState extends State<LockGate>{
 bool unlocked=true;bool checking=true;String? note;
 @override void initState(){super.initState();check();}
 Future<void> check()async{
  bool on=false;
  try{final prefs=await SharedPreferences.getInstance();on=prefs.getBool('bio_lock')??false;}catch(e){logError(e);on=false;}
  if(!mounted)return;
  if(!on){setState((){unlocked=true;checking=false;});return;}
  setState((){unlocked=false;checking=false;});
  await unlock();
 }
 // Every way the prompt can end, including a sensor that never answers, lands
 // on the lock screen with a message and two ways forward. Never a blank page.
 Future<void> unlock()async{
  if(mounted)setState(()=>note=null);
  try{
   final auth=LocalAuthentication();
   final can=(await auth.canCheckBiometrics)||(await auth.isDeviceSupported());
   if(!can){await turnOff(quiet:true);return;} // nothing enrolled here: do not hold the user out
   final ok=await auth.authenticate(localizedReason:tr('افتح RAXON','Unlock RAXON'),options:const AuthenticationOptions(biometricOnly:false,stickyAuth:false)).timeout(const Duration(seconds:45));
   if(!mounted)return;
   if(ok){setState(()=>unlocked=true);return;}
   setState(()=>note=tr('لم يتم التحقق. جرّب مرة أخرى، أو أوقف القفل للمتابعة.','The check did not finish. Try again, or turn the lock off to continue.'));
  }on TimeoutException{
   if(mounted)setState(()=>note=tr('لم يستجب المستشعر. جرّب مرة أخرى، أو أوقف القفل للمتابعة.','The sensor did not respond. Try again, or turn the lock off to continue.'));
  }catch(e){
   logError(e);
   if(mounted)setState(()=>note=tr('تعذر تشغيل التحقق بالبصمة. جرّب مرة أخرى، أو أوقف القفل للمتابعة.','The fingerprint check could not run. Try again, or turn the lock off to continue.'));
  }
 }
 Future<void> turnOff({bool quiet=false})async{
  try{final p=await SharedPreferences.getInstance();await p.setBool('bio_lock',false);}catch(e){logError(e);}
  if(!mounted)return;
  setState((){unlocked=true;note=null;});
  if(!quiet)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('تم إيقاف القفل بالبصمة.','The biometric lock is off.'))));
 }
 @override Widget build(BuildContext c){
  if(unlocked)return widget.child;
  return Scaffold(body:SafeArea(child:Center(child:SingleChildScrollView(padding:const EdgeInsets.all(24),child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:420),child:Column(mainAxisSize:MainAxisSize.min,children:[
   const Icon(Icons.fingerprint,size:72,color:green),const SizedBox(height:14),
   Text(tr('RAXON مقفل','RAXON is locked'),style:const TextStyle(fontSize:18,fontWeight:FontWeight.bold),textAlign:TextAlign.center),
   const SizedBox(height:6),
   Text(checking?tr('جارٍ التحقق...','Checking...'):tr('افتح التطبيق ببصمتك للمتابعة.','Unlock with your fingerprint to continue.'),style:const TextStyle(color:muted,fontSize:12),textAlign:TextAlign.center),
   if(note!=null)...[const SizedBox(height:10),Text(note!,style:const TextStyle(color:Colors.redAccent,fontSize:12,height:1.5),textAlign:TextAlign.center)],
   const SizedBox(height:18),
   FilledButton.icon(onPressed:checking?null:unlock,icon:const Icon(Icons.fingerprint),label:Text(tr('فتح بالبصمة','Unlock'))),
   const SizedBox(height:6),
   TextButton(onPressed:checking?null:()=>turnOff(),child:Text(tr('إيقاف القفل والدخول','Turn the lock off and continue'))),
  ]))))));
 }
}

class BiometricCard extends StatefulWidget{const BiometricCard({super.key});@override State<BiometricCard> createState()=>_BiometricCardState();}
class _BiometricCardState extends State<BiometricCard>{
 bool? on;
 @override void initState(){super.initState();load();}
 Future<void> load()async{final p=await SharedPreferences.getInstance();if(mounted)setState(()=>on=p.getBool('bio_lock')??false);}
 Future<void> toggle(bool v)async{
  if(v&&!await confirmBiometric()){
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('لم يتم تأكيد البصمة، وبقي القفل متوقفًا.','The fingerprint was not confirmed, so the lock stays off.'))));
   return;
  }
  final p=await SharedPreferences.getInstance();
  await p.setBool('bio_lock',v);
  if(mounted)setState(()=>on=v);
 }
 @override Widget build(BuildContext c)=>Card(child:SwitchListTile(
  secondary:const Icon(Icons.fingerprint,color:green),
  title:Text(tr('القفل بالبصمة','Biometric lock'),style:const TextStyle(fontWeight:FontWeight.bold)),
  subtitle:Text(tr('اطلب بصمتك عند فتح التطبيق بدلًا من كتابة كلمة المرور.','Ask for your fingerprint when opening the app instead of typing your password.'),style:const TextStyle(fontSize:12,color:muted)),
  value:on??false,onChanged:on==null?null:toggle));
}

class InfoCard extends StatelessWidget{final String text;final bool ltrNumbers;const InfoCard(this.text,{super.key,this.ltrNumbers=false});@override Widget build(BuildContext c){final t=Text(text);return Card(child:Padding(padding:const EdgeInsets.all(16),child:ltrNumbers?Directionality(textDirection:TextDirection.ltr,child:t):t));}}
class Busy extends StatelessWidget{const Busy({super.key});@override Widget build(BuildContext c)=>const Padding(padding:EdgeInsets.all(24),child:Center(child:CircularProgressIndicator()));}

class NameCard extends StatefulWidget{const NameCard({super.key});@override State<NameCard> createState()=>_NameCardState();}
class _NameCardState extends State<NameCard>{
 String? name;DateTime? changedAt;Country? country;bool loading=true,busy=false;String? error;
 @override void initState(){super.initState();load();}
 Future<void> load()async{
  try{
   final uid=db.auth.currentUser?.id;
   if(uid==null){if(mounted)setState(()=>loading=false);return;}
   final rows=await db.from('profiles').select('display_name, display_name_changed_at, country_code').eq('id',uid) as List;
   final row=rows.isEmpty?const <String,dynamic>{}:Map<String,dynamic>.from(rows.first as Map);
   if(mounted)setState((){name='${row['display_name']??''}';changedAt=DateTime.tryParse('${row['display_name_changed_at']??''}');country=countryByIso('${row['country_code']??''}');if(country!=null)displayCountry.value=country;loading=false;});
  }catch(e){if(mounted)setState((){error=humanError(e);loading=false;});}
 }
 Future<void> changeCountry()async{
  final chosen=await showModalBottomSheet<Country>(context:context,isScrollControlled:true,backgroundColor:panel,shape:const RoundedRectangleBorder(borderRadius:BorderRadius.vertical(top:Radius.circular(20))),builder:(c)=>CountryPickerSheet(selected:country??defaultCountry()));
  if(chosen==null||!mounted)return;
  setState((){busy=true;error=null;});
  try{
   final uid=db.auth.currentUser?.id;
   if(uid!=null){await db.from('profiles').update({'country_code':chosen.iso}).eq('id',uid);}
   if(mounted){
    setState((){country=chosen;busy=false;});
    displayCountry.value=chosen;   // times redraw in the new zone immediately
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('تم تحديث الدولة.','Country updated.'))));
   }
  }catch(e){
   if(mounted)setState((){busy=false;error=tr('تعذر تحديث الدولة','Could not update the country')+': '+humanError(e);});
  }
 }
 Future<void> edit()async{
  final ctrl=TextEditingController(text:name??'');
  final formKey=GlobalKey<FormState>();
  final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
   title:Text(tr('تعديل الاسم','Edit name')),
   content:Form(key:formKey,child:Column(mainAxisSize:MainAxisSize.min,children:[
    TextFormField(controller:ctrl,autofocus:true,textInputAction:TextInputAction.done,decoration:InputDecoration(labelText:tr('الاسم الظاهر','Display name')),validator:(v){final e=validateDisplayName(v??'');return e==null?null:nameErrorText(e);}),
    const SizedBox(height:10),
    Text(tr('يمكنك تغيير الاسم مرة واحدة كل ستة أشهر.','You can change your name once every six months.'),style:const TextStyle(color:muted,fontSize:11)),
   ])),
   actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:Text(tr('إلغاء','Cancel'))),
    FilledButton(onPressed:(){if(formKey.currentState?.validate()==true)Navigator.pop(c,true);},child:Text(tr('حفظ','Save')))],
  ));
  if(ok!=true)return;
  if(mounted)setState((){busy=true;error=null;});
  try{
   final res=await db.rpc('raxon_rename_me',params:{'p_name':cleanDisplayName(ctrl.text)});
   final m=res is Map?res:const {};
   if(m['ok']==true){
    if(mounted)setState((){name='${m['display_name']??cleanDisplayName(ctrl.text)}';changedAt=DateTime.now();});
    if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('تم تحديث الاسم.','Name updated.'))));
   }else{
    final code='${m['error']??'unknown'}';
    final next=DateTime.tryParse('${m['next_allowed_at']??''}');
    if(mounted)setState(()=>error=code=='locked'&&next!=null?tr('لا يمكن التعديل قبل ${fmtDay(next)}','You cannot change it before ${fmtDay(next)}'):nameErrorText(code));
   }
  }catch(e){
   if(mounted)setState(()=>error=tr('تعذر تحديث الاسم','Could not update the name')+': '+humanError(e));
  }finally{if(mounted)setState(()=>busy=false);}
 }
 @override Widget build(BuildContext c){
  final next=nextNameChangeAt(changedAt);
  final locked=next!=null&&DateTime.now().isBefore(next);
  return Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
   Row(children:[
    const Icon(Icons.badge_outlined,color:green,size:20),const SizedBox(width:10),
    Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
     Text(tr('الاسم','Name'),style:const TextStyle(color:muted,fontSize:12)),
     Text(loading?'…':(name==null||name!.isEmpty?tr('بدون اسم','No name'):name!),style:const TextStyle(fontWeight:FontWeight.bold,fontSize:16)),
    ])),
    if(!loading) locked
      ? Text(tr('متاح ${fmtDay(next)}','Available ${fmtDay(next)}'),style:const TextStyle(color:muted,fontSize:11))
      : TextButton(onPressed:busy?null:edit,child:Text(tr('تعديل','Edit'))),
   ]),
   if(country!=null)...[const SizedBox(height:8),InkWell(borderRadius:BorderRadius.circular(8),onTap:busy?null:changeCountry,child:Padding(padding:const EdgeInsets.symmetric(vertical:6),child:Row(children:[FlagBadge(country!.iso,size:20),const SizedBox(width:8),Expanded(child:Text('${country!.name(lang.value)} · \u202A${country!.dial}\u202C',style:const TextStyle(color:muted,fontSize:12))),const Icon(Icons.edit_outlined,size:14,color:muted),const SizedBox(width:4),Text(tr('تغيير','Change'),style:const TextStyle(color:muted,fontSize:11))])))],
   if(locked)...[const SizedBox(height:8),Text(tr('تغيير الاسم مسموح مرة واحدة كل ستة أشهر.','A name can be changed once every six months.'),style:const TextStyle(color:muted,fontSize:11))],
   if(error!=null)...[const SizedBox(height:8),Text(error!,style:const TextStyle(color:Colors.redAccent,fontSize:12))],
  ])));
 }
}
class ErrorBox extends StatelessWidget{final Object? error;const ErrorBox(this.error,{super.key});@override Widget build(BuildContext c){logError(error);return InfoCard(humanError(error));}}

// ---------------------------------------------------------------- match dates
// These are the real Match Date widgets; the screens that load data wrap them.
class MatchDateCard extends StatelessWidget{
 final Map<String,dynamic> row;final VoidCallback onTap;
 const MatchDateCard({super.key,required this.row,required this.onTap});
 @override Widget build(BuildContext c){
  final sport=(row['sport'] as Map?)??const {};
  // The list RPC returns a count under `joined`; older shapes carry a players array.
  final joined=(row['players'] as List?)?.length ?? int.tryParse('${row['joined'] ?? ''}') ?? 0;
  final need=row['players_needed'];
  final isPublic='${row['visibility']}'=='public';
  return Padding(padding:const EdgeInsets.only(bottom:10),child:Card(child:InkWell(borderRadius:BorderRadius.circular(20),onTap:onTap,child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
   Row(children:[
    const Icon(Icons.event_available,color:green,size:20),const SizedBox(width:8),
    Expanded(child:Text(pick(sport['name_ar'],sport['name_en']),style:const TextStyle(fontWeight:FontWeight.bold,fontSize:15))),
    Container(padding:const EdgeInsets.symmetric(horizontal:8,vertical:3),decoration:BoxDecoration(color:isPublic?green.withValues(alpha:.15):panel,borderRadius:BorderRadius.circular(999)),child:Text(isPublic?tr('عامة','Public'):tr('خاصة','Private'),style:TextStyle(fontSize:10,color:isPublic?green:muted))),
   ]),
   const SizedBox(height:8),
   Text(fmtWhen(row['starts_at']),style:const TextStyle(color:mint,fontSize:13)),
   const SizedBox(height:4),
   Row(children:[const Icon(Icons.place_outlined,size:14,color:muted),const SizedBox(width:4),Expanded(child:Text(pick(row['venue'],row['venue_en']),style:const TextStyle(color:muted,fontSize:12)))]),
   const SizedBox(height:6),
   Row(children:[const Icon(Icons.group_outlined,size:14,color:muted),const SizedBox(width:4),Text('$joined${need!=null?'/$need':''} ${tr('لاعب','players')}',style:const TextStyle(color:muted,fontSize:12))]),
  ])))));
 }
}
class MatchDatesView extends StatelessWidget{
 final List<Map<String,dynamic>> rows;final VoidCallback onCreate;final ValueChanged<Map<String,dynamic>> onOpen;
 const MatchDatesView({super.key,required this.rows,required this.onCreate,required this.onOpen});
 @override Widget build(BuildContext c)=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
  FilledButton.icon(onPressed:onCreate,icon:const Icon(Icons.add),label:Text(tr('أنشئ ماتش ديت','Create a match date'))),
  const SizedBox(height:14),
  if(rows.isEmpty)InfoCard(tr('لا توجد ماتش ديتس لهذه الرياضة بعد.','No match dates for this sport yet.'))
  else ...rows.map((r)=>MatchDateCard(row:r,onTap:()=>onOpen(r))),
 ]);
}
class CreateMatchDateView extends StatefulWidget{
 final List<Map<String,dynamic>> sports;final String? initialSport;
 // `now` exists so the form can be rendered at a fixed time in tests.
 final DateTime? now;
 // `onSubmit` receives the filled form; without it the button is inert (mockups).
 final Future<void> Function(Map<String,dynamic> values)? onSubmit;
 const CreateMatchDateView({super.key,required this.sports,this.initialSport,this.now,this.onSubmit});
 @override State<CreateMatchDateView> createState()=>_CreateMatchDateViewState();
}
class _CreateMatchDateViewState extends State<CreateMatchDateView>{
 late String? sport=widget.initialSport??(widget.sports.isEmpty?null:'${widget.sports.first['id']}');
 int players=4;bool isPublic=false;bool busy=false;
 final venue=TextEditingController(),note=TextEditingController();
 late DateTime when=(widget.now??DateTime.now()).add(const Duration(days:2));
 Future<void> pickWhen(BuildContext c)async{
  final d=await showDatePicker(context:c,initialDate:when,firstDate:DateTime.now().subtract(const Duration(days:1)),lastDate:DateTime.now().add(const Duration(days:365)));
  if(d==null||!c.mounted)return;
  final t=await showTimePicker(context:c,initialTime:TimeOfDay.fromDateTime(when));
  if(!c.mounted)return;
  setState(()=>when=DateTime(d.year,d.month,d.day,t?.hour??when.hour,t?.minute??when.minute));
 }
 Future<void> submit(BuildContext c)async{
  final fn=widget.onSubmit;if(fn==null)return;
  if(sport==null){ScaffoldMessenger.of(c).showSnackBar(SnackBar(content:Text(tr('اختر الرياضة أولاً.','Pick a sport first.'))));return;}
  if(venue.text.trim().isEmpty){ScaffoldMessenger.of(c).showSnackBar(SnackBar(content:Text(tr('أدخل اسم الملعب.','Enter the venue.'))));return;}
  setState(()=>busy=true);
  try{
   await fn({'sport_id':sport,'starts_at':when.toUtc().toIso8601String(),'venue':venue.text.trim(),
    'venue_en':venue.text.trim(),'players_needed':players,
    'note':note.text.trim().isEmpty?null:note.text.trim(),'visibility':isPublic?'public':'private'});
  }catch(e){
   if(c.mounted)ScaffoldMessenger.of(c).showSnackBar(SnackBar(content:Text(tr('تعذر إنشاء الماتش','Could not create it')+': '+humanError(e))));
  }finally{if(mounted)setState(()=>busy=false);}
 }
 @override Widget build(BuildContext c)=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
  DropdownButtonFormField<String>(initialValue:sport,decoration:InputDecoration(labelText:tr('الرياضة','Sport'),border:const OutlineInputBorder()),items:widget.sports.map((s)=>DropdownMenuItem(value:'${s['id']}',child:Text(pick(s['name_ar'],s['name_en'])))).toList(),onChanged:(v)=>setState(()=>sport=v)),
  const SizedBox(height:12),
  InkWell(onTap:()=>pickWhen(c),child:InputDecorator(decoration:InputDecoration(labelText:tr('الموعد','Date and time'),border:const OutlineInputBorder(),suffixIcon:const Icon(Icons.schedule)),child:Text(fmtWhen(when.toIso8601String())))),
  const SizedBox(height:12),
  TextField(controller:venue,decoration:InputDecoration(labelText:tr('الملعب','Venue'),border:const OutlineInputBorder())),
  const SizedBox(height:12),
  Row(children:[
   Expanded(child:Text(tr('عدد اللاعبين','Players needed'),style:const TextStyle(color:muted,fontSize:12))),
   IconButton(onPressed:()=>setState(()=>players=players>2?players-1:2),icon:const Icon(Icons.remove_circle_outline)),
   Text('$players',style:const TextStyle(fontWeight:FontWeight.w800,fontSize:16)),
   IconButton(onPressed:()=>setState(()=>players=players<30?players+1:30),icon:const Icon(Icons.add_circle_outline)),
  ]),
  const SizedBox(height:6),
  TextField(controller:note,maxLines:2,decoration:InputDecoration(labelText:tr('ملاحظة قصيرة','Short note'),border:const OutlineInputBorder())),
  const SizedBox(height:14),
  SegmentedButton<bool>(segments:[ButtonSegment(value:false,label:Text(tr('خاصة','Private')),icon:const Icon(Icons.lock_outline,size:16)),ButtonSegment(value:true,label:Text(tr('عامة','Public')),icon:const Icon(Icons.public,size:16))],selected:{isPublic},onSelectionChanged:(s)=>setState(()=>isPublic=s.first)),
  const SizedBox(height:8),
  Text(isPublic?tr('تظهر لكل اللاعبين في هذه الرياضة.','Shown to everyone in this sport.'):tr('يراها فقط من يملك الرابط.','Only people with the link can see it.'),style:const TextStyle(color:muted,fontSize:11)),
  const SizedBox(height:14),
  FilledButton.icon(onPressed:busy?null:()=>submit(c),icon:const Icon(Icons.check),label:Text(busy?tr('جارٍ الإنشاء...','Creating...'):tr('أنشئ الماتش','Create match date'))),
 ]);
}
class MatchDateDetailView extends StatelessWidget{
 final Map<String,dynamic> md;final List<Map<String,dynamic>> players;final bool joined;final VoidCallback onJoin;final String shareLink;
 final VoidCallback? onCopy;
 const MatchDateDetailView({super.key,required this.md,required this.players,required this.joined,required this.onJoin,required this.shareLink,this.onCopy});
 @override Widget build(BuildContext c){
  final sport=(md['sport'] as Map?)??const {};
  return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
   InfoCard('${pick(sport['name_ar'],sport['name_en'])}\n${fmtWhen(md['starts_at'])}\n${pick(md['venue'],md['venue_en'])}\n${players.length}/${md['players_needed']} ${tr('لاعب','players')}'),
   const SizedBox(height:12),
   if('${md['note']??''}'.isNotEmpty)...[InfoCard('${md['note']}'),const SizedBox(height:12)],
   Text(tr('اللاعبون','Players'),style:const TextStyle(fontWeight:FontWeight.bold)),
   const SizedBox(height:6),
   ...players.map((p)=>Padding(padding:const EdgeInsets.symmetric(vertical:3),child:Row(children:[
    const Icon(Icons.person_outline,size:16,color:muted),const SizedBox(width:8),Text('${p['display_name']??tr('لاعب','Player')}'),
   ]))),
   const SizedBox(height:14),
   FilledButton.icon(onPressed:joined?null:onJoin,icon:Icon(joined?Icons.check:Icons.how_to_reg),label:Text(joined?tr('أنت مشترك','You have joined'):tr('انضم للماتش','Join this match'))),
   const SizedBox(height:14),
   Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Text(tr('رابط المشاركة','Share link'),style:const TextStyle(fontWeight:FontWeight.bold,fontSize:13)),
    const SizedBox(height:6),
    SelectableText(shareLink,style:const TextStyle(color:muted,fontSize:11)),
    const SizedBox(height:8),
    OutlinedButton.icon(onPressed:onCopy,icon:const Icon(Icons.share,size:16),label:Text(tr('انسخ الرابط','Copy link'))),
   ]))),
  ]);
 }
}
class SettingsView extends StatelessWidget{
 final String name;final Country? country;final DateTime? nameChangedAt;final bool bioLock;
 final VoidCallback onEditName,onChangeCountry,onToggleBio,onSignOut,onUpload,onMfa;final String videoMessage;
 const SettingsView({super.key,required this.name,required this.country,required this.nameChangedAt,required this.bioLock,
   required this.onEditName,required this.onChangeCountry,required this.onToggleBio,required this.onSignOut,
   required this.onUpload,required this.onMfa,required this.videoMessage});
 @override Widget build(BuildContext c){
  final next=nextNameChangeAt(nameChangedAt);
  final locked=next!=null&&DateTime.now().isBefore(next);
  final countryLine=country==null?tr('اختر الدولة','Choose country'):'${country!.name(lang.value)} · \u202A${country!.dial}\u202C';
  return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
   Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
     const Icon(Icons.badge_outlined,color:green,size:22),
     const SizedBox(width:12),
     Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text(tr('الاسم','Name'),style:const TextStyle(color:muted,fontSize:13)),
      Text(name,style:const TextStyle(fontWeight:FontWeight.w800,fontSize:17)),
     ])),
     if(!locked)TextButton(onPressed:onEditName,child:Text(tr('تعديل','Edit'),style:const TextStyle(color:green,fontWeight:FontWeight.w700))),
    ]),
    if(locked)Padding(padding:const EdgeInsets.only(top:6,left:34),child:Text(tr('متاح ${fmtDay(next)}','Available ${fmtDay(next)}'),style:const TextStyle(color:muted,fontSize:11))),
    const SizedBox(height:10),
    InkWell(onTap:onChangeCountry,child:Row(children:[
     country==null?const SizedBox.shrink():FlagBadge(country!.iso,size:20),
     const SizedBox(width:10),
     Expanded(child:Text(countryLine,style:const TextStyle(color:muted,fontSize:13))),
     const Icon(Icons.edit_outlined,size:14,color:muted),
     const SizedBox(width:5),
     Text(tr('تغيير','Change'),style:const TextStyle(color:muted,fontSize:13)),
    ])),
   ]))),
   const SizedBox(height:14),
   Card(child:Padding(padding:const EdgeInsets.all(16),child:Row(children:[
    const Icon(Icons.lock_outline,color:green,size:22),
    const SizedBox(width:12),
    Expanded(child:Text(tr('كلمة المرور','Password'),style:const TextStyle(fontWeight:FontWeight.w800,fontSize:16))),
    TextButton(onPressed:()=>Navigator.push(c,MaterialPageRoute(builder:(_)=>const ChangePasswordScreen())),child:Text(tr('تغيير','Change'),style:const TextStyle(color:green,fontWeight:FontWeight.w700))),
   ]))),
   const SizedBox(height:14),
   Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Text(tr('فيديوهات التدريب','Training videos'),style:const TextStyle(fontWeight:FontWeight.bold,fontSize:16)),
    const SizedBox(height:8),
    Text(videoMessage,style:const TextStyle(fontSize:14)),
    const SizedBox(height:12),
    FilledButton.icon(onPressed:onUpload,style:FilledButton.styleFrom(backgroundColor:green,foregroundColor:const Color(0xFF07080B),padding:const EdgeInsets.symmetric(horizontal:20,vertical:14)),icon:const Icon(Icons.upload_file,size:18),label:Text(tr('اختيار فيديو ورفعه','Pick a video and upload'),style:const TextStyle(fontWeight:FontWeight.w700))),
   ]))),
   const SizedBox(height:14),
   Card(child:Padding(padding:const EdgeInsets.all(16),child:Row(children:[
    const Icon(Icons.fingerprint,color:green,size:26),
    const SizedBox(width:14),
    Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
     Text(tr('القفل بالبصمة','Biometric lock'),style:const TextStyle(fontWeight:FontWeight.bold,fontSize:16)),
     const SizedBox(height:4),
     Text(tr('اطلب بصمتك عند فتح التطبيق بدلًا من كتابة كلمة المرور.','Ask for your fingerprint when opening the app instead of typing your password.'),style:const TextStyle(color:muted,fontSize:12)),
    ])),
    const SizedBox(width:10),
    Switch(value:bioLock,onChanged:(v)=>onToggleBio(),activeThumbColor:green,activeTrackColor:green.withValues(alpha:.35)),
   ]))),
   const SizedBox(height:14),
   Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Row(children:[const Icon(Icons.security,color:green,size:22),const SizedBox(width:10),Expanded(child:Text(tr('التحقق بخطوتين (Google Authenticator)','Two-step verification (Google Authenticator)'),style:const TextStyle(fontWeight:FontWeight.bold,fontSize:15)))]),
    const SizedBox(height:14),
    SizedBox(width:double.infinity,child:FilledButton.tonal(onPressed:onMfa,style:FilledButton.styleFrom(padding:const EdgeInsets.symmetric(vertical:14)),child:Text(tr('تفعيل التحقق بخطوتين','Enable two-step verification'),style:const TextStyle(fontWeight:FontWeight.w700)))),
   ]))),
   const SizedBox(height:18),
   SizedBox(width:double.infinity,child:FilledButton.tonal(onPressed:onSignOut,style:FilledButton.styleFrom(padding:const EdgeInsets.symmetric(vertical:16)),child:Text(tr('تسجيل الخروج','Sign out'),style:const TextStyle(fontWeight:FontWeight.w700)))),
  ]);
 }
}


// ---- password recovery ------------------------------------------------------
// Three screens, no emailed link: ask for the address, type the six-digit code
// that arrives, then choose a new password. verifyOtp with type recovery turns
// the code itself into the session, so the flow works on a phone where a link
// would open the wrong browser.
String? passwordProblem(String pw, String confirm) {
  if (pw.length < 10) return 'short';
  if (pw != confirm) return 'mismatch';
  return null;
}
String passwordProblemText(String code) => switch (code) {
  'short' => tr('كلمة المرور قصيرة. استخدم 10 أحرف على الأقل.', 'That password is too short. Use at least 10 characters.'),
  'mismatch' => tr('الكلمتان غير متطابقتين.', 'The two passwords do not match.'),
  _ => tr('تعذر حفظ كلمة المرور. أعد المحاولة.', 'Could not save the password. Try again.'),
};

class ForgotPasswordScreen extends StatefulWidget {
  final String initialEmail;
  const ForgotPasswordScreen({super.key, this.initialEmail = ''});
  @override State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  late final email = TextEditingController(text: widget.initialEmail);
  bool busy = false;
  String? error;
  Future<void> send() async {
    setState(() { busy = true; error = null; });
    if (!looksLikeEmail(email.text)) {
      setState(() { busy = false; error = tr('صيغة البريد الإلكتروني غير صحيحة.', 'That email address is not valid.'); });
      return;
    }
    try {
      await db.auth.resetPasswordForEmail(email.text.trim());
      if (!mounted) return;
      setState(() => busy = false);
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => ResetCodeScreen(email: email.text.trim())));
    } catch (e) {
      logError(e);
      if (mounted) setState(() { busy = false; error = humanError(e); });
    }
  }
  @override Widget build(BuildContext c) => Scaffold(
    appBar: AppBar(title: Text(tr('استعادة كلمة المرور', 'Reset password'))),
    body: SafeArea(child: Center(child: SingleChildScrollView(padding: const EdgeInsets.all(24), child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 430),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Text(tr('اكتب بريدك الإلكتروني وسنرسل رمزًا من ٦ أرقام.', 'Enter your email and we will send a six-digit code.'),
          style: const TextStyle(color: muted, height: 1.5)),
        const SizedBox(height: 18),
        TextField(controller: email, keyboardType: TextInputType.emailAddress, textDirection: TextDirection.ltr,
          decoration: InputDecoration(labelText: tr('البريد الإلكتروني', 'Email'), border: const OutlineInputBorder())),
        if (error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(error!, style: const TextStyle(color: Colors.redAccent, height: 1.4))),
        const SizedBox(height: 16),
        FilledButton(onPressed: busy ? null : send, child: Text(busy ? '...' : tr('إرسال الرمز', 'Send the code'))),
        const SizedBox(height: 6),
        TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('رجوع', 'Back'))),
      ]),
    )))));
}

class ResetCodeScreen extends StatefulWidget {
  final String email;
  const ResetCodeScreen({super.key, required this.email});
  @override State<ResetCodeScreen> createState() => _ResetCodeScreenState();
}

class _ResetCodeScreenState extends State<ResetCodeScreen> {
  final code = TextEditingController();
  bool busy = false;
  String? error, info;
  int resendAt = 0;
  @override void initState() { super.initState(); resendAt = DateTime.now().millisecondsSinceEpoch + 60000; }
  Future<void> verify() async {
    final v = code.text.replaceAll(RegExp(r'[^0-9]'), '');
    setState(() { busy = true; error = null; info = null; });
    if (v.length != 6) {
      setState(() { busy = false; error = tr('الرمز من ٦ أرقام.', 'The code is six digits.'); });
      return;
    }
    try {
      await db.auth.verifyOTP(type: OtpType.recovery, email: widget.email, token: v);
      if (!mounted) return;
      setState(() => busy = false);
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => NewPasswordScreen()));
    } catch (e) {
      logError(e);
      if (mounted) setState(() { busy = false; error = humanError(e); });
    }
  }
  Future<void> resend() async {
    final left = resendAt - DateTime.now().millisecondsSinceEpoch;
    if (left > 0) {
      setState(() => info = tr('انتظر ${(left / 1000).ceil()} ثانية قبل إعادة الإرسال.', 'Wait ${(left / 1000).ceil()} seconds before sending again.'));
      return;
    }
    setState(() { busy = true; error = null; info = null; });
    try {
      await db.auth.resetPasswordForEmail(widget.email);
      resendAt = DateTime.now().millisecondsSinceEpoch + 60000;
      if (mounted) setState(() { busy = false; info = tr('أرسلنا رمزًا جديدًا.', 'We sent a new code.'); });
    } catch (e) {
      logError(e);
      if (mounted) setState(() { busy = false; error = humanError(e); });
    }
  }
  @override Widget build(BuildContext c) => Scaffold(
    appBar: AppBar(title: Text(tr('رمز التحقق', 'Verification code'))),
    body: SafeArea(child: Center(child: SingleChildScrollView(padding: const EdgeInsets.all(24), child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 430),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Text(tr('أرسلنا رمزًا من ٦ أرقام إلى ${widget.email}.', 'We sent a six-digit code to ${widget.email}.'),
          style: const TextStyle(color: muted, height: 1.5)),
        const SizedBox(height: 18),
        TextField(controller: code, keyboardType: TextInputType.number, textAlign: TextAlign.center, maxLength: 6,
          style: const TextStyle(fontSize: 26, letterSpacing: 10, fontWeight: FontWeight.w700),
          decoration: InputDecoration(counterText: '', hintText: '••••••', border: const OutlineInputBorder())),
        if (error != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(error!, style: const TextStyle(color: Colors.redAccent, height: 1.4))),
        if (info != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(info!, style: const TextStyle(color: mint, height: 1.4))),
        const SizedBox(height: 12),
        FilledButton(onPressed: busy ? null : verify, child: Text(busy ? '...' : tr('تأكيد الرمز', 'Confirm the code'))),
        const SizedBox(height: 6),
        TextButton(onPressed: busy ? null : resend, child: Text(tr('إرسال رمز جديد', 'Send a new code'))),
      ]),
    )))));
}

class NewPasswordScreen extends StatefulWidget {
  const NewPasswordScreen({super.key});
  @override State<NewPasswordScreen> createState() => _NewPasswordScreenState();
}

class _NewPasswordScreenState extends State<NewPasswordScreen> {
  final pw = TextEditingController(), confirm = TextEditingController();
  bool busy = false, shown = false;
  String? error;
  Future<void> save() async {
    final problem = passwordProblem(pw.text, confirm.text);
    setState(() { busy = true; error = problem == null ? null : passwordProblemText(problem); });
    if (problem != null) { setState(() => busy = false); return; }
    try {
      await db.auth.updateUser(UserAttributes(password: pw.text));
      if (!mounted) return;
      setState(() => busy = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('تم حفظ كلمة المرور.', 'Your new password is saved.'))));
      Navigator.popUntil(context, (r) => r.isFirst);
    } catch (e) {
      logError(e);
      if (mounted) setState(() { busy = false; error = humanError(e); });
    }
  }
  @override Widget build(BuildContext c) => Scaffold(
    appBar: AppBar(title: Text(tr('كلمة مرور جديدة', 'New password'))),
    body: SafeArea(child: Center(child: SingleChildScrollView(padding: const EdgeInsets.all(24), child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 430),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Text(tr('اختر كلمة مرور جديدة من 10 أحرف على الأقل.', 'Choose a new password of at least 10 characters.'),
          style: const TextStyle(color: muted, height: 1.5)),
        const SizedBox(height: 18),
        TextField(controller: pw, obscureText: !shown, decoration: InputDecoration(
          labelText: tr('كلمة المرور الجديدة', 'New password'), border: const OutlineInputBorder(),
          suffixIcon: IconButton(icon: Icon(shown ? Icons.visibility_off : Icons.visibility), onPressed: () => setState(() => shown = !shown)))),
        const SizedBox(height: 12),
        TextField(controller: confirm, obscureText: !shown, decoration: InputDecoration(
          labelText: tr('تأكيد كلمة المرور', 'Confirm the password'), border: const OutlineInputBorder())),
        if (error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(error!, style: const TextStyle(color: Colors.redAccent, height: 1.4))),
        const SizedBox(height: 16),
        FilledButton(onPressed: busy ? null : save, child: Text(busy ? '...' : tr('حفظ كلمة المرور', 'Save the password'))),
      ]),
    )))));
}


class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});
  @override State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final pw = TextEditingController(), confirm = TextEditingController();
  bool busy = false, shown = false;
  String? error, done;

  Future<void> save() async {
    final email = db.auth.currentUser?.email;
    setState(() { busy = true; error = null; done = null; });
    if (email == null) {
      setState(() { busy = false; error = tr('سجّل الدخول أولاً.', 'Sign in first.'); });
      return;
    }
    final problem = passwordProblem(pw.text, confirm.text);
    if (problem != null) {
      setState(() { busy = false; error = passwordProblemText(problem); });
      return;
    }
    try {
      // Already signed in: the session is the authority, so someone who forgot
      // the old password is not stuck. The emailed code flow is for people who
      // are signed out.
      await db.auth.updateUser(UserAttributes(password: pw.text));
      if (!mounted) return;
      setState(() {
        busy = false;
        done = tr('تم تغيير كلمة المرور.', 'Your password is changed.');
        pw.clear(); confirm.clear();
      });
    } on AuthException catch (e) {
      logError(e);
      final s = '${e.code ?? ''} ${e.message}'.toLowerCase();
      if (!mounted) return;
      setState(() {
        busy = false;
        error = (s.contains('invalid login') || s.contains('invalid_credentials'))
            ? tr('كلمة المرور الحالية غير صحيحة.', 'The current password is not correct.')
            : humanError(e);
      });
    } catch (e) {
      logError(e);
      if (mounted) setState(() { busy = false; error = humanError(e); });
    }
  }

  @override Widget build(BuildContext c) => Scaffold(
    appBar: AppBar(
      leading: IconButton(
        // arrow_back mirrors itself in Arabic, so the control points the way
        // back actually goes in each language.
        icon: const Icon(Icons.arrow_back),
        tooltip: tr('رجوع', 'Back'),
        onPressed: () => Navigator.maybePop(c),
      ),
      title: Text(tr('تغيير كلمة المرور', 'Change password'))),
    body: SafeArea(child: Align(alignment: Alignment.topCenter, child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(24, 20, 24, 24), child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 430),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Text(tr('اختر كلمة مرور جديدة من 10 أحرف على الأقل.', 'Choose a new password of at least 10 characters.'),
          style: const TextStyle(color: muted, height: 1.6)),
        const SizedBox(height: 18),
        TextField(controller: pw, obscureText: !shown, decoration: InputDecoration(
          labelText: tr('كلمة المرور الجديدة', 'New password'), border: const OutlineInputBorder(),
          suffixIcon: IconButton(icon: Icon(shown ? Icons.visibility_off : Icons.visibility), onPressed: () => setState(() => shown = !shown)))),
        const SizedBox(height: 12),
        TextField(controller: confirm, obscureText: !shown, decoration: InputDecoration(
          labelText: tr('تأكيد كلمة المرور الجديدة', 'Confirm the new password'), border: const OutlineInputBorder())),
        if (error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(error!, style: const TextStyle(color: Colors.redAccent, height: 1.5))),
        if (done != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(done!, style: const TextStyle(color: green, height: 1.5))),
        const SizedBox(height: 16),
        FilledButton(onPressed: busy ? null : save, child: Text(busy ? '...' : tr('حفظ كلمة المرور', 'Save the password'))),
      ]),
    )))));
}
