import 'dart:async';

import 'package:flutter/material.dart';

import '../services.dart';
import '../theme.dart';
import '../upi.dart';
import 'chat.dart';
import 'pay.dart';
import 'virtual_services.dart';

class SearchTab extends StatefulWidget {
  const SearchTab({super.key});
  @override
  State<SearchTab> createState() => _SearchTabState();
}

class _SearchTabState extends State<SearchTab> {
  final _c = TextEditingController();
  List<Map<String, dynamic>> _users = [];
  List<TxItem> _recent = [];
  bool _loading = false;
  Timer? _debounce;
  StreamSubscription? _sub;

  static const _chips = ['Recharge', 'Electricity', 'Movie', 'Loan', 'Insurance', 'Flight', 'Split'];

  @override
  void initState() {
    super.initState();
    _sub = Db.transfersStream().listen((t) {
      t.removeWhere((e) => e.service != null || e.vpa.startsWith('service@') || e.direction == 'credit' || e.direction == 'debit');
      t.sort((a, b) => (b.ts ?? DateTime(2000)).compareTo(a.ts ?? DateTime(2000)));
      final seen = <String>{};
      if (mounted) setState(() => _recent = t.where((e) => seen.add(e.vpa)).take(8).toList());
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _sub?.cancel();
    _debounce?.cancel();
    super.dispose();
  }

  String get _q => _c.text.trim();

  void _onChanged(String _) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _search);
  }

  Future<void> _search() async {
    final q = _q.toLowerCase();
    if (q.length < 3 || !RegExp(r'^[\d@a-z.\-_]+$').hasMatch(q)) {
      setState(() => _users = []);
      return;
    }
    setState(() => _loading = true);
    try {
      final snap = await Db.fs.collection('users').where('upiId', isGreaterThanOrEqualTo: q).where('upiId', isLessThan: '$q\uf8ff').limit(10).get();
      if (!mounted) return;
      setState(() => _users = snap.docs.where((d) => d.id != Db.uid).map((d) => {...d.data(), 'uid': d.id}).toList());
    } catch (_) {
      if (mounted) setState(() => _users = []);
    }
    if (mounted) setState(() => _loading = false);
  }

  List<MapEntry<String, ServiceSpec>> get _services {
    final q = _q.toLowerCase();
    if (q.isEmpty) return kServices.entries.toList();
    return kServices.entries.where((e) => e.value.title.toLowerCase().contains(q) || e.key.contains(q)).toList();
  }

  void _push(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w));

  Widget _person(String name, String vpa, {String? uid}) => InkWell(
        onTap: () => _push(PayScreen(payee: UpiPayee(vpa: vpa, name: name))),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          child: Row(children: [
            CircleAvatar(radius: 22, backgroundColor: kPrimary.withValues(alpha: 0.14), child: Text(name.isEmpty ? '?' : name[0].toUpperCase(), style: const TextStyle(color: kPrimary, fontWeight: FontWeight.w800, fontSize: 18))),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              Text(vpa, style: TextStyle(fontSize: 13, color: context.muted)),
            ])),
            if (uid != null)
              IconButton(
                icon: const Icon(Icons.chat_bubble_outline, color: kPrimary),
                onPressed: () => _push(ChatScreen(otherUid: uid, otherName: name, otherVpa: vpa)),
              ),
          ]),
        ),
      );

  Widget _title(String t) => Padding(padding: const EdgeInsets.fromLTRB(16, 18, 16, 8), child: Text(t, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, letterSpacing: 0.8, color: context.muted)));

  @override
  Widget build(BuildContext context) {
    final q = _q;
    final svc = _services;
    return ListView(padding: const EdgeInsets.only(bottom: 120), children: [
      const Padding(padding: EdgeInsets.fromLTRB(20, 14, 20, 8), child: Text('Search', style: TextStyle(fontSize: 32, fontWeight: FontWeight.w800))),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: TextField(
          controller: _c,
          onChanged: _onChanged,
          decoration: InputDecoration(
            hintText: 'Search people, UPI ID, bills, recharge…',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: q.isEmpty ? null : IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() { _c.clear(); _users = []; })),
            filled: true,
            fillColor: context.greyBox,
            contentPadding: const EdgeInsets.symmetric(vertical: 16),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: BorderSide.none),
          ),
        ),
      ),
      if (_loading) const Padding(padding: EdgeInsets.fromLTRB(24, 6, 24, 0), child: LinearProgressIndicator()),
      if (q.isEmpty) ...[
        _title('TRY SEARCHING'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Wrap(spacing: 8, runSpacing: 0, children: [
            for (final c in _chips)
              ActionChip(
                label: Text(c),
                onPressed: () {
                  _c.text = c;
                  _onChanged(c);
                },
              ),
          ]),
        ),
        if (_recent.isNotEmpty) ...[
          _title('RECENT PEOPLE'),
          SizedBox(
            height: 92,
            child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 10), children: [
              for (final t in _recent)
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => _push(PayScreen(payee: UpiPayee(vpa: t.vpa, name: t.name))),
                  child: Container(
                    width: 78,
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(children: [
                      CircleAvatar(radius: 27, backgroundColor: kPrimary.withValues(alpha: 0.14), child: Text(t.name.isEmpty ? '?' : t.name[0].toUpperCase(), style: const TextStyle(color: kPrimary, fontWeight: FontWeight.w800, fontSize: 20))),
                      const SizedBox(height: 6),
                      Text(t.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5)),
                    ]),
                  ),
                ),
            ]),
          ),
        ],
      ] else ...[
        if (_users.isNotEmpty) _title('PEOPLE'),
        for (final u in _users) _person(u['name'] ?? 'Payly user', u['upiId'], uid: u['uid']),
        if (RegExp(r'^\d{10}$').hasMatch(q) && _users.isEmpty && !_loading) _person('Pay $q', '$q@$kHandle'),
      ],
      if (svc.isNotEmpty) ...[
        _title(q.isEmpty ? 'POPULAR SERVICES' : 'SERVICES'),
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 4,
          mainAxisSpacing: 6,
          childAspectRatio: 0.82,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          children: [
            for (final e in svc)
              InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => _push(e.key == 'loan' ? const LoansScreen() : ServicePayScreen(spec: e.value)),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  IconBadge(e.value.icon, e.value.color, size: 52),
                  const SizedBox(height: 6),
                  Padding(padding: const EdgeInsets.symmetric(horizontal: 2), child: Text(e.value.title, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5))),
                ]),
              ),
          ],
        ),
      ],
      if (q.isNotEmpty && _users.isEmpty && svc.isEmpty && !_loading)
        Padding(padding: const EdgeInsets.all(40), child: Center(child: Text('No results for "$q"', style: TextStyle(color: context.muted)))),
    ]);
  }
}
