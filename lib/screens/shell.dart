import 'dart:convert';
import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:local_auth/local_auth.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../budget_store.dart';
import '../main.dart';
import '../chat_socket.dart';
import '../services.dart';
import '../theme.dart';
import '../widgets.dart';
import 'alerts.dart';
import 'budget.dart';
import 'history.dart';
import 'home.dart';
import 'login.dart';
import 'pin.dart';
import 'scan.dart';
import 'search.dart';

final _local = FlutterLocalNotificationsPlugin();

/// Runs when the user taps an action on a system notification while the app is closed or in the background.
@pragma('vm:entry-point')
void notificationBackgroundHandler(NotificationResponse r) async {
  if (r.actionId != 'mark_read') return;
  final parts = (r.payload ?? '').split('|'); // tab|notificationId|uid
  if (parts.length < 3 || parts[1].isEmpty) return;
  final p = await SharedPreferences.getInstance();
  await p.reload();
  final key = 'notif_read_${parts[2]}';
  final read = (p.getStringList(key) ?? <String>[]).toSet()..add(parts[1]);
  await p.setStringList(key, read.toList());
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  int _tab = 0;
  final _visited = <int>{0};
  bool _offline = false;
  bool _ready = false;
  String? _bootError;
  int _unread = 0;
  Set<String> _readIds = {}, _delIds = {};
  bool _paused = false;
  final List<StreamSubscription> _subs = [];
  DateTime _lastShake = DateTime(2000);
  final Map<String, Map<String, dynamic>> _notifs = {}; // from the server
  final Map<String, Map<String, dynamic>> _localAlerts = {}; // payments / chat / budget alerts kept on this phone
  final Set<String> _seenReq = {};
  Timer? _readPoll;

  Map<String, Map<String, dynamic>> get _all => {..._localAlerts, ..._notifs};
  bool _firstNotif = true, _firstPay = true, _firstReq = true, _firstChat = true;
  final Map<String, DateTime> _chatSeen = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // The Android "Mark as read" button runs in a background isolate, so re-read the saved state while the app is open.
    _readPoll = Timer.periodic(const Duration(seconds: 2), (_) {
      if (_ready && !loggingOut.value && FirebaseAuth.instance.currentUser != null) _loadNotifState(onlyIfChanged: true);
    });
    ChatSocket.I.connect();
    _boot();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    _paused = s != AppLifecycleState.resumed;
    if (s == AppLifecycleState.resumed && _ready) _loadNotifState();
  }

  // ---- notification read / deleted state (kept on this device) ----
  Future<void> _loadNotifState({bool onlyIfChanged = false}) async {
    final p = await SharedPreferences.getInstance();
    await p.reload();
    final read = (p.getStringList('notif_read_${Db.uid}') ?? <String>[]).toSet();
    final del = (p.getStringList('notif_del_${Db.uid}') ?? <String>[]).toSet();
    if (_localAlerts.isEmpty) {
      try {
        final raw = jsonDecode(p.getString('notif_local_${Db.uid}') ?? '{}') as Map<String, dynamic>;
        raw.forEach((k, v) => _localAlerts[k] = Map<String, dynamic>.from(v as Map));
      } catch (_) {}
    }
    if (onlyIfChanged && read.length == _readIds.length && read.containsAll(_readIds) && del.length == _delIds.length) return;
    _readIds = read;
    _delIds = del;
    if (mounted) setState(_recount);
  }

  Future<void> _saveLocal() async {
    final p = await SharedPreferences.getInstance();
    final keys = _localAlerts.keys.toList()..sort();
    for (final k in keys.take((keys.length - 50).clamp(0, 1 << 20))) {
      _localAlerts.remove(k);
    }
    await p.setString('notif_local_${Db.uid}', jsonEncode(_localAlerts));
  }

  void _recount() => _unread = _all.keys.where((id) => !_delIds.contains(id) && !_readIds.contains(id)).length;

  Future<void> _saveNotifState() async {
    final p = await SharedPreferences.getInstance();
    await p.setStringList('notif_read_${Db.uid}', _readIds.toList());
    await p.setStringList('notif_del_${Db.uid}', _delIds.toList());
  }

  void _markRead(String id) {
    if (_readIds.add(id)) {
      setState(_recount);
      _saveNotifState();
    }
  }

  void _markAllRead() {
    _readIds.addAll(_all.keys);
    setState(_recount);
    _saveNotifState();
  }

  void _deleteNotif(String id) {
    _delIds.add(id);
    setState(_recount);
    _saveNotifState();
  }

  void _clearAllNotifs() {
    _delIds.addAll(_all.keys);
    setState(_recount);
    _saveNotifState();
  }

  Future<void> _boot() async {
    try {
      await _bootInner();
    } catch (e) {
      if (mounted) setState(() => _bootError = friendlyError(e));
    }
  }

  Future<void> _bootInner() async {
    var u = await Db.loadUser();
    var isNew = false;
    if (u == null) {
      final name = PendingSignup.name ?? await _askName();
      PendingSignup.name = null;
      await Db.createAccount(name);
      u = await Db.loadUser();
      isNew = true;
    }
    Session.name = u?['name'] ?? '';
    Session.avatar = (u?['avatar'] ?? 0) as int;
    await _loadNotifState();
    await BudgetStore.load();
    await _initLocalNotifications();
    _guardSession();
    _listenNotifications();
    _listenPayments();
    _listenShake();
    _listenConnection();
    _listenBudget();
    _subs.add(Db.userDoc.snapshots().listen((d) => Session.frozen = d.data()?['frozen'] == true, onError: (_) {}));
    if (mounted) setState(() => _ready = true);
    // New accounts set a UPI PIN straight away, then may enable fingerprint/face lock.
    if (!await Db.hasPin() && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        await createPin(context, dismissible: false);
        if (mounted && isNew) _offerBiometric();
      });
    }
  }

  Future<String> _askName() async {
    final c = TextEditingController();
    String? name;
    while (name == null || name.isEmpty) {
      if (!mounted) return 'User';
      name = await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: const Text('Welcome to Payly'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('Your UPI ID will be ${Db.myVpa}'),
            const SizedBox(height: 12),
            TextField(controller: c, decoration: const InputDecoration(labelText: 'Your full name', border: OutlineInputBorder())),
          ]),
          actions: [FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Continue'))],
        ),
      );
    }
    return name;
  }

  /// Only offered on phones that actually have biometrics / a screen lock.
  Future<void> _offerBiometric() async {
    final auth = LocalAuthentication();
    try {
      if (!await auth.isDeviceSupported() || !await auth.canCheckBiometrics) return;
    } catch (_) {
      return;
    }
    if (!mounted) return;
    final yes = await showModalBottomSheet<bool>(
      context: context,
      isDismissible: false,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 22, 24, 24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const IconBadge(Icons.fingerprint, kPrimary, size: 72),
          const SizedBox(height: 16),
          const Text('Secure Payly with fingerprint or face', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800), textAlign: TextAlign.center),
          const SizedBox(height: 8),
          Text('Unlock the app quickly and keep your money safe. You can change this anytime in Profile → Security.', textAlign: TextAlign.center, style: TextStyle(color: ctx.muted)),
          const SizedBox(height: 22),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Enable')),
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Not now')),
        ]),
      ),
    );
    if (yes != true) return;
    try {
      final ok = await auth.authenticate(localizedReason: 'Enable app lock', biometricOnly: false);
      if (ok) (await SharedPreferences.getInstance()).setBool('app_lock', true);
    } catch (_) {}
  }

  // ------------------------------------------------------------ single active device
  void _guardSession() {
    _subs.add(Db.sessionStream().listen((s) async {
      final mine = await Db.deviceId();
      if (!s.exists) {
        await Db.claimSession();
        return;
      }
      if (s.data()?['device'] != mine) {
        messengerKey.currentState?.showSnackBar(const SnackBar(content: Text('You were logged out because your account was opened on another device.'), duration: Duration(seconds: 6)));
        await appLogout();
      }
    }, onError: (_) {}));
  }

  // ------------------------------------------------------------ budget alerts
  List<TxItem> _txW = [], _txE = [];
  bool _gotW = false, _gotE = false;

  void _listenBudget() {
    BudgetStore.data.addListener(_checkBudget);
    _subs.add(Db.transfersStream().listen((l) {
      _txW = l;
      _gotW = true;
      _checkBudget();
    }, onError: (_) {}));
    _subs.add(Db.externalStream().listen((l) {
      _txE = l;
      _gotE = true;
      _checkBudget();
    }, onError: (_) {}));
  }

  /// Alerts once per month at 80% and 100% of the monthly budget, and at 100% of each category limit.
  Future<void> _checkBudget() async {
    if (!_gotW || !_gotE || !mounted) return;
    final monthly = BudgetStore.monthly;
    final limits = BudgetStore.cats;
    if (monthly <= 0 && limits.values.every((v) => v <= 0)) return;
    final now = DateTime.now();
    final mine = [..._txW, ..._txE].where(isBudgetSpend).where((t) => t.ts!.year == now.year && t.ts!.month == now.month).toList();
    final p = await SharedPreferences.getInstance();
    final key = 'budget_alerts_${Db.uid}_${now.year}_${now.month}';
    final fired = (p.getStringList(key) ?? <String>[]).toSet();
    final out = <(String, String)>[];
    String r(int paise) => rupees(paise).replaceAll('.00', '');

    final spent = mine.fold<int>(0, (a, t) => a + t.paise);
    if (monthly > 0) {
      final ratio = spent / monthly;
      if (ratio >= 1) {
        fired.add('all:80');
        if (fired.add('all:100')) out.add(('Budget crossed', "You've spent ${r(spent)} of your ${r(monthly)} monthly budget."));
      } else if (ratio >= 0.8 && fired.add('all:80')) {
        out.add(('80% of budget used', 'Only ${r(monthly - spent)} left this month.'));
      }
    }
    for (final c in kBudgetCats) {
      final limit = limits[c.name] ?? 0;
      if (limit <= 0) continue;
      final cs = mine.where((t) => budgetCatOf(t).name == c.name).fold<int>(0, (a, t) => a + t.paise);
      if (cs >= limit && fired.add('${c.name}:100')) out.add(('${c.name} limit crossed', 'Spent ${r(cs)} against a ${r(limit)} limit.'));
    }
    if (out.isEmpty) return;
    await p.setStringList(key, fired.toList());
    for (final a in out) {
      _alert(a.$1, a.$2, icon: Icons.savings_rounded, tab: 0);
    }
  }

  // ------------------------------------------------------------ connection
  /// Firestore tells us when data comes from the local cache (no connection to the server).
  void _listenConnection() {
    _subs.add(Db.walletDoc.snapshots(includeMetadataChanges: true).listen((s) {
      final off = s.metadata.isFromCache;
      if (off != _offline && mounted) setState(() => _offline = off);
    }, onError: (_) {}));
  }

  // ------------------------------------------------------------ notifications
  Future<void> _initLocalNotifications() async {
    try {
      await _local.initialize(
        settings: const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')),
        onDidReceiveNotificationResponse: (r) {
          final parts = (r.payload ?? '').split('|'); // tab|notificationId|uid
          if (r.actionId == 'mark_read') {
            if (parts.length > 1 && parts[1].isNotEmpty && mounted) _markRead(parts[1]);
            return;
          }
          final t = int.tryParse(parts.first);
          if (t != null && mounted) setState(() => _tab = t);
        },
        onDidReceiveBackgroundNotificationResponse: notificationBackgroundHandler,
      );
      final android = _local.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      await android?.createNotificationChannel(const AndroidNotificationChannel(
        'payly_alerts_v2',
        'Payly alerts',
        description: 'Payments, requests and messages',
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
      ));
      await android?.requestNotificationsPermission();
    } catch (_) {}
  }

  void _alert(String title, String body, {IconData icon = Icons.notifications_active, int tab = 3, String? nid, bool record = true}) {
    // Alerts that don't come from the server get a local record, so they show in Alerts and can be marked as read.
    if (nid == null && record) {
      nid = 'l${DateTime.now().microsecondsSinceEpoch}';
      _localAlerts[nid] = {'title': title, 'body': body, 'ts': DateTime.now().millisecondsSinceEpoch};
      _saveLocal();
      if (mounted) setState(_recount);
    }
    // Real Android heads-up notification (drops from the top like WhatsApp), even while the app is open.
    () async {
      try {
        final android = _local.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
        final allowed = await android?.areNotificationsEnabled() ?? false;
        if (!allowed) throw StateError('notifications off');
        await _local.show(
          id: DateTime.now().millisecondsSinceEpoch ~/ 1000 % 2147483647,
          title: title,
          body: body,
          payload: '$tab|${nid ?? ''}|${Db.uid}',
          notificationDetails: NotificationDetails(
            android: AndroidNotificationDetails(
              'payly_alerts_v2',
              'Payly alerts',
              channelDescription: 'Payments, requests and messages',
              importance: Importance.max,
              priority: Priority.max,
              category: AndroidNotificationCategory.message,
              visibility: NotificationVisibility.public,
              ticker: title,
              styleInformation: BigTextStyleInformation(body),
              playSound: true,
              enableVibration: true,
              actions: const [AndroidNotificationAction('mark_read', 'Mark as read', cancelNotification: true, showsUserInterface: false)],
            ),
          ),
        );
      } catch (_) {
        // Permission denied: fall back to the in-app banner so nothing is missed.
        if (!_paused) showHeadsUp(title: title, body: body, icon: icon, onTap: () => setState(() => _tab = tab));
      }
    }();
  }

  void _listenNotifications() {
    _subs.add(FirebaseFirestore.instance.collection('notifications').where('target', whereIn: ['all', Db.uid]).snapshots().listen((snap) async {
      final prefs = await SharedPreferences.getInstance();
      _notifs
        ..clear()
        ..addEntries(snap.docs.map((d) => MapEntry(d.id, d.data())));
      if (!_firstNotif && (prefs.getBool('popups') ?? true)) {
        for (final c in snap.docChanges.where((c) => c.type == DocumentChangeType.added)) {
          _alert(c.doc.data()?['title'] ?? 'Payly', c.doc.data()?['body'] ?? '', nid: c.doc.id);
        }
      }
      _firstNotif = false;
      if (mounted) setState(_recount);
    }, onError: (_) {}));
  }

  void _listenPayments() {
    // money received
    _subs.add(Db.fs.collection('transfers').where('participants', arrayContains: Db.uid).snapshots().listen((snap) {
      if (!_firstPay) {
        for (final c in snap.docChanges.where((c) => c.type == DocumentChangeType.added && !c.doc.metadata.hasPendingWrites)) {
          final t = c.doc.data()!;
          if (t['type'] == 'p2p' && t['to'] == Db.uid) _alert('${rupees(t['amount'])} received', 'from ${t['fromName']}', icon: Icons.south_west, tab: 4);
          if (t['type'] == 'admin' && t['direction'] == 'credit') _alert('${rupees(t['amount'])} added to your wallet', t['note'] ?? '', icon: Icons.account_balance_wallet, tab: 4);
        }
      }
      _firstPay = false;
    }, onError: (_) {}));
    // new chat messages from other people
    _subs.add(Db.myChats().listen((snap) {
      for (final d in snap.docs) {
        final m = d.data();
        final ts = (m['lastTs'] as Timestamp?)?.toDate();
        if (ts == null) continue;
        final prev = _chatSeen[d.id];
        _chatSeen[d.id] = ts;
        if (_firstChat || m['lastFrom'] == Db.uid || (prev != null && !ts.isAfter(prev)) || d.metadata.hasPendingWrites) continue;
        final from = (m['lastFrom'] ?? '') as String;
        final name = ((m['names'] ?? {}) as Map)[from] ?? 'New message';
        _alert('$name', '${m['lastMsg'] ?? ''}', icon: Icons.chat_bubble, tab: 0);
      }
      _firstChat = false;
    }, onError: (_) {}));
    // money requests
    _subs.add(Db.incomingRequests().listen((docs) {
      if (!_firstReq) {
        for (final d in docs) {
          if (!_seenReq.add(d.id)) continue;
          final r = d.data();
          _alert('${r['fromName']} requested ${rupees(r['amount'])}', r['note'] ?? '', icon: Icons.request_page, record: false);
        }
      } else {
        _seenReq.addAll(docs.map((d) => d.id));
      }
      _firstReq = false;
    }, onError: (_) {}));
  }

  Future<void> _listenShake() async {
    _subs.add(userAccelerometerEventStream().listen((e) async {
      final g = math.sqrt(e.x * e.x + e.y * e.y + e.z * e.z);
      if (g < 22 || DateTime.now().difference(_lastShake) < const Duration(seconds: 2)) return;
      _lastShake = DateTime.now();
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool('shake_scan') ?? false) navKey.currentState?.push(MaterialPageRoute(builder: (_) => const ScanScreen()));
    }, onError: (_) {}));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _readPoll?.cancel();
    ChatSocket.I.disconnect();
    BudgetStore.data.removeListener(_checkBudget);
    BudgetStore.stop();
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  // ------------------------------------------------------------ UI
  @override
  Widget build(BuildContext context) {
    if (_bootError != null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const IconBadge(Icons.cloud_off, Colors.orange, size: 72),
              const SizedBox(height: 16),
              const Text("We couldn't load your account", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Text(_bootError!, textAlign: TextAlign.center, style: TextStyle(color: context.muted)),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: () {
                  setState(() => _bootError = null);
                  _boot();
                },
                child: const Text('Try again'),
              ),
              TextButton(onPressed: appLogout, child: const Text('Log out')),
            ]),
          ),
        ),
      );
    }
    if (!_ready) return const Scaffold(body: PaylyLoader(label: 'Setting things up…'));

    _visited.add(_tab);
    final pages = <Widget>[
      HomeTab(onTab: (i) => setState(() => _tab = i)),
      const SafeArea(bottom: false, child: SearchTab()),
      const SizedBox(),
      SafeArea(bottom: false, child: AlertsTab(
        items: [for (final e in _all.entries) if (!_delIds.contains(e.key)) {...e.value, 'id': e.key}],
        readIds: _readIds,
        onRead: _markRead,
        onDelete: _deleteNotif,
        onMarkAll: _markAllRead,
        onClearAll: _clearAllNotifs,
      )),
      const SafeArea(bottom: false, child: HistoryTab(embedded: true)),
    ];

    Widget item(int i, IconData off, IconData on, String label, {int badge = 0}) {
      final sel = _tab == i;
      final c = sel ? kPrimary : context.muted;
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: () {
            setState(() {
              _tab = i;
              _visited.add(i);
            });
          },
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Badge(isLabelVisible: badge > 0, label: Text('$badge'), child: Icon(sel ? on : off, size: 26, color: c)),
            const SizedBox(height: 3),
            Text(label, style: TextStyle(fontSize: 11.5, fontWeight: sel ? FontWeight.w800 : FontWeight.w500, color: c)),
          ]),
        ),
      );
    }

    return Scaffold(
      extendBody: true,
      body: Stack(children: [
        // Tabs are built when first opened and then kept alive: instant switching, scroll positions kept.
        IndexedStack(index: _tab, children: [for (var i = 0; i < pages.length; i++) _visited.contains(i) ? pages[i] : const SizedBox.shrink()]),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: IgnorePointer(
            child: AnimatedSlide(
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutCubic,
              offset: _offline ? Offset.zero : const Offset(0, -1.6),
              child: SafeArea(
                child: Center(
                  child: Container(
                    margin: const EdgeInsets.only(top: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(color: const Color(0xFF3B3355), borderRadius: BorderRadius.circular(22), boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 10)]),
                    child: const Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.cloud_off_rounded, color: Colors.white, size: 16),
                      SizedBox(width: 8),
                      Text("You're offline. Showing saved data", style: TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600)),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
      ]),
      // Floating pill bar (not attached to the bottom edge)
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: SizedBox(
            height: 74,
            child: Stack(clipBehavior: Clip.none, alignment: Alignment.bottomCenter, children: [
              Container(
                height: 66,
                decoration: BoxDecoration(
                  color: context.surface,
                  borderRadius: BorderRadius.circular(34),
                  border: Border.all(color: context.line),
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: context.isDark ? 0.5 : 0.14), blurRadius: 22, offset: const Offset(0, 8))],
                ),
                child: Row(children: [
                  item(0, Icons.home_outlined, Icons.home_rounded, 'Home'),
                  item(1, Icons.search_rounded, Icons.search_rounded, 'Search'),
                  const Expanded(child: SizedBox()),
                  item(3, Icons.notifications_none_rounded, Icons.notifications_rounded, 'Alerts', badge: _unread),
                  item(4, Icons.history_rounded, Icons.history_toggle_off_rounded, 'History'),
                ]),
              ),
              Positioned(
                bottom: 18,
                child: GestureDetector(
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ScanScreen())),
                  child: Container(
                    width: 68,
                    height: 68,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: kHeaderGradient,
                      border: Border.all(color: context.surface, width: 4),
                      boxShadow: [BoxShadow(color: kPrimary.withValues(alpha: 0.45), blurRadius: 16, offset: const Offset(0, 6))],
                    ),
                    child: const Icon(Icons.qr_code_scanner_rounded, color: Colors.white, size: 32),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
