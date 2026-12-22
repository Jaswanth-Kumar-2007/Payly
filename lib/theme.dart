import 'package:flutter/material.dart';

const kPrimary = Color(0xFF5B2EA6); // deep violet
const kPrimaryDark = Color(0xFF3F1D7A);
const kAccent = Color(0xFF00BFA5);
const kBg = Color(0xFFF4F2F9);

const kHeaderGradient = LinearGradient(
  colors: [Color(0xFF6A3DC0), Color(0xFF3F1D7A)],
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
);

ThemeData buildTheme([Brightness b = Brightness.light]) {
  final dark = b == Brightness.dark;
  return ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: kPrimary, brightness: b),
      useMaterial3: true,
      scaffoldBackgroundColor: dark ? const Color(0xFF110E1A) : kBg,
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: CupertinoPageTransitionsBuilder(), // smooth slide + swipe-back
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      }),
      snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
      dialogTheme: DialogThemeData(backgroundColor: dark ? const Color(0xFF1D1830) : Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22))),
      bottomSheetTheme: BottomSheetThemeData(backgroundColor: dark ? const Color(0xFF1D1830) : Colors.white),
      appBarTheme: AppBarTheme(backgroundColor: dark ? const Color(0xFF1D1730) : kPrimary, foregroundColor: Colors.white, elevation: 0),
      cardTheme: CardThemeData(color: dark ? const Color(0xFF1D1830) : Colors.white, elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(backgroundColor: kPrimary, minimumSize: const Size.fromHeight(48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
      ),
      inputDecorationTheme: InputDecorationTheme(border: OutlineInputBorder(borderRadius: BorderRadius.circular(14))),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: dark ? const Color(0xFF1D1830) : Colors.white,
        indicatorColor: kPrimary.withValues(alpha: 0.12),
        labelTextStyle: WidgetStatePropertyAll(const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
      ),
    );
}

/// Fade + slide-up entrance animation, staggered by [index].
class FadeSlide extends StatelessWidget {
  final int index;
  final Widget child;
  const FadeSlide({super.key, this.index = 0, required this.child});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: Duration(milliseconds: 380 + index * 90),
        curve: Curves.easeOutCubic,
        builder: (_, v, c) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 24 * (1 - v)), child: c)),
        child: child,
      );
}

/// Round coloured icon used across the app.
class IconBadge extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  const IconBadge(this.icon, this.color, {super.key, this.size = 46});
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * 0.34),
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [color.withValues(alpha: 0.20), color.withValues(alpha: 0.08)]),
        ),
        child: Glyph3D(icon, color, size: size * 0.52),
      );
}

/// Icon glyph tilted in real 3D (perspective + rotation) with a layered
/// extrusion and soft shadow, so it looks like a solid object on the plate.
class Glyph3D extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  final Color? depth;
  const Glyph3D(this.icon, this.color, {super.key, required this.size, this.depth});

  @override
  Widget build(BuildContext context) {
    final d = depth ?? HSLColor.fromColor(color).withLightness((HSLColor.fromColor(color).lightness * 0.55).clamp(0.0, 1.0)).toColor();
    final step = size * 0.045;
    final layers = <Widget>[
      // ground shadow
      Transform.translate(offset: Offset(size * 0.14, size * 0.18), child: Icon(icon, size: size, color: Colors.black.withValues(alpha: 0.16))),
      // extrusion (back to front)
      for (var i = 4; i >= 1; i--) Transform.translate(offset: Offset(step * i, step * i), child: Icon(icon, size: size, color: d)),
      Icon(icon, size: size, color: color),
    ];
    return Transform(
      alignment: Alignment.center,
      transform: Matrix4.identity()
        ..setEntry(3, 2, 0.0022)
        ..rotateX(-0.42)
        ..rotateY(-0.5)
        ..rotateZ(0.08),
      child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: layers),
    );
  }
}

/// Theme-aware surface colours used by screens (light / dark).
extension AppColors on BuildContext {
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
  Color get surface => isDark ? const Color(0xFF1D1830) : Colors.white;
  Color get greyBox => isDark ? const Color(0xFF2A2440) : const Color(0xFFF4F4F6);
  Color get soft => isDark ? const Color(0xFF2E2547) : const Color(0xFFF3EDFF);
  Color get muted => isDark ? const Color(0xFFB4AFC4) : const Color(0xFF6B6880);
  Color get line => isDark ? Colors.white12 : Colors.black12;
}

/// App-wide theme mode (persisted in SharedPreferences by the Preferences screen).
final themeMode = ValueNotifier<ThemeMode>(ThemeMode.light);

/// Branded loading animation: pulsing "P" inside a spinning ring.
class PaylyLoader extends StatefulWidget {
  final double size;
  final String? label;
  const PaylyLoader({super.key, this.size = 64, this.label});
  @override
  State<PaylyLoader> createState() => _PaylyLoaderState();
}

class _PaylyLoaderState extends State<PaylyLoader> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        AnimatedBuilder(
          animation: _c,
          builder: (_, _) {
            final pulse = 0.88 + 0.12 * (0.5 + 0.5 * (1 - (2 * _c.value - 1).abs()));
            return SizedBox(
              width: s,
              height: s,
              child: Stack(alignment: Alignment.center, children: [
                Transform.rotate(angle: _c.value * 6.2832, child: SizedBox(width: s, height: s, child: CircularProgressIndicator(value: 0.28, strokeWidth: 3.5, color: kPrimary, backgroundColor: kPrimary.withValues(alpha: 0.12)))),
                Transform.scale(
                  scale: pulse,
                  child: Container(
                    width: s * 0.62,
                    height: s * 0.62,
                    decoration: BoxDecoration(gradient: kHeaderGradient, borderRadius: BorderRadius.circular(s * 0.2)),
                    child: Center(child: Text('P', style: TextStyle(color: Colors.white, fontSize: s * 0.38, fontWeight: FontWeight.w900))),
                  ),
                ),
              ]),
            );
          },
        ),
        if (widget.label != null) Padding(padding: const EdgeInsets.only(top: 14), child: Text(widget.label!, style: TextStyle(color: context.muted))),
      ]),
    );
  }
}
