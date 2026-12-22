import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services.dart';
import '../theme.dart';
import '../upi.dart';
import 'chat.dart';
import 'pay.dart';
import 'splitter.dart';

class _Contact {
  final String vpa, name;
  String last;
  DateTime? ts;
  String? uid;
  _Contact(this.vpa, this.name, this.last, this.ts, [this.uid]);
}

/// "Send Money" – search a contact / number / UPI ID, recent payments and chats.
class SendMoneyScreen extends StatefulWidget {
  const SendMoneyScreen({super.key});
  @override
  State<SendMoneyScreen> createState() => _SendMoneyScreenState();
}

class _SendMoneyScreenState extends State<SendMoneyScreen> {
  final _q = TextEditingController();
  List<TxItem> _tx = [];
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _chats = [];
  final List<StreamSubscription> _subs = [];
  Map<String, dynamic>? _found;
  bool _looking = false;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _subs.add(Db.transfersStream().listen((t) => mounted ? setState(() => _tx = t) : null, onError: (_) {}));
    _subs.add(Db.myChats().listen((s) => mounted ? setState(() => _chats = s.docs) : null, onError: (_) {}));
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _debounce?.cancel();
    super.dispose();
  }

  List<_Contact> get _contacts {
    final m = <String, _Contact>{};
    final list = [..._tx]..sort((a, b) => (b.ts ?? DateTime(2000)).compareTo(a.ts ?? DateTime(2000)));
    for (final t in list) {
      if (t.service != null || t.vpa.startsWith('service@') || t.direction == 'credit' || t.direction == 'debit') continue;
      m.putIfAbsent(t.vpa, () => _Contact(t.vpa, t.name, t.isOut ? 'You : ${rupees(t.paise)} - Sent Securely' : '${rupees(t.paise)} - Received Instantly', t.ts));
    }
    for (final c in _chats) {
      final d = c.data();
      final other = (d['participants'] as List).firstWhere((p) => p != Db.uid, orElse: () => '') as String;
      if (other.isEmpty) continue;
      final name = ((d['names'] ?? {}) as Map)[other] ?? 'User';
      final ts = (d['lastTs'] as Timestamp?)?.toDate();
      final msg = '${d['lastFrom'] == Db.uid ? 'You : ' : ''}${d['lastMsg']}';
      final existing = m.values.where((e) => e.name == name).toList();
      if (existing.isNotEmpty) {
        final e = existing.first;
        if (ts != null && (e.ts == null || ts.isAfter(e.ts!))) {
          e.last = msg;
          e.ts = ts;
        }
        e.uid = other;
      } else {
        m['chat_$other'] = _Contact('', name, msg, ts, other);
      }
    }
    final out = m.values.toList()..sort((a, b) => (b.ts ?? DateTime(2000)).compareTo(a.ts ?? DateTime(2000)));
    final q = _q.text.trim().toLowerCase();
    return q.isEmpty ? out : out.where((c) => c.name.toLowerCase().contains(q) || c.vpa.contains(q)).toList();
  }

  bool get _isNumber => RegExp(r'^\d{10}$').hasMatch(_q.text.trim());
  bool get _isVpa => RegExp(r'^[\w.\-]{2,}@[a-zA-Z]{2,}$').hasMatch(_q.text.trim());

  void _onChanged(String v) {
    setState(() => _found = null);
    _debounce?.cancel();
    if (_isNumber) {
      _debounce = Timer(const Duration(milliseconds: 300), () async {
        setState(() => _looking = true);
        try {
          final u = await Db.findByVpa('${_q.text.trim()}@$kHandle');
          if (mounted) setState(() => _found = u);
        } catch (_) {}
        if (mounted) setState(() => _looking = false);
      });
    }
  }

  void _pay(String vpa, String name) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => PayScreen(payee: UpiPayee(vpa: vpa, name: name))));

  void _openChat(_Contact c) async {
    var uid = c.uid;
    var name = c.name;
    if (uid == null && c.vpa.endsWith('@$kHandle')) {
      final u = await Db.findByVpa(c.vpa);
      uid = u?['uid'];
    }
    if (!mounted) return;
    if (uid == null) {
      _pay(c.vpa, name);
      return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(otherUid: uid!, otherName: name, otherVpa: c.vpa.isEmpty ? '${name}@$kHandle' : c.vpa)));
  }

  @override
  Widget build(BuildContext context) {
    final contacts = _contacts;
    final q = _q.text.trim();
    return Scaffold(
      appBar: AppBar(title: const Text('Send Money', style: TextStyle(fontWeight: FontWeight.w800)), centerTitle: false),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PayToVpaScreen(byMobile: true))),
        icon: const Icon(Icons.add),
        label: const Text('New Payment'),
      ),
      body: ListView(padding: const EdgeInsets.only(bottom: 100), children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(
            controller: _q,
            onChanged: _onChanged,
            decoration: InputDecoration(
              hintText: 'Search any contact / name / number / UPI ID',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: q.isEmpty ? null : IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() { _q.clear(); _found = null; })),
              filled: true,
              fillColor: context.greyBox,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: BorderSide.none),
            ),
          ),
        ),
        if (_looking) const Padding(padding: EdgeInsets.all(12), child: LinearProgressIndicator()),
        if (_found != null) _row(_found!['name'] ?? 'Payly user', _found!['upiId'], 'Payly user', null, () => _pay(_found!['upiId'], _found!['name']), avatar: _found!['avatar']),
        if (_isNumber && _found == null && !_looking)
          _row('Pay $q', '$q@$kHandle', 'Not on Payly? Try another UPI ID', null, () => _pay('$q@$kHandle', q)),
        if (_isVpa) _row('Pay $q', q, 'UPI ID', null, () => _pay(q, q)),
        if (q.isEmpty) ...[
          InkWell(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SplitterScreen())),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(children: [
                const IconBadge(Icons.groups_2_rounded, kPrimary, size: 46),
                const SizedBox(width: 14),
                const Text('Split expenses', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(color: Colors.green, borderRadius: BorderRadius.circular(8)),
                  child: const Text('New', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                ),
                const Spacer(),
                Icon(Icons.chevron_right, color: context.muted),
              ]),
            ),
          ),
          Container(
            margin: const EdgeInsets.fromLTRB(16, 4, 16, 14),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(gradient: kHeaderGradient, borderRadius: BorderRadius.circular(18)),
            child: const Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Pay friends instantly', style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
                  SizedBox(height: 4),
                  Text('Send to any Payly number, chat and settle up in one place.', style: TextStyle(color: Colors.white70, fontSize: 12.5)),
                ]),
              ),
              Icon(Icons.bolt_rounded, color: Colors.amber, size: 46),
            ]),
          ),
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
          child: Text('PAYMENTS & CHAT', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, letterSpacing: 0.8, color: context.muted)),
        ),
        if (contacts.isEmpty)
          Padding(padding: const EdgeInsets.all(30), child: Center(child: Text(q.isEmpty ? 'No payments yet. Tap New Payment to start.' : 'No matching contacts', style: TextStyle(color: context.muted))))
        else
          for (final c in contacts) _row(c.name, c.vpa, c.last, c.ts, () => _openChat(c)),
      ]),
    );
  }

  Widget _initial(String name) {
    const cols = [Color(0xFF5B2EA6), Color(0xFF00897B), Color(0xFFEF6C00), Color(0xFF1E88E5), Color(0xFFD81B60), Color(0xFF6D4C41)];
    final c = cols[name.codeUnits.fold<int>(0, (a, b) => a + b) % cols.length];
    return CircleAvatar(radius: 23, backgroundColor: c.withValues(alpha: 0.18), child: Text(name.isEmpty ? '?' : name[0].toUpperCase(), style: TextStyle(color: c, fontWeight: FontWeight.w800, fontSize: 18)));
  }

  Widget _row(String name, String? vpa, String sub, DateTime? ts, VoidCallback onTap, {dynamic avatar}) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(children: [
            _initial(name),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: context.muted)),
              ]),
            ),
            if (ts != null) Text(DateFormat('dd/MM').format(ts), style: TextStyle(fontSize: 12, color: context.muted)),
          ]),
        ),
      );
}
