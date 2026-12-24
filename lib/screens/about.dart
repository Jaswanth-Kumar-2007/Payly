import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../main.dart';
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

const kNotice = [
  ('General-purpose app', 'Payly is a general-purpose, open-source project made for learning and demonstration. It is not a bank, a payment company or a licensed payment service.'),
  ('Not for real payment use', 'The wallet balance is managed by the Payly admin and is not real money. Do not use Payly to send, receive or hold money you cannot afford to lose. Payments to other UPI IDs are handed to your own UPI app, and those payments are between you and that app.'),
  ('Follow the law', 'Use Payly only for lawful purposes and obey every law that applies to you. Do not use it for fraud, money laundering, scams, harassment, or any other illegal activity.'),
  ('The maker is not responsible', 'Any misuse of this app, any illegal use, and any loss or damage that comes from using it is not related to, and is not the responsibility of, the maker, Jaswanth Kumar. You use it at your own risk.'),
];

const kMit = '''MIT License

Copyright (c) 2026 Jaswanth Kumar

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.''';

/// About Payly: version, the notice that this is not for real payments, the MIT licence, and the optional star / sponsor links.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  void _pay(BuildContext context, double? amount) => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => PayScreen(payee: UpiPayee(vpa: kSponsorVpa, name: kSponsorName, amount: amount, note: 'Payly sponsor'))),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('About Payly')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: const LinearGradient(colors: [Color(0xFF7B3FE4), Color(0xFF4A1FA8)], begin: Alignment.topLeft, end: Alignment.bottomRight),
          ),
          child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Payly', style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
            SizedBox(height: 4),
            Text('Version $kAppVersion  ·  Powered by KJK', style: TextStyle(color: Colors.white70)),
            SizedBox(height: 8),
            Text('Free and open source (MIT). Made by Jaswanth Kumar.', style: TextStyle(color: Colors.white70, height: 1.4)),
          ]),
        ),
        const SizedBox(height: 16),
        Card(
          color: const Color(0xFFFFF4E0),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Row(children: [Icon(Icons.warning_amber_rounded, color: Color(0xFFB45309)), SizedBox(width: 8), Text('Important notice', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF7A3E00)))]),
              const SizedBox(height: 10),
              for (final n in kNotice) ...[
                Text(n.$1, style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF3B2A12))),
                const SizedBox(height: 2),
                Text(n.$2, style: const TextStyle(height: 1.4, color: Color(0xFF3B2A12))),
                const SizedBox(height: 10),
              ],
            ]),
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: ListTile(
            leading: const IconBadge(Icons.gavel_rounded, Color(0xFF4A1FA8), size: 40),
            title: const Text('MIT License', style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: const Text('Copyright (c) 2026 Jaswanth Kumar'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LicenseScreen())),
          ),
        ),
        Card(
          child: ListTile(
            leading: const IconBadge(Icons.star_rounded, Color(0xFFF5A623), size: 40),
            title: const Text('Star Payly on GitHub', style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: const Text('Jaswanth-Kumar-2007/Payly'),
            trailing: const Icon(Icons.open_in_new),
            onTap: () => openRepo(context),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Row(children: [IconBadge(Icons.favorite_rounded, Color(0xFFE5484D), size: 40), SizedBox(width: 12), Text('Sponsor the developer', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800))]),
              const SizedBox(height: 6),
              Text('Optional. It never affects your account.', style: TextStyle(fontSize: 12.5, color: context.muted)),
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
        const SizedBox(height: 24),
      ]),
    );
  }
}

class LicenseScreen extends StatelessWidget {
  const LicenseScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('MIT License')),
        body: const SingleChildScrollView(padding: EdgeInsets.all(16), child: SelectableText(kMit, style: TextStyle(height: 1.5))),
      );
}
