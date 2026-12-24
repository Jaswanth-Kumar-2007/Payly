import 'dart:async';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services.dart';
import '../theme.dart';
import '../upi.dart';
import '../upi_launcher.dart';
import '../widgets.dart';
import 'confirm.dart';
import 'upi_picker.dart';
import 'history.dart';
import 'tx_detail.dart';
import 'pin.dart';
import 'splitter.dart';

/// Type a UPI ID or a 10-digit mobile number, then continue to [PayScreen].
class PayToVpaScreen extends StatefulWidget {
  final bool byMobile;
  final bool request; // true = request money instead of paying
  const PayToVpaScreen({super.key, this.byMobile = false, this.request = false});
  @override
  State<PayToVpaScreen> createState() => _PayToVpaScreenState();
}

class _PayToVpaScreenState extends State<PayToVpaScreen> {
  final _vpa = TextEditingController();
  final _key = GlobalKey<FormState>();
  Timer? _debounce;
  String? _foundName; // verified Payly account holder name
  bool _looking = false, _notFound = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _vpa.dispose();
    super.dispose();
  }

  String get _fullVpa {
    final v = _vpa.text.trim().toLowerCase();
    return widget.byMobile ? '$v@$kHandle' : v;
  }

  /// Looks up the account holder's name as soon as a full Payly UPI ID / number is typed.
  void _onChanged(String _) {
    _debounce?.cancel();
    setState(() {
      _foundName = null;
      _notFound = false;
      _looking = false;
    });
    final v = _fullVpa;
    final ok = widget.byMobile ? RegExp(r'^\d{10}$').hasMatch(_vpa.text.trim()) : UpiPayee.isValidVpa(v);
    if (!ok) return;
    setState(() => _looking = true);
    _debounce = Timer(const Duration(milliseconds: 400), () async {
      String? name;
      var missing = false;
      try {
        if (v.endsWith('@$kHandle')) {
          final u = await Db.findByVpa(v);
          if (u == null) {
            missing = true;
          } else {
            name = (u['name'] ?? '').toString();
          }
        } else {
          name = await VpaNames.get(v); // other apps: only names seen before in a scanned QR
        }
      } catch (_) {}
      if (!mounted || v != _fullVpa) return;
      setState(() {
        _looking = false;
        _foundName = (name == null || name.isEmpty) ? null : name;
        _notFound = missing;
      });
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.request ? 'Request money' : (widget.byMobile ? 'Pay to mobile number' : 'Pay to UPI ID'))),
        body: Form(
          key: _key,
          child: ListView(padding: const EdgeInsets.all(16), children: [
            TextFormField(
              controller: _vpa,
              onChanged: _onChanged,
              keyboardType: widget.byMobile ? TextInputType.phone : TextInputType.emailAddress,
              maxLength: widget.byMobile ? 10 : null,
              decoration: InputDecoration(
                labelText: widget.byMobile ? 'Mobile number' : 'UPI ID',
                prefixText: widget.byMobile ? '+91 ' : null,
                hintText: widget.byMobile ? null : 'name@bank',
                prefixIcon: Icon(widget.byMobile ? Icons.phone_android : Icons.alternate_email),
              ),
              validator: (v) {
                v = (v ?? '').trim();
                if (widget.byMobile) return RegExp(r'^\d{10}$').hasMatch(v) ? null : 'Enter 10 digits';
                return UpiPayee.isValidVpa(v) ? null : 'Invalid UPI ID';
              },
            ),
            if (_looking)
              const Padding(padding: EdgeInsets.only(bottom: 8), child: Row(children: [SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)), SizedBox(width: 10), Text('Checking account…')]))
            else if (_foundName != null)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: Colors.green.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
                child: Row(children: [
                  const Icon(Icons.verified, color: Colors.green),
                  const SizedBox(width: 10),
                  Expanded(child: Text(_foundName!, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
                ]),
              )
            else if (_fullVpa.isNotEmpty && !_fullVpa.endsWith('@$kHandle') && UpiPayee.isValidVpa(_fullVpa))
              Padding(padding: const EdgeInsets.only(bottom: 8), child: Text("Name appears for IDs you've scanned before. Other apps verify the name when you pay.", style: TextStyle(color: context.muted, fontSize: 12.5)))
            else if (_notFound)
              const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('No Payly user found for this ID', style: TextStyle(color: Colors.red))),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () {
                if (!_key.currentState!.validate()) return;
                final v = _fullVpa;
                Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => PayScreen(payee: UpiPayee(vpa: v, name: _foundName ?? v), request: widget.request)));
              },
              child: const Text('Continue'),
            ),
          ]),
        ),
      );
}

/// GPay-style amount entry with a keypad. Payly users (@kjk) are paid from the wallet;
/// any other UPI ID is paid through the user's own UPI app.
class PayScreen extends StatefulWidget {
  final UpiPayee payee;
  final bool request;
  final String? requestId; // when paying an incoming request
  const PayScreen({super.key, required this.payee, this.request = false, this.requestId});
  @override
  State<PayScreen> createState() => _PayScreenState();
}

class _PayScreenState extends State<PayScreen> {
  late String _amt = widget.payee.amount == null ? '' : _trim(widget.payee.amount!);
  String _note = '';
  bool _busy = false;
  bool _loading = true;
  Map<String, dynamic>? _target;
  String? _error;
  int _balance = 0;

  static String _trim(double d) => d == d.roundToDouble() ? d.toInt().toString() : d.toStringAsFixed(2);

  bool get _isPayly => widget.payee.vpa.toLowerCase().endsWith('@$kHandle');

  @override
  void initState() {
    super.initState();
    _note = widget.payee.note ?? '';
    _resolve();
  }

  Future<void> _resolve() async {
    if (_isPayly) {
      _target = await Db.findByVpa(widget.payee.vpa);
      _balance = await Db.balance();
      if (_target == null) _error = 'No Payly user found for ${widget.payee.vpa}';
      if (_target?['uid'] == Db.uid) _error = "You can't pay yourself";
    } else if (widget.request) {
      _error = 'Money requests work only between Payly users (@$kHandle)';
    }
    if (mounted) setState(() => _loading = false);
  }

  void _toast(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  void _digit(String d) {
    if (d == '.') {
      if (_amt.contains('.')) return;
      setState(() => _amt = _amt.isEmpty ? '0.' : '$_amt.');
      return;
    }
    if (_amt.contains('.') && _amt.split('.')[1].length >= 2) return;
    if (_amt.replaceAll('.', '').length >= 8) return;
    if (_amt == '0') _amt = '';
    setState(() => _amt += d);
  }

  int get _paise => (((double.tryParse(_amt) ?? 0) * 100)).round();

  Future<void> _editNote() async {
    final c = TextEditingController(text: _note);
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add a note'),
        content: TextField(controller: c, autofocus: true, maxLength: 60, decoration: const InputDecoration(hintText: 'What is this for?')),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Done'))],
      ),
    );
    if (v != null) setState(() => _note = v);
  }

  Future<void> _go() async {
    if (_paise <= 0) return _toast('Enter an amount');
    if (!widget.request) {
      if (_isPayly && _paise > _balance) return _toast('Insufficient balance (${rupees(_balance)})');
      final go = await confirmPayment(context,
          paise: _paise, toName: _target?['name'] ?? widget.payee.name, toVpa: widget.payee.vpa, note: _note, wallet: _isPayly, balance: _isPayly ? _balance : null);
      if (!go || !mounted) return;
    }
    setState(() => _busy = true);
    try {
      if (widget.request) {
        await _sendRequest();
      } else if (_isPayly) {
        await _payWallet();
      } else {
        await _payExternal();
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendRequest() async {
    await Db.createRequest(toUid: _target!['uid'], toName: _target!['name'], toVpa: _target!['upiId'], paise: _paise, note: _note, myName: Session.name);
    if (!mounted) return;
    _toast('Request for ${rupees(_paise)} sent to ${_target!['name']}');
    Navigator.pop(context);
  }

  Future<void> _payWallet() async {
    if (_paise > _balance) return _toast('Insufficient balance (${rupees(_balance)})');
    if (!await authorizeWithPin(context, title: 'Pay ${rupees(_paise)}', subtitle: 'to ${_target!['name']}') || !mounted) return;
    try {
      final tid = await Db.transfer(
        toUid: _target!['uid'],
        toName: _target!['name'],
        toVpa: _target!['upiId'],
        paise: _paise,
        note: _note,
        myName: Session.name,
      );
      if (widget.requestId != null) await Db.setRequestStatus(widget.requestId!, 'paid');
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => ReceiptScreen(success: true, paise: _paise, title: _target!['name'], subtitle: _target!['upiId'], txnId: Db.txnId(tid), note: _note, bank: kBankName)),
      );
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _payExternal() async {
    final chosen = await pickUpiApp(context, amountText: rupees(_paise), toName: widget.payee.name, canSkipAmount: !widget.payee.isMerchant);
    if (!mounted) return;
    if (chosen.noApps) return _toast('No UPI app found on this device');
    if (chosen.app == null) return; // user closed the picker: nothing was sent
    final ref = 'PLY${DateTime.now().millisecondsSinceEpoch}';
    // Merchant QR codes keep their own reference and signed parameters; person-to-person gets no reference at all.
    final p = widget.payee;
    final uri = buildUpiUri(vpa: p.vpa, name: p.name, amount: _paise / 100, note: _note, txnRef: p.extra['tr'] ?? (p.isMerchant ? ref : null), extra: p.extra);
    // Saved first (locally, even offline), so the payment is never lost if the app is closed or the UPI app gives no result.
    Db.addExternal(vpa: widget.payee.vpa, name: widget.payee.name, paise: _paise, note: _note, status: 'pending', ref: ref);
    var triedPlain = false;
    late UpiResult res;
    if (chosen.withoutAmount) {
      // The user asked for this up front: open the app with only the person filled in, and copy the amount to paste.
      triedPlain = true;
      await Clipboard.setData(ClipboardData(text: (_paise / 100).toStringAsFixed(_paise % 100 == 0 ? 0 : 2)));
      _toast('Amount ${rupees(_paise)} copied. Paste it in ${chosen.app!.label}.');
      res = await UpiLauncher.pay(buildUpiUri(vpa: p.vpa, name: p.name), package: chosen.app!.package);
    } else {
      res = await UpiLauncher.pay(uri, package: chosen.app!.package);
    }
    if (!mounted) return;
    if (res.outcome == UpiOutcome.noApp) {
      Db.deleteExternal(ref);
      return _toast('Could not open ${chosen.app!.label}');
    }
    var status = 'pending';
    var utr = res.txnId;
    while (true) {
      if (res.outcome == UpiOutcome.success) {
        status = 'success';
        break;
      }
      if (res.outcome == UpiOutcome.pending) break;
      // Failed, or the app reported nothing. Some apps (PhonePe especially) refuse a payment that another app starts with the
      // amount filled in ("declined for security reasons"). The fallback opens the app with only the payee and copies the amount.
      final failed = res.outcome == UpiOutcome.failure;
      final canPlain = !triedPlain && !p.isMerchant;
      final c = TextEditingController();
      final pick = await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: Text(failed ? 'The payment did not go through' : 'Did the payment go through?'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(failed
                  ? '${chosen.app!.label} declined ${rupees(_paise)} to ${p.name}.${canPlain ? ' Some apps block payments started from another app. You can open ${chosen.app!.label} with only the person filled in and type the amount there; Payly copies ${rupees(_paise)} for you.' : ''}'
                  : '${rupees(_paise)} to ${p.name}. ${chosen.app!.label} did not tell Payly the result, so please check its history or your SMS.${canPlain ? ' If it showed "declined for security reasons", use the button below.' : ''}'),
              const SizedBox(height: 12),
              TextField(controller: c, decoration: const InputDecoration(labelText: 'UPI reference / UTR (optional)', isDense: true)),
            ]),
          ),
          actions: [
            if (canPlain) TextButton(onPressed: () => Navigator.pop(ctx, 'plain'), child: const Text('Try without amount')),
            TextButton(onPressed: () => Navigator.pop(ctx, 'pending'), child: const Text('Not sure yet')),
            TextButton(onPressed: () => Navigator.pop(ctx, 'failed'), child: const Text('It failed')),
            FilledButton(onPressed: () => Navigator.pop(ctx, 'success'), child: const Text('Paid')),
          ],
        ),
      );
      if (!mounted) return;
      if (pick == 'plain') {
        triedPlain = true;
        await Clipboard.setData(ClipboardData(text: (_paise / 100).toStringAsFixed(_paise % 100 == 0 ? 0 : 2)));
        _toast('Amount ${rupees(_paise)} copied. Paste it in ${chosen.app!.label}.');
        res = await UpiLauncher.pay(buildUpiUri(vpa: p.vpa, name: p.name), package: chosen.app!.package);
        if (!mounted) return;
        if (res.outcome == UpiOutcome.noApp) return _toast('Could not open ${chosen.app!.label}');
        utr = res.txnId ?? utr;
        continue;
      }
      status = pick ?? 'pending';
      if (c.text.trim().isNotEmpty) utr = c.text.trim();
      break;
    }
    Db.setExternalStatus(ref, status, utr: utr);
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => ReceiptScreen(success: status == 'success', pending: status == 'pending', extRef: ref, paise: _paise, title: widget.payee.name, subtitle: widget.payee.vpa, txnId: utr == null || utr.isEmpty ? ref : utr, note: _note, bank: 'UPI app')),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return Scaffold(appBar: AppBar(), body: const PaylyLoader());
    final name = _target?['name'] ?? widget.payee.name;
    final verb = widget.request ? 'Request' : 'Pay';
    return Scaffold(
      appBar: AppBar(title: Text(widget.request ? 'Request money' : 'Paying')),
      body: SafeArea(
        child: Column(children: [
          const SizedBox(height: 18),
          Hero(
            tag: 'avatar-${widget.payee.vpa}',
            child: CircleAvatar(radius: 34, backgroundColor: kPrimary.withValues(alpha: 0.12), child: Text(name.isEmpty ? '?' : name[0].toUpperCase(), style: const TextStyle(fontSize: 30, color: kPrimary, fontWeight: FontWeight.bold))),
          ),
          const SizedBox(height: 10),
          Text(name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          Text(widget.payee.vpa, style: const TextStyle(color: Colors.grey)),
          if (_isPayly && !widget.request) Padding(padding: const EdgeInsets.only(top: 4), child: Text('Balance ${rupees(_balance)}', style: const TextStyle(fontSize: 12, color: Colors.grey))),
          if (_error != null) Padding(padding: const EdgeInsets.all(16), child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.red))),
          const Spacer(),
          if (_error == null) ...[
            AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 150),
              style: TextStyle(fontSize: _amt.length > 7 ? 38 : 52, fontWeight: FontWeight.w600, color: _amt.isEmpty ? Colors.grey : null),
              child: Text('₹${_amt.isEmpty ? '0' : _amt}'),
            ),
            const SizedBox(height: 6),
            ActionChip(
              avatar: const Icon(Icons.edit_note, size: 18),
              label: Text(_note.isEmpty ? 'Add a note' : _note),
              onPressed: _editNote,
            ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: NumPad(showDot: true, onDigit: _digit, onBackspace: () => setState(() => _amt = _amt.isEmpty ? '' : _amt.substring(0, _amt.length - 1))),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 12),
              child: FilledButton(
                onPressed: (_busy || _paise <= 0) ? null : _go,
                child: _busy
                    ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : Text(_paise > 0 ? '$verb ${rupees(_paise)}' : verb),
              ),
            ),
          ],
          if (_error != null) const Spacer(),
        ]),
      ),
    );
  }
}

/// Payment receipt: animated tick, sound, full details, and actions. Stays open until the user taps Done.
class ReceiptScreen extends StatefulWidget {
  final bool success;
  final int paise;
  final String title; // payee name / service
  final String subtitle; // UPI id / provider detail
  final String txnId;
  final String note;
  final String bank;
  final bool pending;
  final String? extRef; // history doc id for payments made in another UPI app
  const ReceiptScreen({super.key, required this.success, this.pending = false, this.extRef, required this.paise, required this.title, required this.subtitle, required this.txnId, this.note = '', required this.bank});
  @override
  State<ReceiptScreen> createState() => _ReceiptScreenState();
}

class _ReceiptScreenState extends State<ReceiptScreen> with SingleTickerProviderStateMixin {
  final _player = AudioPlayer();
  late final _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..forward();
  final _when = DateTime.now();
  final _shareKey = GlobalKey();
  int _reward = 0; // paise; 0 = none

  /// Random cashback for payments made from the Payly wallet (₹1 – ₹15).
  static const _rewardTable = <(int, int)>[(100, 22), (150, 18), (250, 14), (300, 12), (400, 9), (500, 8), (800, 6), (1000, 5), (1200, 4), (1500, 2)];

  int _pickReward() {
    final r = math.Random().nextInt(100);
    var acc = 0;
    for (final (amt, w) in _rewardTable) {
      acc += w;
      if (r < acc) return amt;
    }
    return 100;
  }

  @override
  void initState() {
    super.initState();
    if (widget.success && widget.bank == kBankName && widget.paise >= 1000) {
      _reward = _pickReward();
      Db.addReward(widget.txnId, _reward);
    }
    if (widget.success) {
      SharedPreferences.getInstance().then((p) {
        if (p.getBool('haptics') ?? true) HapticFeedback.mediumImpact();
        if (p.getBool('sound') ?? true) _player.play(AssetSource('payment_sound.mp3'));
      });
    } else {
      HapticFeedback.heavyImpact();
    }
  }

  @override
  void dispose() {
    _player.dispose();
    _anim.dispose();
    super.dispose();
  }

  TxItem get _tx => TxItem(widget.extRef ?? widget.txnId, widget.bank == kBankName, 'sent', widget.title, widget.subtitle, widget.paise, widget.note, widget.pending ? 'pending' : (widget.success ? 'success' : 'failed'), _when, utr: widget.extRef != null && widget.extRef != widget.txnId ? widget.txnId : null);

  Future<void> _balance() => showBalance(context);

  Widget _tile(IconData icon, String label, VoidCallback onTap) => Expanded(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(children: [
              Container(width: 62, height: 62, decoration: BoxDecoration(color: context.soft, shape: BoxShape.circle), child: Icon(icon, color: kPrimary, size: 28)),
              const SizedBox(height: 8),
              Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14.5)),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final ok = widget.success;
    final pend = widget.pending;
    final color = pend ? const Color(0xFFB26A00) : (ok ? const Color(0xFF0F7B3A) : const Color(0xFFC62828));
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.popUntil(context, (r) => r.isFirst);
      },
      child: Scaffold(
        backgroundColor: context.greyBox,
        body: offscreenCapture(
          _shareKey,
          ReceiptShareCard(ok: ok, pending: pend, paise: widget.paise, title: widget.title, subtitle: widget.subtitle, txnId: widget.txnId, bank: widget.bank, note: widget.note, when: DateFormat('dd MMM yyyy, hh:mm a').format(_when)),
          Column(children: [
          Expanded(
            child: ListView(padding: EdgeInsets.zero, children: [
              Container(
                color: color,
                padding: EdgeInsets.fromLTRB(16, MediaQuery.of(context).padding.top + 24, 16, 70),
                child: Column(children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), shape: BoxShape.circle),
                    child: pend
                        ? const SizedBox(width: 96, height: 96, child: Icon(Icons.hourglass_top_rounded, color: Colors.white, size: 64))
                        : AnimatedBuilder(animation: _anim, builder: (_, _) => CustomPaint(size: const Size(96, 96), painter: _TickPainter(_anim.value, ok))),
                  ),
                  const SizedBox(height: 18),
                  FadeSlide(index: 1, child: Text(pend ? 'Payment Pending' : (ok ? 'Payment Successful' : 'Payment Failed'), style: const TextStyle(color: Colors.white, fontSize: 25, fontWeight: FontWeight.w700))),
                  const SizedBox(height: 4),
                  Text(DateFormat("dd MMMM yyyy 'at' hh:mm a").format(_when), style: const TextStyle(color: Color(0xFFFFF59D), fontSize: 16)),
                ]),
              ),
              Transform.translate(
                offset: const Offset(0, -46),
                child: Column(children: [
                  FadeSlide(
                    index: 2,
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 14),
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(color: context.surface, borderRadius: BorderRadius.circular(22), boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 12, offset: Offset(0, 4))]),
                      child: Column(children: [
                        Row(children: [
                          txAvatar(_tx, r: 32),
                          const SizedBox(width: 16),
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(widget.title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                            Text(widget.subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.grey)),
                          ])),
                        ]),
                        const SizedBox(height: 14),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0, end: widget.paise.toDouble()),
                            duration: const Duration(milliseconds: 900),
                            curve: Curves.easeOutCubic,
                            builder: (_, v, _) => Text(rupees(v.round()).replaceAll('.00', ''), style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800)),
                          ),
                        ),
                        if (widget.note.isNotEmpty) Align(alignment: Alignment.centerLeft, child: Text(widget.note, style: const TextStyle(color: Colors.grey))),
                      ]),
                    ),
                  ),
                  FadeSlide(
                    index: 3,
                    child: Container(
                      margin: const EdgeInsets.fromLTRB(14, 12, 14, 0),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: context.surface, borderRadius: BorderRadius.circular(22)),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        _tile(Icons.account_balance, 'Check Balance', _balance),
                        _tile(Icons.description_outlined, 'View Details', () => Navigator.push(context, MaterialPageRoute(builder: (_) => TxDetailScreen(tx: _tx)))),
                        _tile(Icons.share, 'Share Receipt', () => shareWidgetAsImage(_shareKey, 'payly_receipt', text: 'Payly receipt • ${widget.txnId}')),
                      ]),
                    ),
                  ),
                  if (_reward > 0) FadeSlide(index: 4, child: _CashbackCard(paise: _reward)),
                  if (ok)
                    FadeSlide(
                      index: 5,
                      child: GestureDetector(
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SplitterScreen(amount: widget.paise / 100, reason: widget.note.isNotEmpty ? widget.note : widget.title))),
                        child: Container(
                          margin: const EdgeInsets.fromLTRB(14, 12, 14, 0),
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(gradient: kHeaderGradient, borderRadius: BorderRadius.circular(22)),
                          child: const Row(children: [
                            Icon(Icons.groups, color: Colors.white, size: 40),
                            SizedBox(width: 14),
                            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('Shared this expense?', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
                              Text('Split it with friends in one tap', style: TextStyle(color: Colors.white70)),
                            ])),
                            Icon(Icons.chevron_right, color: Colors.white),
                          ]),
                        ),
                      ),
                    ),
                  InkWell(
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: widget.txnId));
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Transaction ID copied')));
                    },
                    child: Padding(padding: const EdgeInsets.all(16), child: Text('Txn ID: ${widget.txnId}  ⧉', style: const TextStyle(color: Colors.grey))),
                  ),
                ]),
              ),
            ]),
          ),
          Container(
            color: context.surface,
            width: double.infinity,
            child: SafeArea(
              top: false,
              child: TextButton(
                onPressed: () => Navigator.popUntil(context, (r) => r.isFirst),
                child: const Padding(padding: EdgeInsets.symmetric(vertical: 14), child: Text('Done', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700))),
              ),
            ),
          ),
        ])),
      ),
    );
  }
}

class _TickPainter extends CustomPainter {
  final double t;
  final bool ok;
  _TickPainter(this.t, this.ok);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final ring = Curves.easeOut.transform((t / 0.45).clamp(0, 1));
    canvas.drawCircle(c, r * ring, Paint()..color = Colors.white);
    final mark = Curves.easeOut.transform(((t - 0.4) / 0.6).clamp(0, 1));
    if (mark <= 0) return;
    final p = Paint()
      ..color = ok ? const Color(0xFF2E9E5B) : Colors.red
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path();
    if (ok) {
      final a = Offset(c.dx - r * 0.38, c.dy + r * 0.02), b = Offset(c.dx - r * 0.1, c.dy + r * 0.3), d = Offset(c.dx + r * 0.42, c.dy - r * 0.26);
      path.moveTo(a.dx, a.dy);
      final first = (mark * 2).clamp(0, 1).toDouble();
      path.lineTo(a.dx + (b.dx - a.dx) * first, a.dy + (b.dy - a.dy) * first);
      if (mark > 0.5) {
        final s = ((mark - 0.5) * 2).clamp(0, 1).toDouble();
        path.lineTo(b.dx + (d.dx - b.dx) * s, b.dy + (d.dy - b.dy) * s);
      }
    } else {
      final k = r * 0.3 * mark;
      path.moveTo(c.dx - k, c.dy - k);
      path.lineTo(c.dx + k, c.dy + k);
      path.moveTo(c.dx + k, c.dy - k);
      path.lineTo(c.dx - k, c.dy + k);
    }
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(_TickPainter o) => o.t != t;
}

/// "You won" card: the amount flips in after a short delay, like a scratch card reveal.
class _CashbackCard extends StatefulWidget {
  final int paise;
  const _CashbackCard({required this.paise});
  @override
  State<_CashbackCard> createState() => _CashbackCardState();
}

class _CashbackCardState extends State<_CashbackCard> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 700), () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final amt = (widget.paise % 100 == 0) ? '₹${widget.paise ~/ 100}' : '₹${(widget.paise / 100).toStringAsFixed(2)}';
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 12, 14, 0),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(colors: [Color(0xFFFFB300), Color(0xFFFF7A00)], begin: Alignment.topLeft, end: Alignment.bottomRight),
      ),
      child: Row(children: [
        const Glyph3D(Icons.card_giftcard_rounded, Colors.white, size: 40, depth: Color(0xFF8A3B00)),
        const SizedBox(width: 18),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Cashback reward', style: TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w600)),
            AnimatedBuilder(
              animation: _c,
              builder: (_, _) {
                final t = Curves.elasticOut.transform(_c.value);
                return Opacity(
                  opacity: _c.value.clamp(0.0, 1.0),
                  child: Transform.scale(scale: 0.6 + 0.4 * t, alignment: Alignment.centerLeft, child: Text('You won $amt', style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800))),
                );
              },
            ),
            const Text('Added to your Rewards', style: TextStyle(color: Colors.white70, fontSize: 12)),
          ]),
        ),
      ]),
    );
  }
}
