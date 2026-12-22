import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services.dart';
import '../theme.dart';
import '../upi.dart';
import '../widgets.dart';
import 'budget.dart';
import 'my_qr.dart';
import 'pay.dart';
import 'pin.dart';
import 'scan.dart';
import 'send_money.dart';
import 'splitter.dart';
import 'virtual_services.dart';

class HomeTab extends StatefulWidget {
  final void Function(int) onTab;
  const HomeTab({super.key, required this.onTab});
  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  bool _show = false;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (mounted && (p.getBool('show_balance') ?? false)) setState(() => _show = true);
    });
  }
  bool _more = false;

  void _push(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w));
  void _service(String key) => _push(key == 'loan' ? const LoansScreen() : ServicePayScreen(spec: kServices[key]!));

  Future<void> _checkBalance() => showBalance(context);

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: ListView(padding: const EdgeInsets.only(bottom: 110), children: [
        _hero(),
        Container(
          transform: Matrix4.translationValues(0, -26, 0),
          decoration: BoxDecoration(color: context.surface, borderRadius: const BorderRadius.vertical(top: Radius.circular(28))),
          padding: const EdgeInsets.fromLTRB(18, 22, 18, 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            FadeSlide(index: 0, child: _transfers()),
            const SizedBox(height: 18),
            FadeSlide(index: 1, child: _promos()),
            FadeSlide(index: 2, child: _recent()),
            const SizedBox(height: 22),
            FadeSlide(index: 3, child: _bills()),
            const SizedBox(height: 22),
            FadeSlide(index: 4, child: _moreFromPayly()),
            const SizedBox(height: 14),
            const VirtualNotice(),
          ]),
        ),
      ]),
    );
  }

  // ------------------------------------------------------------ hero
  Widget _hero() {
    return Container(
      decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF0F0724), Color(0xFF2B1166)], begin: Alignment.topCenter, end: Alignment.bottomCenter)),
      padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 10, 20, 52),
      child: Column(children: [
        Row(children: [
          const ProfileAvatar(onDark: true),
          const Spacer(),
          IconButton(icon: const Icon(Icons.help_outline, color: Colors.white, size: 28), onPressed: () => widget.onTab(3)),
        ]),
        const SizedBox(height: 4),
        StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: Db.walletDoc.snapshots(),
          builder: (context, snap) {
            final bal = (snap.data?.data()?['balance'] ?? 0) as int;
            return GestureDetector(
              onTap: () => setState(() => _show = !_show),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                decoration: BoxDecoration(color: Colors.white12, borderRadius: BorderRadius.circular(30)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.account_balance_wallet, color: Colors.white70, size: 16),
                  const SizedBox(width: 8),
                  AnimatedSwitcher(duration: const Duration(milliseconds: 200), child: Text(_show ? rupees(bal) : 'Wallet  ₹ ••••', key: ValueKey(_show), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600))),
                  const SizedBox(width: 8),
                  Icon(_show ? Icons.visibility : Icons.visibility_off, color: Colors.white54, size: 16),
                ]),
              ),
            );
          },
        ),
        const SizedBox(height: 22),
        // Scan & Pay card
        GestureDetector(
          onTap: () => _push(const ScanScreen()),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: const LinearGradient(colors: [Color(0xFF7B3FE4), Color(0xFF5B2EA6)], begin: Alignment.topLeft, end: Alignment.bottomRight),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.3), blurRadius: 18, offset: const Offset(0, 8))],
            ),
            child: Row(children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(18)),
                child: const Center(child: Glyph3D(Icons.qr_code_scanner, Colors.white, size: 30, depth: Color(0xFF2E1070))),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Scan & Pay', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                  SizedBox(height: 2),
                  Text('Scan any UPI QR code', style: TextStyle(color: Colors.white70, fontSize: 13.5)),
                ]),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22)),
                child: const Text('Scan QR', style: TextStyle(color: kPrimary, fontWeight: FontWeight.w800)),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: _heroCard(Icons.send_rounded, 'Send money', 'To UPI ID or mobile', () => _push(const SendMoneyScreen()))),
          const SizedBox(width: 12),
          Expanded(child: _heroCard(Icons.qr_code_2, 'Receive money', 'Show your QR code', () => _push(const MyQrScreen()))),
        ]),
      ]),
    );
  }

  Widget _heroCard(IconData icon, String title, String sub, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(18), border: Border.all(color: Colors.white12)),
          child: Row(children: [
            Glyph3D(icon, Colors.white, size: 24, depth: const Color(0xFF3A1D86)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14.5)),
                Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white60, fontSize: 11.5)),
              ]),
            ),
          ]),
        ),
      );

  // ------------------------------------------------------------ sections
  Widget _title(String t, {Widget? trailing}) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(children: [Expanded(child: Text(t, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700))), if (trailing != null) trailing]),
      );

  Widget _transfers() {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _title('Money Transfers',
          trailing: GestureDetector(
            onTap: () => _push(const PayToVpaScreen(byMobile: true, request: true)),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: BoxDecoration(color: const Color(0xFFFFF0E6), borderRadius: BorderRadius.circular(24)),
              child: const Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.request_page, size: 18, color: Color(0xFFE8590C)), SizedBox(width: 6), Text('Request money', style: TextStyle(color: Color(0xFFE8590C), fontWeight: FontWeight.w600))]),
            ),
          )),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: BigAction(icon: Icons.phone_android, label: 'To Mobile\nNumber', tag: 'Offers', onTap: () => _push(const SendMoneyScreen()))),
        Expanded(child: BigAction(icon: Icons.account_balance, label: 'To UPI ID', onTap: () => _push(const PayToVpaScreen()))),
        Expanded(child: BigAction(icon: Icons.account_balance_wallet, label: 'Payly\nWallet', onTap: () => setState(() => _show = true))),
        Expanded(child: BigAction(icon: Icons.currency_rupee, label: 'Check\nBalance', onTap: _checkBalance)),
      ]),
      const SizedBox(height: 18),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: BigAction(icon: Icons.call_split, label: 'Split\nMoney', onTap: () => _push(const SplitterScreen()))),
        Expanded(child: BigAction(icon: Icons.person_search, label: 'Find\nPeople', onTap: () => widget.onTab(1))),
        Expanded(child: BigAction(icon: Icons.receipt_long, label: 'History', onTap: () => widget.onTab(4))),
        Expanded(child: BigAction(icon: Icons.workspace_premium, label: 'Offers &\nRewards', onTap: () => _push(const OffersScreen()))),
      ]),
    ]);
  }

  Widget _promos() {
    Widget chip(IconData icon, Color c, String text, VoidCallback onTap) => GestureDetector(
          onTap: onTap,
          child: Container(
            width: 290,
            margin: const EdgeInsets.only(right: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: context.line), gradient: LinearGradient(colors: [c.withValues(alpha: 0.10), context.surface])),
            child: Row(children: [IconBadge(icon, c, size: 46), const SizedBox(width: 12), Expanded(child: Text(text, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)))]),
          ),
        );
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: SizedBox(
        height: 74,
        child: ListView(scrollDirection: Axis.horizontal, children: [
          chip(Icons.account_balance_wallet, const Color(0xFF6D4C41), 'Personal loan up to ₹1,00,000. Apply now', () => _push(const LoansScreen())),
          chip(Icons.percent, const Color(0xFF00A86B), '5% off on mobile recharge of ₹199+', () => _service('recharge')),
          chip(Icons.groups, const Color(0xFFEF6C00), 'Going out? Split the bill with friends', () => _push(const SplitterScreen())),
          chip(Icons.bolt, const Color(0xFFF9A825), 'Pay electricity bills in seconds', () => _service('electricity')),
        ]),
      ),
    );
  }

  Widget _recent() {
    return StreamBuilder<List<TxItem>>(
      stream: Db.transfersStream(),
      builder: (context, snap) {
        final seen = <String>{};
        final people = <TxItem>[];
        final list = [...(snap.data ?? [])]..sort((a, b) => (b.ts ?? DateTime.now()).compareTo(a.ts ?? DateTime.now()));
        for (final t in list) {
          if (t.service != null || t.direction == 'credit' || t.direction == 'debit') continue;
          if (seen.add(t.vpa)) people.add(t);
          if (people.length >= 8) break;
        }
        if (people.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _title('People'),
            SizedBox(
              height: 84,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (final t in people)
                  InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => _push(PayScreen(payee: UpiPayee(vpa: t.vpa, name: t.name))),
                    child: SizedBox(
                      width: 78,
                      child: Column(children: [
                        Hero(tag: 'avatar-${t.vpa}', child: CircleAvatar(radius: 27, backgroundColor: kPrimary.withValues(alpha: 0.12), child: Text(t.name.isEmpty ? '?' : t.name[0].toUpperCase(), style: const TextStyle(color: kPrimary, fontWeight: FontWeight.bold, fontSize: 20)))),
                        const SizedBox(height: 6),
                        Text(t.name.split(' ').first, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5)),
                      ]),
                    ),
                  ),
              ]),
            ),
          ]),
        );
      },
    );
  }

  static const _short = {
    'recharge': 'Mobile\nrecharge',
    'dth': 'DTH /\nCable',
    'electricity': 'Electricity',
    'gas': 'Gas\ncylinder',
    'water': 'Water\nbill',
    'broadband': 'Broadband',
    'fastag': 'FASTag',
    'loan': 'Loan\nrepayment',
  };

  Widget _tile(String key) {
    final s = kServices[key]!;
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () => _service(key),
      child: Column(children: [
        Container(
          height: 74,
          width: double.infinity,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [s.color.withValues(alpha: 0.20), s.color.withValues(alpha: 0.07)]),
            border: Border.all(color: s.color.withValues(alpha: 0.12)),
          ),
          child: Center(child: Glyph3D(s.icon, s.color, size: 34)),
        ),
        const SizedBox(height: 8),
        Text(_short[key] ?? s.title, textAlign: TextAlign.center, maxLines: 2, style: const TextStyle(fontSize: 12.5, height: 1.2, fontWeight: FontWeight.w500)),
      ]),
    );
  }

  Widget _bills() {
    const first = ['recharge', 'dth', 'electricity', 'gas'];
    const rest = ['water', 'broadband', 'fastag', 'loan'];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _title('Recharge & Bills'),
      Row(children: [for (final k in first) Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 5), child: _tile(k)))]),
      AnimatedSize(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOut,
        child: _more
            ? Padding(padding: const EdgeInsets.only(top: 14), child: Row(children: [for (final k in rest) Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 5), child: _tile(k)))]))
            : const SizedBox(width: double.infinity),
      ),
      const SizedBox(height: 14),
      Row(children: [
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(color: context.greyBox, borderRadius: BorderRadius.circular(14), border: Border.all(color: context.line)),
            child: const Row(children: [Expanded(child: Text('Pay all your bills in one place', style: TextStyle(fontSize: 15))), Icon(Icons.receipt_long, color: kPrimary)]),
          ),
        ),
        const SizedBox(width: 12),
        GestureDetector(
          onTap: () => setState(() => _more = !_more),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            decoration: BoxDecoration(color: context.greyBox, borderRadius: BorderRadius.circular(14), border: Border.all(color: context.line)),
            child: Row(children: [Text(_more ? 'Less' : 'More', style: const TextStyle(color: kPrimary, fontWeight: FontWeight.w700, fontSize: 16)), const SizedBox(width: 4), Icon(_more ? Icons.arrow_upward : Icons.arrow_forward, color: kPrimary, size: 20)]),
          ),
        ),
      ]),
    ]);
  }

  Widget _moreFromPayly() {
    Widget item(IconData icon, Color c, String label, VoidCallback onTap) => GestureDetector(
          onTap: onTap,
          child: SizedBox(
            width: 92,
            child: Column(children: [IconBadge(icon, c, size: 58), const SizedBox(height: 8), Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, height: 1.2))]),
          ),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _title('More from Payly'),
      SizedBox(
        height: 98,
        child: ListView(scrollDirection: Axis.horizontal, children: [
          item(Icons.savings_rounded, const Color(0xFF00A86B), 'Budget\ntracker', () => _push(const BudgetScreen())),
          item(Icons.account_balance_wallet, const Color(0xFF6D4C41), 'Loans', () => _push(const LoansScreen())),
          item(Icons.health_and_safety, const Color(0xFFE53935), 'Insurance', () => _push(const ProductsScreen(service: 'Insurance'))),
          item(Icons.trending_up, const Color(0xFF43A047), 'Mutual funds', () => _push(const ProductsScreen(service: 'Mutual funds'))),
          item(Icons.directions_bus, const Color(0xFF3949AB), 'Travel &\ntransit', () => _push(const TravelScreen())),
          item(Icons.local_offer, const Color(0xFFD81B60), 'Offers &\nrewards', () => _push(const OffersScreen())),
        ]),
      ),
    ]);
  }
}
