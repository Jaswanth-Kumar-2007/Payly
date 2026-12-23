import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../main.dart';
import '../services.dart';
import '../theme.dart';
import '../upi.dart';
import '../widgets.dart';
import 'admin.dart';
import 'budget.dart';
import 'pin.dart';
import 'sponsor.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _admin = false;
  final _qrKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    Db.isAdmin().then((a) {
      if (mounted) setState(() => _admin = a);
    });
  }

  void _push(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w));

  Future<void> _editName() async {
    final c = TextEditingController(text: Session.name);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Change name'),
        content: TextField(controller: c, autofocus: true, maxLength: 40, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Full name', border: OutlineInputBorder())),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    if (name == null || name.length < 2) return;
    try {
      await Db.updateName(name);
      Session.name = name;
      if (mounted) setState(() {});
    } catch (e) {
      messengerKey.currentState?.showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }

  Future<void> _pickAvatar() async {
    final i = await showModalBottomSheet<int>(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Choose your profile icon', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 18),
          Wrap(spacing: 16, runSpacing: 16, alignment: WrapAlignment.center, children: [
            for (var i = 0; i < kAvatars.length; i++)
              GestureDetector(
                onTap: () => Navigator.pop(ctx, i),
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Session.avatar == i ? kPrimary : Colors.transparent, width: 2.5)),
                  child: i == 0
                      ? CircleAvatar(radius: 28, backgroundColor: kPrimary, child: Text(Session.name.isEmpty ? '?' : Session.name[0].toUpperCase(), style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)))
                      : CircleAvatar(radius: 28, backgroundColor: kAvatars[i].$2, child: Icon(kAvatars[i].$1, color: Colors.white, size: 28)),
                ),
              ),
          ]),
        ]),
      ),
    );
    if (i == null) return;
    try {
      await Db.setAvatar(i);
      Session.avatar = i;
      if (mounted) setState(() {});
    } catch (e) {
      messengerKey.currentState?.showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final qr = buildUpiUri(vpa: Db.myVpa, name: Session.name);
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: ListView(children: [
        const SizedBox(height: 14),
        Center(
          child: Stack(children: [
            GestureDetector(onTap: _pickAvatar, child: const UserAvatar(radius: 42)),
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(color: kPrimary, shape: BoxShape.circle, border: Border.all(color: context.surface, width: 2)),
                child: const Icon(Icons.edit, size: 14, color: Colors.white),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 10),
        Center(
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: _editName,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Flexible(child: Text(Session.name, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800), overflow: TextOverflow.ellipsis)),
                const SizedBox(width: 6),
                Icon(Icons.edit_outlined, size: 17, color: context.muted),
              ]),
            ),
          ),
        ),
        Center(child: Text(Db.myVpa, style: TextStyle(color: context.muted))),
        const SizedBox(height: 16),
        Center(
          child: RepaintBoundary(
            key: _qrKey,
            child: Container(
              width: 250,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: context.line)),
              child: Column(children: [
                const Text('Payly', style: TextStyle(color: kPrimary, fontWeight: FontWeight.w900, fontSize: 18)),
                const SizedBox(height: 8),
                PaylyQr(data: qr, size: 200),
                const SizedBox(height: 8),
                Text(Session.name, style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.w700)),
                Text(Db.myVpa, style: const TextStyle(color: Colors.black54, fontSize: 12)),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Center(
          child: OutlinedButton.icon(
            onPressed: () => shareWidgetAsImage(_qrKey, 'payly_qr', text: 'Pay ${Session.name} on Payly • ${Db.myVpa}'),
            icon: const Icon(Icons.share_outlined),
            label: const Text('Share QR code'),
          ),
        ),
        const _Header('Bank account'),
        StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: Db.walletDoc.snapshots(),
          builder: (context, snap) => ListTile(
            leading: const IconBadge(Icons.account_balance, kPrimary),
            title: const Text(kBankName),
            subtitle: const Text('Primary and only account'),
            trailing: Text(rupees((snap.data?.data()?['balance'] ?? 0) as int), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          ),
        ),
        const _Header('Settings'),
        _tile(Icons.savings_rounded, 'Budget tracker', () => _push(const BudgetScreen()), color: const Color(0xFF00A86B)),
        _tile(Icons.tune, 'Preferences', () => _push(const PreferencesScreen())),
        _tile(Icons.security, 'Security', () => _push(const SecurityScreen())),
        _tile(Icons.support_agent, 'Help & support', () => showDialog(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('Help & support'),
                content: const Text('Payments to @kjk IDs move wallet money instantly.\nPayments to other UPI IDs open your own UPI app.\n\nFor wallet top-ups or issues, contact the Payly admin.'),
                actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
              ),
            )),
        _tile(Icons.star_rounded, 'Star Payly on GitHub', () => openRepo(context), color: const Color(0xFFF5A623)),
        _tile(Icons.favorite_rounded, 'Sponsor the developer', () => _push(const SponsorScreen()), color: const Color(0xFFE5484D)),
        _tile(Icons.info_outline, 'About Payly', () => showAboutDialog(
              context: context,
              applicationName: 'Payly',
              applicationVersion: kAppVersion,
              applicationLegalese: 'Powered by KJK\nOpen source: github.com/Jaswanth-Kumar-2007/Payly\nWallet balance is managed by the Payly admin.',
            )),
        if (_admin) _tile(Icons.admin_panel_settings, 'Admin panel', () => _push(const AdminScreen()), color: Colors.deepPurple),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.logout, color: Colors.red),
          title: const Text('Log out', style: TextStyle(color: Colors.red)),
          onTap: appLogout,
        ),
        const SizedBox(height: 24),
      ]),
    );
  }

  Widget _tile(IconData i, String t, VoidCallback onTap, {Color color = kPrimary}) =>
      ListTile(leading: IconBadge(i, color, size: 40), title: Text(t), trailing: const Icon(Icons.chevron_right), onTap: onTap);
}

class _Header extends StatelessWidget {
  final String t;
  const _Header(this.t);
  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 4), child: Text(t, style: TextStyle(fontWeight: FontWeight.bold, color: context.muted)));
}

class PreferencesScreen extends StatefulWidget {
  const PreferencesScreen({super.key});
  @override
  State<PreferencesScreen> createState() => _PreferencesScreenState();
}

class _PreferencesScreenState extends State<PreferencesScreen> {
  SharedPreferences? _p;
  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) => setState(() => _p = p));
  }

  Future<void> _setTheme(String v) async {
    await _p!.setString('theme', v);
    themeMode.value = v == 'dark' ? ThemeMode.dark : v == 'light' ? ThemeMode.light : ThemeMode.system;
    setState(() {});
  }

  Widget _sw(String key, String title, String sub, {bool def = true}) => SwitchListTile(
        title: Text(title),
        subtitle: Text(sub),
        value: _p!.getBool(key) ?? def,
        onChanged: (v) async {
          await _p!.setBool(key, v);
          setState(() {});
        },
      );

  @override
  Widget build(BuildContext context) {
    final p = _p;
    if (p == null) return Scaffold(appBar: AppBar(title: const Text('Preferences')), body: const PaylyLoader());
    final theme = p.getString('theme') ?? 'light';
    return Scaffold(
      appBar: AppBar(title: const Text('Preferences')),
      body: ListView(children: [
        const _Header('Appearance'),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
          child: SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'light', icon: Icon(Icons.light_mode_outlined), label: Text('Light')),
              ButtonSegment(value: 'dark', icon: Icon(Icons.dark_mode_outlined), label: Text('Dark')),
              ButtonSegment(value: 'system', icon: Icon(Icons.phone_android), label: Text('System')),
            ],
            selected: {theme},
            onSelectionChanged: (s) => _setTheme(s.first),
          ),
        ),
        const _Header('General'),
        _sw('shake_scan', 'Shake to scan', 'Shake your phone to open the QR scanner', def: false),
        _sw('popups', 'Pop-up notifications', 'Show alerts at the top of the screen'),
        _sw('sound', 'Payment sound', 'Play a sound after a successful payment'),
        _sw('haptics', 'Vibration', 'Vibrate on successful payments'),
        _sw('show_balance', 'Show balance on open', 'Otherwise tap the wallet chip to reveal it', def: false),
      ]),
    );
  }
}

class SecurityScreen extends StatefulWidget {
  const SecurityScreen({super.key});
  @override
  State<SecurityScreen> createState() => _SecurityScreenState();
}

class _SecurityScreenState extends State<SecurityScreen> {
  SharedPreferences? _p;
  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) => setState(() => _p = p));
  }

  Future<void> _toggleLock(bool v) async {
    if (v) {
      final auth = LocalAuthentication();
      try {
        if (!await auth.isDeviceSupported()) {
          messengerKey.currentState?.showSnackBar(const SnackBar(content: Text('Set up a fingerprint, face or screen lock on your phone first.')));
          return;
        }
        final ok = await auth.authenticate(localizedReason: 'Confirm to enable app lock', biometricOnly: false);
        if (!ok) return;
      } catch (_) {
        messengerKey.currentState?.showSnackBar(const SnackBar(content: Text("App lock isn't available on this device.")));
        return;
      }
    }
    await _p!.setBool('app_lock', v);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final p = _p;
    if (p == null) return Scaffold(appBar: AppBar(title: const Text('Security')), body: const PaylyLoader());
    return Scaffold(
      appBar: AppBar(title: const Text('Security')),
      body: ListView(children: [
        SwitchListTile(
          title: const Text('App lock'),
          subtitle: const Text('Fingerprint / face or phone PIN when opening Payly'),
          value: p.getBool('app_lock') ?? false,
          onChanged: _toggleLock,
        ),
        ListTile(
          title: const Text('Change UPI PIN'),
          leading: const Icon(Icons.pin),
          onTap: () async {
            final ok = await changePin(context);
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok ? 'UPI PIN updated' : 'PIN not changed')));
          },
        ),
        const ListTile(leading: Icon(Icons.devices), title: Text('One device at a time'), subtitle: Text('Logging in on a new phone signs you out of the old one.')),
      ]),
    );
  }
}
