import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../upi.dart';
import 'pay.dart';

class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});
  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final _controller = MobileScannerController();
  bool _handled = false;
  bool _torch = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handle(BarcodeCapture? cap) {
    if (_handled || cap == null) return;
    for (final b in cap.barcodes) {
      final payee = UpiPayee.parse(b.rawValue ?? '');
      if (payee != null) {
        _handled = true;
        VpaNames.save(payee.vpa, payee.name);
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => PayScreen(payee: payee)));
        return;
      }
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Not a UPI QR code')));
  }

  Future<void> _upload() async {
    final f = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (f == null) return;
    final cap = await _controller.analyzeImage(f.path);
    if (cap == null || cap.barcodes.isEmpty) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No QR code found in that image')));
      return;
    }
    _handle(cap);
  }

  @override
  Widget build(BuildContext context) {
    const box = 290.0;
    return Scaffold(
      backgroundColor: const Color(0xFF120A1F),
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
            child: Row(children: [
              IconButton(icon: const Icon(Icons.arrow_back, color: Colors.white), onPressed: () => Navigator.pop(context)),
              const Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Scan any QR', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                  Text('Works with any UPI QR code', style: TextStyle(color: Colors.white70, fontSize: 13)),
                ]),
              ),
            ]),
          ),
          const Spacer(),
          SizedBox(
            width: box + 40,
            height: box + 40,
            child: Stack(alignment: Alignment.center, children: [
              ClipRRect(borderRadius: BorderRadius.circular(24), child: SizedBox(width: box, height: box, child: MobileScanner(controller: _controller, onDetect: _handle))),
              CustomPaint(size: const Size(box + 40, box + 40), painter: _Corners()),
            ]),
          ),
          const SizedBox(height: 26),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            _Round(Icons.image_outlined, 'Upload QR', _upload),
            const SizedBox(width: 44),
            _Round(_torch ? Icons.flashlight_off : Icons.flashlight_on_outlined, 'Torch', () async {
              await _controller.toggleTorch();
              setState(() => _torch = !_torch);
            }),
          ]),
          const Spacer(),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 32),
            child: Text('Pay instantly to any Payly user, or to any UPI ID through your UPI app', textAlign: TextAlign.center, style: TextStyle(color: Colors.white70)),
          ),
          const SizedBox(height: 28),
        ]),
      ),
    );
  }
}

class _Round extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _Round(this.icon, this.label, this.onTap);
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Column(children: [
          Container(width: 62, height: 62, decoration: const BoxDecoration(color: Color(0xFF2A2236), shape: BoxShape.circle), child: Icon(icon, color: Colors.white, size: 28)),
          const SizedBox(height: 8),
          Text(label, style: const TextStyle(color: Colors.white)),
        ]),
      );
}

class _Corners extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..color = const Color(0xFF9B5CFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    const l = 46.0, r = 20.0;
    final w = s.width, h = s.height;
    Path c(double x, double y, int sx, int sy) => Path()
      ..moveTo(x + sx * l, y)
      ..lineTo(x + sx * r, y)
      ..quadraticBezierTo(x, y, x, y + sy * r)
      ..lineTo(x, y + sy * l);
    canvas.drawPath(c(2, 2, 1, 1), p);
    canvas.drawPath(c(w - 2, 2, -1, 1), p);
    canvas.drawPath(c(2, h - 2, 1, -1), p);
    canvas.drawPath(c(w - 2, h - 2, -1, -1), p);
  }

  @override
  bool shouldRepaint(_) => false;
}
