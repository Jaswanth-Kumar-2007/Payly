import '../theme.dart';
import 'package:flutter/material.dart';

class SplashScreen extends StatefulWidget {
  final Widget next;
  const SplashScreen({super.key, required this.next});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..forward();

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 2400), () {
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        PageRouteBuilder(pageBuilder: (_, _, _) => widget.next, transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child)),
      );
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPrimary,
      body: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ScaleTransition(
            scale: CurvedAnimation(parent: _c, curve: Curves.elasticOut),
            child: Container(
              width: 110,
              height: 110,
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(28)),
              child: const Center(child: Text('P', style: TextStyle(fontSize: 72, fontWeight: FontWeight.w900, color: kPrimary))),
            ),
          ),
          const SizedBox(height: 20),
          FadeTransition(
            opacity: _c,
            child: const Text('Payly', style: TextStyle(fontSize: 38, fontWeight: FontWeight.bold, color: Colors.white, letterSpacing: 1)),
          ),
          const SizedBox(height: 6),
          FadeTransition(
            opacity: _c,
            child: const Text('Powered by KJK', style: TextStyle(fontSize: 14, color: Colors.white70, letterSpacing: 2)),
          ),
        ]),
      ),
    );
  }
}
