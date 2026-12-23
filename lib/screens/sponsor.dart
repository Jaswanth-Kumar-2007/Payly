import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme.dart';
import '../upi.dart';
import 'pay.dart';

const kRepoUrl = 'https://github.com/Jaswanth-Kumar-2007/Payly';
const kSponsorVpa = '7670841203@ybl';
const kSponsorName = 'Jaswanth Kumar';

Future<void> openRepo(BuildContext context) async {
  final ok = await launchUrl(Uri.parse(kRepoUrl), mode: LaunchMode.externalApplication).catchError((_) => false);
  if (!ok && context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not open the browser. Search "Jaswanth-Kumar-2007/Payly" on GitHub.')));
}

/// Star the repo and sponsor the developer. Sponsoring is a normal payment to a UPI ID through the user's own UPI app.
class SponsorScreen extends StatelessWidget {
  const SponsorScreen({super.key});

  void _pay(BuildContext context, double? amount) => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => PayScreen(payee: UpiPayee(vpa: kSponsorVpa, name: kSponsorName, amount: amount, note: 'Payly sponsor'))),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Support Payly')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: const LinearGradient(colors: [Color(0xFF7B3FE4), Color(0xFF4A1FA8)], begin: Alignment.topLeft, end: Alignment.bottomRight),
          ),
          child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Payly is free and open source', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
            SizedBox(height: 6),
            Text('Built and maintained by one developer. A star on GitHub or a small contribution helps keep it going. Both are optional and never affect your account.', style: TextStyle(color: Colors.white70, height: 1.4)),
          ]),
        ),
        const SizedBox(height: 16),
        Card(
          child: ListTile(
            leading: const IconBadge(Icons.star_rounded, Color(0xFFF5A623), size: 40),
            title: const Text('Star the repo on GitHub', style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: const Text('Jaswanth-Kumar-2007/Payly'),
            trailing: const Icon(Icons.open_in_new),
            onTap: () => openRepo(context),
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Row(children: [IconBadge(Icons.favorite_rounded, Color(0xFFE5484D), size: 40), SizedBox(width: 12), Text('Sponsor the developer', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800))]),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(color: context.greyBox, borderRadius: BorderRadius.circular(14)),
                child: Row(children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('UPI ID', style: TextStyle(fontSize: 11.5, color: context.muted)),
                    const SelectableText(kSponsorVpa, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                  ])),
                  IconButton(
                    tooltip: 'Copy',
                    icon: const Icon(Icons.copy_rounded),
                    onPressed: () {
                      Clipboard.setData(const ClipboardData(text: kSponsorVpa));
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('UPI ID copied')));
                    },
                  ),
                ]),
              ),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final a in [20, 50, 100, 500]) OutlinedButton(onPressed: () => _pay(context, a.toDouble()), child: Text('₹$a')),
                OutlinedButton(onPressed: () => _pay(context, null), child: const Text('Other amount')),
              ]),
              const SizedBox(height: 10),
              Text('Opens your UPI app (PhonePe, Paytm, Navi ...) to complete the payment. Thank you!', style: TextStyle(fontSize: 12.5, color: context.muted)),
            ]),
          ),
        ),
      ]),
    );
  }
}
