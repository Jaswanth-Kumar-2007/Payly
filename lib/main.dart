import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screens/lock.dart';
import 'screens/login.dart';
import 'screens/shell.dart';
import 'screens/splash.dart';
import 'theme.dart';

final messengerKey = GlobalKey<ScaffoldMessengerState>();
final navKey = GlobalKey<NavigatorState>();
const kAppVersion = '2.0.0';

/// True while a logout is in progress: the signed-in UI is torn down BEFORE the session ends,
/// so no screen ever touches a signed-out account (that caused "something went wrong" on logout).
final loggingOut = ValueNotifier<bool>(false);

Future<void> appLogout() async {
  if (loggingOut.value) return;
  navKey.currentState?.popUntil((r) => r.isFirst);
  loggingOut.value = true;
  await Future<void>.delayed(const Duration(milliseconds: 250));
  try {
    await FirebaseAuth.instance.signOut();
  } catch (_) {}
  // Safety net: if no sign-out event arrives, don't stay on the loader.
  Future<void>.delayed(const Duration(seconds: 3), () => loggingOut.value = false);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Never show red/grey error screens or raw exceptions to users.
  ErrorWidget.builder = (details) => kDebugMode
      ? ErrorWidget(details.exception)
      : const Material(color: Colors.transparent, child: Center(child: Padding(padding: EdgeInsets.all(24), child: Text('Something went wrong here. Please go back and try again.', textAlign: TextAlign.center))));
  PlatformDispatcher.instance.onError = (e, st) => !kDebugMode;
  String? firebaseError;
  try {
    await Firebase.initializeApp();
    // Sessions from the old phone-OTP login have no <phone>@kjk.com email: drop them.
    final u = FirebaseAuth.instance.currentUser;
    if (u != null && !(u.email ?? '').endsWith('@kjk.com')) await FirebaseAuth.instance.signOut();
  } catch (e) {
    firebaseError = e.toString();
  }
  final prefs = await SharedPreferences.getInstance();
  themeMode.value = switch (prefs.getString('theme')) {
    'dark' => ThemeMode.dark,
    'system' => ThemeMode.system,
    _ => ThemeMode.light,
  };
  runApp(PaylyApp(firebaseError: firebaseError));
}

class PaylyApp extends StatelessWidget {
  final String? firebaseError;
  const PaylyApp({super.key, this.firebaseError});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeMode,
      builder: (context, mode, _) => MaterialApp(
        title: 'Payly',
        debugShowCheckedModeBanner: false,
        scaffoldMessengerKey: messengerKey,
        navigatorKey: navKey,
        theme: buildTheme(),
        darkTheme: buildTheme(Brightness.dark),
        themeMode: mode,
        scrollBehavior: const MaterialScrollBehavior().copyWith(physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics())),
        home: firebaseError != null
            ? const Scaffold(body: Center(child: Padding(padding: EdgeInsets.all(24), child: Text('Payly could not start. Please check your connection and reopen the app.', textAlign: TextAlign.center))))
            : SplashScreen(next: LockGate(child: const AuthGate())),
      ),
    );
  }
}

/// Shows Login or the app. A brief signed-out blip (token refresh) never kicks the user to Login:
/// we only show Login after the signed-out state has been stable for a moment.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});
  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  User? _user = FirebaseAuth.instance.currentUser;
  bool _ready = false;
  Timer? _debounce;
  StreamSubscription<User?>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = FirebaseAuth.instance.userChanges().listen((u) {
      _debounce?.cancel();
      if (u == null && loggingOut.value) {
        loggingOut.value = false;
        if (mounted) setState(() { _user = null; _ready = true; });
        return;
      }
      if (u != null) {
        loggingOut.value = false;
        if (mounted) setState(() { _user = u; _ready = true; });
      } else {
        _debounce = Timer(const Duration(milliseconds: 1500), () {
          if (mounted) setState(() { _user = null; _ready = true; });
        });
      }
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: loggingOut,
      builder: (context, out, _) {
        if (out) return const Scaffold(body: PaylyLoader(label: 'Logging out…'));
        if (!_ready && _user == null) return const Scaffold(body: PaylyLoader(label: 'Loading…'));
        return _user == null ? const LoginScreen() : const Shell();
      },
    );
  }
}
