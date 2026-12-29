import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:socket_io_client/socket_io_client.dart' as sio;

/// A chat message pushed by the server.
class LiveMsg {
  final String id, cid, from, to, text;
  final DateTime ts;
  const LiveMsg(this.id, this.cid, this.from, this.to, this.text, this.ts);
}

/// Real-time chat over Socket.IO: instant delivery, "typing…" and online status.
/// The official build talks to the hosted server; use `--dart-define=CHAT_URL=https://your-chat-server` to point it elsewhere. When the
/// server cannot be reached, chat keeps working through Firestore alone (just without instant push).
class ChatSocket {
  ChatSocket._();
  static final ChatSocket I = ChatSocket._();
  static const _url = String.fromEnvironment('CHAT_URL', defaultValue: 'https://payly-tegt.onrender.com');
  static bool get configured => _url.isNotEmpty;

  sio.Socket? _s;
  bool _idempotentSend = false;
  final _msgs = StreamController<LiveMsg>.broadcast();
  final _typing = StreamController<({String from, bool on})>.broadcast();
  final _presence = StreamController<({String uid, bool online})>.broadcast();
  final Map<String, bool> _online = {};

  Stream<LiveMsg> get messages => _msgs.stream;
  Stream<({String from, bool on})> get typing => _typing.stream;
  Stream<({String uid, bool online})> get presence => _presence.stream;
  bool get connected => _s?.connected ?? false;
  bool isOnline(String uid) => _online[uid] ?? false;

  /// Called once after sign-in. Reconnects by itself and always uses a fresh Firebase token.
  void connect() {
    if (!configured || _s != null) return;
    final s = sio.io(
      _url,
      sio.OptionBuilder()
          .setTransports(['websocket'])
          .setAuthFn((cb) async {
            try {
              cb({'token': await FirebaseAuth.instance.currentUser?.getIdToken() ?? ''});
            } catch (_) {
              cb({'token': ''});
            }
          })
          .enableReconnection()
          .setReconnectionDelay(1500)
          .setReconnectionDelayMax(15000)
          .enableForceNew()
          .build(),
    );
    s.on('chat:capabilities', (data) { _idempotentSend = data is Map && data['idempotentSend'] == true; });
    s.on('message', (d) {
      final m = _parse(d);
      if (m != null) _msgs.add(m);
    });
    s.on('typing', (d) {
      if (d is Map) _typing.add((from: '${d['from']}', on: d['on'] == true));
    });
    s.on('presence', (d) {
      if (d is Map) {
        _online['${d['uid']}'] = d['online'] == true;
        _presence.add((uid: '${d['uid']}', online: d['online'] == true));
      }
    });
    s.onDisconnect((_) { _idempotentSend = false; _online.clear(); });
    _s = s;
  }

  void disconnect() {
    _s?.dispose();
    _s = null;
    _idempotentSend = false;
    _online.clear();
  }

  static LiveMsg? _parse(dynamic d) {
    if (d is! Map) return null;
    return LiveMsg('${d['id']}', '${d['cid']}', '${d['from']}', '${d['to']}', '${d['text']}', DateTime.fromMillisecondsSinceEpoch((d['ts'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch));
  }

  /// Starts watching [uid]'s online state and returns it.
  Future<bool> watch(String uid) async {
    final s = _s;
    if (s == null || !s.connected) return false;
    try {
      final r = await s.emitWithAckAsync('watch', [uid]).timeout(const Duration(seconds: 4));
      final on = r is Map && r[uid] == true;
      _online[uid] = on;
      return on;
    } catch (_) {
      return false;
    }
  }

  void typingTo(String uid, bool on) {
    final s = _s;
    if (s != null && s.connected) s.emit('typing', {'to': uid, 'on': on});
  }

  /// Returns false when an idempotent socket send is unavailable. The caller can then write to Firestore.
  Future<bool> send({required String id, required String to, required String toName, required String text}) async {
    final s = _s;
    if (s == null || !s.connected || !_idempotentSend) return false;
    final dynamic reply;
    try {
      reply = await s.emitWithAckAsync('send', {'id': id, 'to': to, 'toName': toName, 'text': text}).timeout(const Duration(seconds: 5));
    } catch (_) {
      return false;
    }
    if (reply is Map && reply['ok'] == true) return reply['id'] == id;
    if (reply is Map && reply['error'] != null && reply['error'] != 'server error') {
      throw const FormatException('The chat server rejected this message.');
    }
    return false;
  }
}
