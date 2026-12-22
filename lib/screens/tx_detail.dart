import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../services.dart';
import '../theme.dart';
import '../upi.dart';
import '../widgets.dart';
import 'history.dart';
import 'pay.dart';

class TxDetailScreen extends StatefulWidget {
  final TxItem tx;
  const TxDetailScreen({super.key, required this.tx});
  @override
  State<TxDetailScreen> createState() => _TxDetailScreenState();
}

class _TxDetailScreenState extends State<TxDetailScreen> {
  bool _open = true;
  TxItem get tx => widget.tx;
  late String _status = widget.tx.status;
  late String? _utr = widget.tx.utr;
  final _shareKey = GlobalKey();
  String get _txnId => tx.virtual ? Db.txnId(tx.id) : tx.id;

  void _copy(String v) {
    Clipboard.setData(ClipboardData(text: v));
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Copied')));
  }

  Future<void> _resolve(String status) async {
    final c = TextEditingController();
    String? utr;
    if (status == 'success') {
      final v = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('UPI reference (optional)'),
          content: TextField(controller: c, decoration: const InputDecoration(hintText: 'UTR / transaction ID from your UPI app')),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx, ''), child: const Text('Skip')), FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Save'))],
        ),
      );
      if (v == null) return;
      utr = v;
    }
    Db.setExternalStatus(tx.id, status, utr: utr);
    if (!mounted) return;
    setState(() {
      _status = status;
      if (utr != null && utr.isNotEmpty) _utr = utr;
    });
  }

  Widget _action(IconData icon, String label, VoidCallback onTap) => Expanded(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Column(children: [
            Container(width: 62, height: 62, decoration: BoxDecoration(color: context.soft, shape: BoxShape.circle), child: Icon(icon, color: kPrimary, size: 28)),
            const SizedBox(height: 8),
            Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final ok = _status == 'success';
    final pend = _status == 'pending';
    final headColor = pend ? const Color(0xFFB26A00) : (ok ? const Color(0xFF0F7B3A) : const Color(0xFFC62828));
    final out = tx.isOut;
    final canRepeat = out && tx.direction == 'sent' && tx.service == null && UpiPayee.isValidVpa(tx.vpa);
    final when = tx.ts == null ? '' : DateFormat("hh:mm a 'on' dd MMM yyyy").format(tx.ts!);
    return Scaffold(
      backgroundColor: context.greyBox,
      body: offscreenCapture(
        _shareKey,
        ReceiptShareCard(ok: ok, pending: pend, paise: tx.paise, title: tx.name, subtitle: tx.vpa, txnId: _txnId, bank: tx.bank, note: tx.note, when: when),
        Column(children: [
        Container(
          color: headColor,
          padding: EdgeInsets.fromLTRB(8, MediaQuery.of(context).padding.top + 8, 16, 14),
          child: Row(children: [
            IconButton(icon: const Icon(Icons.arrow_back, color: Colors.white), onPressed: () => Navigator.pop(context)),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(pend ? 'Awaiting confirmation' : (ok ? 'Transaction Successful' : 'Transaction Failed'), style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w700)),
                if (when.isNotEmpty) Text(when, style: const TextStyle(color: Colors.white70, fontSize: 14)),
              ]),
            ),
          ]),
        ),
        Expanded(
          child: ListView(padding: const EdgeInsets.all(14), children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(txLabel(tx), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 14),
                  Row(children: [
                    txAvatar(tx, r: 27),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(tx.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500)),
                        Text(tx.service != null ? tx.service! : tx.vpa, style: const TextStyle(color: Colors.grey, fontSize: 15)),
                      ]),
                    ),
                    Text(rupees(tx.paise).replaceAll('.00', ''), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                  ]),
                  const Divider(height: 28),
                  Row(children: [
                    const SizedBox(width: 110, child: Text('Banking Name', style: TextStyle(color: Colors.grey, fontSize: 15))),
                    const Text(':  ', style: TextStyle(color: Colors.grey)),
                    Expanded(child: Text(tx.name, style: const TextStyle(fontSize: 15))),
                    const Icon(Icons.verified_user, color: Color(0xFF2E9E5B), size: 20),
                  ]),
                  const Divider(height: 28),
                  InkWell(
                    onTap: () => setState(() => _open = !_open),
                    child: Row(children: [
                      const Icon(Icons.list_alt, size: 28),
                      const SizedBox(width: 18),
                      const Expanded(child: Text('Transfer Details', style: TextStyle(fontSize: 18))),
                      Icon(_open ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down),
                    ]),
                  ),
                  if (_open) ...[
                    const SizedBox(height: 14),
                    const Text('Payly Transaction ID', style: TextStyle(color: Colors.grey)),
                    Row(children: [Expanded(child: Text(_txnId, style: const TextStyle(fontSize: 17))), IconButton(onPressed: () => _copy(_txnId), icon: const Icon(Icons.copy, color: kPrimary))]),
                    const SizedBox(height: 6),
                    Text(out ? 'Debited from' : 'Credited to', style: const TextStyle(color: Colors.grey)),
                    const SizedBox(height: 6),
                    Row(children: [
                      Icon(tx.virtual ? Icons.account_balance_wallet : Icons.account_balance, color: kPrimary),
                      const SizedBox(width: 12),
                      Expanded(child: Text(tx.bank, style: const TextStyle(fontSize: 17))),
                      Text(rupees(tx.paise).replaceAll('.00', ''), style: const TextStyle(fontSize: 17)),
                    ]),
                    if (_utr != null && _utr!.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      const Text('UPI reference (UTR)', style: TextStyle(color: Colors.grey)),
                      Row(children: [Expanded(child: Text(_utr!, style: const TextStyle(fontSize: 16))), IconButton(onPressed: () => _copy(_utr!), icon: const Icon(Icons.copy, color: kPrimary))]),
                    ],
                    if (tx.note.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      const Text('Note', style: TextStyle(color: Colors.grey)),
                      Text(tx.note, style: const TextStyle(fontSize: 16)),
                    ],
                  ],
                  const Divider(height: 28),
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    _action(
                      Icons.north_east,
                      'Send Again',
                      canRepeat
                          ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => PayScreen(payee: UpiPayee(vpa: tx.vpa, name: tx.name, amount: tx.paise / 100))))
                          : () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Not available for this payment'))),
                    ),
                    _action(Icons.history, 'View History', () => Navigator.push(context, MaterialPageRoute(builder: (_) => HistoryWithScreen(vpa: tx.vpa, name: tx.name)))),
                    _action(Icons.share, 'Share Receipt', () => shareWidgetAsImage(_shareKey, 'payly_receipt', text: 'Payly receipt • $_txnId')),
                  ]),
                ]),
              ),
            ),
            if (pend && !tx.virtual)
              Card(
                color: const Color(0xFFFFF3E0),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Did this payment go through?', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: Color(0xFF5D3600))),
                    const SizedBox(height: 4),
                    const Text('Your UPI app did not report the result. Check its history or your SMS, then update here.', style: TextStyle(color: Color(0xFF5D3600), fontSize: 13)),
                    const SizedBox(height: 12),
                    Row(children: [
                      Expanded(child: OutlinedButton(onPressed: () => _resolve('failed'), child: const Text('It failed'))),
                      const SizedBox(width: 10),
                      Expanded(child: FilledButton(onPressed: () => _resolve('success'), child: const Text('Mark as paid'))),
                    ]),
                  ]),
                ),
              ),
            const SizedBox(height: 4),
            Card(
              child: ListTile(
                leading: const Icon(Icons.help_outline),
                title: const Text('Contact Payly Support', style: TextStyle(fontSize: 17)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showDialog(
                  context: context,
                  builder: (ctx) => AlertDialog(title: const Text('Payly support'), content: Text('Quote transaction ID\n$_txnId\nto the Payly admin.'), actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))]),
                ),
              ),
            ),
            const SizedBox(height: 24),
            const Center(child: Text('Powered by KJK', style: TextStyle(color: Colors.grey, letterSpacing: 1.5))),
            const SizedBox(height: 16),
          ]),
        ),
      ])),
    );
  }
}
