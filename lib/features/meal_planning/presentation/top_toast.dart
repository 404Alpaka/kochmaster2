import 'package:material_ui/material_ui.dart';

_TopToastHandle? _currentToast;

class _TopToastHandle {
  _TopToastHandle(this.entry, this.key);
  final OverlayEntry entry;
  final GlobalKey<_TopToastState> key;
}

/// Kurze Bestätigung, die oben aus der Notch herunterfällt und nach
/// [duration] von selbst wieder nach oben verschwindet. Wischen nach oben
/// schließt sie sofort. Ersetzt die Snackbar für kleine Erfolgsmeldungen.
void showTopToast(
  BuildContext context, {
  required IconData icon,
  required String title,
  String? subtitle,
  String? actionLabel,
  VoidCallback? onAction,
  Duration duration = const Duration(milliseconds: 2400),
}) {
  final overlay = Overlay.of(context, rootOverlay: true);
  _currentToast?.key.currentState?.dismiss();
  final key = GlobalKey<_TopToastState>();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _TopToast(
      key: key,
      icon: icon,
      title: title,
      subtitle: subtitle,
      actionLabel: actionLabel,
      onAction: onAction,
      hold: duration,
      onClosed: () {
        if (entry.mounted) entry.remove();
        if (_currentToast?.entry == entry) _currentToast = null;
      },
    ),
  );
  overlay.insert(entry);
  _currentToast = _TopToastHandle(entry, key);
}

class _TopToast extends StatefulWidget {
  const _TopToast({
    super.key,
    required this.icon,
    required this.title,
    required this.hold,
    required this.onClosed,
    this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Duration hold;
  final VoidCallback onClosed;

  @override
  State<_TopToast> createState() => _TopToastState();
}

class _TopToastState extends State<_TopToast> with TickerProviderStateMixin {
  static const _enter = Duration(milliseconds: 420);
  static const _leave = Duration(milliseconds: 260);

  // Ein Ablauf aus Hereinfallen, Stehen und Hinausgleiten. Bewusst ohne
  // Timer, damit Widget-Tests mit pumpAndSettle sauber durchlaufen.
  late final AnimationController _life = AnimationController(
    vsync: this,
    duration: _enter + widget.hold + _leave,
  );
  late final AnimationController _exit = AnimationController(
    vsync: this,
    duration: _leave,
  );
  bool _closed = false;

  double get _enterEnd =>
      _enter.inMilliseconds / _life.duration!.inMilliseconds;
  double get _leaveStart =>
      (_enter + widget.hold).inMilliseconds / _life.duration!.inMilliseconds;

  /// 0 = ganz oben versteckt, 1 = sichtbar.
  double get _visible {
    final t = _life.value;
    final double life;
    if (t < _enterEnd) {
      life = Curves.easeOutBack.transform(t / _enterEnd);
    } else if (t < _leaveStart) {
      life = 1;
    } else {
      life =
          1 -
          Curves.easeInCubic.transform(
            (t - _leaveStart) / (1 - _leaveStart),
          );
    }
    return life * (1 - Curves.easeInCubic.transform(_exit.value));
  }

  @override
  void initState() {
    super.initState();
    _life.forward().whenComplete(_close);
  }

  void dismiss() {
    if (_closed || _exit.isAnimating) return;
    _life.stop();
    _exit.forward().whenComplete(_close);
  }

  void _close() {
    if (_closed) return;
    _closed = true;
    widget.onClosed();
  }

  @override
  void dispose() {
    _life.dispose();
    _exit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final top = MediaQuery.paddingOf(context).top;
    return Positioned(
      top: top + 8,
      left: 16,
      right: 16,
      child: SafeArea(
        top: false,
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: AnimatedBuilder(
              animation: Listenable.merge([_life, _exit]),
              builder: (context, child) {
                final v = _visible;
                return Transform.translate(
                  offset: Offset(0, -(1 - v) * (top + 96)),
                  child: Opacity(
                    opacity: v.clamp(0, 1).toDouble(),
                    child: Transform.scale(
                      scale: .92 + .08 * v.clamp(0, 1),
                      alignment: Alignment.topCenter,
                      child: child,
                    ),
                  ),
                );
              },
              child: GestureDetector(
                onVerticalDragEnd: (details) {
                  if ((details.primaryVelocity ?? 0) < 0) dismiss();
                },
                child: Material(
                  color: colors.surface,
                  elevation: 10,
                  shadowColor: Colors.black.withValues(alpha: .25),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(28),
                    side: BorderSide(color: colors.outlineVariant),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
                    child: Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: colors.primaryContainer,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            widget.icon,
                            color: colors.primary,
                            size: 21,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.title,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: colors.onSurface,
                                ),
                              ),
                              if (widget.subtitle != null)
                                Text(
                                  widget.subtitle!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (widget.actionLabel != null) ...[
                          const SizedBox(width: 8),
                          FilledButton.tonal(
                            onPressed: () {
                              dismiss();
                              widget.onAction?.call();
                            },
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 40),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              backgroundColor: colors.primaryContainer,
                              foregroundColor: colors.onPrimaryContainer,
                            ),
                            child: Text(widget.actionLabel!),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
