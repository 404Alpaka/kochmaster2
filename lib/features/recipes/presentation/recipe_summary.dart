import 'package:material_ui/material_ui.dart';

import '../domain/recipe.dart';

/// Shared recipe heading and metadata for home cards and the discovery grid.
class RecipeSummary extends StatelessWidget {
  const RecipeSummary({
    super.key,
    required this.recipe,
    required this.titleStyle,
    required this.metadataStyle,
    this.portions,
    this.trailing,
    this.onTitleTap,
    this.titlePadding = EdgeInsets.zero,
    this.maxLines,
    this.reserveTwoLines = false,
    this.spacing = 5,
  });

  final Recipe recipe;
  final int? portions;
  final TextStyle titleStyle, metadataStyle;
  final Widget? trailing;
  final VoidCallback? onTitleTap;
  final EdgeInsetsGeometry titlePadding;
  final int? maxLines;
  final bool reserveTwoLines;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    final count = portions ?? recipe.servings;
    final scaler = MediaQuery.textScalerOf(context);
    Widget title = Padding(
      padding: titlePadding,
      child: Text(
        recipe.name,
        style: titleStyle,
        maxLines: maxLines,
        overflow: maxLines == null ? null : TextOverflow.ellipsis,
      ),
    );
    if (onTitleTap != null) {
      title = Tooltip(
        message: 'Rezept ansehen',
        child: InkWell(onTap: onTitleTap, child: title),
      );
    }
    if (reserveTwoLines) {
      title = SizedBox(
        height: scaler.scale(titleStyle.fontSize!) * titleStyle.height! * 2,
        child: title,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (trailing != null)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: title),
              const SizedBox(width: 8),
              trailing!,
            ],
          )
        else
          title,
        SizedBox(height: spacing),
        SizedBox(
          height: reserveTwoLines
              ? scaler.scale(metadataStyle.fontSize!) *
                    metadataStyle.height! *
                    2
              : null,
          child: Text(
            '${recipe.minutes} Min. · $count ${count == 1 ? 'Portion' : 'Portionen'}',
            style: metadataStyle,
            maxLines: maxLines,
            overflow: maxLines == null ? null : TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
