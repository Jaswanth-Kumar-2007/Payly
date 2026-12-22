import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../services.dart';
import '../theme.dart';
import 'confirm.dart';
import 'pay.dart';
import 'pin.dart';

/// NOTE: services are paid from the Payly wallet and recorded with a receipt. Fulfilment with
/// real operators (recharge, bills, tickets, policies) needs a provider API — see README.
const kVirtualNotice = 'Payly wallet payment. Service fulfilment is simulated in this version.';

class Offer {
  final int minRupees;
  final int pct;
  final int maxOffRupees;
  const Offer(this.minRupees, this.pct, this.maxOffRupees);
  String get label => '$pct% off on ₹$minRupees+ (max ₹$maxOffRupees)';
  int discountPaise(int paise) => paise >= minRupees * 100 ? min(paise * pct ~/ 100, maxOffRupees * 100) : 0;
}

class Plan {
  final int rupees;
  final String desc;
  const Plan(this.rupees, this.desc);
}

class ServiceSpec {
  final String title;
  final IconData icon;
  final Color color;
  final List<String> providers;
  final String idLabel;
  final int idLen; // 0 = any length >= 4
  final bool numeric;
  final List<Plan> plans;
  final bool fetchBill;
  final Offer? offer;
  const ServiceSpec(this.title, this.icon, this.color, this.providers, this.idLabel,
      {this.idLen = 0, this.numeric = true, this.plans = const [], this.fetchBill = false, this.offer});
}

const kServices = <String, ServiceSpec>{
  'recharge': ServiceSpec('Mobile recharge', Icons.smartphone, Color(0xFF1E88E5), ['Jio', 'Airtel', 'Vi', 'BSNL'], 'Mobile number',
      idLen: 10,
      plans: [Plan(19, '1 day • 1 GB'), Plan(99, '14 days • 6 GB'), Plan(199, '28 days • 1.5 GB/day'), Plan(299, '28 days • 2 GB/day'), Plan(499, '56 days • 1.5 GB/day'), Plan(749, '84 days • 2 GB/day')],
      offer: Offer(199, 5, 25)),
  'electricity': ServiceSpec('Electricity bill', Icons.bolt, Color(0xFFF9A825), ['State Electricity Board', 'Tata Power', 'Adani Electricity', 'BESCOM'], 'Consumer number',
      fetchBill: true, offer: Offer(500, 2, 20)),
  'loan': ServiceSpec('Loan repayment', Icons.payments, Color(0xFF6D4C41), ['KJK Loans', 'Bajaj Finance', 'HDFC Bank', 'SBI'], 'Loan account number'),
  'dth': ServiceSpec('DTH / Cable', Icons.tv, Color(0xFF8E24AA), ['Tata Play', 'Airtel Digital TV', 'Dish TV', 'Sun Direct'], 'Subscriber ID',
      plans: [Plan(200, '1 month • Basic pack'), Plan(350, '1 month • HD pack'), Plan(650, '2 months • HD pack'), Plan(1200, '4 months • Sports pack')]),
  'gas': ServiceSpec('Gas cylinder', Icons.local_fire_department, Color(0xFFE53935), ['Indane', 'HP Gas', 'Bharat Gas'], 'LPG ID / Consumer number', fetchBill: true),
  'water': ServiceSpec('Water bill', Icons.water_drop, Color(0xFF00ACC1), ['Municipal Corporation', 'Jal Board', 'Water Works'], 'Consumer number', fetchBill: true),
  'broadband': ServiceSpec('Broadband', Icons.wifi, Color(0xFF3949AB), ['ACT Fibernet', 'Airtel Xstream', 'JioFiber', 'BSNL Bharat Fibre'], 'Account / phone number',
      plans: [Plan(399, '30 days • 40 Mbps'), Plan(599, '30 days • 100 Mbps'), Plan(999, '30 days • 300 Mbps'), Plan(1499, '30 days • 1 Gbps')]),
  'fastag': ServiceSpec('FASTag', Icons.toll, Color(0xFF00897B), ['ICICI FASTag', 'HDFC FASTag', 'Paytm-style Wallet FASTag', 'SBI FASTag'], 'Vehicle number',
      numeric: false, plans: [Plan(200, 'Top-up'), Plan(500, 'Top-up'), Plan(1000, 'Top-up'), Plan(2000, 'Top-up')]),
};

String _ref(String prefix) => '$prefix${Random().nextInt(900000) + 100000}';

/// Shared "check balance → PIN → debit wallet → result" flow.
Future<void> runVirtualPayment(
  BuildContext context, {
  required int paise,
  required String service,
  required String provider,
  required String detail,
  required String resultTitle,
  String? loanId,
  bool closesLoan = false,
}) async {
  final bal = await Db.balance();
  if (!context.mounted) return;
  if (paise > bal) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Insufficient balance (${rupees(bal)}). Ask the admin to add money.')));
    return;
  }
  if (!await confirmPayment(context, paise: paise, toName: resultTitle, toVpa: provider.isEmpty ? 'service@$kHandle' : provider, note: detail, wallet: true, balance: bal) || !context.mounted) return;
  if (!await authorizeWithPin(context) || !context.mounted) return;
  try {
    final tid = await Db.payService(paise: paise, service: service, provider: provider, detail: detail, loanId: loanId, closesLoan: closesLoan);
    if (!context.mounted) return;
    Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => ReceiptScreen(success: true, paise: paise, title: resultTitle, subtitle: detail, txnId: Db.txnId(tid), note: '', bank: kBankName)));
  } catch (e) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
  }
}

class VirtualNotice extends StatelessWidget {
  const VirtualNotice({super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: const Row(children: [
          Icon(Icons.info_outline, size: 14, color: Colors.grey),
          SizedBox(width: 6),
          Expanded(child: Text(kVirtualNotice, style: TextStyle(fontSize: 11, color: Colors.grey))),
        ]),
      );
}

// ------------------------------------------------------- recharge & bills

class ServicePayScreen extends StatefulWidget {
  final ServiceSpec spec;
  const ServicePayScreen({super.key, required this.spec});
  @override
  State<ServicePayScreen> createState() => _ServicePayScreenState();
}

class _ServicePayScreenState extends State<ServicePayScreen> {
  late String _provider = widget.spec.providers.first;
  final _id = TextEditingController();
  final _amount = TextEditingController();
  int? _plan;
  bool _fetched = false;

  ServiceSpec get s => widget.spec;
  int get _paise => ((double.tryParse(_amount.text.trim()) ?? 0) * 100).round();
  int get _discount => s.offer?.discountPaise(_paise) ?? 0;

  void _toast(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  bool _validId() {
    final v = _id.text.trim();
    if (s.idLen > 0) return v.length == s.idLen;
    return v.length >= 4;
  }

  void _fetch() {
    if (!_validId()) return _toast('Enter a valid ${s.idLabel.toLowerCase()}');
    // Virtual bill: a stable amount derived from the consumer number.
    final h = _id.text.trim().codeUnits.fold(7, (a, b) => (a * 31 + b) % 100000);
    final due = 150 + (h % 1850);
    setState(() {
      _amount.text = '$due.00';
      _fetched = true;
    });
  }

  Future<void> _pay() async {
    if (!_validId()) return _toast('Enter a valid ${s.idLabel.toLowerCase()}');
    if (_paise <= 0) return _toast(s.fetchBill ? 'Fetch the bill first' : 'Enter or choose an amount');
    final payable = _paise - _discount;
    await runVirtualPayment(context,
        paise: payable,
        service: s.title,
        provider: _provider,
        detail: '${s.idLabel}: ${_id.text.trim()}${_discount > 0 ? ' • Offer applied −${rupees(_discount)}' : ''}',
        resultTitle: '${s.title} • $_provider');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(s.title)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        FadeSlide(
          child: Row(children: [
            IconBadge(s.icon, s.color, size: 56),
            const SizedBox(width: 12),
            Expanded(child: Text(s.title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
          ]),
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          initialValue: _provider,
          decoration: const InputDecoration(labelText: 'Provider'),
          items: [for (final p in s.providers) DropdownMenuItem(value: p, child: Text(p))],
          onChanged: (v) => setState(() => _provider = v ?? _provider),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _id,
          keyboardType: s.numeric ? TextInputType.number : TextInputType.text,
          textCapitalization: TextCapitalization.characters,
          maxLength: s.idLen > 0 ? s.idLen : 20,
          onChanged: (_) => setState(() => _fetched = false),
          decoration: InputDecoration(labelText: s.idLabel, counterText: ''),
        ),
        if (s.plans.isNotEmpty) ...[
          const SizedBox(height: 12),
          const Text('Choose a plan / amount', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          for (var i = 0; i < s.plans.length; i++)
            Card(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: _plan == i ? s.color : Colors.transparent, width: 2)),
              child: ListTile(
                title: Text('₹${s.plans[i].rupees}', style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(s.plans[i].desc),
                trailing: _plan == i ? Icon(Icons.check_circle, color: s.color) : null,
                onTap: () => setState(() {
                  _plan = i;
                  _amount.text = '${s.plans[i].rupees}.00';
                }),
              ),
            ),
        ] else ...[
          const SizedBox(height: 12),
          if (s.fetchBill)
            OutlinedButton.icon(onPressed: _fetch, icon: const Icon(Icons.search), label: Text(_fetched ? 'Bill fetched' : 'Fetch bill'))
          else
            TextField(controller: _amount, onChanged: (_) => setState(() {}), keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(prefixText: '₹ ', labelText: 'Amount')),
          if (s.fetchBill && _fetched) Card(child: ListTile(leading: const Icon(Icons.receipt_long), title: const Text('Bill amount due'), trailing: Text(rupees(_paise), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)))),
        ],
        if (s.offer != null) ...[
          const SizedBox(height: 8),
          Row(children: [
            const Icon(Icons.local_offer, size: 16, color: Colors.green),
            const SizedBox(width: 6),
            Expanded(child: Text('Offer: ${s.offer!.label}', style: const TextStyle(color: Colors.green, fontSize: 12.5))),
          ]),
        ],
        if (_discount > 0) Padding(padding: const EdgeInsets.only(top: 6), child: Text('You save ${rupees(_discount)} — pay ${rupees(_paise - _discount)}', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.green))),
        const SizedBox(height: 16),
        const VirtualNotice(),
        const SizedBox(height: 12),
        FilledButton(onPressed: _pay, child: Text(_paise > 0 ? 'Pay ${rupees(_paise - _discount)}' : 'Pay')),
      ]),
    );
  }
}

// ------------------------------------------------------- loans

class LoansScreen extends StatefulWidget {
  const LoansScreen({super.key});
  @override
  State<LoansScreen> createState() => _LoansScreenState();
}

class _LoansScreenState extends State<LoansScreen> {
  double _amount = 20000;
  int _months = 12;
  static const _rate = 12.0; // % p.a., virtual

  int get _emi {
    final r = _rate / 12 / 100;
    final p = _amount;
    final e = p * r * pow(1 + r, _months) / (pow(1 + r, _months) - 1);
    return (e * 100).round();
  }

  Future<void> _apply() async {
    await Db.applyLoan(paise: (_amount * 100).round(), months: _months, emiPaise: _emi, name: Session.name);
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Loan application sent to admin for approval')));
  }

  Widget _loanCard(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data();
    final status = (d['status'] ?? 'pending') as String;
    final emi = (d['emi'] ?? 0) as int;
    final months = (d['months'] ?? 0) as int;
    final total = emi * months;
    final paid = ((d['paid'] ?? 0) as num).toInt();
    final left = (total - paid).clamp(0, total);
    final active = status == 'approved' && left > 0;
    final color = status == 'approved' ? Colors.green : (status == 'closed' ? Colors.blueGrey : (status == 'rejected' ? Colors.red : Colors.orange));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            IconBadge(status == 'approved' ? Icons.check_circle : (status == 'closed' ? Icons.verified : (status == 'rejected' ? Icons.cancel : Icons.hourglass_top)), color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(rupees(d['amount']), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                Text('$months months • EMI ${rupees(emi)}', style: const TextStyle(color: Colors.grey, fontSize: 13)),
              ]),
            ),
            Text(status.toUpperCase(), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: color)),
          ]),
          if (status == 'approved' || status == 'closed') ...[
            const SizedBox(height: 12),
            ClipRRect(borderRadius: BorderRadius.circular(6), child: LinearProgressIndicator(value: total == 0 ? 0 : paid / total, minHeight: 8, color: Colors.green)),
            const SizedBox(height: 6),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text('Repaid ${rupees(paid)}', style: const TextStyle(fontSize: 12.5)),
              Text(left == 0 ? 'Fully repaid' : 'Outstanding ${rupees(left)}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
            ]),
          ],
          if (active) ...[
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: FilledButton(onPressed: () => _repay(doc.id, left < emi ? left : emi, left, total), child: Text('Pay EMI ${rupees(left < emi ? left : emi)}'))),
              const SizedBox(width: 8),
              OutlinedButton(onPressed: () => _repayOther(doc.id, left, total), child: const Text('Other amount')),
            ]),
          ],
        ]),
      ),
    );
  }

  Future<void> _repay(String loanId, int paise, int left, int total) => runVirtualPayment(context,
      paise: paise,
      service: 'Loan repayment',
      provider: 'KJK Loans',
      detail: 'Loan ${loanId.substring(0, 6).toUpperCase()}',
      resultTitle: 'Loan repayment • KJK Loans',
      loanId: loanId,
      closesLoan: paise >= left);

  Future<void> _repayOther(String loanId, int left, int total) async {
    final c = TextEditingController();
    final v = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Repay amount'),
        content: TextField(controller: c, autofocus: true, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(prefixText: '₹ ', helperText: 'Outstanding ${rupees(left)}')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ((double.tryParse(c.text.trim()) ?? 0) * 100).round()), child: const Text('Continue')),
        ],
      ),
    );
    if (v == null || !mounted) return;
    if (v <= 0 || v > left) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(v <= 0 ? 'Enter a valid amount' : 'You only owe ${rupees(left)}')));
      return;
    }
    await _repay(loanId, v, left, total);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Loans')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Instant personal loan', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 12),
              Text('Amount: ${rupees(_amount * 100)}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: kPrimary)),
              Slider(value: _amount, min: 5000, max: 100000, divisions: 19, label: rupees(_amount * 100), onChanged: (v) => setState(() => _amount = v)),
              Text('Tenure: $_months months'),
              Slider(value: _months.toDouble(), min: 3, max: 36, divisions: 11, label: '$_months', onChanged: (v) => setState(() => _months = v.round())),
              const Divider(),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [const Text('Monthly EMI'), Text(rupees(_emi), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18))]),
              Text('Interest ${_rate.toStringAsFixed(0)}% p.a.', style: const TextStyle(color: Colors.grey, fontSize: 12)),
              const SizedBox(height: 12),
              FilledButton(onPressed: _apply, child: const Text('Apply for loan')),
            ]),
          ),
        ),
        const SizedBox(height: 8),
        const VirtualNotice(),
        const Padding(padding: EdgeInsets.fromLTRB(4, 16, 4, 8), child: Text('My applications', style: TextStyle(fontWeight: FontWeight.bold))),
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: Db.fs.collection('loans').where('uid', isEqualTo: Db.uid).snapshots(),
          builder: (context, snap) {
            final docs = snap.data?.docs ?? [];
            if (docs.isEmpty) return const Padding(padding: EdgeInsets.all(8), child: Text('No applications yet', style: TextStyle(color: Colors.grey)));
            return Column(children: [
              for (final d in docs) _loanCard(d),
            ]);
          },
        ),
      ]),
    );
  }
}



// ------------------------------------------------------- insurance & mutual funds

class _Product {
  final String name, desc;
  final int rupees;
  final IconData icon;
  final Color color;
  const _Product(this.name, this.desc, this.rupees, this.icon, this.color);
}

class ProductsScreen extends StatelessWidget {
  final String service; // 'Insurance' | 'Mutual funds'
  const ProductsScreen({super.key, required this.service});

  static const _insurance = [
    _Product('Health Shield', 'Cover ₹5 lakh • monthly premium', 499, Icons.health_and_safety, Color(0xFFE53935)),
    _Product('Bike Secure', 'Own-damage + third party • annual', 1299, Icons.two_wheeler, Color(0xFF1E88E5)),
    _Product('Travel Safe', 'Trip cover up to ₹2 lakh', 299, Icons.flight_takeoff, Color(0xFF00897B)),
    _Product('Term Life', 'Cover ₹50 lakh • monthly premium', 899, Icons.favorite, Color(0xFF8E24AA)),
  ];
  static const _funds = [
    _Product('KJK Liquid Fund', 'Low risk • avg 5.8% p.a.', 100, Icons.water, Color(0xFF00ACC1)),
    _Product('KJK Index 50', 'Medium risk • tracks top 50 stocks', 500, Icons.show_chart, Color(0xFF43A047)),
    _Product('KJK Flexi Cap', 'High risk • long-term growth', 500, Icons.trending_up, Color(0xFFEF6C00)),
    _Product('KJK Tax Saver', 'ELSS • 3-year lock-in', 1000, Icons.savings, Color(0xFF6D4C41)),
  ];

  Future<void> _buy(BuildContext context, _Product p) async {
    final isFund = service == 'Mutual funds';
    final c = TextEditingController(text: '${p.rupees}');
    final amt = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(p.name),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(p.desc),
          const SizedBox(height: 12),
          TextField(
            controller: c,
            enabled: isFund,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(prefixText: '₹ ', labelText: isFund ? 'Invest amount (min ₹${p.rupees})' : 'Premium'),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, int.tryParse(c.text.trim())), child: Text(isFund ? 'Invest' : 'Buy')),
        ],
      ),
    );
    if (amt == null || amt < p.rupees || !context.mounted) return;
    await runVirtualPayment(context,
        paise: amt * 100, service: service, provider: p.name, detail: isFund ? 'Investment' : 'Policy ref ${_ref('POL')}', resultTitle: p.name);
  }

  @override
  Widget build(BuildContext context) {
    final items = service == 'Insurance' ? _insurance : _funds;
    return Scaffold(
      appBar: AppBar(title: Text(service)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        for (var i = 0; i < items.length; i++)
          FadeSlide(
            index: i,
            child: Card(
              child: ListTile(
                contentPadding: const EdgeInsets.all(12),
                leading: IconBadge(items[i].icon, items[i].color, size: 52),
                title: Text(items[i].name, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(items[i].desc),
                trailing: FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(80, 38)),
                  onPressed: () => _buy(context, items[i]),
                  child: Text(service == 'Insurance' ? '₹${items[i].rupees}' : 'Invest'),
                ),
              ),
            ),
          ),
        const VirtualNotice(),
        const Padding(padding: EdgeInsets.fromLTRB(4, 20, 4, 8), child: Text('My purchases', style: TextStyle(fontWeight: FontWeight.bold))),
        StreamBuilder<List<TxItem>>(
          stream: Db.transfersStream(),
          builder: (context, snap) {
            final mine = (snap.data ?? []).where((t) => t.service == service).toList();
            if (mine.isEmpty) return const Padding(padding: EdgeInsets.all(8), child: Text('Nothing yet', style: TextStyle(color: Colors.grey)));
            final total = mine.fold<int>(0, (a, t) => a + t.paise);
            return Column(children: [
              Card(child: ListTile(leading: const Icon(Icons.account_balance_wallet), title: Text(service == 'Insurance' ? 'Total premiums paid' : 'Total invested'), trailing: Text(rupees(total), style: const TextStyle(fontWeight: FontWeight.bold)))),
              for (final t in mine) ListTile(dense: true, title: Text(t.name.split(' • ').last), subtitle: Text(t.note), trailing: Text(rupees(t.paise))),
            ]);
          },
        ),
      ]),
    );
  }
}

// ------------------------------------------------------- travel & transit

class TravelScreen extends StatefulWidget {
  const TravelScreen({super.key});
  @override
  State<TravelScreen> createState() => _TravelScreenState();
}

class _TravelScreenState extends State<TravelScreen> {
  static const _modes = {
    'Bus': (Icons.directions_bus, Color(0xFFEF6C00), 250, 700),
    'Train': (Icons.train, Color(0xFF1E88E5), 300, 1400),
    'Flight': (Icons.flight, Color(0xFF8E24AA), 2500, 6500),
    'Metro': (Icons.subway, Color(0xFF00897B), 20, 60),
  };
  String _mode = 'Bus';
  final _from = TextEditingController();
  final _to = TextEditingController();
  int _pax = 1;
  DateTime _date = DateTime.now().add(const Duration(days: 1));

  int get _fare {
    final m = _modes[_mode]!;
    final key = '${_from.text.trim().toLowerCase()}>${_to.text.trim().toLowerCase()}';
    final h = key.codeUnits.fold(11, (a, b) => (a * 31 + b) % 100000);
    return (m.$3 + h % (m.$4 - m.$3 + 1)) * _pax * 100;
  }

  bool get _ready => _from.text.trim().isNotEmpty && _to.text.trim().isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final color = _modes[_mode]!.$2;
    return Scaffold(
      appBar: AppBar(title: const Text('Travel & transit')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
          for (final e in _modes.entries)
            GestureDetector(
              onTap: () => setState(() => _mode = e.key),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(color: _mode == e.key ? e.value.$2 : Colors.white, borderRadius: BorderRadius.circular(16)),
                child: Column(children: [
                  Icon(e.value.$1, color: _mode == e.key ? Colors.white : e.value.$2),
                  Text(e.key, style: TextStyle(fontSize: 12, color: _mode == e.key ? Colors.white : Colors.black87)),
                ]),
              ),
            ),
        ]),
        const SizedBox(height: 16),
        TextField(controller: _from, onChanged: (_) => setState(() {}), textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'From', prefixIcon: Icon(Icons.trip_origin))),
        const SizedBox(height: 12),
        TextField(controller: _to, onChanged: (_) => setState(() {}), textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'To', prefixIcon: Icon(Icons.location_on))),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              icon: const Icon(Icons.calendar_today),
              label: Text('${_date.day}/${_date.month}/${_date.year}'),
              onPressed: () async {
                final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 120)));
                if (d != null) setState(() => _date = d);
              },
            ),
          ),
          const SizedBox(width: 12),
          IconButton.outlined(onPressed: _pax > 1 ? () => setState(() => _pax--) : null, icon: const Icon(Icons.remove)),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text('$_pax pax', style: const TextStyle(fontWeight: FontWeight.bold))),
          IconButton.outlined(onPressed: _pax < 6 ? () => setState(() => _pax++) : null, icon: const Icon(Icons.add)),
        ]),
        const SizedBox(height: 16),
        if (_ready)
          Card(
            color: color.withValues(alpha: 0.08),
            child: ListTile(
              leading: IconBadge(_modes[_mode]!.$1, color),
              title: Text('$_mode • ${_from.text.trim()} → ${_to.text.trim()}'),
              subtitle: Text('$_pax passenger(s)'),
              trailing: Text(rupees(_fare), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
            ),
          ),
        const SizedBox(height: 8),
        const VirtualNotice(),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: !_ready
              ? null
              : () => runVirtualPayment(context,
                  paise: _fare,
                  service: 'Travel & transit',
                  provider: _mode,
                  detail: '${_from.text.trim()} → ${_to.text.trim()} • ${_date.day}/${_date.month}/${_date.year} • $_pax pax • PNR ${_ref('PNR')}',
                  resultTitle: '$_mode ticket'),
          child: Text(_ready ? 'Book & pay ${rupees(_fare)}' : 'Enter route'),
        ),
      ]),
    );
  }
}

// ------------------------------------------------------- offers & rewards

class OffersScreen extends StatelessWidget {
  const OffersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Offers & rewards')),
      body: StreamBuilder<List<TxItem>>(
        stream: Db.transfersStream(),
        builder: (context, snap) {
          final spent = (snap.data ?? []).where((t) => t.isOut && t.direction == 'sent').fold<int>(0, (a, t) => a + t.paise);
          final points = spent ~/ 1000; // 1 point per ₹10
          final tier = points >= 1000 ? 'Gold' : (points >= 300 ? 'Silver' : 'Bronze');
          final tierColor = points >= 1000 ? const Color(0xFFFFB300) : (points >= 300 ? const Color(0xFF90A4AE) : const Color(0xFFA1887F));
          return ListView(padding: const EdgeInsets.all(16), children: [
            StreamBuilder<int>(
              stream: Db.rewardTotal(),
              builder: (_, r) => Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), gradient: const LinearGradient(colors: [Color(0xFFFFB300), Color(0xFFFF7A00)])),
                child: Row(children: [
                  const Glyph3D(Icons.card_giftcard_rounded, Colors.white, size: 38, depth: Color(0xFF8A3B00)),
                  const SizedBox(width: 16),
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Cashback earned', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                    Text(rupees(r.data ?? 0), style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800)),
                    const Text('Random cashback on wallet payments of ₹10+', style: TextStyle(color: Colors.white70, fontSize: 11.5)),
                  ]),
                ]),
              ),
            ),
            FadeSlide(
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(gradient: kHeaderGradient, borderRadius: BorderRadius.circular(20)),
                child: Row(children: [
                  Icon(Icons.workspace_premium, size: 56, color: tierColor),
                  const SizedBox(width: 16),
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('$tier member', style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                    Text('$points reward points', style: const TextStyle(color: Colors.white70)),
                    const Text('Earn 1 point for every ₹10 you spend', style: TextStyle(color: Colors.white54, fontSize: 11)),
                  ]),
                ]),
              ),
            ),
            const Padding(padding: EdgeInsets.fromLTRB(4, 20, 4, 8), child: Text('Active offers (applied automatically at payment)', style: TextStyle(fontWeight: FontWeight.bold))),
            for (final s in kServices.values.where((s) => s.offer != null))
              Card(child: ListTile(leading: IconBadge(s.icon, s.color), title: Text(s.title), subtitle: Text(s.offer!.label), trailing: const Icon(Icons.local_offer, color: Colors.green))),
          ]);
        },
      ),
    );
  }
}
