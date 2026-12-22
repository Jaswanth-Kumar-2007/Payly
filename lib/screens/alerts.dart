import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services.dart';
import '../theme.dart';
import '../upi.dart';
import '../widgets.dart';
import 'pay.dart';

class AlertsTab extends StatelessWidget {
  final List<Map<String, dynamic>> items; // each has an 'id'
  final Set<String> readIds;
  final void Function(String id) onRead;
  final void Function(String id) onDelete;
  final VoidCallback onMarkAll;
  final VoidCallback onClearAll;
  const AlertsTab({super.key, required this.items, required this.readIds, required this.onRead, required this.onDelete, required this.onMarkAll, required this.onClearAll});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<QueryDocumentSnapshot<Map<String, dynamic>>>>(
      stream: Db.incomingRequests(),
      builder: (context, snap) => _build(context, snap.data ?? const []),
    );
  }

  Widget _header(BuildContext context, int unread, bool any) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const PageHeader(title: 'Alerts'),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 8, 6),
          child: Row(children: [
            const Expanded(child: Text('Alerts', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w800))),
            if (any)
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert),
                onSelected: (v) => v == 'read' ? onMarkAll() : onClearAll(),
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'read', enabled: unread > 0, child: const ListTile(dense: true, leading: Icon(Icons.done_all), title: Text('Mark all as read'))),
                  const PopupMenuItem(value: 'clear', child: ListTile(dense: true, leading: Icon(Icons.delete_sweep_outlined), title: Text('Clear all'))),
                ],
              ),
          ]),
        ),
      ]);

  Widget _build(BuildContext context, List<QueryDocumentSnapshot<Map<String, dynamic>>> reqs) {
    final sorted = [...items]..sort((a, b) {
        final x = (a['ts'] as Timestamp?)?.millisecondsSinceEpoch ?? 1 << 50;
        final y = (b['ts'] as Timestamp?)?.millisecondsSinceEpoch ?? 1 << 50;
        return y.compareTo(x);
      });
    final unread = sorted.where((n) => !readIds.contains(n['id'])).length;
    final header = _header(context, unread, sorted.isNotEmpty);
    if (sorted.isEmpty && reqs.isEmpty) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        header,
        Expanded(
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const IconBadge(Icons.notifications_none_rounded, kPrimary, size: 72),
              const SizedBox(height: 14),
              const Text("You're all caught up", style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text('Payments, requests and messages show up here', style: TextStyle(color: context.muted)),
            ]),
          ),
        ),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      header,
      Expanded(
        child: ListView.builder(
          padding: const EdgeInsets.only(bottom: 110),
          itemCount: reqs.length + sorted.length,
          itemBuilder: (_, i) {
            if (i < reqs.length) return _request(context, reqs[i]);
            return _notification(context, sorted[i - reqs.length]);
          },
        ),
      ),
    ]);
  }

  Widget _request(BuildContext context, QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final r = doc.data();
    return ListTile(
      leading: const IconBadge(Icons.request_page, Color(0xFF00ACC1), size: 44),
      title: Text('${r['fromName']} requested ${rupees(r['amount'])}', style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(r['note'] == '' ? r['fromVpa'] : '${r['note']}\n${r['fromVpa']}'),
      isThreeLine: r['note'] != '',
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(icon: const Icon(Icons.close, color: Colors.red), onPressed: () => Db.setRequestStatus(doc.id, 'declined')),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(64, 36)),
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PayScreen(payee: UpiPayee(vpa: r['fromVpa'], name: r['fromName'], amount: r['amount'] / 100, note: r['note']), requestId: doc.id))),
          child: const Text('Pay'),
        ),
      ]),
    );
  }

  Widget _notification(BuildContext context, Map<String, dynamic> n) {
    final id = n['id'] as String;
    final unread = !readIds.contains(id);
    final ts = (n['ts'] as Timestamp?)?.toDate();
    final title = (n['title'] ?? '') as String;
    final isBudget = title.toLowerCase().contains('budget') || title.toLowerCase().contains('limit');
    return Dismissible(
      key: ValueKey('notif-$id'),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        color: Colors.red.withValues(alpha: 0.85),
        child: const Icon(Icons.delete_outline, color: Colors.white),
      ),
      onDismissed: (_) {
        onDelete(id);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Notification deleted')));
      },
      child: Container(
        color: unread ? kPrimary.withValues(alpha: context.isDark ? 0.14 : 0.06) : null,
        child: ListTile(
          onTap: unread ? () => onRead(id) : null,
          leading: Stack(clipBehavior: Clip.none, children: [
            IconBadge(isBudget ? Icons.savings_rounded : Icons.notifications_rounded, isBudget ? const Color(0xFF00A86B) : kPrimary, size: 44),
            if (unread) Positioned(right: -2, top: -2, child: Container(width: 12, height: 12, decoration: BoxDecoration(color: Colors.red, shape: BoxShape.circle, border: Border.all(color: context.surface, width: 2)))),
          ]),
          title: Text(title, style: TextStyle(fontWeight: unread ? FontWeight.w800 : FontWeight.w500)),
          subtitle: Text('${n['body'] ?? ''}${ts == null ? '' : '\n${DateFormat('dd MMM, hh:mm a').format(ts)}'}'),
          isThreeLine: ts != null,
          trailing: PopupMenuButton<String>(
            icon: Icon(Icons.more_vert, color: context.muted),
            onSelected: (v) => v == 'read' ? onRead(id) : onDelete(id),
            itemBuilder: (_) => [
              PopupMenuItem(value: 'read', enabled: unread, child: ListTile(dense: true, leading: Icon(unread ? Icons.done : Icons.done_all, color: unread ? null : Colors.green), title: Text(unread ? 'Mark as read' : 'Marked as read'))),
              const PopupMenuItem(value: 'delete', child: ListTile(dense: true, leading: Icon(Icons.delete_outline), title: Text('Delete'))),
            ],
          ),
        ),
      ),
    );
  }
}
