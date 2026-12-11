import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';

/// Öffnet ein Bearbeitungsfenster als Blatt von unten.
///
/// Gibt zurück, was [Navigator.pop] im Blatt übergibt (wie `showDialog`).
Future<T?> showEditSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: builder,
);

/// Einheitlicher Aufbau für Bearbeitungsfenster: Kopf mit Label und Titel,
/// scrollbarer Inhalt, feste Aktionsleiste unten.
class EditSheet extends StatelessWidget {
  const EditSheet({
    super.key,
    required this.title,
    required this.children,
    required this.primaryLabel,
    required this.onPrimary,
    this.eyebrow,
    this.onCancel,
    this.destructiveLabel,
    this.onDestructive,
  });

  final String title;
  final String? eyebrow;
  final List<Widget> children;
  final String primaryLabel;
  final VoidCallback? onPrimary;
  final VoidCallback? onCancel;
  final String? destructiveLabel;
  final VoidCallback? onDestructive;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .9,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (eyebrow != null) ...[
                    Text(
                      eyebrow!.toUpperCase(),
                      style: TextStyle(
                        fontSize: 11,
                        letterSpacing: 1.3,
                        fontWeight: FontWeight.w600,
                        color: colors.secondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                  ],
                  Text(
                    title,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontSize: 26,
                      height: 1.15,
                      letterSpacing: -0.4,
                    ),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 18, 24, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
                ),
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: colors.outlineVariant)),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 24, 16),
                // OverflowBar stapelt die Knöpfe bei wenig Platz oder großer
                // Schrift untereinander, statt überzulaufen.
                child: OverflowBar(
                  alignment: MainAxisAlignment.end,
                  overflowAlignment: OverflowBarAlignment.end,
                  spacing: 8,
                  overflowSpacing: 4,
                  children: [
                    if (destructiveLabel != null)
                      TextButton.icon(
                        onPressed: onDestructive,
                        style: TextButton.styleFrom(
                          foregroundColor: colors.error,
                        ),
                        icon: const Icon(Icons.delete_outline, size: 18),
                        label: Text(destructiveLabel!),
                      ),
                    TextButton(
                      onPressed:
                          onCancel ?? () => Navigator.of(context).pop(),
                      style: TextButton.styleFrom(
                        foregroundColor: colors.onSurfaceVariant,
                      ),
                      child: const Text('Abbrechen'),
                    ),
                    FilledButton(
                      onPressed: onPrimary,
                      child: Text(primaryLabel),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ein beschrifteter Abschnitt im Bearbeitungsfenster.
class EditField extends StatelessWidget {
  const EditField({
    super.key,
    required this.label,
    required this.child,
    this.hint,
  });

  final String label;
  final String? hint;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: colors.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          child,
          if (hint != null) ...[
            const SizedBox(height: 6),
            Text(
              hint!,
              style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }
}

/// Auswahl als Pillen (z. B. Lagerort). Ersetzt kleine Dropdowns.
class PillChoice extends StatelessWidget {
  const PillChoice({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.icons = const {},
  });

  final List<String> options;
  final String value;
  final ValueChanged<String> onChanged;
  final Map<String, IconData> icons;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final option in options)
          ChoiceChip(
            avatar: icons[option] == null
                ? null
                : Icon(
                    icons[option],
                    size: 17,
                    color: option == value ? colors.surface : colors.primary,
                  ),
            label: Text(option),
            selected: option == value,
            showCheckmark: false,
            selectedColor: colors.onSurface,
            labelStyle: TextStyle(
              fontWeight: option == value ? FontWeight.w600 : FontWeight.w500,
              color: option == value ? colors.surface : colors.onSurface,
            ),
            onSelected: (_) => onChanged(option),
          ),
      ],
    );
  }
}

/// Eine antippbare Zeile, z. B. für ein Datum.
class EditTile extends StatelessWidget {
  const EditTile({
    super.key,
    required this.icon,
    required this.title,
    required this.onTap,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(AppTheme.controlRadius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTheme.controlRadius),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Icon(icon, size: 20, color: colors.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(fontSize: 15, color: colors.onSurface),
                ),
              ),
              ?trailing,
            ],
          ),
        ),
      ),
    );
  }
}
