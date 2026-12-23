import 'package:material_ui/material_ui.dart';

import '../domain/market_offer.dart';
import 'market_offers_controller.dart';

/// A branch choice inside the supermarket question, without leaving the flow.
class ReweMarketPicker extends StatefulWidget {
  const ReweMarketPicker({
    super.key,
    required this.controller,
    required this.selectedKey,
    required this.onSelected,
    this.onSearchChanged,
  });

  final VoidCallback? onSearchChanged;
  final MarketOffersController controller;
  final String? selectedKey;
  final ValueChanged<OfferMarket> onSelected;

  @override
  State<ReweMarketPicker> createState() => ReweMarketPickerState();
}

class ReweMarketPickerState extends State<ReweMarketPicker> {
  final searchFocus = FocusNode();
  final query = TextEditingController();
  List<OfferMarket> results = [];
  bool busy = false, searched = false;
  final firstResult = GlobalKey();
  bool get hasQuery => query.text.trim().isNotEmpty;
  bool get hasResults => searched && results.isNotEmpty;

  void showResults() {
    final target = firstResult.currentContext;
    if (target != null) {
      Scrollable.ensureVisible(
        target,
        duration: const Duration(milliseconds: 200),
        alignment: 0.2,
      );
    }
  }

  int generation = 0;
  int? nextPage;
  String? error, notice;

  @override
  void dispose() {
    generation++;
    searchFocus.dispose();
    query.dispose();
    super.dispose();
  }

  Future<void> search({int page = 1}) async {
    if (busy) return;
    final term = query.text.trim();
    if (RegExp(r'^[0-9]+$').hasMatch(term) && term.length != 5) {
      searchFocus.requestFocus();
      setState(() => error = 'Bitte gib eine fünfstellige PLZ ein.');
      return;
    }
    if (term.length < 2) {
      searchFocus.requestFocus();
      setState(() => error = 'Bitte eine PLZ oder einen Ort eingeben.');
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    final request = ++generation;
    setState(() {
      busy = true;
      searched = true;
      error = null;
      notice = null;
      if (page == 1) results = [];
    });
    widget.onSearchChanged?.call();
    try {
      final found = await widget.controller.repository.search(
        OfferRetailer.rewe,
        query.text.trim(),
        page: page,
      );
      if (!mounted || request != generation) return;
      setState(() {
        results = [
          if (page > 1) ...results,
          ...found.markets.where(
            (market) => market.retailer == OfferRetailer.rewe,
          ),
        ];
        nextPage = found.nextPage;
        notice = found.notice;
      });
    } catch (_) {
      if (!mounted || request != generation) return;
      setState(() {
        error = 'Die Marktsuche ist gerade nicht erreichbar. Bitte versuche es erneut oder wähle deine Filiale später.';
        nextPage = null;
      });
    } finally {
      if (mounted && request == generation) {
        setState(() => busy = false);
        widget.onSearchChanged?.call();
        if (page == 1 && hasResults) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && generation == request) showResults();
          });
        }
      }
    }
  }

  void select(OfferMarket market) {
    if (!widget.controller.markets.any((m) => m.key == market.key)) {
      if (widget.controller.markets.length >= 6) {
        setState(
          () => error = 'Du hast bereits sechs Filialen gespeichert. Entferne zuerst eine Filiale unter „Deine Märkte“.',
        );
        return;
      }
      widget.controller.add(market);
    }
    FocusManager.instance.primaryFocus?.unfocus();
    generation++;
    query.clear();
    setState(() {
      busy = false;
      searched = false;
      results = [];
      nextPage = null;
      error = null;
      notice = null;
    });
    widget.onSelected(market);
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.controller,
    builder: (context, _) {
      final markets = <String, OfferMarket>{
        for (final market in searched ? results : widget.controller.markets)
          if (market.retailer == OfferRetailer.rewe) market.key: market,
      }.values;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Dein REWE-Markt',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          const Text(
            'Wähle deine Filiale. Ihre verfügbaren Angebote fließen automatisch in deinen Wochenplan ein.',
          ),
          const SizedBox(height: 16),
          TextField(
            key: const ValueKey('rewe-market-search'),
            controller: query,
            focusNode: searchFocus,
            textInputAction: TextInputAction.search,
            onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
            decoration: InputDecoration(
              labelText: 'PLZ, Ort oder Marktname',
              prefixIcon: const Icon(Icons.location_on_outlined),
              suffixIcon: IconButton(
                tooltip: 'REWE-Märkte suchen',
                onPressed: busy ? null : () => search(),
                icon: const Icon(Icons.search),
              ),
            ),
            onSubmitted: (_) => search(),
            onChanged: (value) {
              generation++;
              setState(() {
                busy = false;
                searched = false;
                results = [];
                nextPage = null;
                error = null;
                notice = null;
              });
              if (RegExp(r'^[0-9]{5}$').hasMatch(value.trim())) {
                search();
              } else {
                widget.onSearchChanged?.call();
              }
            },
          ),
          if (busy) ...[
            const SizedBox(height: 12),
            const LinearProgressIndicator(
              semanticsLabel: 'REWE-Märkte werden gesucht',
            ),
          ],
          if (error != null) ...[
            const SizedBox(height: 12),
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          if (notice != null) ...[const SizedBox(height: 12), Text(notice!)],
          for (final market in markets)
            Padding(
              key: searched && market.key == markets.first.key
                  ? firstResult
                  : null,
              padding: const EdgeInsets.only(top: 10),
              child: Semantics(
                selected: market.key == widget.selectedKey,
                button: true,
                child: ListTile(
                  key: ValueKey('rewe-branch-${market.key}'),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: market.key == widget.selectedKey
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).colorScheme.outlineVariant,
                    ),
                  ),
                  selected: market.key == widget.selectedKey,
                  selectedTileColor: Theme.of(context).colorScheme.primary
                      .withValues(alpha: 0.07),
                  leading: Icon(
                    market.key == widget.selectedKey
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked,
                    color: market.key == widget.selectedKey
                        ? Theme.of(context).colorScheme.primary
                        : null,
                  ),
                  title: Text(market.name),
                  subtitle: market.address.isEmpty
                      ? null
                      : Text(market.address),
                  onTap: () => select(market),
                ),
              ),
            ),
          if (searched && !busy && error == null && markets.isEmpty) ...[
            const SizedBox(height: 12),
            const Text(
              'Keine passenden REWE-Märkte gefunden. Versuche eine andere PLZ oder einen Ortsnamen.',
            ),
          ],
          if (nextPage != null)
            TextButton(
              onPressed: busy ? null : () => search(page: nextPage!),
              child: const Text('Weitere Filialen anzeigen'),
            ),
          const SizedBox(height: 12),
          Text(
            widget.selectedKey == null
                ? 'Du kannst deine Filiale auch später ergänzen.'
                : 'Deine gewählte Filiale wird für die Planung verwendet.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      );
    },
  );
}
