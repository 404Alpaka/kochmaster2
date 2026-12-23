// Shared by the app and the offline catalogue preparation tool.
// These are planning horizons, never guaranteed shelf prices.
enum PricePolicy {
  dairy('Milchprodukte', 14, 60),
  dry('Trockenvorrat', 30, 180),
  canned('Konserven', 30, 180),
  spices('Gewürze', 60, 365),
  meat('Fleisch & Fisch', 7, 30),
  produce('Obst & Gemüse', 7, 21),
  frozen('Tiefkühlprodukte', 30, 90),
  drinks('Getränke', 30, 90),
  other('Sonstige', 7, 21);

  const PricePolicy(this.label, this.reviewDays, this.maxDays);
  final String label;
  final int reviewDays, maxDays;

  static PricePolicy forProduct(String name, [Object? categories]) {
    final category = categories is List
        ? categories
              .map((v) => v is Map ? v['name'] : v)
              .whereType<String>()
              .join(' ')
        : '';
    PricePolicy? classify(String label) {
      final s = label
          .toLowerCase()
          .replaceAll('ä', 'ae')
          .replaceAll('ö', 'oe')
          .replaceAll('ü', 'ue')
          .replaceAll('ß', 'ss')
          .replaceAll(RegExp('[^a-z]+'), ' ')
          .trim();
      bool has(String pattern) =>
          RegExp(r'\b(?:' + pattern + r')\b').hasMatch(s);
      if (has('tk|tiefkuehl[a-z]*|tiefgefroren|frozen|speiseeis'))
        return frozen;
      if (has(
        'konserve[n]?|[a-z]*konserven|dose[n]?|dosen[a-z]+|canned|einmachglas',
      ))
        return canned;
      if (has(
        'gewuerz[a-z]*|[a-z]*pfeffer|[a-z]*salz|zimt|paprikapulver|kurkuma|currypulver|spices',
      ))
        return spices;
      if (has(
        'getraenke|[a-z]*saft|saefte|nektar|wasser|mineralwasser|limonade|cola|bier|wein|drinks|beverages',
      ))
        return drinks;
      if (has(
        'nudeln|[a-z]*nudeln|pasta|penne|spaghetti|fusilli|reis|basmatireis|jasminreis|naturreis|vollkornreis|milchreis|[a-z]*mehl|haferflocken|trockenvorrat',
      ))
        return dry;
      if (has(
        'butter|markenbutter|suessrahmbutter|sauerrahmbutter|streichbutter|milch|vollmilch|frischmilch|buttermilch|[a-z]*kaese|gouda|emmentaler|mozzarella|feta|[a-z]*joghurt|quark|sahne|milchprodukte|molkereiprodukte|dairy',
      ))
        return dairy;
      if (has(
        '[a-z]*fleisch|[a-z]*hack|[a-z]*fisch|lachs|forelle|rind|schwein|haehnchen[a-z]*|gefluegel|pute|wurst|meat|fish',
      ))
        return meat;
      if (has(
        'obst|gemuese|kartoffeln|tomaten|moehren|karotten|paprika|bananen|aepfel|salat|gurken|zwiebeln|fruits|vegetables',
      ))
        return produce;
      return null;
    }

    final group = classify(category);
    final product = classify(name);
    if (group == frozen || product == frozen) return frozen;
    if (group == canned || product == canned) return canned;
    return group ?? product ?? other;
  }

  bool due(DateTime observed, DateTime now) =>
      !now.isBefore(observed.add(Duration(days: reviewDays)));
  bool usable(DateTime observed, DateTime now, DateTime purchase) {
    if (observed.isAfter(now.add(const Duration(minutes: 5)))) return false;
    final limit = observed.add(Duration(days: maxDays));
    if (now.isAfter(limit)) return false;
    final end = limit.toLocal();
    return !DateTime(
      purchase.year,
      purchase.month,
      purchase.day,
    ).isAfter(DateTime(end.year, end.month, end.day));
  }
}
