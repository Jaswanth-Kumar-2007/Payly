import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme.dart';
import '../upi_launcher.dart';

/// Result of the picker: [app] is the chosen app, null with [noApps] true when none is installed, null when the user cancelled.
class UpiPick {
  final UpiApp? app;
  final bool noApps;

  /// The user chose to open the app with only the person filled in and type the amount there (Payly copies it).
  final bool withoutAmount;
  const UpiPick(this.app, {this.noApps = false, this.withoutAmount = false});
}

/// Lists the UPI apps installed on this phone and returns the one the user taps.
/// The last used app is shown first. One installed app is used without asking.
Future<UpiPick> pickUpiApp(BuildContext context, {required String amountText, required String toName, bool canSkipAmount = false}) async {
  final apps = await UpiLauncher.installedApps();
  if (apps.isEmpty) return const UpiPick(null, noApps: true);
  final prefs = await SharedPreferences.getInstance();
  final last = prefs.getString('last_upi_app');
  apps.sort((a, b) => (b.package == last ? 1 : 0) - (a.package == last ? 1 : 0));
  if (apps.length == 1 && !canSkipAmount) return UpiPick(apps.first);
  if (!context.mounted) return const UpiPick(null);
  var withoutAmount = false;
  final chosen = await showModalBottomSheet<UpiApp>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Pay $amountText with', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          Text('to $toName', style: TextStyle(color: ctx.muted)),
          const SizedBox(height: 8),
          if (canSkipAmount)
            StatefulBuilder(
              builder: (c, set) => SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Open without the amount', style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: const Text('Use this if the app says "declined for security reasons". Payly copies the amount; paste it in the app.'),
                value: withoutAmount,
                onChanged: (v) => set(() => withoutAmount = v),
              ),
            ),
          Flexible(
            child: ListView(shrinkWrap: true, children: [
              for (final a in apps)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: a.icon == null ? const CircleAvatar(child: Icon(Icons.account_balance_wallet_outlined)) : ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.memory(a.icon!, width: 42, height: 42)),
                  title: Text(a.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                  trailing: a.package == last ? Text('Last used', style: TextStyle(color: ctx.muted, fontSize: 12)) : const Icon(Icons.chevron_right),
                  onTap: () => Navigator.pop(ctx, a),
                ),
            ]),
          ),
        ]),
      ),
    ),
  );
  if (chosen != null) await prefs.setString('last_upi_app', chosen.package);
  return UpiPick(chosen, withoutAmount: withoutAmount);
}
