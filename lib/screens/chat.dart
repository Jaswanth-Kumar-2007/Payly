import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../chat_socket.dart';
import '../main.dart';
import '../services.dart';
import '../theme.dart';
import '../upi.dart';
import 'pin.dart';
import 'pay.dart';

/// Real-time chat with a Payly user. Payments between the two appear as bubbles.
/// Messages arrive instantly over Socket.IO (see chat_socket.dart) and are stored in Firestore; if the socket
/// server is unreachable the screen keeps working through Firestore alone.
class ChatScreen extends StatefulWidget {
  final String otherUid, otherName, otherVpa;
  const ChatScreen({super.key, required this.otherUid, required this.otherName, required this.otherVpa});
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _c = TextEditingController();
  final _scroll = ScrollController();
  final _subs = <StreamSubscription>[];
  final Map<String, LiveMsg> _live = {}; // pushed by the socket, until Firestore has them too
  List<TxItem> _tx = [];
  late Stream<QuerySnapshot<Map<String, dynamic>>> _msgs = Db.chatMessages(widget.otherUid);
  Timer? _retry, _typingOff, _typingIdle;
  bool _otherTyping = false, _online = false, _sentTyping = false;

  String get _cid => Db.chatId(Db.uid, widget.otherUid);

  @override
  void initState() {
    super.initState();
    _subs.add(Db.transfersStream().listen((t) {
      if (mounted) setState(() => _tx = t.where((e) => e.vpa == widget.otherVpa).toList());
    }, onError: (_) {}));
    final cs = ChatSocket.I;
    _subs.add(cs.messages.listen((m) {
      if (m.cid != _cid || !mounted) return;
      setState(() => _live[m.id] = m);
    }));
    _subs.add(cs.typing.listen((t) {
      if (t.from != widget.otherUid || !mounted) return;
      _typingOff?.cancel();
      setState(() => _otherTyping = t.on);
      if (t.on) _typingOff = Timer(const Duration(seconds: 5), () => mounted ? setState(() => _otherTyping = false) : null);
    }));
    _subs.add(cs.presence.listen((p) {
      if (p.uid == widget.otherUid && mounted) setState(() => _online = p.online);
    }));
    cs.watch(widget.otherUid).then((on) => mounted ? setState(() => _online = on) : null);
    _c.addListener(_onTyping);
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    if (_sentTyping) ChatSocket.I.typingTo(widget.otherUid, false);
    _retry?.cancel();
    _typingOff?.cancel();
    _typingIdle?.cancel();
    _c.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onTyping() {
    if (_c.text.isEmpty) return;
    if (!_sentTyping) {
      _sentTyping = true;
      ChatSocket.I.typingTo(widget.otherUid, true);
    }
    _typingIdle?.cancel();
    _typingIdle = Timer(const Duration(seconds: 2), () {
      _sentTyping = false;
      ChatSocket.I.typingTo(widget.otherUid, false);
    });
  }

  Future<void> _send() async {
    final text = _c.text.trim();
    if (text.isEmpty) return;
    final sender = Db.uid;
    final messageId = Db.newChatMessageId(widget.otherUid);
    _c.clear();
    _typingIdle?.cancel();
    _sentTyping = false;
    ChatSocket.I.typingTo(widget.otherUid, false);
    try {
      // Instant path first; if the server is asleep or unreachable, write to Firestore directly so the message is never lost.
      final sent = await ChatSocket.I.send(id: messageId, to: widget.otherUid, toName: widget.otherName, text: text);
      if (!sent && FirebaseAuth.instance.currentUser?.uid == sender) {
        await Db.sendMessage(messageId: messageId, otherUid: widget.otherUid, otherName: widget.otherName, text: text, myName: Session.name);
      }
    } catch (e) {
      if (mounted && _c.text.isEmpty && FirebaseAuth.instance.currentUser?.uid == sender) _c.text = text;
      messengerKey.currentState?.showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }

  /// A dropped Firestore stream (bad signal, server restart) used to replace the whole chat with an error screen.
  /// Now the chat stays visible and re-subscribes by itself.
  void _scheduleRetry() {
    if (_retry?.isActive ?? false) return;
    _retry = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _msgs = Db.chatMessages(widget.otherUid));
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(children: [
          Stack(children: [
            CircleAvatar(radius: 18, backgroundColor: kPrimary.withValues(alpha: 0.15), child: Text(widget.otherName.isEmpty ? '?' : widget.otherName[0].toUpperCase(), style: const TextStyle(color: kPrimary, fontWeight: FontWeight.w800))),
            if (_online) Positioned(right: 0, bottom: 0, child: Container(width: 11, height: 11, decoration: BoxDecoration(color: Colors.green, shape: BoxShape.circle, border: Border.all(color: context.surface, width: 2)))),
          ]),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(widget.otherName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800), overflow: TextOverflow.ellipsis),
              Text(_otherTyping ? 'typing…' : (_online ? 'online' : widget.otherVpa), style: TextStyle(fontSize: 12, color: _otherTyping || _online ? Colors.green : context.muted)),
            ]),
          ),
        ]),
      ),
      body: Column(children: [
        Expanded(
          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _msgs,
            builder: (context, snap) {
              final failed = snap.hasError;
              if (failed) _scheduleRetry();
              if (!snap.hasData && !failed) return const PaylyLoader();
              final docs = snap.data?.docs ?? const <QueryDocumentSnapshot<Map<String, dynamic>>>[];
              final stored = {for (final d in docs) d.id};
              final items = <(DateTime, Widget)>[];
              for (final d in docs) {
                final m = d.data();
                final ts = (m['ts'] as Timestamp?)?.toDate() ?? DateTime.now();
                items.add((ts, _bubble(m['text'] ?? '', m['from'] == Db.uid, ts)));
              }
              for (final m in _live.values) {
                if (stored.contains(m.id)) continue; // Firestore has it now
                items.add((m.ts, _bubble(m.text, m.from == Db.uid, m.ts)));
              }
              for (final t in _tx) {
                if (t.ts == null) continue;
                items.add((t.ts!, _payBubble(t)));
              }
              items.sort((a, b) => a.$1.compareTo(b.$1));
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
              });
              return Column(children: [
                if (failed)
                  Container(
                    width: double.infinity,
                    color: Colors.orange.withValues(alpha: 0.15),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    child: Text('Reconnecting… new messages will appear as soon as you are back online.', style: TextStyle(fontSize: 12.5, color: context.muted)),
                  ),
                Expanded(
                  child: items.isEmpty
                      ? Center(child: Text('Say hi 👋 or send money', style: TextStyle(color: context.muted)))
                      : ListView(controller: _scroll, padding: const EdgeInsets.all(14), children: items.map((e) => e.$2).toList()),
                ),
              ]);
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
