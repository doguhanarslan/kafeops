import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Coffee decorations and small animations shared by the screens.
/// Everything is drawn, so there are no image files, and animations only move or fade, which is cheap to draw.

/// One coffee bean: an oval with the curved cut in the middle.
class CoffeeBean extends StatelessWidget {
  const CoffeeBean({super.key, this.size = 24, this.angle = 0, this.color, this.cut});
  final double size;
  final double angle;
  final Color? color;
  final Color? cut;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return CustomPaint(
      size: Size.square(size), // Room for the bean at any angle.
      painter: _BeansPainter([_Bean(0.5, 0.5, 1, angle)], color ?? colors.primary, cut ?? colors.surface, size),
    );
  }
}

/// Faint beans scattered over an area, always in the same places.
class BeanPattern extends StatelessWidget {
  const BeanPattern({super.key, required this.color, required this.cut, this.beanSize = 26});
  final Color color;
  final Color cut;
  final double beanSize;

  static final _beans = () {
    final random = Random(7);
    return [
      for (var i = 0; i < 18; i++)
        _Bean(random.nextDouble(), random.nextDouble(), 0.6 + random.nextDouble() * 0.6, random.nextDouble() * pi),
    ];
  }();

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(painter: _BeansPainter(_beans, color, cut, beanSize), size: Size.infinite),
  );
}

class _Bean {
  const _Bean(this.x, this.y, this.scale, this.angle);

  /// Position as a fraction of the area.
  final double x, y;
  final double scale;
  final double angle;
}

class _BeansPainter extends CustomPainter {
  _BeansPainter(this.beans, this.color, this.cut, this.size);
  final List<_Bean> beans;
  final Color color;
  final Color cut;
  final double size;

  @override
  void paint(Canvas canvas, Size area) {
    canvas.clipRect(Offset.zero & area); // Beans at the edge are cut off, not drawn outside.
    final fill = Paint()..color = color;
    final line = Paint()
      ..color = cut
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (final bean in beans) {
      final h = size * bean.scale;
      final w = h * 0.72;
      canvas
        ..save()
        ..translate(bean.x * area.width, bean.y * area.height)
        ..rotate(bean.angle)
        ..drawOval(Rect.fromCenter(center: Offset.zero, width: w, height: h), fill);
      line.strokeWidth = w * 0.1;
      canvas
        ..drawPath(
          Path()
            ..moveTo(0, -h * 0.4)
            ..cubicTo(-w * 0.32, -h * 0.12, w * 0.32, h * 0.12, 0, h * 0.4),
          line,
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_BeansPainter old) => old.color != color || old.cut != cut || old.size != size;
}

/// The loading indicator: a bean that turns, slowing down at each half turn.
class BeanSpinner extends StatefulWidget {
  const BeanSpinner({super.key, this.size = 40});
  final double size;

  @override
  State<BeanSpinner> createState() => _BeanSpinnerState();
}

class _BeanSpinnerState extends State<BeanSpinner> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat();
  late final _turns = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeInOutCubic,
  ).drive(Tween(begin: 0.0, end: 0.5));

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Yükleniyor',
    child: RotationTransition(
      turns: _turns,
      child: CoffeeBean(size: widget.size),
    ),
  );
}

/// Fades and slides its child in once. A higher [index] starts a little later, so lists come in one by one.
class Appear extends StatefulWidget {
  const Appear({super.key, this.index = 0, required this.child});
  final int index;
  final Widget child;

  @override
  State<Appear> createState() => _AppearState();
}

class _AppearState extends State<Appear> with SingleTickerProviderStateMixin {
  static const _step = 45; // Milliseconds between items.
  static const _length = 320;

  late final AnimationController _controller;
  late final Animation<double> _curve;

  @override
  void initState() {
    super.initState();
    final delay = min(widget.index, 10) * _step;
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: delay + _length),
    );
    _curve = CurvedAnimation(
      parent: _controller,
      curve: Interval(delay / (delay + _length), 1, curve: Curves.easeOutCubic),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller.isAnimating || _controller.isCompleted) return;
    // Phones set to reduce motion get no animation.
    MediaQuery.disableAnimationsOf(context) ? _controller.value = 1 : _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _curve,
    child: SlideTransition(
      position: _curve.drive(Tween(begin: const Offset(0, 0.12), end: Offset.zero)),
      child: widget.child,
    ),
  );
}

/// A tappable card that sinks slightly while pressed.
class PressCard extends StatefulWidget {
  const PressCard({super.key, required this.onTap, required this.child, this.color});
  final VoidCallback onTap;
  final Widget child;
  final Color? color;

  @override
  State<PressCard> createState() => _PressCardState();
}

class _PressCardState extends State<PressCard> {
  var _pressed = false;

  @override
  Widget build(BuildContext context) => AnimatedScale(
    scale: _pressed ? 0.96 : 1,
    duration: const Duration(milliseconds: 140),
    curve: Curves.easeOut,
    child: Card(
      color: widget.color,
      child: InkWell(
        onTap: widget.onTap,
        onHighlightChanged: (value) => setState(() => _pressed = value),
        child: widget.child,
      ),
    ),
  );
}

/// The dark bar with beans at the top of the home screens.
AppBar homeBar(BuildContext context, {required Widget title, List<Widget>? actions}) {
  final theme = Theme.of(context);
  final colors = theme.colorScheme;
  return AppBar(
    title: title,
    actions: actions,
    toolbarHeight: 68,
    backgroundColor: colors.inverseSurface,
    foregroundColor: colors.onInverseSurface,
    titleTextStyle: theme.appBarTheme.titleTextStyle?.copyWith(color: colors.onInverseSurface),
    systemOverlayStyle: SystemUiOverlayStyle.light,
    clipBehavior: Clip.antiAlias,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(bottom: Radius.circular(24))),
    flexibleSpace: ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(24)),
      child: BeanPattern(
        color: colors.onInverseSurface.withValues(alpha: 0.07),
        cut: colors.inverseSurface,
        beanSize: 22,
      ),
    ),
  );
}
