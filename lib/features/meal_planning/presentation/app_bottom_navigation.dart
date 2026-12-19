import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import 'app_navigation.dart';

class AppBottomNavigation extends StatelessWidget {
  const AppBottomNavigation({
    super.key,
    required this.selectedTab,
    required this.onSelect,
  });

  final int selectedTab;
  final ValueChanged<int> onSelect;

  static const destinations = [
    (5, 'Start', Icons.home_outlined, Icons.home_rounded),
    (0, 'Rezepte', Icons.menu_book_outlined, Icons.menu_book_rounded),
    (1, 'Plan', Icons.calendar_month_outlined, Icons.calendar_month_rounded),
    (2, 'Vorrat', Icons.kitchen_outlined, Icons.kitchen_rounded),
    (3, 'Einkauf', Icons.shopping_cart_outlined, Icons.shopping_cart_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final visibleDestinations = [
      ...destinations,
      if (selectedTab == AppSection.profile.index)
        (
          AppSection.profile.index,
          'Profil',
          Icons.person_outline,
          Icons.person_outline,
        ),
    ];
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(12, 6, 12, 8),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(40),
              boxShadow: [
                BoxShadow(
                  color: colors.onSurface.withValues(alpha: dark ? .24 : .07),
                  blurRadius: 30,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(40),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
                child: Container(
                  key: const ValueKey('bottom-navigation-surface'),
                  padding: const EdgeInsets.all(4),
                  // Transparente Milchglas-Leiste: der Inhalt scheint
                  // weichgezeichnet durch, Text bleibt durch den Blur lesbar.
                  decoration: BoxDecoration(
                    color: colors.surface.withValues(
                      alpha: dark ? .36 : .28,
                    ),
                    borderRadius: BorderRadius.circular(40),
                    border: Border.all(
                      color: dark
                          ? colors.outlineVariant.withValues(alpha: .7)
                          : Colors.white.withValues(alpha: .6),
                    ),
                  ),
                  child: Material(
                    type: MaterialType.transparency,
                    child: Row(
                      children: [
                        for (final (tab, label, icon, activeIcon)
                            in visibleDestinations)
                          Expanded(
                            child: Semantics(
                              selected: selectedTab == tab,
                              button: true,
                              label: label,
                              excludeSemantics: true,
                              onTap: () => onSelect(tab),
                              child: Tooltip(
                                message: label,
                                child: InkWell(
                                  onTap: () => onSelect(tab),
                                  borderRadius: BorderRadius.circular(32),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 200),
                                    curve: Curves.easeOutCubic,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 2,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: selectedTab == tab
                                          ? colors.primary
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(32),
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        SizedBox(
                                          height: 24,
                                          child: AnimatedSwitcher(
                                            duration: const Duration(
                                              milliseconds: 220,
                                            ),
                                            switchInCurve: Curves.easeOutBack,
                                            switchOutCurve: Curves.easeInCubic,
                                            transitionBuilder:
                                                (child, animation) =>
                                                    FadeTransition(
                                                      opacity: animation,
                                                      child: ScaleTransition(
                                                        scale: Tween<double>(
                                                          begin: .72,
                                                          end: 1,
                                                        ).animate(animation),
                                                        child: child,
                                                      ),
                                                    ),
                                            child: Icon(
                                              selectedTab == tab
                                                  ? activeIcon
                                                  : icon,
                                              key: ValueKey(selectedTab == tab),
                                              size: 23,
                                              color: selectedTab == tab
                                                  ? colors.onPrimary
                                                  : colors.onSurface,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        AnimatedDefaultTextStyle(
                                          duration: const Duration(
                                            milliseconds: 180,
                                          ),
                                          curve: Curves.easeOutCubic,
                                          style: TextStyle(
                                            fontFamily: Theme.of(context)
                                                .textTheme
                                                .labelSmall
                                                ?.fontFamily,
                                            fontSize: 10.5,
                                            height: 1.15,
                                            fontWeight: selectedTab == tab
                                                ? FontWeight.w600
                                                : FontWeight.w500,
                                            color: selectedTab == tab
                                                ? colors.onPrimary
                                                : colors.onSurface,
                                          ),
                                          child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Text(
                                              label,
                                              maxLines: 1,
                                              textAlign: TextAlign.center,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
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
