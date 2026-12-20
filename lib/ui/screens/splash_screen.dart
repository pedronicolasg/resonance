import 'package:material_ui/material_ui.dart';

import '../../design/design.dart';
import '../shell/nav_widgets.dart';

/// Abertura: a marca sobre o preto, uma única entrada suave.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      _ctrl.value = 1;
    } else if (!_ctrl.isAnimating && _ctrl.value == 0) {
      _ctrl.forward();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final curve = CurvedAnimation(parent: _ctrl, curve: Motion.out);
    return Scaffold(
      body: Center(
        child: FadeTransition(
          opacity: curve,
          child: SlideTransition(
            position: Tween(
              begin: const Offset(0, 0.04),
              end: Offset.zero,
            ).animate(curve),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const LogoMark(size: 132),
                const SizedBox(height: Sp.x2),
                Text(
                  'RESONANCE',
                  style: Type.title.copyWith(
                    letterSpacing: 9,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: Sp.x4),
                ScaleTransition(
                  scale: Tween(begin: 0.0, end: 1.0).animate(curve),
                  child: const SlantMark(width: 40, height: 4),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
