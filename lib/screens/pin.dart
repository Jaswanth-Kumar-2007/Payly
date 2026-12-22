// ignore_for_file: use_build_context_synchronously
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services.dart';
import '../theme.dart';

class Session {
  static String name = '';
  static bool frozen = false; // set by an admin; blocks payments
  static int avatar = 0; // 0 = initial letter, 1.. = preset icon avatars
}

/// Numeric keypad used for the UPI PIN (and reused by the amount screen).
class NumPad extends StatelessWidget {
  final void Function(String digit) onDigit;
  final VoidCallback onBackspace;
  final bool showDot;
  const NumPad({super.key, required this.onDigit, required this.onBackspace, this.showDot = false});

  @override
  Widget build(BuildContext context) {
    Widget key(String label, VoidCallback onTap, {IconData? icon}) => Expanded(
          child: InkResponse(
            onTap: () {
              HapticFeedback.selectionClick();
              onTap();
            },
            radius: 36,
            child: SizedBox(
              height: 62,
              child: Center(child: icon != null ? Icon(icon, size: 26) : Text(label, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w500))),
            ),
          ),
        );
    Widget row(List<String> d) => Row(children: [for (final x in d) key(x, () => onDigit(x))]);
    return Column(mainAxisSize: MainAxisSize.min, children: [
      row(['1', '2', '3']),
      row(['4', '5', '6']),
      row(['7', '8', '9']),
      Row(children: [
        showDot ? key('.', () => onDigit('.')) : const Expanded(child: SizedBox(height: 62)),
        key('0', () => onDigit('0')),
        key('', onBackspace, icon: Icons.backspace_outlined),
      ]),
    ]);
  }
}

/// Bottom sheet that collects a 4-digit PIN with dots + keypad. Returns the PIN or null.
Future<String?> showPinSheet(BuildContext context, String title, {String? subtitle, String? error, bool dismissible = true}) {
  return showModalBottomSheet<String>(
    context: context,
    isDismissible: dismissible,
    enableDrag: dismissible,
    isScrollControlled: true,
    backgroundColor: context.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
    builder: (ctx) => _PinSheet(title: title, subtitle: subtitle, error: error),
  );
}

class _PinSheet extends StatefulWidget {
  final String title;
  final String? subtitle, error;
  const _PinSheet({required this.title, this.subtitle, this.error});
  @override
  State<_PinSheet> createState() => _PinSheetState();
}

class _PinSheetState extends State<_PinSheet> {
  String _pin = '';

  void _digit(String d) {
    if (_pin.length >= 4) return;
    setState(() => _pin += d);
    if (_pin.length == 4) {
      Future.delayed(const Duration(milliseconds: 160), () {
        if (mounted) Navigator.pop(context, _pin);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 12),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 40, height: 4, decoration: BoxDecoration(color: context.line, borderRadius: BorderRadius.circular(4))),
          const SizedBox(height: 18),
          const Icon(Icons.lock, color: kPrimary, size: 30),
          const SizedBox(height: 8),
          Text(widget.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          if (widget.subtitle != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(widget.subtitle!, style: TextStyle(color: context.muted))),
          const SizedBox(height: 20),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < 4; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                margin: const EdgeInsets.symmetric(horizontal: 9),
                width: 16,
                height: 16,
                decoration: BoxDecoration(shape: BoxShape.circle, color: i < _pin.length ? kPrimary : Colors.transparent, border: Border.all(color: i < _pin.length ? kPrimary : Colors.grey, width: 2)),
              ),
          ]),
          SizedBox(height: 22, child: widget.error == null ? null : Center(child: Text(widget.error!, style: const TextStyle(color: Colors.red, fontSize: 12.5)))),
          const SizedBox(height: 6),
          NumPad(onDigit: _digit, onBackspace: () => setState(() => _pin = _pin.isEmpty ? '' : _pin.substring(0, _pin.length - 1))),
        ]),
      ),
    );
  }
}

/// First-time PIN creation (used during onboarding and when a PIN is missing).
Future<bool> createPin(BuildContext context, {bool dismissible = true}) async {
  while (true) {
    final p1 = await showPinSheet(context, 'Create your UPI PIN', subtitle: 'You will use this 4-digit PIN to approve payments', dismissible: dismissible);
    if (p1 == null) {
      if (dismissible || !context.mounted) return false;
      continue;
    }
    if (!context.mounted) return false;
    final p2 = await showPinSheet(context, 'Confirm UPI PIN', dismissible: false);
    if (p2 == null || !context.mounted) continue;
    if (p1 != p2) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('PINs did not match, try again')));
      continue;
    }
    await Db.setPin(p1);
    return true;
  }
}

/// Asks for the UPI PIN (creating it if the account has none). True when authorised.
Future<bool> authorizeWithPin(BuildContext context, {String title = 'Enter UPI PIN', String? subtitle}) async {
  if (!await Db.hasPin()) {
    if (!context.mounted) return false;
    return createPin(context);
  }
  String? error;
  for (var i = 0; i < 3; i++) {
    if (!context.mounted) return false;
    final pin = await showPinSheet(context, title, subtitle: subtitle, error: error);
    if (pin == null) return false;
    if (await Db.verifyPin(pin)) return true;
    HapticFeedback.heavyImpact();
    error = 'Wrong PIN (${2 - i} ${2 - i == 1 ? 'try' : 'tries'} left)';
  }
  return false;
}

Future<bool> changePin(BuildContext context) async {
  if (await Db.hasPin()) {
    if (!context.mounted || !await authorizeWithPin(context, title: 'Enter current UPI PIN')) return false;
  }
  if (!context.mounted) return false;
  return createPin(context);
}

/// PIN-protected balance check shown as a themed card (works in light and dark mode).
Future<void> showBalance(BuildContext context) async {
  if (!await authorizeWithPin(context, title: 'Enter UPI PIN', subtitle: 'to check balance') || !context.mounted) return;
  int? b;
  try {
    b = await Db.balance();
  } catch (e) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
    return;
  }
  if (!context.mounted) return;
  showDialog(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28),
      child: Container(
        padding: const EdgeInsets.fromLTRB(24, 26, 24, 18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          gradient: const LinearGradient(colors: [Color(0xFF7B3FE4), Color(0xFF3A1D86)], begin: Alignment.topLeft, end: Alignment.bottomRight),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Glyph3D(Icons.account_balance_wallet_rounded, Colors.white, size: 40, depth: Color(0xFF2E1070)),
          const SizedBox(height: 14),
          const Text('Account balance', style: TextStyle(color: Colors.white70, fontSize: 14)),
          const SizedBox(height: 4),
          Text(rupees(b ?? 0), style: const TextStyle(color: Colors.white, fontSize: 36, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          const Text(kBankName, style: TextStyle(color: Colors.white60, fontSize: 12.5)),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: kPrimary),
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close', style: TextStyle(fontWeight: FontWeight.w800)),
            ),
          ),
        ]),
      ),
    ),
  );
}
