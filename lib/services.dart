import 'dart:async';
import 'dart:convert';

import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

const kHandle = 'kjk';
const kBankName = 'Payly Wallet (KJK)';

String rupees(num paise) => '₹${(paise / 100).toStringAsFixed(2)}';

/// One row in the unified history list.
class TxItem {
  final String id;
  final bool virtual; // true = wallet-to-wallet inside Payly
  final String direction; // sent | received | credit | debit
  final String name;
  final String vpa;
  final int paise;
  final String note;
  final String status;
  final DateTime? ts;
  final String? service; // set for virtual bill/recharge/booking payments
  final String? utr; // bank reference for payments made in another UPI app
  const TxItem(this.id, this.virtual, this.direction, this.name, this.vpa, this.paise, this.note, this.status, this.ts, {this.service, this.utr});

  bool get isOut => direction == 'sent' || direction == 'debit';
  String get bank => virtual ? kBankName : 'UPI app';
}

/// Turns any exception into a short, friendly message (never raw database errors).
String friendlyError(Object e) {
  if (e is TimeoutException) return 'Please check your internet connection and try again.';
  if (e is FirebaseException) {
    switch (e.code) {
      case 'unavailable':
      case 'network-request-failed':
      case 'deadline-exceeded':
        return 'Please check your internet connection and try again.';
      case 'permission-denied':
        return "That action isn't allowed right now.";
      case 'not-found':
        return 'We could not find that. Please try again.';
      case 'resource-exhausted':
        return 'Too many requests. Please wait a moment.';
    }
  }
  return 'Something went wrong. Please try again.';
}

class Db {
  static final fs = FirebaseFirestore.instance;
  static User get me => FirebaseAuth.instance.currentUser!;
  static String get uid => me.uid;
  /// Login is phone + password, stored in Firebase as phone@kjk.com.
  static String get phone10 => (me.email ?? '').split('@').first;
  static String get myVpa => '$phone10@$kHandle';

  static DocumentReference<Map<String, dynamic>> get userDoc => fs.collection('users').doc(uid);
  static DocumentReference<Map<String, dynamic>> get walletDoc => fs.collection('wallets').doc(uid);
  static CollectionReference<Map<String, dynamic>> get extTxns => userDoc.collection('txns');

  // ---------- account ----------
  /// Returns the user doc, repairing legacy UPI ids and creating the wallet if needed.
  /// Returns null when the user has no profile yet (needs a name).
  static Future<Map<String, dynamic>?> loadUser() async {
    final d = await userDoc.get();
    if (!d.exists) return null;
    final m = d.data()!;
    if (m['upiId'] != myVpa) {
      await userDoc.update({'upiId': myVpa, 'phone': '+91$phone10'});
      m['upiId'] = myVpa;
    }
    final w = await walletDoc.get();
    if (!w.exists) await walletDoc.set({'balance': 0});
    return m;
  }

  static Future<void> createAccount(String name) async {
    final b = fs.batch();
    b.set(userDoc, {'name': name, 'phone': '+91$phone10', 'upiId': myVpa, 'createdAt': FieldValue.serverTimestamp()});
    b.set(walletDoc, {'balance': 0});
    await b.commit();
  }

  static String adminStatus = '';

  static Future<bool> isAdmin() async {
    try {
      // Admin if users/<uid>.role == 'admin' (set in the console) OR admins/<phone> exists.
      final u = await userDoc.get();
      if (u.data()?['role'] == 'admin') {
        adminStatus = 'admin (role)';
        return true;
      }
      final ok = (await fs.collection('admins').doc(phone10).get()).exists;
      adminStatus = ok ? 'admin' : 'no role=admin on your user document and no admins/$phone10';
      return ok;
    } catch (e) {
      adminStatus = 'error: ${e is FirebaseException ? e.code : e}';
      return false;
    }
  }

  static Future<int> balance() async => ((await walletDoc.get()).data()?['balance'] ?? 0) as int;

  // ---------- connectivity guard ----------
  /// Throws a friendly error when the server can't be reached (so payments never hang or queue offline).
  static Future<void> ensureOnline() async {
    await walletDoc.get(const GetOptions(source: Source.server)).timeout(const Duration(seconds: 8));
  }

  // ---------- single active session per account ----------
  static String? _deviceId;

  static Future<String> deviceId() async {
    if (_deviceId != null) return _deviceId!;
    final p = await SharedPreferences.getInstance();
    var id = p.getString('device_id');
    if (id == null) {
      id = '${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(1 << 30)}';
      await p.setString('device_id', id);
    }
    return _deviceId = id;
  }

  /// Called right after a successful login: this device becomes the only active one.
  static Future<void> claimSession() async =>
      fs.collection('sessions').doc(uid).set({'device': await deviceId(), 'ts': FieldValue.serverTimestamp()});

  static Stream<DocumentSnapshot<Map<String, dynamic>>> sessionStream() => fs.collection('sessions').doc(uid).snapshots();

  // ---------- profile ----------
  static Future<void> updateName(String name) => userDoc.update({'name': name});
  static Future<void> setAvatar(int i) => userDoc.update({'avatar': i});

  // ---------- chat ----------
  static String chatId(String a, String b) => (a.compareTo(b) < 0) ? '${a}_$b' : '${b}_$a';

  static Stream<QuerySnapshot<Map<String, dynamic>>> chatMessages(String otherUid) =>
      fs.collection('chats').doc(chatId(uid, otherUid)).collection('messages').orderBy('ts').snapshots();

  static String newChatMessageId(String otherUid) =>
      fs.collection('chats').doc(chatId(uid, otherUid)).collection('messages').doc().id;

  static Future<void> sendMessage({required String messageId, required String otherUid, required String otherName, required String text, required String myName}) async {
    final ref = fs.collection('chats').doc(chatId(uid, otherUid));
    final msg = ref.collection('messages').doc(messageId);
    final summary = {'lastMsg': text, 'lastFrom': uid, 'lastTs': FieldValue.serverTimestamp()};
    final body = {'from': uid, 'text': text, 'ts': FieldValue.serverTimestamp()};
    Future<bool> alreadyStored(FirebaseException error) async {
      if (error.code != 'permission-denied') return false;
      // The socket may have already created the immutable message before its acknowledgement was lost.
      final stored = (await msg.get(const GetOptions(source: Source.server))).data();
      return stored?['from'] == body['from'] && stored?['text'] == body['text'];
    }

    // Existing chat: update only the summary. The security rules require `participants` to stay exactly as the person who
    // started the chat stored it, so rewriting it in my own order (me, friend) was refused for the one who replied.
    try {
      final b = fs.batch()
        ..update(ref, {...summary, 'names.$uid': myName, 'names.$otherUid': otherName})
        ..set(msg, body);
      await b.commit();
      return;
    } on FirebaseException catch (e) {
      // An update to a chat that does not exist yet is refused by the security rules as "permission-denied" (the rules
      // have no existing chat to check), not "not-found". That was the "That action isn't allowed right now" on the very
      // first message. So both codes mean "create it".
      if (e.code != 'not-found' && e.code != 'permission-denied') rethrow;
      if (await alreadyStored(e)) return;
    }
    // First message ever between the two: create the chat (participants sorted, so both sides agree on the order).
    // merge: if the chat does exist after all, this is an ordinary update that keeps the same two people.
    final b = fs.batch()
      ..set(
          ref,
          {
            'participants': [uid, otherUid]..sort(),
            'names': {uid: myName, otherUid: otherName},
            ...summary,
          },
          SetOptions(merge: true))
      ..set(msg, body);
    try {
      await b.commit();
    } on FirebaseException catch (e) {
      if (!await alreadyStored(e)) rethrow;
    }
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>> myChats() => fs.collection('chats').where('participants', arrayContains: uid).snapshots();

  // ---------- UPI PIN ----------
  static String _hash(String pin) => sha256.convert(utf8.encode('$uid:$pin')).toString();
  static Future<bool> hasPin() async => (await walletDoc.get()).data()?['pinHash'] != null;
  static Future<void> setPin(String pin) => walletDoc.update({'pinHash': _hash(pin)});
  static Future<bool> verifyPin(String pin) async => (await walletDoc.get()).data()?['pinHash'] == _hash(pin);

  // ---------- virtual payments ----------
  static Future<Map<String, dynamic>?> findByVpa(String vpa) async {
    final q = await fs.collection('users').where('upiId', isEqualTo: vpa.toLowerCase()).limit(1).get();
    if (q.docs.isEmpty) return null;
    return {...q.docs.first.data(), 'uid': q.docs.first.id};
  }

  /// Atomic wallet-to-wallet transfer. Firestore rules verify the money is conserved.
  static Future<String> transfer({
    required String toUid,
    required String toName,
    required String toVpa,
    required int paise,
    required String note,
    required String myName,
  }) async {
    await ensureOnline();
    final ref = fs.collection('transfers').doc();
    final prev = await _sentHash();
    final cts = DateTime.now().millisecondsSinceEpoch;
    final hash = ledgerHash(prev, ref.id, 'p2p', uid, toUid, paise, cts);
    final b = fs.batch();
    b.set(ref, {
      'prevHash': prev,
      'hash': hash,
      'clientTs': cts,
      'type': 'p2p',
      'from': uid,
      'to': toUid,
      'fromName': myName,
      'toName': toName,
      'fromVpa': myVpa,
      'toVpa': toVpa,
      'amount': paise,
      'note': note,
      'status': 'success',
      'participants': [uid, toUid],
      'ts': FieldValue.serverTimestamp(),
    });
    b.update(walletDoc, {'balance': FieldValue.increment(-paise), 'lastTid': ref.id, 'sentHash': hash});
    b.update(fs.collection('wallets').doc(toUid), {'balance': FieldValue.increment(paise), 'lastTid': ref.id});
    await b.commit();
    return ref.id;
  }

  // ---------- tamper-evident ledger (hash chain) ----------
  /// Every outgoing payment stores prevHash + hash = SHA-256(prevHash | fields).
  /// Editing or deleting any past record breaks the chain; the admin website can verify it.
  static String ledgerHash(String prev, String id, String type, String from, String to, int paise, int clientTs) =>
      sha256.convert(utf8.encode('$prev|$id|$type|$from|$to|$paise|$clientTs')).toString();

  static Future<String> _sentHash() async => ((await walletDoc.get()).data()?['sentHash'] ?? '') as String;

  static String txnId(String id) => 'PLY${id.substring(0, 12).toUpperCase()}';

  /// Records a payment made through another UPI app. Written to the local cache first, so it is
  /// kept (and synced later) even when the phone is offline or the app is closed mid-payment.
  static void addExternal({
    required String vpa,
    required String name,
    required int paise,
    required String note,
    required String status,
    required String ref,
  }) {
    extTxns.doc(ref).set({
      'payeeVpa': vpa,
      'payeeName': name,
      'amount': paise,
      'note': note,
      'status': status,
      'ts': FieldValue.serverTimestamp(),
    }).catchError((_) {});
  }

  /// status: success | failed | pending. [utr] is the bank reference reported by the UPI app (or typed by the user).
  static void setExternalStatus(String ref, String status, {String? utr}) {
    extTxns.doc(ref).set({'status': status, if (utr != null && utr.isNotEmpty) 'utr': utr, 'updatedAt': FieldValue.serverTimestamp()}, SetOptions(merge: true)).catchError((_) {});
  }

  static void deleteExternal(String ref) => extTxns.doc(ref).delete().catchError((_) {});

  // ---------- budget tracker ----------
  static DocumentReference<Map<String, dynamic>> get budgetDoc => userDoc.collection('settings').doc('budget');
  static Stream<Map<String, dynamic>> budgetStream() => budgetDoc.snapshots().map((d) => d.data() ?? {});

  /// [monthly] and [cats] values are in paise; 0 / missing = no limit.
  static void saveBudget({int? monthly, Map<String, int>? cats}) {
    budgetDoc.set({'monthly': ?monthly, 'cats': ?cats, 'updatedAt': FieldValue.serverTimestamp()}, SetOptions(merge: true)).catchError((_) {});
  }

  // ---------- cashback rewards (recorded per payment; shown in Offers & rewards) ----------
  static CollectionReference<Map<String, dynamic>> get rewards => userDoc.collection('rewards');

  /// Records the reward and credits it to the wallet in one atomic write (rules check both match).
  static void addReward(String txnId, int paise) {
    final b = fs.batch();
    b.set(rewards.doc(txnId), {'amount': paise, 'ts': FieldValue.serverTimestamp()});
    b.update(walletDoc, {'balance': FieldValue.increment(paise), 'lastReward': txnId});
    b.commit().catchError((_) {});
  }

  static Stream<int> rewardTotal() => rewards.snapshots().map((s) => s.docs.fold<int>(0, (a, d) => a + ((d.data()['amount'] ?? 0) as int)));

  // ---------- history ----------
  static TxItem fromTransfer(String id, Map<String, dynamic> d) {
    final ts = (d['ts'] as Timestamp?)?.toDate();
    if (d['type'] == 'service') {
      final prov = (d['provider'] ?? '') as String;
      return TxItem(id, true, 'sent', prov.isEmpty ? d['service'] : '${d['service']} • $prov', 'service@$kHandle', d['amount'],
          d['detail'] ?? '', 'success', ts,
          service: d['service']);
    }
    if (d['type'] == 'admin') {
      final credit = d['direction'] == 'credit';
      return TxItem(id, true, credit ? 'credit' : 'debit', 'KJK Bank', 'admin@$kHandle', d['amount'], d['note'] ?? '', 'success', ts);
    }
    final sent = d['from'] == uid;
    return TxItem(id, true, sent ? 'sent' : 'received', sent ? d['toName'] : d['fromName'], sent ? d['toVpa'] : d['fromVpa'],
        d['amount'], d['note'] ?? '', d['status'] ?? 'success', ts);
  }

  static TxItem fromExternal(String id, Map<String, dynamic> d) => TxItem(
      id, false, 'sent', d['payeeName'] ?? '', d['payeeVpa'] ?? '', ((d['amount'] as num) * (d['amount'] is double ? 100 : 1)).round(),
      d['note'] ?? '', d['status'] ?? 'failed', (d['ts'] as Timestamp?)?.toDate(), utr: d['utr']);

  static Stream<List<TxItem>> transfersStream() => fs
      .collection('transfers')
      .where('participants', arrayContains: uid)
      .snapshots()
      .map((s) => s.docs.map((d) => fromTransfer(d.id, d.data())).toList());

  static Stream<List<TxItem>> externalStream() =>
      extTxns.snapshots().map((s) => s.docs.map((d) => fromExternal(d.id, d.data())).toList());

  // ---------- admin ----------
  static Future<void> adminAdjust(String targetUid, int paise, bool credit, String note) async {
    final ref = fs.collection('transfers').doc();
    final b = fs.batch();
    b.set(ref, {
      'type': 'admin',
      'direction': credit ? 'credit' : 'debit',
      'to': targetUid,
      'amount': paise,
      'note': note,
      'participants': [targetUid],
      'ts': FieldValue.serverTimestamp(),
    });
    b.update(fs.collection('wallets').doc(targetUid), {'balance': FieldValue.increment(credit ? paise : -paise)});
    await b.commit();
  }

  // ---------- virtual services (recharge, bills, bookings...) ----------
  /// Debits the wallet for a virtual service. No real-world payment is made.
  static Future<String> payService({required int paise, required String service, required String provider, required String detail, String? loanId, bool closesLoan = false}) async {
    await ensureOnline();
    final ref = fs.collection('transfers').doc();
    final prev = await _sentHash();
    final cts = DateTime.now().millisecondsSinceEpoch;
    final hash = ledgerHash(prev, ref.id, 'service', uid, service, paise, cts);
    final b = fs.batch();
    b.set(ref, {
      'prevHash': prev,
      'hash': hash,
      'clientTs': cts,
      'type': 'service',
      'from': uid,
      'service': service,
      'provider': provider,
      'detail': detail,
      'amount': paise,
      'status': 'success',
      'participants': [uid],
      'ts': FieldValue.serverTimestamp(),
    });
    b.update(walletDoc, {'balance': FieldValue.increment(-paise), 'lastTid': ref.id, 'sentHash': hash});
    if (loanId != null) {
      // Loan repayment: reduces the outstanding amount in the same atomic write (rules verify it matches the payment).
      b.update(fs.collection('loans').doc(loanId), {'paid': FieldValue.increment(paise), 'lastRepayTid': ref.id, if (closesLoan) 'status': 'closed'});
    }
    await b.commit();
    return ref.id;
  }

  // ---------- money requests ----------
  static CollectionReference<Map<String, dynamic>> get requests => fs.collection('requests');

  static Future<void> createRequest({required String toUid, required String toName, required String toVpa, required int paise, required String note, required String myName}) =>
      requests.add({
        'from': uid,
        'fromName': myName,
        'fromVpa': myVpa,
        'to': toUid,
        'toName': toName,
        'toVpa': toVpa,
        'amount': paise,
        'note': note,
        'status': 'pending',
        'participants': [uid, toUid],
        'ts': FieldValue.serverTimestamp(),
      });

  static Stream<List<QueryDocumentSnapshot<Map<String, dynamic>>>> incomingRequests() =>
      requests.where('to', isEqualTo: uid).where('status', isEqualTo: 'pending').snapshots().map((s) => s.docs);

  /// Every request I sent or received (for History). Paid ones are skipped: the transfer itself shows there.
  static Stream<List<TxItem>> requestHistory() => requests.where('participants', arrayContains: uid).snapshots().map((s) => [
        for (final d in s.docs)
          if (d.data()['status'] != 'paid')
            () {
              final r = d.data();
              final mine = r['from'] == uid;
              final st = r['status'] == 'pending' ? 'pending' : 'failed';
              return TxItem(d.id, true, mine ? 'req_out' : 'req_in', mine ? (r['toName'] ?? '') : (r['fromName'] ?? ''), mine ? (r['toVpa'] ?? '') : (r['fromVpa'] ?? ''),
                  (r['amount'] ?? 0) as int, r['note'] ?? '', st, (r['ts'] as Timestamp?)?.toDate());
            }(),
      ]);

  static Future<void> setRequestStatus(String id, String status) => requests.doc(id).update({'status': status});

  // ---------- loans ----------
  static Future<void> applyLoan({required int paise, required int months, required int emiPaise, required String name}) =>
      fs.collection('loans').add({
        'uid': uid,
        'name': name,
        'vpa': myVpa,
        'amount': paise,
        'months': months,
        'emi': emiPaise,
        'status': 'pending',
        'ts': FieldValue.serverTimestamp(),
      });

  static Future<void> decideLoan(String loanId, String targetUid, int paise, bool approve) async {
    await fs.collection('loans').doc(loanId).update({'status': approve ? 'approved' : 'rejected'});
    if (approve) await adminAdjust(targetUid, paise, true, 'Loan disbursed');
  }

  // ---------- split groups ----------
  static CollectionReference<Map<String, dynamic>> get groups => userDoc.collection('splitGroups');

  static Future<Map<String, List<String>>> customSubs() async {
    final m = ((await userDoc.get()).data()?['splitSubs'] ?? {}) as Map;
    return m.map((k, v) => MapEntry('$k', List<String>.from(v)));
  }

  static Future<void> addCustomSub(String cat, String sub) => userDoc.update({'splitSubs.$cat': FieldValue.arrayUnion([sub])});

  static Future<void> sendNotification(String title, String body, String target) =>
      fs.collection('notifications').add({'title': title, 'body': body, 'target': target, 'ts': FieldValue.serverTimestamp()});
}
