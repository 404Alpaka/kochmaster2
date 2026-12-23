part of 'planning_page.dart';

class _SwapGallery extends StatefulWidget {
  const _SwapGallery({
    super.key,
    required this.recipes,
    required this.matches,
    required this.favorites,
    required this.onFavorite,
    required this.onPreview,
  });
  final List<Recipe> recipes;
  final Map<String, PantryRecipeMatch> matches;
  final Set<String> favorites;
  final ValueChanged<Recipe> onFavorite;
  final ValueChanged<PantryRecipeMatch> onPreview;
  @override
  State<_SwapGallery> createState() => _SwapGalleryState();
}

class _SwapGalleryState extends State<_SwapGallery> {
  final search = TextEditingController();
  String filter = 'Für dich';
  int limit = 16;
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  void changeFilter(String value) {
    setState(() {
      filter = value;
      limit = 16;
    });
  }

  Widget tile(Recipe recipe, double width, double height) {
    final theme = Theme.of(context);
    final favorite = widget.favorites.contains(recipe.id);
    return SizedBox(
      width: width,
      child: Material(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => widget.onPreview(widget.matches[recipe.id]!),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Stack(
                children: [
                  RecipeImage(recipeImageSource(recipe), height: height),
                  Positioned(
                    top: 4,
                    right: 4,
                    child: IconButton(
                      tooltip: favorite
                          ? 'Aus Favoriten entfernen'
                          : 'Zu Favoriten hinzufügen',
                      onPressed: () => widget.onFavorite(recipe),
                      icon: CircleAvatar(
                        radius: 17,
                        backgroundColor: Colors.white.withValues(alpha: .92),
                        child: Icon(
                          favorite
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          size: 20,
                          color: AppTheme.light.colorScheme.primary,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 9,
                    left: 9,
                    right: 9,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: .92),
                          borderRadius: BorderRadius.circular(30),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 5,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.schedule_rounded,
                                size: 15,
                                color: Colors.black87,
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  '${recipe.minutes} Min.',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.black87,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: Text(
                  recipe.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final terms = search.text.trim().toLowerCase().split(RegExp(r'\s+'));
    final visible = widget.recipes.where((r) {
      final match = widget.matches[r.id]!;
      if (filter == 'Schnell' && r.minutes > 30) return false;
      if (filter == 'Favoriten' && !widget.favorites.contains(r.id))
        return false;
      if (filter == 'Vorrat' && match.availableCount == 0) return false;
      if (terms.first.isEmpty) return true;
      final text = [
        r.name,
        ...r.ingredients.map((i) => i.name),
      ].join(' ').toLowerCase();
      return terms.every(text.contains);
    }).toList();
    if (filter == 'Vorrat') {
      visible.sort(
        (a, b) => widget.matches[b.id]!.percentage.compareTo(
          widget.matches[a.id]!.percentage,
        ),
      );
    }
    final featured = filter == 'Für dich' && terms.first.isEmpty
        ? visible.take(4).toList()
        : <Recipe>[];
    final rest = visible.skip(featured.length).toList();
    final heading = Theme.of(context).textTheme.titleLarge;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: search,
          textInputAction: TextInputAction.search,
          onTapOutside: (_) => FocusScope.of(context).unfocus(),
          onChanged: (_) => changeFilter(filter),
          decoration: InputDecoration(
            hintText: 'Rezept oder Zutat suchen',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: search.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Suche löschen',
                    icon: const Icon(Icons.close),
                    onPressed: () {
                      search.clear();
                      changeFilter(filter);
                    },
                  ),
          ),
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final name in ['Für dich', 'Schnell', 'Favoriten', 'Vorrat'])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(name == 'Schnell' ? 'Bis 30 Min.' : name),
                    selected: filter == name,
                    showCheckmark: false,
                    selectedColor: Theme.of(context).colorScheme.primary,
                    labelStyle: TextStyle(
                      color: filter == name
                          ? Theme.of(context).colorScheme.onPrimary
                          : Theme.of(context).colorScheme.onSurface,
                    ),
                    shape: const StadiumBorder(),
                    onSelected: (_) => changeFilter(name),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        if (featured.isNotEmpty) ...[
          Row(
            children: [
              Icon(
                Icons.auto_awesome_outlined,
                color: Theme.of(context).colorScheme.primary,
                size: 21,
              ),
              const SizedBox(width: 8),
              Expanded(child: Text('Besonders passend', style: heading)),
            ],
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final recipe in featured)
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: tile(recipe, 198, 135),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 22),
        ],
        if (rest.isNotEmpty) ...[
          Text(
            featured.isEmpty ? 'Passende Gerichte' : 'Weitere Alternativen',
            style: heading,
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, box) {
              final columns = box.maxWidth < 270
                  ? 1
                  : ((box.maxWidth + 12) / 185).floor().clamp(2, 5);
              final width = (box.maxWidth - 12 * (columns - 1)) / columns;
              return Wrap(
                spacing: 12,
                runSpacing: 14,
                children: [
                  for (final r in rest.take(limit))
                    tile(r, width, (width * .8).clamp(112, 200).toDouble()),
                ],
              );
            },
          ),
          if (rest.length > limit)
            TextButton(
              onPressed: () => setState(() => limit += 16),
              child: const Text('Mehr Gerichte anzeigen'),
            ),
        ],
        if (visible.isEmpty) ...[
          const Text(
            'Keine passenden Gerichte gefunden.',
            textAlign: TextAlign.center,
          ),
          TextButton(
            onPressed: () {
              search.clear();
              changeFilter('Für dich');
            },
            child: const Text('Alle Alternativen anzeigen'),
          ),
        ],
      ],
    );
  }
}
