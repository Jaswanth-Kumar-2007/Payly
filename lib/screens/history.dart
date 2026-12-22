import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../services.dart';
import '../theme.dart';
import '../widgets.dart';
import 'pin.dart';
import 'tx_detail.dart';

String timeAgo(DateTime? t) {
  if (t == null) return 'just now';
  final d = DateTime.now().difference(t);
  if (d.inSeconds < 60) return '${d.inSeconds < 0 ? 0 : d.inSeconds} secs ago';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} hour${d.inHours == 1 ? '' : 's'} ago';
  return DateFormat('dd MMM').format(t);
}

/// Avatar used in lists: wallet/service/person.
Widget txAvatar(TxItem t, {double r = 26}) {
  if (t.service != null) return CircleAvatar(radius: r, backgroundColor: const Color(0xFFEDE7F6), child: const Icon(Icons.receipt_long, color: kPrimary));
  if (t.direction == 'credit' || t.direction == 'debit') return CircleAvatar(radius: r, backgroundColor: const Color(0xFFE3F2FD), child: const Icon(Icons.account_balance, color: Color(0xFF1565C0)));
  if (t.isOut && t.virtual == false) return CircleAvatar(radius: r, backgroundColor: const Color(0xFFF1F1F4), child: const Icon(Icons.north_east, color: Colors.black87));
  return CircleAvatar(radius: r, backgroundColor: kPrimary.withValues(alpha: 0.12), child: Text(t.name.isEmpty ? '?' : t.name[0].toUpperCase(), style: TextStyle(color: kPrimary, fontWeight: FontWeight.bold, fontSize: r * 0.8)));
}

String txLabel(TxItem t) {
  if (t.service != null) return 'Paid for';
  switch (t.direction) {
    case 'received':
      return 'Received from';
    case 'req_out':
      return 'You requested from';
    case 'req_in':
      return 'Requested by';
    case 'credit':
      return 'Added by';
    case 'debit':
      return 'Deducted by';
    default:
      return t.virtual ? 'Transfer to' : 'Paid to';
  }
}

/// History page (tab): month-grouped list with search and filters.
class HistoryTab extends StatefulWidget {
  final String? vpaFilter;
  final bool embedded; // true when shown as a tab (adds the big header)
  const HistoryTab({super.key, this.vpaFilter, this.embedded = false});
  @override
  State<HistoryTab> createState() => _HistoryTabState();
}

class _HistoryTabState extends State<HistoryTab> {
  List<TxItem> _wallet = [], _external = [], _reqs = [];
  StreamSubscription? _a, _b, _c;
  String? _error;
  String _filter = 'All';
  String _dir = 'Any';
  final _q = TextEditingController();

  @override
  void initState() {
    super.initState();
    _a = Db.transfersStream().listen((v) => setState(() => _wallet = v), onError: (e) => setState(() => _error = friendlyError(e)));
    _c = Db.requestHistory().listen((v) => setState(() => _reqs = v), onError: (_) {});
    _b = Db.externalStream().listen((v) => setState(() => _external = v), onError: (e) => setState(() => _error = friendlyError(e)));
  }

  @override
  void dispose() {
    _a?.cancel();
    _b?.cancel();
    _c?.cancel();
    super.dispose();
  }

  List<TxItem> get _items {
    var all = [..._wallet, ..._external, ..._reqs];
    if (widget.vpaFilter != null) all = all.where((t) => t.vpa == widget.vpaFilter).toList();
    if (_filter == 'Wallet') all = all.where((t) => t.virtual).toList();
    if (_filter == 'UPI app') all = all.where((t) => !t.virtual).toList();
    if (_dir == 'Sent') all = all.where((t) => t.isOut).toList();
    if (_dir == 'Received') all = all.where((t) => !t.isOut).toList();
    final q = _q.text.trim().toLowerCase();
    if (q.isNotEmpty) all = all.where((t) => '${t.name} ${t.vpa} ${t.note}'.toLowerCase().contains(q)).toList();
    all.sort((a, b) => (b.ts ?? DateTime.now()).compareTo(a.ts ?? DateTime.now()));
    return all;
  }

  void _filters() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Padding(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Filter', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            const Text('Paid via'),
            Wrap(spacing: 8, children: [for (final f in ['All', 'Wallet', 'UPI app']) ChoiceChip(label: Text(f), selected: _filter == f, onSelected: (_) { set(() => _filter = f); setState(() {}); })]),
            const SizedBox(height: 12),
            const Text('Direction'),
            Wrap(spacing: 8, children: [for (final f in ['Any', 'Sent', 'Received']) ChoiceChip(label: Text(f), selected: _dir == f, onSelected: (_) { set(() => _dir = f); setState(() {}); })]),
            const SizedBox(height: 12),
          ]),
        ),
      ),
    );
  }

  void _statement(List<TxItem> items) {
    final f = DateFormat('dd MMM yyyy, hh:mm a');
    final lines = items.map((t) => '${t.ts == null ? '' : f.format(t.ts!)} | ${txLabel(t)} ${t.name} | ${t.isOut ? '-' : '+'}${rupees(t.paise)}').join('\n');
    SharePlus.instance.share(ShareParams(text: 'Payly statement — ${Session.name} (${Db.myVpa})\n\n$lines'));
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final groups = <String, List<TxItem>>{};
    for (final t in items) {
      groups.putIfAbsent(t.ts == null ? 'NOW' : DateFormat('MMM yyyy').format(t.ts!).toUpperCase(), () => []).add(t);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (widget.embedded) ...[
        SafeArea(bottom: false, child: const PageHeader(title: 'History')),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Row(children: [
            const Expanded(child: Text('History', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w800))),
            OutlinedButton.icon(
              onPressed: () => _statement(items),
              icon: const Icon(Icons.download_for_offline_outlined),
              label: const Text('My Statements', style: TextStyle(fontWeight: FontWeight.w700)),
              style: OutlinedButton.styleFrom(foregroundColor: Colors.black87, shape: const StadiumBorder(), padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14)),
            ),
          ]),
        ),
      ],
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Container(
          decoration: BoxDecoration(color: context.soft, borderRadius: BorderRadius.circular(30)),
          child: Row(children: [
            const Padding(padding: EdgeInsets.only(left: 18), child: Icon(Icons.search)),
            Expanded(child: TextField(controller: _q, onChanged: (_) => setState(() {}), decoration: const InputDecoration(hintText: 'Search', border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 16)))),
            Container(width: 1, height: 28, color: Colors.black12),
            IconButton(icon: const Icon(Icons.tune), onPressed: _filters),
          ]),
        ),
      ),
      if (_error != null) Padding(padding: const EdgeInsets.all(8), child: Text(_error!, style: const TextStyle(color: Colors.orange, fontSize: 12))),
      Expanded(
        child: items.isEmpty
            ? const Center(child: Text('No transactions yet', style: TextStyle(color: Colors.grey)))
            : ListView(padding: const EdgeInsets.only(bottom: 100), children: [
                for (final e in groups.entries) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
                    child: Row(children: [
                      Expanded(child: Text(e.key, style: const TextStyle(letterSpacing: 2.5, color: Colors.grey, fontWeight: FontWeight.w500))),
                      Text(_monthTotal(e.value), style: const TextStyle(color: Color(0xFF1B7F3B), fontWeight: FontWeight.w700, fontSize: 16)),
                      const Icon(Icons.chevron_right, color: Colors.grey),
                    ]),
                  ),
                  for (final t in e.value) _row(t),
                ],
              ]),
      ),
    ]);
  }

  String _monthTotal(List<TxItem> l) {
    final recv = l.where((t) => !t.isOut && t.status == 'success').fold<int>(0, (a, t) => a + t.paise);
    final sent = l.where((t) => t.isOut && t.status == 'success').fold<int>(0, (a, t) => a + t.paise);
    return recv >= sent ? '+ ${rupees(recv - sent)}' : '− ${rupees(sent - recv)}';
  }

  Widget _row(TxItem t) {
    final failed = t.status == 'failed';
    final pend = t.status == 'pending';
    final isReq = t.direction.startsWith('req_');
    return InkWell(
      onTap: isReq ? null : () => Navigator.push(context, MaterialPageRoute(builder: (_) => TxDetailScreen(tx: t))),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
        child: Column(children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            txAvatar(t, r: 25),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(txLabel(t), style: const TextStyle(color: Colors.grey, fontSize: 15)),
                Text(t.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500)),
                const SizedBox(height: 8),
                Text(timeAgo(t.ts), style: const TextStyle(color: Colors.grey, fontSize: 14.5)),
              ]),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(rupees(t.paise).replaceAll('.00', ''), style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: (failed || pend) ? Colors.grey : (t.isOut ? null : const Color(0xFF1B7F3B)))),
              const SizedBox(height: 14),
              Builder(builder: (_) {
                final c = failed ? Colors.red : (pend ? const Color(0xFFB26A00) : (t.isOut ? kPrimary : const Color(0xFF1B7F3B)));
                final label = isReq ? (failed ? 'Declined' : 'Requested') : (failed ? 'Failed' : (pend ? 'Pending' : (t.isOut ? 'Sent' : 'Received')));
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(color: c.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(8)),
                  child: Text(label, style: TextStyle(color: c, fontSize: 12, fontWeight: FontWeight.w700)),
                );
              }),
            ]),
          ]),
          const SizedBox(height: 14),
          const Divider(height: 1, indent: 64),
        ]),
      ),
    );
  }
}

class HistoryWithScreen extends StatelessWidget {
  final String vpa;
  final String name;
  const HistoryWithScreen({super.key, required this.vpa, required this.name});
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: Text('History with $name')), body: HistoryTab(vpaFilter: vpa));
}
