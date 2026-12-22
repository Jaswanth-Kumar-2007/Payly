import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services.dart';
import '../upi.dart';
import '../widgets.dart';
import 'pay.dart';

class AlertsTab extends StatelessWidget {
  final List<Map<String, dynamic>> items;
  const AlertsTab({super.key, required this.items});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<QueryDocumentSnapshot<Map<String, dynamic>>>>(
      stream: Db.incomingRequests(),
      builder: (context, snap) => _build(context, snap.data ?? const []),
    );
  }

  Widget _build(BuildContext context, List<QueryDocumentSnapshot<Map<String, dynamic>>> reqs) {
    const header = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [PageHeader(title: 'Alerts'), Padding(padding: EdgeInsets.fromLTRB(20, 0, 20, 8), child: Text('Alerts', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w800)))]);
    if (items.isEmpty && reqs.isEmpty) return const Column(children: [header, Expanded(child: Center(child: Text('No notifications', style: TextStyle(color: Colors.grey))))]);
    final sorted = [...items]..sort((a, b) {
        final x = (a['ts'] as Timestamp?)?.millisecondsSinceEpoch ?? 1 << 50;
        final y = (b['ts'] as Timestamp?)?.millisecondsSinceEpoch ?? 1 << 50;
        return y.compareTo(x);
      });
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [header, Expanded(child: ListView.separated(
      itemCount: reqs.length + sorted.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (_, i) {
        if (i < reqs.length) {
          final r = reqs[i].data();
          return ListTile(
            leading: const CircleAvatar(backgroundColor: Color(0xFFE0F7FA), child: Icon(Icons.request_page, color: Color(0xFF00ACC1))),
            title: Text('${r['fromName']} requested ${rupees(r['amount'])}'),
            subtitle: Text(r['note'] == '' ? r['fromVpa'] : '${r['note']}\n${r['fromVpa']}'),
            isThreeLine: r['note'] != '',
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(icon: const Icon(Icons.close, color: Colors.red), onPressed: () => Db.setRequestStatus(reqs[i].id, 'declined')),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(64, 36)),
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PayScreen(payee: UpiPayee(vpa: r['fromVpa'], name: r['fromName'], amount: r['amount'] / 100, note: r['note']), requestId: reqs[i].id))),
                child: const Text('Pay'),
              ),
            ]),
          );
        }
        final n = sorted[i - reqs.length];
        final ts = (n['ts'] as Timestamp?)?.toDate();
        return ListTile(
          leading: const CircleAvatar(child: Icon(Icons.notifications)),
          title: Text(n['title'] ?? ''),
          subtitle: Text('${n['body'] ?? ''}${ts == null ? '' : '\n${DateFormat('dd MMM, hh:mm a').format(ts)}'}'),
          isThreeLine: ts != null,
        );
      },
    ))]);
  }
}
