import '../theme.dart';
import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Requires fingerprint/face or the phone's screen-lock PIN/pattern on launch
/// and when returning after a minute in the background.
class LockGate extends StatefulWidget {
  final Widget child;
  const LockGate({super.key, required this.child});
  @override
  State<LockGate> createState() => _LockGateState();
}

class _LockGateState extends State<LockGate> with WidgetsBindingObserver {
  final _auth = LocalAuthentication();
  bool _unlocked = false;
  bool _busy = false;
  DateTime? _pausedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _unlock();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused) _pausedAt = DateTime.now();
    if (s == AppLifecycleState.resumed && _pausedAt != null && !_busy) {
      if (DateTime.now().difference(_pausedAt!) > const Duration(minutes: 1)) {
        setState(() => _unlocked = false);
        _unlock();
      }
      _pausedAt = null;
    }
  }

  Future<void> _unlock() async {
    if (_busy) return;
    _busy = true;
    final prefs = await SharedPreferences.getInstance();
    if (!(prefs.getBool('app_lock') ?? false)) {
      _busy = false;
      if (mounted) setState(() => _unlocked = true);
      return;
    }
    bool ok;
    try {
      if (!await _auth.isDeviceSupported()) {
        ok = true; // phone has no lock screen set up
      } else {
        ok = await _auth.authenticate(
          localizedReason: 'Unlock Payly',
          biometricOnly: false, // allows fingerprint/face OR device PIN/pattern
          persistAcrossBackgrounding: true,
        );
      }
    } catch (_) {
      ok = false;
    }
    _busy = false;
    if (mounted) setState(() => _unlocked = ok);
  }

  @override
  Widget build(BuildContext context) {
    if (_unlocked) return widget.child;
    return Scaffold(
      body: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.lock_outline, size: 64, color: kPrimary),
          const SizedBox(height: 16),
          const Text('Payly is locked', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 16),
          FilledButton.icon(onPressed: _unlock, icon: const Icon(Icons.fingerprint), label: const Text('Unlock')),
        ]),
      ),
    );
  }
}
