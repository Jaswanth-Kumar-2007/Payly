import 'package:flutter/material.dart';

import '../services.dart';
import '../theme.dart';
import '../upi.dart';
import '../widgets.dart';
import 'pin.dart';

class MyQrScreen extends StatefulWidget {
  const MyQrScreen({super.key});
  @override
  State<MyQrScreen> createState() => _MyQrScreenState();
}

class _MyQrScreenState extends State<MyQrScreen> {
  final _amount = TextEditingController();
  final _key = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final amt = double.tryParse(_amount.text.trim());
    final data = buildUpiUri(vpa: Db.myVpa, name: Session.name, amount: (amt != null && amt > 0) ? amt : null);
    return Scaffold(
      appBar: AppBar(title: const Text('My QR code')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        RepaintBoundary(key: _key, child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(gradient: kHeaderGradient, borderRadius: BorderRadius.circular(26)),
          child: Column(children: [
            const Text('Payly', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: 1)),
            const SizedBox(height: 14),
            Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)), child: PaylyQr(data: data, size: 230)),
            const SizedBox(height: 14),
            Text(Session.name, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
            Text(Db.myVpa, style: const TextStyle(color: Colors.white70)),
            const SizedBox(height: 6),
            const Text('Scan with Payly or any UPI app', style: TextStyle(color: Colors.white54, fontSize: 12)),
          ]),
        )),
        const SizedBox(height: 16),
        TextField(
          controller: _amount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(prefixText: '₹ ', labelText: 'Fixed amount (optional)'),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => shareWidgetAsImage(_key, 'payly_qr', text: 'Pay ${Session.name} on Payly • ${Db.myVpa}'),
          icon: const Icon(Icons.share),
          label: const Text('Share QR code'),
        ),
      ]),
    );
  }
}
