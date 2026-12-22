import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../budget_store.dart';
import '../services.dart';
import '../theme.dart';

/// Spending categories, derived from each payment (no manual tagging needed).
class BudgetCat {
  final String name;
  final IconData icon;
  final Color color;
  const BudgetCat(this.name, this.icon, this.color);
}

const kBudgetCats = <BudgetCat>[
  BudgetCat('Bills & recharge', Icons.receipt_long, Color(0xFF1E88E5)),
  BudgetCat('Loans & EMI', Icons.payments, Color(0xFF6D4C41)),
  BudgetCat('Insurance & investing', Icons.trending_up, Color(0xFF43A047)),
  BudgetCat('Travel', Icons.directions_bus, Color(0xFF3949AB)),
  BudgetCat('Sent to people', Icons.people_alt, Color(0xFFE8590C)),
  BudgetCat('Other UPI apps', Icons.account_balance, Color(0xFF8E24AA)),
  BudgetCat('Other', Icons.category, Color(0xFF78909C)),
];

BudgetCat budgetCatOf(TxItem t) {
  if (!t.virtual) return kBudgetCats[5];
  final s = (t.service ?? '').toLowerCase();
  if (s.isEmpty) return kBudgetCats[4];
  if (s.contains('loan')) return kBudgetCats[1];
  if (s.contains('insur') || s.contains('fund')) return kBudgetCats[2];
  if (s.contains('travel') || s.contains('flight') || s.contains('bus') || s.contains('train') || s.contains('movie')) return kBudgetCats[3];
  if (s.contains('recharge') || s.contains('electric') || s.contains('gas') || s.contains('water') || s.contains('broadband') || s.contains('dth') || s.contains('fastag') || s.contains('bill')) return kBudgetCats[0];
  return kBudgetCats[6];
}

bool isBudgetSpend(TxItem t) => t.isOut && t.direction == 'sent' && t.status == 'success' && t.ts != null;

String _r(int paise) => rupees(paise).replaceAll('.00', '');

class BudgetScreen extends StatefulWidget {
  const BudgetScreen({super.key});
  @override
  State<BudgetScreen> createState() => _BudgetScreenState();
}

class _BudgetScreenState extends State<BudgetScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  bool get _isNow => _month.year == DateTime.now().year && _month.month == DateTime.now().month;

  void _set({int? monthly, Map<String, int>? cats}) {
    BudgetStore.save(monthly: monthly, cats: cats);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Budget saved. Payly will alert you at 80% and 100%.'), duration: Duration(seconds: 3)));
  }

  Future<int?> _askAmount(String title, int current, {String hint = 'Amount in ₹'}) async {
    final c = TextEditingController(text: current > 0 ? (current ~/ 100).toString() : '');
    final v = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(prefixText: '₹ ', hintText: hint),
        ),
        actions: [
          if (current > 0) TextButton(onPressed: () => Navigator.pop(ctx, 0), child: const Text('Remove')),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              final n = int.tryParse(c.text.trim());
              Navigator.pop(ctx, n == null ? null : n * 100);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    return v;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Budget tracker')),
      body: ValueListenableBuilder<Map<String, dynamic>>(
        valueListenable: BudgetStore.data,
        builder: (context, _, _) => StreamBuilder<List<TxItem>>(
          stream: Db.transfersStream(),
          builder: (context, ts) => StreamBuilder<List<TxItem>>(
            stream: Db.externalStream(),
            builder: (context, es) {
              if (!ts.hasData && !es.hasData && !(ts.hasError || es.hasError)) return const PaylyLoader();
              final all = <TxItem>[...(ts.data ?? <TxItem>[]), ...(es.data ?? <TxItem>[])].where(isBudgetSpend).toList();
              return _body(all, BudgetStore.monthly, BudgetStore.cats);
            },
          ),
        ),
      ),
    );
  }

  Widget _body(List<TxItem> all, int monthly, Map<String, int> limits) {
    bool inMonth(TxItem t, DateTime m) => t.ts!.year == m.year && t.ts!.month == m.month;
    final mine = all.where((t) => inMonth(t, _month)).toList()..sort((a, b) => b.ts!.compareTo(a.ts!));
    final spent = mine.fold<int>(0, (a, t) => a + t.paise);
    final byCat = <BudgetCat, int>{};
    for (final t in mine) {
      byCat[budgetCatOf(t)] = (byCat[budgetCatOf(t)] ?? 0) + t.paise;
    }
    final ratio = monthly > 0 ? spent / monthly : 0.0;
    final left = monthly - spent;
    final now = DateTime.now();
    final daysInMonth = DateUtils.getDaysInMonth(_month.year, _month.month);
    final daysLeft = _isNow ? daysInMonth - now.day + 1 : 0;

    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
      _monthBar(),
      const SizedBox(height: 12),
      FadeSlide(child: monthly <= 0 ? _setup() : _hero(spent, monthly, ratio, left, daysLeft)),
      if (monthly > 0 && ratio >= 0.8) FadeSlide(index: 1, child: _warning(ratio, left)),
      const SizedBox(height: 18),
      FadeSlide(index: 2, child: _section('Where your money goes')),
      FadeSlide(index: 2, child: _categories(byCat, spent, limits)),
      const SizedBox(height: 18),
      FadeSlide(index: 3, child: _section('Last 6 months')),
      FadeSlide(index: 3, child: _history(all, monthly)),
      const SizedBox(height: 18),
      FadeSlide(index: 4, child: _section('Biggest payments this month')),
      FadeSlide(index: 4, child: _top(mine)),
    ]);
  }

  Widget _section(String t) => Padding(padding: const EdgeInsets.only(bottom: 10, left: 2), child: Text(t, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)));

  Widget _monthBar() => Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        IconButton(onPressed: () => setState(() => _month = DateTime(_month.year, _month.month - 1)), icon: const Icon(Icons.chevron_left_rounded)),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
          decoration: BoxDecoration(color: context.soft, borderRadius: BorderRadius.circular(20)),
          child: Text(DateFormat('MMMM yyyy').format(_month), style: const TextStyle(fontWeight: FontWeight.w800, color: kPrimary)),
        ),
        IconButton(onPressed: _isNow ? null : () => setState(() => _month = DateTime(_month.year, _month.month + 1)), icon: const Icon(Icons.chevron_right_rounded)),
      ]);

  // ---------------------------------------------------------------- hero
  Widget _hero(int spent, int monthly, double ratio, int left, int daysLeft) {
    final color = ratio >= 1 ? const Color(0xFFFF6B6B) : (ratio >= 0.8 ? const Color(0xFFFFB74D) : const Color(0xFF69F0AE));
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: const LinearGradient(colors: [Color(0xFF7B3FE4), Color(0xFF3A1D86)], begin: Alignment.topLeft, end: Alignment.bottomRight),
        boxShadow: [BoxShadow(color: kPrimary.withValues(alpha: 0.35), blurRadius: 20, offset: const Offset(0, 10))],
      ),
      child: Column(children: [
        Row(children: [
          SizedBox(
            width: 128,
            height: 128,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: ratio.clamp(0.0, 1.0)),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (_, v, _) => CustomPaint(
                painter: _RingPainter(v, color),
                child: Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text('${(ratio * 100).round()}%', style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800)),
                    const Text('used', style: TextStyle(color: Colors.white70, fontSize: 12)),
                  ]),
                ),
              ),
            ),
          ),
          const SizedBox(width: 20),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(left >= 0 ? 'Left to spend' : 'Over budget by', style: const TextStyle(color: Colors.white70, fontSize: 13)),
              Text(_r(left.abs()), style: TextStyle(color: left >= 0 ? Colors.white : const Color(0xFFFFB4B4), fontSize: 30, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Text('Spent ${_r(spent)} of ${_r(monthly)}', style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
            ]),
          ),
        ]),
        const SizedBox(height: 16),
        Row(children: [
          if (daysLeft > 0 && left > 0)
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
                child: Row(children: [
                  const Icon(Icons.wb_sunny_outlined, color: Colors.white70, size: 18),
                  const SizedBox(width: 8),
                  Expanded(child: Text('Safe to spend ${_r(left ~/ daysLeft)}/day for $daysLeft days', style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600))),
                ]),
              ),
            )
          else
            const Spacer(),
          const SizedBox(width: 10),
          GestureDetector(
            onTap: () async {
              final v = await _askAmount('Monthly budget', monthly);
              if (v != null) _set(monthly: v);
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
              child: const Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.edit, size: 16, color: kPrimary), SizedBox(width: 6), Text('Edit', style: TextStyle(color: kPrimary, fontWeight: FontWeight.w800))]),
            ),
          ),
        ]),
      ]),
    );
  }

  Widget _setup() => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: context.surface, borderRadius: BorderRadius.circular(24), border: Border.all(color: context.line)),
        child: Column(children: [
          const IconBadge(Icons.savings_rounded, kPrimary, size: 70),
          const SizedBox(height: 14),
          const Text('Set your monthly budget', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text('Payly tracks every payment against it and tells you how much is safe to spend each day.', textAlign: TextAlign.center, style: TextStyle(color: context.muted)),
          const SizedBox(height: 16),
          Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.center, children: [
            for (final v in [5000, 10000, 20000, 30000])
              ActionChip(label: Text('₹${NumberFormat.decimalPattern('en_IN').format(v)}'), onPressed: () => _set(monthly: v * 100)),
            ActionChip(
              avatar: const Icon(Icons.edit, size: 16),
              label: const Text('Custom'),
              onPressed: () async {
                final v = await _askAmount('Monthly budget', 0);
                if (v != null && v > 0) _set(monthly: v);
              },
            ),
          ]),
        ]),
      );

  Widget _warning(double ratio, int left) {
    final over = ratio >= 1;
    final c = over ? Colors.red : const Color(0xFFE08A00);
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(16), border: Border.all(color: c.withValues(alpha: 0.35))),
      child: Row(children: [
        Icon(over ? Icons.warning_rounded : Icons.info_rounded, color: c),
        const SizedBox(width: 12),
        Expanded(child: Text(over ? "You've crossed this month's budget. Try to hold off on non-essential spending." : "You've used ${(ratio * 100).round()}% of your budget. Only ${_r(left)} left.", style: TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: 13.5))),
      ]),
    );
  }

  // ---------------------------------------------------------------- categories
  Widget _categories(Map<BudgetCat, int> byCat, int spent, Map<String, int> limits) {
    final list = kBudgetCats.where((c) => (byCat[c] ?? 0) > 0 || (limits[c.name] ?? 0) > 0).toList()..sort((a, b) => (byCat[b] ?? 0).compareTo(byCat[a] ?? 0));
    if (list.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(color: context.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: context.line)),
        child: Center(child: Text('No spending this month yet', style: TextStyle(color: context.muted))),
      );
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
      decoration: BoxDecoration(color: context.surface, borderRadius: BorderRadius.circular(22), border: Border.all(color: context.line)),
      child: Column(children: [
        if (spent > 0)
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              height: 12,
              child: Row(children: [for (final c in list.where((c) => (byCat[c] ?? 0) > 0)) Expanded(flex: math.max(1, byCat[c]!), child: Container(color: c.color))]),
            ),
          ),
        const SizedBox(height: 10),
        for (final c in list) _catRow(c, byCat[c] ?? 0, spent, limits[c.name] ?? 0, limits),
        Padding(padding: const EdgeInsets.only(bottom: 10), child: Text('Tap a category to set a limit for it.', style: TextStyle(color: context.muted, fontSize: 12))),
      ]),
    );
  }

  Widget _catRow(BudgetCat c, int amt, int total, int limit, Map<String, int> limits) {
    final share = total > 0 ? amt / total : 0.0;
    final p = limit > 0 ? (amt / limit).clamp(0.0, 1.0) : share;
    final over = limit > 0 && amt > limit;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () async {
        final v = await _askAmount('${c.name} limit', limit, hint: 'Monthly limit in ₹');
        if (v != null) _set(cats: {...limits, c.name: v});
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(children: [
          IconBadge(c.icon, c.color, size: 42),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5))),
                Text(_r(amt), style: TextStyle(fontWeight: FontWeight.w800, color: over ? Colors.red : null)),
              ]),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: p),
                  duration: const Duration(milliseconds: 700),
                  curve: Curves.easeOutCubic,
                  builder: (_, v, _) => LinearProgressIndicator(value: v, minHeight: 7, backgroundColor: c.color.withValues(alpha: 0.14), color: over ? Colors.red : c.color),
                ),
              ),
              const SizedBox(height: 3),
              Text(limit > 0 ? (over ? 'Over limit of ${_r(limit)}' : '${_r(limit - amt)} left of ${_r(limit)}') : '${(share * 100).round()}% of spending', style: TextStyle(fontSize: 11.5, color: over ? Colors.red : context.muted)),
            ]),
          ),
        ]),
      ),
    );
  }

  // ---------------------------------------------------------------- 6-month chart
  Widget _history(List<TxItem> all, int monthly) {
    final months = [for (var i = 5; i >= 0; i--) DateTime(_month.year, _month.month - i)];
    final totals = [for (final m in months) all.where((t) => t.ts!.year == m.year && t.ts!.month == m.month).fold<int>(0, (a, t) => a + t.paise)];
    final maxV = math.max(math.max(monthly, totals.fold<int>(0, math.max)), 1);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
      decoration: BoxDecoration(color: context.surface, borderRadius: BorderRadius.circular(22), border: Border.all(color: context.line)),
      child: SizedBox(
        height: 150,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (var i = 0; i < months.length; i++)
            Expanded(
              child: GestureDetector(
                onTap: () => setState(() => _month = months[i]),
                child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  Text(totals[i] == 0 ? '' : _short(totals[i]), style: TextStyle(fontSize: 10.5, color: context.muted)),
                  const SizedBox(height: 4),
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: totals[i] / maxV),
                    duration: Duration(milliseconds: 500 + i * 80),
                    curve: Curves.easeOutCubic,
                    builder: (_, v, _) => Container(
                      height: 90 * v + 4,
                      margin: const EdgeInsets.symmetric(horizontal: 8),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        color: months[i] == _month ? kPrimary : kPrimary.withValues(alpha: 0.28),
                        border: monthly > 0 && totals[i] > monthly ? Border.all(color: Colors.red, width: 1.5) : null,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(DateFormat('MMM').format(months[i]), style: TextStyle(fontSize: 11.5, fontWeight: months[i] == _month ? FontWeight.w800 : FontWeight.w500)),
                ]),
              ),
            ),
        ]),
      ),
    );
  }

  String _short(int paise) {
    final r = paise / 100;
    if (r >= 100000) return '₹${(r / 100000).toStringAsFixed(1)}L';
    if (r >= 1000) return '₹${(r / 1000).toStringAsFixed(r >= 10000 ? 0 : 1)}k';
    return '₹${r.round()}';
  }

  // ---------------------------------------------------------------- top payments
  Widget _top(List<TxItem> mine) {
    final top = [...mine]..sort((a, b) => b.paise.compareTo(a.paise));
    if (top.isEmpty) return Text('Nothing yet', style: TextStyle(color: context.muted));
    return Container(
      decoration: BoxDecoration(color: context.surface, borderRadius: BorderRadius.circular(22), border: Border.all(color: context.line)),
      child: Column(children: [
        for (final t in top.take(5))
          ListTile(
            leading: IconBadge(budgetCatOf(t).icon, budgetCatOf(t).color, size: 40),
            title: Text(t.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text('${budgetCatOf(t).name} • ${DateFormat('dd MMM').format(t.ts!)}', style: const TextStyle(fontSize: 12)),
            trailing: Text(_r(t.paise), style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
      ]),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double v;
  final Color color;
  _RingPainter(this.v, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final r = rect.deflate(9);
    final bg = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14
      ..color = Colors.white.withValues(alpha: 0.16);
    final fg = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(r, 0, math.pi * 2, false, bg);
    canvas.drawArc(r, -math.pi / 2, math.pi * 2 * v, false, fg);
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.v != v || o.color != color;
}
