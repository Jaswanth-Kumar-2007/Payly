import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../main.dart';
import '../services.dart';
import '../theme.dart';
import '../upi.dart';
import 'pin.dart';
import 'pay.dart';

/// Real-time chat with a Payly user. Payments between the two appear as bubbles.
class ChatScreen extends StatefulWidget {
  final String otherUid, otherName, otherVpa;
  const ChatScreen({super.key, required this.otherUid, required this.otherName, required this.otherVpa});
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _c = TextEditingController();
  final _scroll = ScrollController();
  List<TxItem> _tx = [];
  late Stream<QuerySnapshot<Map<String, dynamic>>> _msgs = Db.chatMessages(widget.otherUid);

  @override
  void initState() {
    super.initState();
    Db.transfersStream().listen((t) {
      if (mounted) setState(() => _tx = t.where((e) => e.vpa == widget.otherVpa).toList());
    }, onError: (_) {});
  }

  Future<void> _send() async {
    final text = _c.text.trim();
    if (text.isEmpty) return;
    _c.clear();
    try {
      await Db.sendMessage(otherUid: widget.otherUid, otherName: widget.otherName, text: text, myName: Session.name);
    } catch (e) {
      messengerKey.currentState?.showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(children: [
          CircleAvatar(radius: 18, backgroundColor: kPrimary.withValues(alpha: 0.15), child: Text(widget.otherName.isEmpty ? '?' : widget.otherName[0].toUpperCase(), style: const TextStyle(color: kPrimary, fontWeight: FontWeight.w800))),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(widget.otherName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800), overflow: TextOverflow.ellipsis),
              Text(widget.otherVpa, style: TextStyle(fontSize: 12, color: context.muted)),
            ]),
          ),
        ]),
      ),
      body: Column(children: [
        Expanded(
          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _msgs,
            builder: (context, snap) {
              if (snap.hasError) {
                final code = snap.error is FirebaseException ? (snap.error as FirebaseException).code : '';
                final denied = code == 'permission-denied';
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const IconBadge(Icons.chat_bubble_outline, kPrimary, size: 64),
                      const SizedBox(height: 14),
                      Text(denied ? 'Chat is being set up' : 'Chat is unavailable right now', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 6),
                      Text(denied ? 'Chat needs a one-time update on the server. Please try again in a little while.' : 'Please check your internet connection and try again.${code.isEmpty ? '' : ' ($code)'}', textAlign: TextAlign.center, style: TextStyle(color: context.muted)),
                      const SizedBox(height: 14),
                      OutlinedButton(onPressed: () => setState(() => _msgs = Db.chatMessages(widget.otherUid)), child: const Text('Try again')),
                    ]),
                  ),
                );
              }
              if (!snap.hasData) return const PaylyLoader();
              final items = <(DateTime, Widget)>[];
              for (final d in snap.data!.docs) {
                final m = d.data();
                final ts = (m['ts'] as Timestamp?)?.toDate() ?? DateTime.now();
                final mine = m['from'] == Db.uid;
                items.add((ts, _bubble(m['text'] ?? '', mine, ts)));
              }
              for (final t in _tx) {
                if (t.ts == null) continue;
                items.add((t.ts!, _payBubble(t)));
              }
              items.sort((a, b) => a.$1.compareTo(b.$1));
              if (items.isEmpty) return Center(child: Text('Say hi 👋 or send money', style: TextStyle(color: context.muted)));
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
              });
              return ListView(controller: _scroll, padding: const EdgeInsets.all(14), children: items.map((e) => e.$2).toList());
            },
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _c,
                  maxLength: 500,
                  minLines: 1,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: 'Message',
                    filled: true,
                    fillColor: context.greyBox,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: BorderSide.none),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(onPressed: _send, icon: const Icon(Icons.send_rounded)),
              const SizedBox(width: 4),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: Colors.green.shade700, minimumSize: const Size(0, 46)),
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PayScreen(payee: UpiPayee(vpa: widget.otherVpa, name: widget.otherName)))),
                icon: const Icon(Icons.currency_rupee, size: 18),
                label: const Text('Pay'),
              ),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _bubble(String text, bool mine, DateTime ts) => Align(
        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 3),
          padding: const EdgeInsets.fromLTRB(14, 9, 14, 7),
          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
          decoration: BoxDecoration(
            color: mine ? kPrimary : context.greyBox,
            borderRadius: BorderRadius.only(topLeft: const Radius.circular(18), topRight: const Radius.circular(18), bottomLeft: Radius.circular(mine ? 18 : 4), bottomRight: Radius.circular(mine ? 4 : 18)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
            Text(text, style: TextStyle(color: mine ? Colors.white : null, fontSize: 15)),
            const SizedBox(height: 2),
            Text(DateFormat('h:mm a').format(ts), style: TextStyle(fontSize: 10.5, color: mine ? Colors.white70 : context.muted)),
          ]),
        ),
      );

  Widget _payBubble(TxItem t) => Align(
        alignment: t.isOut ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 6),
          padding: const EdgeInsets.all(14),
          width: 210,
          decoration: BoxDecoration(
            color: context.isDark ? const Color(0xFF16301F) : const Color(0xFFE8F6EC),
            border: Border.all(color: Colors.green.withValues(alpha: 0.4)),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t.isOut ? 'You paid' : 'You received', style: TextStyle(fontSize: 12.5, color: context.muted)),
            Text(rupees(t.paise), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Row(children: [
              const Icon(Icons.check_circle, color: Colors.green, size: 15),
              const SizedBox(width: 4),
              Text(t.ts == null ? '' : DateFormat('dd MMM, h:mm a').format(t.ts!), style: TextStyle(fontSize: 11.5, color: context.muted)),
            ]),
            if (t.note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(t.note, style: const TextStyle(fontSize: 13))),
          ]),
        ),
      );
}
