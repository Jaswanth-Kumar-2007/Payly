import '../theme.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../services.dart';

/// Visible only to phone numbers listed in Firestore `admins/{+91XXXXXXXXXX}`.
/// Firestore rules enforce this server-side as well.
class AdminScreen extends StatelessWidget {
  const AdminScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Admin panel'),
          bottom: const TabBar(labelColor: Colors.white, unselectedLabelColor: Colors.white70, indicatorColor: Colors.white, tabs: [Tab(text: 'Users'), Tab(text: 'Loans'), Tab(text: 'Notify')]),
        ),
        body: const TabBarView(children: [_UsersTab(), _LoansTab(), _NotifyTab()]),
      ),
    );
  }
}

class _UsersTab extends StatelessWidget {
  const _UsersTab();

  Future<void> _adjust(BuildContext context, String uid, String name, int current) async {
    final amt = TextEditingController();
    final note = TextEditingController(text: 'Balance update by admin');
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(name),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('Current balance ${rupees(current)}'),
          const SizedBox(height: 12),
          TextField(controller: amt, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(prefixText: '₹ ', labelText: 'Amount', border: OutlineInputBorder())),
          const SizedBox(height: 8),
          TextField(controller: note, decoration: const InputDecoration(labelText: 'Note', border: OutlineInputBorder())),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          OutlinedButton(onPressed: () => Navigator.pop(ctx, 'debit'), child: const Text('Deduct')),
          FilledButton(onPressed: () => Navigator.pop(ctx, 'credit'), child: const Text('Add')),
        ],
      ),
    );
    final v = double.tryParse(amt.text.trim());
    if (action == null || v == null || v <= 0) return;
    final paise = (v * 100).round();
    if (action == 'debit' && paise > current) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Cannot deduct more than the balance')));
      return;
    }
    try {
      await Db.adminAdjust(uid, paise, action == 'credit', note.text.trim());
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Balance updated')));
    } catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: Db.fs.collection('users').snapshots(),
      builder: (context, users) {
        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: Db.fs.collection('wallets').snapshots(),
          builder: (context, wallets) {
            if (users.hasError || wallets.hasError) return Center(child: Text(friendlyError(users.error ?? wallets.error!)));
            if (!users.hasData || !wallets.hasData) return const PaylyLoader();
            final bal = {for (final w in wallets.data!.docs) w.id: (w.data()['balance'] ?? 0) as int};
            final list = users.data!.docs;
            return ListView.separated(
              itemCount: list.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (_, i) {
                final u = list[i].data();
                final b = bal[list[i].id] ?? 0;
                return ListTile(
                  title: Text(u['name'] ?? ''),
                  subtitle: Text('${u['upiId']}'),
                  trailing: Text(rupees(b), style: const TextStyle(fontWeight: FontWeight.bold)),
                  onTap: () => _adjust(context, list[i].id, u['name'] ?? '', b),
                );
              },
            );
          },
        );
      },
    );
  }
}

class _LoansTab extends StatelessWidget {
  const _LoansTab();
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: Db.fs.collection('loans').where('status', isEqualTo: 'pending').snapshots(),
      builder: (context, snap) {
        if (snap.hasError) return Center(child: Text(friendlyError(snap.error!)));
        if (!snap.hasData) return const PaylyLoader();
        final docs = snap.data!.docs;
        if (docs.isEmpty) return const Center(child: Text('No pending loan applications', style: TextStyle(color: Colors.black45)));
        return ListView(children: [
          for (final d in docs)
            Card(
              margin: const EdgeInsets.all(10),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${d['name']} (${d['vpa']})', style: const TextStyle(fontWeight: FontWeight.bold)),
                  Text('${rupees(d['amount'])} for ${d['months']} months • EMI ${rupees(d['emi'])}'),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(child: OutlinedButton(onPressed: () => Db.decideLoan(d.id, d['uid'], d['amount'], false), child: const Text('Reject'))),
                    const SizedBox(width: 8),
                    Expanded(child: FilledButton(onPressed: () => Db.decideLoan(d.id, d['uid'], d['amount'], true), child: const Text('Approve & credit'))),
                  ]),
                ]),
              ),
            ),
        ]);
      },
    );
  }
}

class _NotifyTab extends StatefulWidget {
  const _NotifyTab();
  @override
  State<_NotifyTab> createState() => _NotifyTabState();
}

class _NotifyTabState extends State<_NotifyTab> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  String _target = 'all';
  bool _busy = false;

  Future<void> _send() async {
    if (_title.text.trim().isEmpty) return;
    setState(() => _busy = true);
    try {
      await Db.sendNotification(_title.text.trim(), _body.text.trim(), _target);
      _title.clear();
      _body.clear();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Notification sent')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.all(16), children: [
      StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: Db.fs.collection('users').snapshots(),
        builder: (context, s) {
          final items = [
            const DropdownMenuItem(value: 'all', child: Text('All users')),
            ...?s.data?.docs.map((d) => DropdownMenuItem(value: d.id, child: Text('${d.data()['name']} (${d.data()['upiId']})'))),
          ];
          final value = items.any((e) => e.value == _target) ? _target : 'all';
          return DropdownButtonFormField<String>(
            initialValue: value,
            isExpanded: true,
            items: items,
            decoration: const InputDecoration(labelText: 'Send to', border: OutlineInputBorder()),
            onChanged: (v) => setState(() => _target = v ?? 'all'),
          );
        },
      ),
      const SizedBox(height: 12),
      TextField(controller: _title, decoration: const InputDecoration(labelText: 'Title', border: OutlineInputBorder())),
      const SizedBox(height: 12),
      TextField(controller: _body, maxLines: 3, decoration: const InputDecoration(labelText: 'Message', border: OutlineInputBorder())),
      const SizedBox(height: 16),
      FilledButton.icon(onPressed: _busy ? null : _send, icon: const Icon(Icons.send), label: const Text('Send notification')),
      const SizedBox(height: 8),
      const Text('Users with the app open see it as a pop-up at the top and in Alerts.', style: TextStyle(fontSize: 12, color: Colors.black54)),
    ]);
  }
}
