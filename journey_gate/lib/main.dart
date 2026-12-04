import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/app.dart';
import 'screens/home.dart';
import 'screens/profile.dart';
import 'screens/trips.dart';

/// Lets any screen switch the bottom tab (e.g. jump to "My Trips").
final shellTab = ValueNotifier<int>(0);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await app.load();
  app.sync();
  runApp(const JourneyGateApp());
}

class JourneyGateApp extends StatelessWidget {
  const JourneyGateApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) => MaterialApp(
        title: 'بوابة الرحلة',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        locale: Locale(app.isAr ? 'ar' : 'en'),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const Splash(),
      ),
    );
  }
}

class Splash extends StatefulWidget {
  const Splash({super.key});
  @override
  State<Splash> createState() => _SplashState();
}

class _SplashState extends State<Splash> {
  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 1400), () {
      if (!mounted) return;
      Navigator.pushReplacement(
          context,
          PageRouteBuilder(
              pageBuilder: (_, _, _) => const Shell(),
              transitionsBuilder: (_, a, _, child) =>
                  FadeTransition(opacity: a, child: child)));
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(48),
          child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 280),
              child: Image.asset('assets/logo_full.png')),
        ),
      ),
    );
  }
}

class Shell extends StatelessWidget {
  const Shell({super.key});

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: ValueListenableBuilder<int>(
        valueListenable: shellTab,
        builder: (context, tab, _) => Scaffold(
          // Keyed by language so every tab is rebuilt when it changes.
          body: IndexedStack(
              key: ValueKey(app.isAr),
              index: tab,
              children: const [HomeTab(), TripsTab(), ProfileTab()]),
          bottomNavigationBar: Container(
            decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: C.line))),
            child: SafeArea(
              top: false,
              child: SizedBox(
                height: 64,
                child: Row(children: [
                  _item(0, tab, Icons.search_rounded, t('البحث', 'Search')),
                  _item(1, tab, Icons.luggage_rounded, t('رحلاتي', 'My Trips')),
                  _item(2, tab, Icons.person_rounded, t('حسابي', 'Profile')),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _item(int i, int tab, IconData icon, String label) {
    final on = i == tab;
    return Expanded(
      child: InkWell(
        onTap: () => shellTab.value = i,
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
            decoration: BoxDecoration(
                color: on ? C.navy : Colors.transparent,
                borderRadius: BorderRadius.circular(20)),
            child: Icon(icon, size: 22, color: on ? Colors.white : C.muted),
          ),
          const SizedBox(height: 3),
          Text(label,
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: on ? FontWeight.w800 : FontWeight.w500,
                  color: on ? C.navy : C.muted)),
        ]),
      ),
    );
  }
}
