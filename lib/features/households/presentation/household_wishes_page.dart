import 'package:material_ui/material_ui.dart';

import '../../recipes/domain/recipe.dart';
import '../data/household_wishes_repository.dart';

class HouseholdWishesPage extends StatefulWidget {
  const HouseholdWishesPage({
    super.key,
    required this.repository,
    required this.recipes,
    required this.week,
    this.canPlan = true,
    this.isAdmin = false,
  });
  final HouseholdWishesRepository repository;
  final List<Recipe> recipes;
  final String week;
  final bool canPlan, isAdmin;
  @override
  State<HouseholdWishesPage> createState() => _HouseholdWishesPageState();
}

class _HouseholdWishesPageState extends State<HouseholdWishesPage> {
  List<HouseholdRecipeWish> wishes = [];
  bool busy = true;
  String? error;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load([Future<void> Function()? operation]) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (operation != null) await operation();
      final result = await widget.repository.load();
      if (mounted) setState(() => wishes = result);
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'Rezeptwünsche konnten nicht gespeichert oder geladen werden. Bitte Verbindung und die Datenbank-Erweiterung für Rezeptwünsche prüfen.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> suggest() async {
    var query = '';
    final id = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Ein Gericht wünschen'),
          content: SizedBox(
            width: 350,
            height: 360,
            child: Column(
              children: [
                TextField(
                  decoration: const InputDecoration(labelText: 'Rezept suchen'),
                  onChanged: (v) =>
                      setDialogState(() => query = v.toLowerCase()),
                ),
                Expanded(
                  child: ListView(
                    children: [
                      for (final r in widget.recipes.where(
                        (r) => r.name.toLowerCase().contains(query),
                      ))
                        ListTile(
                          title: Text(r.name),
                          onTap: () => Navigator.pop(context, r.id),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Abbrechen'),
            ),
          ],
        ),
      ),
    );
    if (id != null && mounted) await load(() => widget.repository.suggest(id));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Rezeptwünsche im Haushalt'),
      actions: [
        IconButton(
          tooltip: 'Wünsche aktualisieren',
          onPressed: busy ? null : load,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          'Für die Woche ab ${widget.week}',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        const Text(
          'Schlagt Gerichte vor und stimmt mit einem Herz ab. Jede Person hat eine Stimme je Gericht. Das Einplanen prüft weiterhin eure festen Regeln.',
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: busy ? null : suggest,
          icon: const Icon(Icons.add),
          label: const Text('Gericht vorschlagen'),
        ),
        if (busy) const LinearProgressIndicator(),
        if (error != null) ...[
          Text(error!),
          TextButton(onPressed: load, child: const Text('Erneut versuchen')),
        ],
        if (!busy && error == null && wishes.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Noch keine Wünsche. Welches Gericht soll diese Woche auf den Tisch?',
            ),
          ),
        for (final wish in wishes)
          Builder(
            builder: (context) {
              final matches = widget.recipes.where(
                (r) => r.id == wish.recipeId,
              );
              final recipe = matches.isEmpty ? null : matches.first;
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        recipe?.name ?? 'Rezept nicht mehr verfügbar',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            '${wish.votes} ${wish.votes == 1 ? 'Stimme' : 'Stimmen'}',
                          ),
                          IconButton(
                            tooltip: wish.ownVote
                                ? 'Stimme zurücknehmen'
                                : 'Dafür stimmen',
                            onPressed: busy
                                ? null
                                : () => load(
                                    () => widget.repository.vote(
                                      wish.recipeId,
                                      !wish.ownVote,
                                    ),
                                  ),
                            icon: Icon(
                              wish.ownVote
                                  ? Icons.favorite
                                  : Icons.favorite_border,
                            ),
                          ),
                          if (widget.canPlan && recipe != null)
                            TextButton(
                              onPressed: busy
                                  ? null
                                  : () => Navigator.pop(context, recipe),
                              child: const Text('Einplanen'),
                            ),
                          if (wish.author == widget.repository.userId ||
                              widget.isAdmin)
                            IconButton(
                              tooltip: 'Wunsch entfernen',
                              onPressed: busy
                                  ? null
                                  : () => load(
                                      () => widget.repository.remove(
                                        wish.recipeId,
                                      ),
                                    ),
                              icon: const Icon(Icons.delete_outline),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    ),
  );
}
