import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/quantities.dart';
import '../../recipes/domain/recipe.dart';
import '../domain/market_offer.dart';
import 'market_offers_controller.dart';

String offerMoney(int cents) =>
    '${(cents / 100).toStringAsFixed(2).replaceAll('.', ',')} €';
String offerDate(DateTime date) => '${date.day}.${date.month}.${date.year}';

Future<void> openOfferLink(
  BuildContext context,
  String link,
  OfferRetailer retailer,
) async {
  final uri = officialOfferUri(link, retailer);
  try {
    if (uri != null &&
        await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      return;
    }
  } catch (_) {
    /* Show a useful fallback when the device has no URL handler. */
  }
  if (context.mounted) {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Link im Browser öffnen'),
        content: SelectableText(uri?.toString() ?? retailer.searchUrl),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Schließen'),
          ),
        ],
      ),
    );
  }
}

class OfferMarketsPage extends StatefulWidget {
  const OfferMarketsPage({super.key, required this.controller});
  final MarketOffersController controller;
  @override
  State<OfferMarketsPage> createState() => _OfferMarketsPageState();
}

class _OfferMarketsPageState extends State<OfferMarketsPage> {
  final query = TextEditingController();
  OfferRetailer retailer = OfferRetailer.rewe;
  List<OfferMarket> results = [];
  String? error, notice;
  int? nextPage;
  int generation = 0;
  bool busy = false;
  bool searched = false;
  @override
  void initState() {
    super.initState();
    unawaited(widget.controller.checkStatus());
  }

  @override
  void dispose() {
    generation++;
    query.dispose();
    super.dispose();
  }

  Future<void> search({int page = 1}) async {
    if (query.text.trim().length < 2) {
      setState(
        () => error = 'Bitte eine PLZ, einen Ort oder Marktname eingeben.',
      );
      return;
    }
    final request = ++generation;
    setState(() {
      busy = true;
      error = null;
      if (page == 1) results = [];
      searched = true;
    });
    try {
      final found = await widget.controller.repository.search(
        retailer,
        query.text.trim(),
        page: page,
      );
      if (!mounted || request != generation) return;
      setState(() {
        results = page == 1 ? found.markets : [...results, ...found.markets];
        nextPage = found.nextPage;
        notice = found.notice;
      });
    } catch (e) {
      if (mounted && request == generation) {
        setState(() => error = e.toString());
      }
    } finally {
      if (mounted && request == generation) setState(() => busy = false);
    }
  }

  Future<void> addLink() async {
    final link = TextEditingController();
    final name = TextEditingController();
    final form = GlobalKey<FormState>();
    final market = await showDialog<OfferMarket>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Markt über Link merken'),
        content: SingleChildScrollView(
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Öffne die offizielle Marktsuche und kopiere den Link zur Seite deiner Filiale hierher.',
                ),
                const SizedBox(height: 16),
                TextFormField(
                  key: const ValueKey('offer-market-link'),
                  controller: link,
                  decoration: const InputDecoration(
                    labelText: 'Link zur REWE- oder EDEKA-Filiale',
                  ),
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  validator: (value) =>
                      OfferMarket.fromLink(value ?? '') == null
                      ? 'Bitte einen offiziellen Link zu einer konkreten Filiale eingeben.'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: name,
                  maxLength: 100,
                  decoration: const InputDecoration(
                    labelText: 'Name für deinen Markt (optional)',
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) {
                Navigator.pop(
                  context,
                  OfferMarket.fromLink(link.text, name: name.text),
                );
              }
            },
            child: const Text('Markt merken'),
          ),
        ],
      ),
    );
    // Let route animations release the fields before disposing controllers.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    link.dispose();
    name.dispose();
    if (mounted && market != null) widget.controller.add(market);
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.controller,
    builder: (context, _) => Scaffold(
      appBar: AppBar(title: const Text('Deine Märkte')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                'Angebote gelten für die gewählte Filiale. Deine Märkte werden auf diesem Gerät gespeichert.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              for (final market in widget.controller.markets)
                Card(
                  child: ListTile(
                    title: Text(market.name),
                    subtitle: Text(
                      market.address.isEmpty
                          ? market.retailer.label
                          : market.address,
                    ),
                    trailing: IconButton(
                      tooltip: '${market.name} entfernen',
                      icon: const Icon(Icons.close),
                      onPressed: () => widget.controller.remove(market),
                    ),
                  ),
                ),
              if (widget.controller.markets.length >= 6)
                const Text('Du kannst bis zu sechs Märkte merken.')
              else ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final value in OfferRetailer.values)
                      ChoiceChip(
                        label: Text(value.label),
                        selected: retailer == value,
                        onSelected: (_) => setState(() {
                          retailer = value;
                          generation++;
                          results = [];
                          nextPage = null;
                          error = null;
                          notice = null;
                          busy = false;
                          searched = false;
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const ValueKey('offer-market-query'),
                  controller: query,
                  decoration: InputDecoration(
                    labelText: 'PLZ, Ort oder Marktname',
                    suffixIcon: IconButton(
                      tooltip: 'Märkte suchen',
                      onPressed: busy ? null : () => search(),
                      icon: const Icon(Icons.search),
                    ),
                  ),
                  onChanged: (_) {
                    generation++;
                    setState(() {
                      busy = false;
                      searched = false;
                      results = [];
                      nextPage = null;
                      notice = null;
                      error = null;
                    });
                  },
                  onSubmitted: (_) => search(),
                ),
                if (busy)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: LinearProgressIndicator(),
                  ),
                if (widget.controller.configured[retailer] == false)
                  const Padding(
                    padding: EdgeInsets.only(top: 14),
                    child: Text(
                      'Liveangebote sind noch nicht eingerichtet. Über die offizielle Marktsuche kannst du deine Filiale bereits finden und ihren Link merken.',
                    ),
                  ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(error!),
                  ),
                if (notice != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(notice!),
                  ),
                for (final market in results)
                  Card(
                    child: ListTile(
                      title: Text(market.name),
                      subtitle: Text(market.address),
                      trailing: Icon(
                        widget.controller.markets.any(
                              (m) => m.key == market.key,
                            )
                            ? Icons.check_circle
                            : Icons.add_circle_outline,
                      ),
                      onTap: () => widget.controller.add(market),
                    ),
                  ),
                if (!busy && results.isEmpty && error == null && searched)
                  const Text('Keine passenden Märkte gefunden.'),
                if (nextPage != null)
                  TextButton(
                    onPressed: busy ? null : () => search(page: nextPage!),
                    child: const Text('Weitere Märkte laden'),
                  ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: () =>
                      openOfferLink(context, retailer.searchUrl, retailer),
                  icon: const Icon(Icons.open_in_new),
                  label: Text('${retailer.label}-Marktsuche öffnen'),
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  key: const ValueKey('offer-add-market-link'),
                  onPressed: addLink,
                  icon: const Icon(Icons.link),
                  label: const Text('Markt über Link merken'),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

class MarketOfferCard extends StatelessWidget {
  const MarketOfferCard({
    super.key,
    required this.offer,
    required this.market,
    this.onChoose,
    this.chooseLabel = 'Angebot wählen',
    this.quantityNote,
  });
  final MarketOffer offer;
  final OfferMarket market;
  final VoidCallback? onChoose;
  final String chooseLabel;
  final String? quantityNote;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (offer.imageUrl != null) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.network(
                      offer.imageUrl!,
                      width: 58,
                      height: 58,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => const SizedBox(
                        width: 58,
                        height: 58,
                        child: Icon(Icons.local_offer_outlined),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(market.name, style: theme.textTheme.labelMedium),
                      const SizedBox(height: 4),
                      Text(offer.title, style: theme.textTheme.titleMedium),
                    ],
                  ),
                ),
              ],
            ),
            if (offer.description.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(offer.description),
              ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  offerMoney(offer.priceCents),
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                ),
                if (offer.appOnly)
                  const Chip(label: Text('Nur mit Händler-App')),
                if (offer.bonusCents != null)
                  Text(
                    '${offerMoney(offer.bonusCents!)} Bonus separat',
                    style: theme.textTheme.bodySmall,
                  ),
              ],
            ),
            if (offer.unitPrice.isNotEmpty)
              Text(offer.unitPrice, style: theme.textTheme.bodySmall),
            Text(
              'Gültig ${offerDate(offer.validFrom)} – ${offerDate(offer.validTo)}',
              style: theme.textTheme.bodySmall,
            ),
            if (quantityNote != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(quantityNote!),
              ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (onChoose != null)
                  FilledButton.icon(
                    onPressed: onChoose,
                    icon: const Icon(Icons.check, size: 18),
                    label: Text(chooseLabel),
                  ),
                TextButton.icon(
                  onPressed: () =>
                      openOfferLink(context, offer.sourceUrl, offer.retailer),
                  icon: const Icon(Icons.open_in_new, size: 16),
                  label: const Text('Quelle öffnen'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

String offerPurchaseNote(MarketOffer offer, IngredientAmount item) {
  final pack = offer.packageFor(item);
  final count = offer.packsFor(item);
  if (pack == null || count == null) {
    return 'Packungsinhalt bitte im Prospekt prüfen.';
  }
  final remainder = count * pack - item.quantity;
  return '$count × ${quantityLabel(pack, item.unit)} · ${offerMoney(count * offer.priceCents)}'
      '${remainder > .000001 ? ' · ${quantityLabel(remainder, item.unit)} übrig' : ''}';
}

class OfferBrowser extends StatefulWidget {
  const OfferBrowser({
    super.key,
    required this.controller,
    required this.items,
    required this.onChoose,
    this.readOnly = false,
  });
  final MarketOffersController controller;
  final List<IngredientAmount> items;
  final Future<void> Function(IngredientAmount, MarketOffer) onChoose;
  final bool readOnly;
  @override
  State<OfferBrowser> createState() => _OfferBrowserState();
}

class _OfferBrowserState extends State<OfferBrowser> {
  String query = '';
  String? marketKey, category;
  bool matching = false, includeApp = true;
  int visible = 30;
  @override
  void initState() {
    super.initState();
    unawaited(widget.controller.checkStatus());
    for (final market in widget.controller.markets) {
      final batch = widget.controller.batches[market.key];
      if (batch == null ||
          widget.controller.clock().difference(batch.fetchedAt) >
              const Duration(hours: 6)) {
        unawaited(widget.controller.refresh(market));
      }
    }
  }

  Future<void> choose(MarketOffer offer) async {
    final matches = widget.items
        .where((item) => offerMatches(offer, item))
        .toList();
    if (matches.isEmpty) return;
    final item = matches.length == 1
        ? matches.single
        : await showDialog<IngredientAmount>(
            context: context,
            builder: (context) => SimpleDialog(
              title: const Text('Für welche Zutat?'),
              children: [
                for (final item in matches)
                  SimpleDialogOption(
                    onPressed: () => Navigator.pop(context, item),
                    child: Text(item.name),
                  ),
              ],
            ),
          );
    if (item != null && mounted) await widget.onChoose(item, offer);
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.controller,
    builder: (context, _) {
      final controller = widget.controller;
      final categories =
          controller.activeOffers
              .map((o) => o.category)
              .where((s) => s.isNotEmpty)
              .toSet()
              .toList()
            ..sort();
      final selectedCategory = categories.contains(category) ? category : null;
      final filtered = controller.activeOffers
          .where(
            (offer) =>
                (marketKey == null ||
                    '${offer.retailer.name}:${offer.marketId}' == marketKey) &&
                (selectedCategory == null ||
                    offer.category == selectedCategory) &&
                (includeApp || !offer.appOnly) &&
                (query.isEmpty ||
                    offerWords('${offer.title} ${offer.description}')
                        .contains(offerWords(query))) &&
                (!matching ||
                    widget.items.any((item) => offerMatches(offer, item))),
          )
          .toList();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (controller.markets.isEmpty) ...[
            const SizedBox(height: 16),
            const Icon(Icons.local_offer_outlined, size: 48),
            const SizedBox(height: 12),
            Text(
              'Deine Wochenangebote',
              style: Theme.of(context).textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            const Text(
              'Wähle deine REWE- und EDEKA-Filialen über „Märkte wählen“. Hier findest du danach ihre Angebote und passende Produkte für deine Einkaufsliste.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            for (final retailer in OfferRetailer.values)
              TextButton.icon(
                onPressed: () =>
                    openOfferLink(context, retailer.searchUrl, retailer),
                icon: const Icon(Icons.open_in_new),
                label: Text('${retailer.label}-Prospekte öffnen'),
              ),
          ] else ...[
            for (final market in controller.markets)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        market.name,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      if (market.address.isNotEmpty) Text(market.address),
                      if (controller.loading.contains(market.key))
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 10),
                          child: LinearProgressIndicator(),
                        ),
                      if (controller.errors[market.key] case final message?)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(message),
                        ),
                      if (controller.batches[market.key] case final batch?) ...[
                        Text(
                          'Stand: ${offerDate(batch.fetchedAt.toLocal())}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        if (batch.staleAt(controller.clock()))
                          const Text(
                            'Diese Daten sind veraltet. Preise werden bis zur Aktualisierung nicht verwendet.',
                          ),
                        if (!batch.complete)
                          Text(
                            batch.notice ?? 'Die Übersicht kann unvollständig sein. Prüfe bei Bedarf den Originalprospekt.',
                          ),
                      ],
                      Wrap(
                        spacing: 8,
                        children: [
                          TextButton.icon(
                            onPressed: () => openOfferLink(
                              context,
                              market.flyerUrl,
                              market.retailer,
                            ),
                            icon: const Icon(
                              Icons.menu_book_outlined,
                              size: 18,
                            ),
                            label: const Text('Originalprospekt'),
                          ),
                          TextButton.icon(
                            onPressed: controller.loading.contains(market.key)
                                ? null
                                : () => controller.refresh(market),
                            icon: const Icon(Icons.refresh, size: 18),
                            label: const Text('Aktualisieren'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                ChoiceChip(
                  label: const Text('Alle Märkte'),
                  selected: marketKey == null,
                  onSelected: (_) => setState(() {
                    marketKey = null;
                    visible = 30;
                  }),
                ),
                for (final market in controller.markets)
                  ChoiceChip(
                    label: Text(market.name),
                    selected: marketKey == market.key,
                    onSelected: (_) => setState(() {
                      marketKey = market.key;
                      visible = 30;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              decoration: const InputDecoration(
                labelText: 'Angebote durchsuchen',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (value) => setState(() {
                query = value;
                visible = 30;
              }),
            ),
            const SizedBox(height: 12),
            if (categories.isNotEmpty)
              DropdownButtonFormField<String>(
                key: ValueKey(selectedCategory),
                initialValue: selectedCategory,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Kategorie'),
                items: [
                  const DropdownMenuItem(
                    value: null,
                    child: Text('Alle Kategorien'),
                  ),
                  for (final value in categories)
                    DropdownMenuItem(
                      value: value,
                      child: Text(
                        value.replaceAll('-', ' '),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (value) => setState(() {
                  category = value;
                  visible = 30;
                }),
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Passend zu deiner Liste'),
              value: matching,
              onChanged: (value) => setState(() {
                matching = value;
                visible = 30;
              }),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('App-Angebote anzeigen'),
              value: includeApp,
              onChanged: (value) => setState(() {
                includeApp = value;
                visible = 30;
              }),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                '${filtered.length} ${filtered.length == 1 ? 'aktuell gültiges Angebot' : 'aktuell gültige Angebote'}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            if (filtered.isEmpty && controller.loading.isEmpty)
              const Padding(
                padding: EdgeInsets.only(bottom: 16),
                child: Text(
                  'Für diese Auswahl sind noch keine passenden Angebote verfügbar. Über „Originalprospekt“ kannst du direkt beim Händler nachsehen.',
                ),
              ),
            for (final offer in filtered.take(visible))
              MarketOfferCard(
                offer: offer,
                market: controller.markets.firstWhere(
                  (m) => m.id == offer.marketId && m.retailer == offer.retailer,
                ),
                onChoose:
                    widget.readOnly ||
                        !widget.items.any((item) => offerMatches(offer, item))
                    ? null
                    : () => choose(offer),
              ),
            if (filtered.length > visible)
              OutlinedButton(
                onPressed: () => setState(() => visible += 30),
                child: const Text('Weitere Angebote anzeigen'),
              ),
          ],
        ],
      );
    },
  );
}
