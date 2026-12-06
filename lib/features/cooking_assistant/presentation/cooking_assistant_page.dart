import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../../core/local_store.dart';
import '../../recipes/domain/recipe.dart';
import '../domain/cooking_assistant.dart';
import '../domain/cooking_conversation.dart';

class CookingAssistantPage extends StatefulWidget {
  const CookingAssistantPage({
    super.key,
    required this.catalog,
    required this.storageKey,
    required this.allowCatalog,
    required this.allowDraft,
    this.pantry = const [],
    this.favorites = const {},
    this.portions = 2,
    this.rulesNotice,
  });
  final List<Recipe> catalog;
  final String storageKey;
  final List<Map<String, dynamic>> pantry;
  final Set<String> favorites;
  final int portions;
  final bool Function(Recipe) allowCatalog, allowDraft;
  final String? rulesNotice;
  @override
  State<CookingAssistantPage> createState() => _CookingAssistantPageState();
}

class _CookingAssistantPageState extends State<CookingAssistantPage> {
  late CookingAssistant assistant;
  final turns = <CookingTurn>[];
  final input = TextEditingController();
  final scroll = ScrollController();
  final inputFocus = FocusNode();
  GlobalKey latestTurnKey = GlobalKey();
  void revealLatest() {
    final anchor = latestTurnKey;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = anchor.currentContext;
      if (mounted && target != null) {
        Scrollable.ensureVisible(
          target,
          alignment: 0,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  void initState() {
    super.initState();
    var request = CookingRequest(portions: widget.portions);
    CookingSuggestion? focus;
    try {
      final raw = LocalStore.instance.read(widget.storageKey);
      if (raw != null && raw.length < 500000) {
        final data = jsonDecode(raw) as Map<String, dynamic>;
        if (data['version'] == 1) {
          request = CookingRequest.fromJson(
            Map<String, dynamic>.from(data['request'] as Map),
          );
          turns.addAll(
            (data['turns'] as List)
                .take(12)
                .map(
                  (t) =>
                      CookingTurn.fromJson(Map<String, dynamic>.from(t as Map)),
                ),
          );
          if (data['focus'] is Map) {
            focus = CookingSuggestion.fromJson(
              Map<String, dynamic>.from(data['focus'] as Map),
            );
          }
        }
      }
    } catch (_) {
      turns.clear();
      request = CookingRequest(portions: widget.portions);
    }
    _create(request);
    assistant.focus = focus;
    for (var index = 0; index < turns.length; index++) {
      final turn = turns[index];
      final rebound = <CookingSuggestion>[];
      for (final suggestion in turn.reply.suggestions) {
        if (suggestion.isDraft) {
          rebound.add(suggestion);
          continue;
        }
        final current = widget.catalog
            .where((r) => r.id == suggestion.recipe.id)
            .firstOrNull;
        if (current != null) rebound.add(CookingSuggestion(current));
      }
      turns[index] = CookingTurn(
        turn.message,
        CookingReply(turn.reply.text, rebound),
      );
    }
    if (turns.isNotEmpty) {
      revealLatest();
    }
  }

  void _create(CookingRequest request) {
    assistant = CookingAssistant(
      catalog: widget.catalog,
      allowCatalog: widget.allowCatalog,
      allowDraft: widget.allowDraft,
      pantry: widget.pantry,
      favorites: widget.favorites,
      request: request,
    );
    request.wanted.removeWhere(
      (i) => !assistant.vocabulary.labels.containsKey(i),
    );
    request.missing.removeWhere(
      (i) => !assistant.vocabulary.labels.containsKey(i),
    );
    if (turns.isNotEmpty) assistant.recent = turns.last.reply.suggestions;
  }

  void _save() => LocalStore.instance.writeLater(
    widget.storageKey,
    jsonEncode({
      'version': 1,
      'request': assistant.request.toJson(),
      'turns': turns.map((t) => t.toJson()).toList(),
      'focus': assistant.focus?.toJson(),
    }),
  );
  void send([String? suggestion]) {
    final text = (suggestion ?? input.text).trim();
    if (text.isEmpty) return;
    if (text.length > 1000) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Bitte kürze deine Nachricht auf höchstens 1.000 Zeichen.',
          ),
        ),
      );
      return;
    }
    setState(() {
      latestTurnKey = GlobalKey();
      turns.add(CookingTurn(text, assistant.respond(text)));
      if (turns.length > 12) turns.removeAt(0);
      input.clear();
    });
    _save();
    revealLatest();
  }

  Future<void> reset() async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Neues Gespräch beginnen?'),
        content: const Text(
          'Die Nachrichten und Wünsche dieses Gesprächs werden von diesem Gerät entfernt.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Neu beginnen'),
          ),
        ],
      ),
    );
    if (accepted != true || !mounted) return;
    setState(() {
      turns.clear();
      input.clear();
      _create(CookingRequest(portions: widget.portions));
    });
    LocalStore.instance.writeLater(widget.storageKey, null);
  }

  void choose(CookingSuggestion suggestion) {
    final allowed = suggestion.isDraft
        ? widget.allowDraft(suggestion.recipe)
        : widget.allowCatalog(suggestion.recipe);
    if (!allowed || !assistant.matchesRequest(suggestion.recipe)) return;
    Navigator.pop(
      context,
      CookingAssistantSelection(suggestion, assistant.request.portions),
    );
  }

  Widget bubble(String text, {bool user = false}) {
    final colors = Theme.of(context).colorScheme;
    return Align(
      alignment: user ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 620),
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: user ? colors.primaryContainer : colors.surface,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Semantics(
          container: true,
          label: text,
          liveRegion: !user,
          child: ExcludeSemantics(
            child: SelectableText(
              text,
              style: TextStyle(
                color: user ? colors.onPrimaryContainer : colors.onSurface,
                height: 1.45,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget recipeCard(CookingSuggestion suggestion) {
    final recipe = suggestion.recipe;
    final current =
        (suggestion.isDraft
            ? widget.allowDraft(recipe)
            : widget.allowCatalog(recipe)) &&
        assistant.matchesRequest(recipe);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  suggestion.isDraft
                      ? Icons.auto_fix_high_outlined
                      : Icons.restaurant_menu_outlined,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    recipe.name,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '${recipe.minutes} Min. · ${assistant.request.portions} ${assistant.request.portions == 1 ? 'Portion' : 'Portionen'}',
            ),
            const SizedBox(height: 6),
            Text(
              suggestion.isDraft
                  ? (suggestion.kind == 'variant'
                        ? 'Rezeptvariante · Entwurf'
                        : 'Neue Rezeptidee · Entwurf')
                  : 'Aus deinen Rezepten',
              style: Theme.of(context).textTheme.labelMedium,
            ),
            if (suggestion.source != null && suggestion.kind == 'variant')
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  suggestion.source!,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            const SizedBox(height: 8),
            Text(
              recipe.ingredients.map((i) => i.name).join(' · '),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                FilledButton.tonal(
                  onPressed: current ? () => choose(suggestion) : null,
                  child: Text(
                    suggestion.isDraft ? 'Entwurf prüfen' : 'Rezept ansehen',
                  ),
                ),
                if (current)
                  TextButton(
                    onPressed: () => setState(() {
                      assistant.focus = suggestion;
                      inputFocus.requestFocus();
                      _save();
                    }),
                    child: const Text('Anpassen'),
                  ),
              ],
            ),
            if (!current)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  'Passt nicht mehr zu deinen aktuellen Wünschen oder festen Regeln.',
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget contextChips() {
    final r = assistant.request;
    Widget chip(String label, VoidCallback change) {
      void remove() {
        setState(change);
        send('Vorschläge aktualisieren');
      }

      return Semantics(
        button: true,
        label: 'Filter $label entfernen',
        onTap: remove,
        excludeSemantics: true,
        child: InputChip(
          label: Text(label),
          isEnabled: true,
          onPressed: remove,
          onDeleted: remove,
          deleteButtonTooltipMessage: 'Filter entfernen',
        ),
      );
    }

    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        for (final item in r.wanted)
          chip(
            assistant.vocabulary.labels[item] ?? item,
            () => r.wanted.remove(item),
          ),
        for (final item in r.missing)
          chip(
            'Ohne ${assistant.vocabulary.labels[item] ?? item}',
            () => r.missing.remove(item),
          ),
        if (r.diet != null) chip(r.diet!, () => r.diet = null),
        if (r.maxMinutes != null)
          chip('Bis ${r.maxMinutes} Min.', () => r.maxMinutes = null),
        if (r.usePantry) chip('Vorrat bevorzugen', () => r.usePantry = false),
      ],
    );
  }

  Widget quickAction(String text) => Semantics(
    button: true,
    label: text,
    onTap: () => send(text),
    excludeSemantics: true,
    child: ActionChip(label: Text(text), onPressed: () => send(text)),
  );

  Widget welcome() {
    final colors = Theme.of(context).colorScheme;
    const entries = [
      (
        Icons.restaurant_outlined,
        'Zutaten verwerten',
        'Zum Beispiel Kartoffeln',
        'Kartoffeln',
      ),
      (
        Icons.kitchen_outlined,
        'Aus meinem Vorrat',
        'Vorhandenes zuerst nutzen',
        'Aus meinem Vorrat',
      ),
      (
        Icons.schedule_outlined,
        'Schnell auf dem Tisch',
        'Für 2 Personen in 25 Minuten',
        'Für 2 Personen in 25 Minuten',
      ),
      (
        Icons.eco_outlined,
        'Ohne Milch kochen',
        'Zum Beispiel Nudeln',
        'Nudeln ohne Milch',
      ),
    ];
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: Column(
          key: const ValueKey('assistant-welcome'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Icon(
                  Icons.soup_kitchen_outlined,
                  size: 32,
                  color: colors.primary,
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Was möchtest du kochen?',
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              'Nenne eine Zutat oder wähle einen Einstieg. Zeit, Portionen und Wünsche kannst du danach ergänzen.',
              style: TextStyle(color: colors.onSurfaceVariant, height: 1.5),
            ),
            const SizedBox(height: 22),
            LayoutBuilder(
              builder: (context, constraints) {
                final single =
                    constraints.maxWidth < 340 ||
                    MediaQuery.textScalerOf(context).scale(14) > 18;
                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (var index = 0; index < entries.length; index++)
                      SizedBox(
                        width: single
                            ? constraints.maxWidth
                            : (constraints.maxWidth - 12) / 2,
                        child: Material(
                          color: colors.surface,
                          borderRadius: BorderRadius.circular(20),
                          child: InkWell(
                            key: ValueKey('assistant-starter-$index'),
                            onTap: () => send(entries[index].$4),
                            borderRadius: BorderRadius.circular(20),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    entries[index].$1,
                                    color: colors.primary,
                                    size: 22,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          entries[index].$2,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        const SizedBox(height: 5),
                                        Text(
                                          entries[index].$3,
                                          style: TextStyle(
                                            fontSize: 12,
                                            height: 1.4,
                                            color: colors.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget composer() {
    final colors = Theme.of(context).colorScheme;
    return Container(
      key: const ValueKey('assistant-composer'),
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      padding: const EdgeInsets.fromLTRB(4, 4, 8, 4),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: TextField(
              key: const ValueKey('cooking-assistant-input'),
              controller: input,
              focusNode: inputFocus,
              minLines: 1,
              maxLines: 4,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => send(),
              decoration: InputDecoration(
                hintText: assistant.focus == null
                    ? 'Zutaten oder Wünsche schreiben …'
                    : 'Was soll anders werden?',
                labelText: 'Nachricht',
                fillColor: Colors.transparent,
                contentPadding: const EdgeInsets.fromLTRB(14, 14, 8, 14),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: ValueListenableBuilder(
              valueListenable: input,
              builder: (context, value, child) => IconButton.filled(
                key: const ValueKey('cooking-assistant-send'),
                tooltip: 'Nachricht senden',
                onPressed: value.text.trim().isEmpty ? null : send,
                icon: const Icon(Icons.arrow_upward_rounded),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Koch-Assistent'),
      actions: [
        IconButton(
          tooltip: 'Neues Gespräch',
          onPressed: turns.isEmpty ? null : reset,
          icon: const Icon(Icons.add_comment_outlined),
        ),
      ],
    ),
    body: SafeArea(
      top: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * .16,
                ),
                child: SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        contextChips(),
                        if (widget.rulesNotice != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              widget.rulesNotice!,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        if (assistant.focus != null)
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              'Variante von: ${assistant.focus!.recipe.name}',
                            ),
                            trailing: IconButton(
                              tooltip: 'Rezeptfokus aufheben',
                              onPressed: () {
                                setState(() => assistant.focus = null);
                                _save();
                              },
                              icon: const Icon(Icons.close),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, viewport) => SingleChildScrollView(
                    controller: scroll,
                    padding: const EdgeInsets.all(16),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: turns.isEmpty && viewport.maxHeight > 32
                            ? viewport.maxHeight - 32
                            : 0,
                      ),
                      child: Column(
                        mainAxisAlignment: turns.isEmpty
                            ? MainAxisAlignment.center
                            : MainAxisAlignment.start,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (turns.isEmpty) welcome(),
                          for (final turn in turns) ...[
                            KeyedSubtree(
                              key: identical(turn, turns.last)
                                  ? latestTurnKey
                                  : null,
                              child: bubble(turn.message, user: true),
                            ),
                            bubble(turn.reply.text),
                            for (final suggestion in turn.reply.suggestions)
                              recipeCard(suggestion),
                          ],
                          if (turns.isNotEmpty)
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                for (final text in [
                                  'Ohne Milch',
                                  'Vegetarisch',
                                  'Bis 20 Minuten',
                                  'Neue Rezeptidee',
                                  'Weitere Vorschläge',
                                ])
                                  quickAction(text),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              composer(),
            ],
          ),
        ),
      ),
    ),
  );
  @override
  void dispose() {
    input.dispose();
    scroll.dispose();
    inputFocus.dispose();
    super.dispose();
  }
}
