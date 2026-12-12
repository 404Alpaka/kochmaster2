import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// „+“-Button mit Schnellmenü: Beim Antippen dreht sich das Plus zum ×,
/// ein Kreis mit Stift gleitet nach oben, einer mit Link nach links.
class RecipeSpeedDial extends StatefulWidget {
  const RecipeSpeedDial({
    super.key,
    required this.createTooltip,
    required this.onCreate,
    required this.onImport,
  });

  final String createTooltip;
  final VoidCallback? onCreate;
  final VoidCallback onImport;

  @override
  State<RecipeSpeedDial> createState() => _RecipeSpeedDialState();
}

class _RecipeSpeedDialState extends State<RecipeSpeedDial>
    with SingleTickerProviderStateMixin {
  static const _main = 56.0;
  static const _mini = 48.0;
  static const _distance = 68.0;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
    reverseDuration: const Duration(milliseconds: 200),
  )..addStatusListener((_) => setState(() {}));

  // Leicht versetzt: erst nach oben, kurz danach nach links.
  late final Animation<double> _up = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0, .8, curve: Curves.easeOutBack),
    reverseCurve: Curves.easeInCubic,
  );
  late final Animation<double> _left = CurvedAnimation(
    parent: _controller,
    curve: const Interval(.15, 1, curve: Curves.easeOutBack),
    reverseCurve: Curves.easeInCubic,
  );
  late final Animation<double> _turn = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );

  bool get _open =>
      _controller.status == AnimationStatus.forward ||
      _controller.status == AnimationStatus.completed;

  void _toggle() => _open ? _controller.reverse() : _controller.forward();

  void _choose(VoidCallback? action) {
    if (action == null) return;
    _controller.reverse();
    action();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _miniButton({
    required Animation<double> progress,
    required Offset direction,
    required IconData icon,
    required String tooltip,
    required VoidCallback? onPressed,
  }) {
    final colors = Theme.of(context).colorScheme;
    return AnimatedBuilder(
      animation: progress,
      builder: (context, child) {
        final t = progress.value;
        return Transform.translate(
          offset: direction * (_distance * t),
          child: Opacity(
            opacity: t.clamp(0, 1).toDouble(),
            child: Transform.scale(
              scale: .6 + .4 * t.clamp(0, 1),
              child: child,
            ),
          ),
        );
      },
      child: IgnorePointer(
        ignoring: !_open,
        child: Material(
          color: colors.surface,
          elevation: 3,
          shadowColor: colors.onSurface.withValues(alpha: .3),
          shape: CircleBorder(side: BorderSide(color: colors.outlineVariant)),
          child: IconButton(
            tooltip: tooltip,
            onPressed: onPressed == null ? null : () => _choose(onPressed),
            color: colors.primary,
            constraints: const BoxConstraints.tightFor(
              width: _mini,
              height: _mini,
            ),
            icon: Icon(icon, size: 22),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Platz für die ausgefahrenen Kreise; leere Flächen lassen Tipps durch.
    const size = _main + _distance;
    const inset = (_main - _mini) / 2;
    final closed = _controller.isDismissed;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.bottomRight,
        children: [
          if (!closed) ...[
            Positioned(
              right: inset,
              bottom: inset,
              child: _miniButton(
                progress: _up,
                direction: const Offset(0, -1),
                icon: Icons.edit_outlined,
                tooltip: widget.createTooltip,
                onPressed: widget.onCreate,
              ),
            ),
            Positioned(
              right: inset,
              bottom: inset,
              child: _miniButton(
                progress: _left,
                direction: const Offset(-1, 0),
                icon: Icons.link_rounded,
                tooltip: 'Von einer Webseite importieren',
                onPressed: widget.onImport,
              ),
            ),
          ],
          FloatingActionButton(
            key: const ValueKey('recipe-add'),
            tooltip: _open ? 'Schließen' : 'Rezept hinzufügen',
            shape: const CircleBorder(),
            elevation: 3,
            highlightElevation: 4,
            onPressed: _toggle,
            child: AnimatedBuilder(
              animation: _turn,
              builder: (context, child) => Transform.rotate(
                angle: _turn.value * math.pi / 4,
                child: child,
              ),
              child: const Icon(Icons.add, size: 28),
            ),
          ),
        ],
      ),
    );
  }
}
