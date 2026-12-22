import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services.dart';
import '../theme.dart';

/// Name collected on the sign-up form, used to create the profile right after sign-up.
class PendingSignup {
  static String? name;
}

InputDecoration _field(BuildContext c, String label, IconData icon, {Widget? suffix}) => InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, size: 22),
      suffixIcon: suffix,
      filled: true,
      fillColor: c.soft,
      contentPadding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: kPrimary, width: 1.6)),
    );

Widget _logo() => Column(children: [
      Container(
        width: 84,
        height: 84,
        decoration: BoxDecoration(gradient: kHeaderGradient, borderRadius: BorderRadius.circular(26), boxShadow: [BoxShadow(color: kPrimary.withValues(alpha: 0.35), blurRadius: 20, offset: const Offset(0, 8))]),
        child: const Center(child: Text('P', style: TextStyle(color: Colors.white, fontSize: 52, fontWeight: FontWeight.w900))),
      ),
      const SizedBox(height: 14),
      const Text('Payly', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: 0.5)),
    ]);

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _phone = TextEditingController();
  final _pass = TextEditingController();
  bool _busy = false;
  bool _hide = true;

  void _msg(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _login() async {
    final phone = _phone.text.trim();
    if (!RegExp(r'^\d{10}$').hasMatch(phone)) return _msg('Enter your 10-digit mobile number');
    if (_pass.text.length < 6) return _msg('Password must be at least 6 characters');
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      await FirebaseAuth.instance.signInWithEmailAndPassword(email: '$phone@kjk.com', password: _pass.text);
      await Db.claimSession(); // this device becomes the only active one
    } on FirebaseAuthException catch (e) {
      _msg(switch (e.code) {
        'invalid-credential' || 'wrong-password' || 'user-not-found' || 'invalid-email' => 'Incorrect mobile number or password.',
        'too-many-requests' => 'Too many attempts. Please try again later.',
        'network-request-failed' => 'Please check your internet connection.',
        _ => 'Could not log in. Please try again.',
      });
    } catch (e) {
      _msg(friendlyError(e));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Center(child: _logo()),
                  const SizedBox(height: 36),
                  TextField(controller: _phone, keyboardType: TextInputType.phone, maxLength: 10, decoration: _field(context, 'Mobile number', Icons.phone_android).copyWith(counterText: '', prefixText: '+91  ')),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _pass,
                    obscureText: _hide,
                    onSubmitted: (_) => _login(),
                    decoration: _field(context, 'Password', Icons.lock_outline, suffix: IconButton(icon: Icon(_hide ? Icons.visibility_off_outlined : Icons.visibility_outlined), onPressed: () => setState(() => _hide = !_hide))),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => showDialog(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('Forgot password?'),
                          content: const Text('Contact the Payly admin with your registered mobile number to reset your password.'),
                          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
                        ),
                      ),
                      child: const Text('Forgot password?', style: TextStyle(fontWeight: FontWeight.w600)),
                    ),
                  ),
                  const SizedBox(height: 4),
                  FilledButton(
                    onPressed: _busy ? null : _login,
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                    child: _busy ? const SizedBox(height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white)) : const Text('Log in', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                  ),
                  const SizedBox(height: 22),
                  Row(children: [Expanded(child: Divider(color: context.line)), Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: Text('OR', style: TextStyle(color: context.muted, fontWeight: FontWeight.w600))), Expanded(child: Divider(color: context.line))]),
                ]),
              ),
            ),
          ),
          Container(
            decoration: BoxDecoration(border: Border(top: BorderSide(color: context.line))),
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: TextButton(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SignupScreen())),
              child: const Text.rich(TextSpan(text: "Don't have an account?  ", style: TextStyle(color: Colors.grey, fontSize: 15), children: [TextSpan(text: 'Sign up', style: TextStyle(color: kPrimary, fontWeight: FontWeight.w800))])),
            ),
          ),
        ]),
      ),
    );
  }
}

class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});
  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _pass = TextEditingController();
  final _pass2 = TextEditingController();
  bool _busy = false;
  bool _hide = true;

  void _msg(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _signup() async {
    final phone = _phone.text.trim();
    if (_name.text.trim().length < 2) return _msg('Enter your full name');
    if (!RegExp(r'^\d{10}$').hasMatch(phone)) return _msg('Enter a 10-digit mobile number');
    if (_pass.text.length < 6) return _msg('Password must be at least 6 characters');
    if (_pass.text != _pass2.text) return _msg('Passwords do not match');
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      PendingSignup.name = _name.text.trim();
      await FirebaseAuth.instance.createUserWithEmailAndPassword(email: '$phone@kjk.com', password: _pass.text);
      await Db.claimSession();
      if (mounted) Navigator.popUntil(context, (r) => r.isFirst);
    } on FirebaseAuthException catch (e) {
      PendingSignup.name = null;
      _msg(switch (e.code) {
        'email-already-in-use' => 'This mobile number is already registered. Please log in.',
        'weak-password' => 'Please choose a stronger password.',
        'network-request-failed' => 'Please check your internet connection.',
        'operation-not-allowed' => 'Sign-up is not available right now.',
        _ => 'Could not create your account. Please try again.',
      });
    } catch (e) {
      PendingSignup.name = null;
      _msg(friendlyError(e));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(backgroundColor: Colors.transparent, foregroundColor: Theme.of(context).colorScheme.onSurface, elevation: 0),
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Text('Create your account', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Text('Your UPI ID will be your mobile number @kjk', style: TextStyle(color: context.muted)),
                const SizedBox(height: 26),
                TextField(controller: _name, textCapitalization: TextCapitalization.words, decoration: _field(context, 'Full name', Icons.person_outline)),
                const SizedBox(height: 12),
                TextField(controller: _phone, keyboardType: TextInputType.phone, maxLength: 10, decoration: _field(context, 'Mobile number', Icons.phone_android).copyWith(counterText: '', prefixText: '+91  ')),
                const SizedBox(height: 12),
                TextField(controller: _pass, obscureText: _hide, decoration: _field(context, 'Password', Icons.lock_outline, suffix: IconButton(icon: Icon(_hide ? Icons.visibility_off_outlined : Icons.visibility_outlined), onPressed: () => setState(() => _hide = !_hide)))),
                const SizedBox(height: 12),
                TextField(controller: _pass2, obscureText: _hide, decoration: _field(context, 'Confirm password', Icons.lock_outline)),
                const SizedBox(height: 22),
                FilledButton(
                  onPressed: _busy ? null : _signup,
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                  child: _busy ? const SizedBox(height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white)) : const Text('Create account', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                ),
                const SizedBox(height: 12),
                Text('By signing up you agree to the Payly terms of use.', textAlign: TextAlign.center, style: TextStyle(color: context.muted, fontSize: 12)),
              ]),
            ),
          ),
          Container(
            decoration: BoxDecoration(border: Border(top: BorderSide(color: context.line))),
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: TextButton(onPressed: () => Navigator.pop(context), child: const Text.rich(TextSpan(text: 'Already have an account?  ', style: TextStyle(color: Colors.grey, fontSize: 15), children: [TextSpan(text: 'Log in', style: TextStyle(color: kPrimary, fontWeight: FontWeight.w800))]))),
          ),
        ]),
      ),
    );
  }
}
