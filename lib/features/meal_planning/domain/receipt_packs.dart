import '../../../core/quantities.dart';
import '../../shopping/domain/ingredient_dictionary.dart';

/// Existing pantry rows may still carry a printed size in the product name.
/// A suggested size alone never changes the quantity used for consumption.
(double, String)? stockQuantity(Map<String, dynamic> item) {
  final amount = item['amount'] as String?;
  final parsed = parseQuantity(amount);
  if (parsed?.$2 != 'Packung' ||
      item['quantityConflict'] == true ||
      item['unclearLabel'] == true ||
      item['unlinked'] == true) {
    return parsed;
  }
  final printed = receiptWeight(item['name'] as String? ?? '', amount!);
  return parseQuantity(printed) ?? parsed;
}

/// A proposal never changes stock. Only confirmation converts the pack count.
class ReceiptPackProposal {
  const ReceiptPackProposal(this.count, this.size, {required this.personal});

  final int count;
  final (double, String) size;
  final bool personal;
  String get perPack => quantityLabel(size.$1, size.$2);
  String get total => quantityLabel(count * size.$1, size.$2);
  String get explanation => '$count × $perPack = $total';

  static ReceiptPackProposal? forItem(
    Map<String, dynamic> item, {
    String? remembered,
    String? linkedName,
  }) {
    if (item['unclearLabel'] == true ||
        item['quantityConflict'] == true ||
        item['unlinked'] == true ||
        item['catalogPacks'] != null) {
      return null;
    }
    final packs = parseQuantity(item['amount'] as String?);
    if (packs == null || packs.$2 != 'Packung' || packs.$1 % 1 != 0) {
      return null;
    }
    final count = packs.$1.toInt();
    final prior = parseQuantity(remembered);
    if (prior != null &&
        {'g', 'ml', 'Stück'}.contains(prior.$2) &&
        (prior.$2 != 'Stück' || prior.$1 % 1 == 0) &&
        (prior.$1 * count).isFinite) {
      return ReceiptPackProposal(count, prior, personal: true);
    }

    final product = foodProduct(item['name'] as String? ?? '');
    if (product == null || product.typicalSize == null) return null;
    // A personal remapping may point to a different ingredient entirely.
    if (linkedName != null && foodProduct(linkedName)?.name != product.name) {
      return null;
    }
    return ReceiptPackProposal(count, (
      product.typicalSize!,
      product.unit,
    ), personal: false);
  }
}
