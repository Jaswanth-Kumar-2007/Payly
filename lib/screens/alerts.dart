import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services.dart';
import '../theme.dart';
import '../upi.dart';
import '../widgets.dart';
import 'pay.dart';

class AlertsTab extends StatefulWidget {
  final List<Map<String, dynamic>> items; // each has an 'id'
  final Set<String> readIds;
  final void Function(String id) onRead;
  final void Function(String id) onDelete;
  final VoidCallback onMarkAll;
  final VoidCallback onClearAll;
  const AlertsTab({super.key, required this.items, required this.readIds, required this.onRead, required this.onDelete, required this.onMarkAll, required this.onClearAll});

  @override
  State<AlertsTab> createState() => _AlertsTabState();
}

class _AlertsTabState extends State<AlertsTab> {
  // One stream for the tab's lifetime: creating it in build() made the list re-subscribe and flicker.
  late final Stream<List<QueryDocumentSnapshot<Map<String, dynamic>>>> _reqs = Db.incomingRequests();
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _last = const [];
  final _busy = <String>{};

  List<Map<String, dynamic>> get items => widget.items;
  Set<String> get readIds => widget.readIds;
  void Function(String id) get onRead => widget.onRead;
  void Function(String id) get onDelete => widget.onDelete;
  VoidCallback get onMarkAll => widget.onMarkAll;
  VoidCallback get onClearAll => widget.onClearAll;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<QueryDocumentSnapshot<Map<String, dynamic>>>>(
      stream: _reqs,
      builder: (context, snap) {
        if (snap.hasData) _last = snap.data!;
        return _build(context, _last.where((d) => !_busy.contains(d.id)).toList());
      },
    );
  }

  Future<void> _decline(String id) async {
    setState(() => _busy.add(id));
    try {
      await Db.setRequestStatus(id, 'declined');
    } catch (_) {
      if (mounted) setState(() => _busy.remove(id));
    }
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
        int ms(dynamic t) => t is Timestamp ? t.millisecondsSinceEpoch : (t is int ? t : 1 << 50);
        final x = ms(a['ts']);
        final y = ms(b['ts']);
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
        IconButton(icon: const Icon(Icons.close, color: Colors.red), onPressed: () => _decline(doc.id)),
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
    final rawTs = n['ts'];
    final ts = rawTs is Timestamp ? rawTs.toDate() : (rawTs is int ? DateTime.fromMillisecondsSinceEpoch(rawTs) : null);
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
