import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import 'main.dart' show navKey;
import 'services.dart';
import 'screens/my_qr.dart';
import 'screens/pin.dart';
import 'screens/profile.dart';
import 'theme.dart';

/// Preset avatars (index 0 is the initial-letter avatar).
const kAvatars = <(IconData, Color)>[
  (Icons.person, kPrimary),
  (Icons.face, Color(0xFF1E88E5)),
  (Icons.emoji_emotions, Color(0xFFEF6C00)),
  (Icons.pets, Color(0xFF8D6E63)),
  (Icons.rocket_launch, Color(0xFFE53935)),
  (Icons.sports_esports, Color(0xFF00897B)),
  (Icons.music_note, Color(0xFFD81B60)),
  (Icons.local_florist, Color(0xFF43A047)),
  (Icons.star, Color(0xFFF9A825)),
  (Icons.bolt, Color(0xFF3949AB)),
  (Icons.favorite, Color(0xFFC2185B)),
  (Icons.diamond, Color(0xFF00ACC1)),
];

/// Round avatar for the signed-in user (initial letter or chosen preset).
class UserAvatar extends StatelessWidget {
  final double radius;
  final bool onDark;
  const UserAvatar({super.key, this.radius = 24, this.onDark = false});

  @override
  Widget build(BuildContext context) {
    final a = Session.avatar;
    if (a > 0 && a < kAvatars.length) {
      final (icon, color) = kAvatars[a];
      return CircleAvatar(radius: radius, backgroundColor: color, child: Icon(icon, color: Colors.white, size: radius * 1.05));
    }
    final initial = Session.name.isEmpty ? '?' : Session.name[0].toUpperCase();
    return CircleAvatar(
      radius: radius,
      backgroundColor: onDark ? Colors.white : kPrimary.withValues(alpha: 0.14),
      child: Text(initial, style: TextStyle(color: kPrimary, fontWeight: FontWeight.w800, fontSize: radius * 0.85)),
    );
  }
}

/// Avatar with a small QR badge, opens Profile (QR badge opens My QR).
class ProfileAvatar extends StatelessWidget {
  final bool onDark;
  const ProfileAvatar({super.key, this.onDark = false});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 56,
      height: 54,
      child: Stack(children: [
        Positioned(
          left: 0,
          top: 0,
          child: GestureDetector(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfileScreen())),
            child: UserAvatar(radius: 24, onDark: onDark),
          ),
        ),
        Positioned(
          right: 0,
          bottom: 0,
          child: GestureDetector(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MyQrScreen())),
            child: Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(color: context.surface, shape: BoxShape.circle, border: Border.all(color: context.line)),
              child: Icon(Icons.qr_code_2, size: 15, color: Theme.of(context).colorScheme.onSurface),
            ),
          ),
        ),
      ]),
    );
  }
}

/// Light page header: avatar on the left, help on the right.
class PageHeader extends StatelessWidget {
  final String title;
  final Widget? trailing;
  const PageHeader({super.key, required this.title, this.trailing});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 12, 8),
        child: Row(children: [
          const ProfileAvatar(),
          const Spacer(),
          if (trailing != null) trailing!,
          IconButton(
            icon: const Icon(Icons.help_outline_rounded, size: 26),
            onPressed: () => showDialog(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('Help & support'),
                content: const Text('Payments to @kjk IDs move wallet money instantly.\nPayments to other UPI IDs open your own UPI app.\nFor wallet top-ups or issues, contact the Payly admin.'),
                actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
              ),
            ),
          ),
        ]),
      );
}

/// Main transfer action: violet disc with layered, diagonally tilted glyphs.
class BigAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final String? tag;
  const BigAction({super.key, required this.icon, required this.label, required this.onTap, this.tag});

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(
          width: 84,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(
              width: 64,
              height: 68,
              child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
                Container(
                  width: 60,
                  height: 60,
                  decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [Color(0xFF7B3FE4), Color(0xFF4A1FA8)], begin: Alignment.topLeft, end: Alignment.bottomRight)),
                ),
                // glyph tilted in 3D with extrusion
                const SizedBox.shrink(),
                Glyph3D(icon, const Color(0xFFF6EEFF), size: 28, depth: const Color(0xFF2E1070)),
                if (tag != null)
                  Positioned(
                    top: -2,
                    left: -4,
                    child: Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: const Color(0xFFFF5A1F), borderRadius: BorderRadius.circular(6)), child: Text(tag!, style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.bold))),
                  ),
              ]),
            ),
            const SizedBox(height: 6),
            Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12.5, height: 1.2)),
          ]),
        ),
      );
}

/// Payly QR: standard UPI payload (readable by any UPI scanner) with the Payly "P" in the middle.
class PaylyQr extends StatelessWidget {
  final String data;
  final double size;
  const PaylyQr({super.key, required this.data, this.size = 220});

  @override
  Widget build(BuildContext context) => QrImageView(
        data: data,
        size: size,
        backgroundColor: Colors.white,
        errorCorrectionLevel: QrErrorCorrectLevel.H,
        eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: kPrimaryDark),
        dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: Colors.black),
        embeddedImage: const AssetImage('assets/icon/icon.png'),
        embeddedImageStyle: QrEmbeddedImageStyle(size: Size(size * 0.22, size * 0.22)),
      );
}

/// Captures the widget under [key] (a RepaintBoundary) as a PNG and opens the share sheet.
Future<void> shareWidgetAsImage(GlobalKey key, String name, {String? text}) async {
  final ctx = key.currentContext;
  if (ctx == null) return;
  final boundary = ctx.findRenderObject() as RenderRepaintBoundary;
  final image = await boundary.toImage(pixelRatio: 3);
  final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}/$name.png');
  await file.writeAsBytes(bytes);
  await SharePlus.instance.share(ShareParams(files: [XFile(file.path, mimeType: 'image/png')], text: text));
}

/// WhatsApp-style heads-up notification that slides down from the top of the screen.
void showHeadsUp({required String title, required String body, IconData icon = Icons.notifications_active, VoidCallback? onTap}) {
  final overlay = navKey.currentState?.overlay;
  if (overlay == null) return;
  late OverlayEntry entry;
  var removed = false;
  void remove() {
    if (removed) return;
    removed = true;
    entry.remove();
  }

  entry = OverlayEntry(builder: (_) => _HeadsUp(title: title, body: body, icon: icon, onTap: () { remove(); onTap?.call(); }, onDone: remove));
  overlay.insert(entry);
}

class _HeadsUp extends StatefulWidget {
  final String title, body;
  final IconData icon;
  final VoidCallback onTap, onDone;
  const _HeadsUp({required this.title, required this.body, required this.icon, required this.onTap, required this.onDone});
  @override
  State<_HeadsUp> createState() => _HeadsUpState();
}

class _HeadsUpState extends State<_HeadsUp> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 320))..forward();
  double _drag = 0;

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(seconds: 5), _dismiss);
  }

  Future<void> _dismiss() async {
    if (!mounted) return;
    await _c.reverse();
    widget.onDone();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: SlideTransition(
        position: Tween(begin: const Offset(0, -1.3), end: Offset.zero).animate(CurvedAnimation(parent: _c, curve: Curves.easeOutBack)),
        child: GestureDetector(
          onTap: widget.onTap,
          onVerticalDragUpdate: (d) => setState(() => _drag = (_drag + d.delta.dy).clamp(-120, 0)),
          onVerticalDragEnd: (_) => _drag < -30 ? _dismiss() : setState(() => _drag = 0),
          child: Transform.translate(
            offset: Offset(0, _drag),
            child: Material(
              color: Colors.transparent,
              child: Container(
                margin: EdgeInsets.fromLTRB(10, top + 8, 10, 0),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: const Color(0xFF241B3D), borderRadius: BorderRadius.circular(22), boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 18, offset: Offset(0, 6))]),
                child: Row(children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(gradient: kHeaderGradient, borderRadius: BorderRadius.circular(14)),
                    child: Icon(widget.icon, color: Colors.white, size: 24),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        const Text('Payly', style: TextStyle(color: Colors.white54, fontSize: 12, fontWeight: FontWeight.w600)),
                        const SizedBox(width: 6),
                        const Text('• now', style: TextStyle(color: Colors.white38, fontSize: 12)),
                      ]),
                      const SizedBox(height: 2),
                      Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
                      if (widget.body.isNotEmpty) Text(widget.body, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 14)),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Branded receipt rendered off-screen and shared as a PNG image.
class ReceiptShareCard extends StatelessWidget {
  final bool ok;
  final int paise;
  final String title, subtitle, txnId, bank, when, note;
  final bool pending;
  const ReceiptShareCard({super.key, this.pending = false, required this.ok, required this.paise, required this.title, required this.subtitle, required this.txnId, required this.bank, required this.when, this.note = ''});

  @override
  Widget build(BuildContext context) {
    final c = pending ? const Color(0xFFB26A00) : (ok ? const Color(0xFF0F7B3A) : const Color(0xFFC62828));
    Widget row(String k, String v) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 92, child: Text(k, style: const TextStyle(color: Colors.black54, fontSize: 13))),
            Expanded(child: Text(v, style: const TextStyle(color: Colors.black87, fontSize: 13.5, fontWeight: FontWeight.w600))),
          ]),
        );
    return Material(
      color: Colors.white,
      child: SizedBox(
        width: 340,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
            color: c,
            child: Column(children: [
              const Text('Payly', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w900, fontSize: 16, letterSpacing: 1)),
              const SizedBox(height: 10),
              Icon(pending ? Icons.hourglass_top : (ok ? Icons.check_circle : Icons.cancel), color: Colors.white, size: 44),
              const SizedBox(height: 8),
              Text(rupees(paise), style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w800)),
              Text(pending ? 'Payment pending' : (ok ? 'Payment successful' : 'Payment failed'), style: const TextStyle(color: Colors.white70)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(children: [
              row('To', title),
              if (subtitle.isNotEmpty) row('UPI ID', subtitle),
              row('From', '${Session.name}\n${Db.myVpa}'),
              row('Bank', bank),
              row('Date', when),
              if (note.isNotEmpty) row('Note', note),
              row('Txn ID', txnId),
            ]),
          ),
          const Padding(padding: EdgeInsets.only(bottom: 16), child: Text('Powered by KJK', style: TextStyle(color: Colors.black38, fontSize: 12))),
        ]),
      ),
    );
  }
}

/// Places [card] outside the visible area (but still painted) so it can be captured as an image.
Widget offscreenCapture(GlobalKey key, Widget card, Widget child) => Stack(clipBehavior: Clip.hardEdge, children: [
      Positioned.fill(child: child),
      Positioned(left: -2000, top: 0, child: RepaintBoundary(key: key, child: card)),
    ]);
