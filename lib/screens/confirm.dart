import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services.dart';
import '../theme.dart';
import 'pin.dart';

/// "Review → Confirm" step shown before every payment. Returns true when the user swipes to pay.
Future<bool> confirmPayment(
  BuildContext context, {
  required int paise,
  required String toName,
  required String toVpa,
  required String note,
  required bool wallet,
  int? balance,
}) async {
  if (Session.frozen) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Your account is on hold. Please contact support to make payments.')));
    return false;
  }
  final ok = await Navigator.push<bool>(
    context,
    MaterialPageRoute(builder: (_) => ConfirmPayScreen(paise: paise, toName: toName, toVpa: toVpa, note: note, wallet: wallet, balance: balance)),
  );
  return ok ?? false;
}

class ConfirmPayScreen extends StatelessWidget {
  final int paise;
  final String toName, toVpa, note;
  final bool wallet;
  final int? balance;
  const ConfirmPayScreen({super.key, required this.paise, required this.toName, required this.toVpa, required this.note, required this.wallet, this.balance});

  Widget _person(BuildContext context, String label, String name, String vpa, {String? trailing}) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: context.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: context.line)),
        child: Row(children: [
          CircleAvatar(radius: 24, backgroundColor: kPrimary.withValues(alpha: 0.14), child: Text(name.isEmpty ? '?' : name[0].toUpperCase(), style: const TextStyle(color: kPrimary, fontWeight: FontWeight.w800, fontSize: 20))),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: TextStyle(fontSize: 11.5, color: context.muted, fontWeight: FontWeight.w600)),
              Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              Text(vpa, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: context.muted)),
            ]),
          ),
          if (trailing != null) Text(trailing, style: TextStyle(fontSize: 12.5, color: context.muted)),
        ]),
      );

  Widget _row(BuildContext context, String k, String v, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(children: [
          Text(k, style: TextStyle(color: context.muted, fontSize: 14.5)),
          const Spacer(),
          Text(v, style: TextStyle(fontSize: bold ? 16 : 14.5, fontWeight: bold ? FontWeight.w800 : FontWeight.w600, color: bold ? kPrimary : null)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Confirm transaction')),
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 16), children: [
              FadeSlide(
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    gradient: const LinearGradient(colors: [Color(0xFF7B3FE4), Color(0xFF4A1FA8)], begin: Alignment.topLeft, end: Alignment.bottomRight),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('YOU ARE SENDING', style: TextStyle(color: Colors.white70, fontSize: 12, letterSpacing: 1.2, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    Text(rupees(paise).replaceAll('.00', ''), style: const TextStyle(color: Colors.white, fontSize: 42, fontWeight: FontWeight.w800)),
                    if (note.isNotEmpty) Text(note, style: const TextStyle(color: Colors.white70)),
                  ]),
                ),
              ),
              const SizedBox(height: 14),
              FadeSlide(index: 1, child: _person(context, 'FROM', Session.name.isEmpty ? 'You' : Session.name, Db.myVpa, trailing: wallet && balance != null ? 'Balance ${rupees(balance!)}' : null)),
              const SizedBox(height: 10),
              FadeSlide(index: 2, child: _person(context, 'TO', toName, toVpa)),
              const SizedBox(height: 14),
              FadeSlide(
                index: 3,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                  decoration: BoxDecoration(color: context.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: context.line)),
                  child: Column(children: [
                    _row(context, 'Amount', rupees(paise)),
                    _row(context, 'Paying with', wallet ? 'Payly wallet' : 'Your UPI app'),
                    _row(context, 'Fee', '₹0.00'),
                    Divider(color: context.line),
                    _row(context, 'Total', rupees(paise), bold: true),
                  ]),
                ),
              ),
              if (!wallet)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text('You will finish this payment in your UPI app. Come back to Payly afterwards to confirm the result.', style: TextStyle(color: context.muted, fontSize: 12.5)),
                ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
            child: SwipeToPay(label: 'Swipe to pay ${rupees(paise).replaceAll('.00', '')}', onConfirmed: () => Navigator.pop(context, true)),
          ),
        ]),
      ),
    );
  }
}

/// Drag the thumb across the track to confirm. Springs back if released early.
class SwipeToPay extends StatefulWidget {
  final String label;
  final VoidCallback onConfirmed;
  const SwipeToPay({super.key, required this.label, required this.onConfirmed});
  @override
  State<SwipeToPay> createState() => _SwipeToPayState();
}

class _SwipeToPayState extends State<SwipeToPay> with SingleTickerProviderStateMixin {
  static const _h = 62.0;
  double _x = 0;
  bool _done = false;
  late final AnimationController _back = AnimationController(vsync: this, duration: const Duration(milliseconds: 220));
  Animation<double>? _backAnim;

  @override
  void dispose() {
    _back.dispose();
    super.dispose();
  }

  void _release(double max) {
    if (_done) return;
    if (_x >= max * 0.85) {
      setState(() {
        _x = max;
        _done = true;
      });
      HapticFeedback.mediumImpact();
      widget.onConfirmed();
      return;
    }
    final from = _x;
    _backAnim = Tween(begin: from, end: 0.0).animate(CurvedAnimation(parent: _back, curve: Curves.easeOutCubic))
      ..addListener(() => setState(() => _x = _backAnim!.value));
    _back
      ..reset()
      ..forward();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final max = c.maxWidth - _h;
      final p = max <= 0 ? 0.0 : (_x / max).clamp(0.0, 1.0);
      return Container(
        height: _h,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(_h), color: Color.lerp(kPrimary, const Color(0xFF1B7F3B), p)),
        child: Stack(alignment: Alignment.centerLeft, children: [
          Center(
            child: Opacity(
              opacity: (1 - p * 1.6).clamp(0.0, 1.0),
              child: Padding(padding: const EdgeInsets.only(left: 40), child: Text(widget.label, style: const TextStyle(color: Colors.white, fontSize: 16.5, fontWeight: FontWeight.w700))),
            ),
          ),
          Positioned(
            left: _x + 5,
            child: GestureDetector(
              onHorizontalDragStart: (_) => _back.stop(),
              onHorizontalDragUpdate: (d) {
                if (_done) return;
                setState(() => _x = (_x + d.delta.dx).clamp(0.0, max));
                if ((_x / max) > 0.98) HapticFeedback.selectionClick();
              },
              onHorizontalDragEnd: (_) => _release(max),
              child: Container(
                width: _h - 10,
                height: _h - 10,
                decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                child: Icon(_done ? Icons.check_rounded : Icons.arrow_forward_rounded, color: kPrimary, size: 28),
              ),
            ),
          ),
        ]),
      );
    });
  }
}
