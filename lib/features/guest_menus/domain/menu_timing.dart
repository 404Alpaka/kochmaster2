import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../recipes/domain/recipe.dart';

String menuRecipeSignature(Recipe recipe) {
  final snapshot = recipeSnapshot(recipe);
  // Nutrient display data does not alter cooking times. Excluding these new
  // fields also preserves signatures for menus confirmed before their addition.
  for (final field in [...recipeNutritionFields, 'nutrition_is_estimated', 'adaptation_rules','meal_types']) {
    snapshot.remove(field);
  }
  return sha256.convert(utf8.encode(jsonEncode(snapshot))).toString();
}

enum MenuHeatSource {
  none('Kein Kochfeld / Ofen'),
  hob('Kochfeld'),
  oven('Ofenplatz');

  const MenuHeatSource(this.label);
  final String label;
}

/// Explicit host declarations for this recipe snapshot and these portions.
/// Legacy total/active recipe minutes never imply preparation or resting times.
class MenuCourseTiming {
  const MenuCourseTiming({
    required this.recipeSignature,
    required this.portions,
    this.preparationMinutes,
    this.cookingMinutes,
    this.restingMinutes,
    this.servingOffsetMinutes,
    this.heatSource = MenuHeatSource.none,
    this.cookingNeedsAttention = true,
    this.preparationPreviousDay = false,
    this.preparationNote = '',
    this.confirmed = false,
  });
  final String recipeSignature;
  final double portions;
  final int? preparationMinutes,
      cookingMinutes,
      restingMinutes,
      servingOffsetMinutes;
  final MenuHeatSource heatSource;
  final bool cookingNeedsAttention, preparationPreviousDay, confirmed;
  final String preparationNote;
  bool get complete =>
      preparationMinutes != null &&
      cookingMinutes != null &&
      restingMinutes != null &&
      servingOffsetMinutes != null;
  bool appliesTo(Recipe recipe, double currentPortions) =>
      confirmed &&
      complete &&
      portions == currentPortions &&
      recipeSignature == menuRecipeSignature(recipe) &&
      validation() == null;
  String? validation() {
    if (!portions.isFinite ||
        portions <= 0 ||
        portions > 120 ||
        recipeSignature.isEmpty) {
      return 'Bitte prüfe Rezept und Portionen für die Zeitangaben.';
    }
    if ([
      preparationMinutes,
      cookingMinutes,
      restingMinutes,
      servingOffsetMinutes,
    ].any((v) => v != null && (v < 0 || v > 1440))) {
      return 'Zeitangaben müssen zwischen 0 und 1.440 Minuten liegen.';
    }
    if (preparationNote.length > 500) {
      return 'Bitte kürze den Vorbereitungshinweis auf 500 Zeichen.';
    }
    if (preparationPreviousDay &&
        (preparationNote.trim().isEmpty || (preparationMinutes ?? 0) <= 0)) {
      return 'Ergänze die Vorbereitungsdauer und deinen Hinweis für den Vortag.';
    }
    if (confirmed && !complete) {
      return 'Bitte ergänze alle Zeiten, auch ausdrücklich 0 Minuten.';
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
    'recipe_signature': recipeSignature,
    'portions': portions,
    'preparation_minutes': preparationMinutes,
    'cooking_minutes': cookingMinutes,
    'resting_minutes': restingMinutes,
    'serving_offset_minutes': servingOffsetMinutes,
    'heat_source': heatSource.name,
    'cooking_needs_attention': cookingNeedsAttention,
    'preparation_previous_day': preparationPreviousDay,
    'preparation_note': preparationNote,
    'confirmed': confirmed,
  };
  factory MenuCourseTiming.fromJson(Map<String, dynamic> data) {
    final result = MenuCourseTiming(
      recipeSignature: data['recipe_signature'] as String,
      portions: (data['portions'] as num).toDouble(),
      preparationMinutes: data['preparation_minutes'] as int?,
      cookingMinutes: data['cooking_minutes'] as int?,
      restingMinutes: data['resting_minutes'] as int?,
      servingOffsetMinutes: data['serving_offset_minutes'] as int?,
      heatSource: MenuHeatSource.values.byName(data['heat_source'] as String),
      cookingNeedsAttention: data['cooking_needs_attention'] != false,
      preparationPreviousDay: data['preparation_previous_day'] == true,
      preparationNote: data['preparation_note'] as String? ?? '',
      confirmed: data['confirmed'] == true,
    );
    if (result.validation() != null) {
      throw const FormatException('Ungültige Menüzeiten');
    }
    return result;
  }
}

class MenuKitchen {
  const MenuKitchen({this.people = 1, this.hobs = 1, this.ovenSlots = 1});
  final int people, hobs, ovenSlots;
  bool get valid =>
      people >= 1 &&
      people <= 12 &&
      hobs >= 0 &&
      hobs <= 12 &&
      ovenSlots >= 0 &&
      ovenSlots <= 12;
  Map<String, dynamic> toJson() => {
    'people': people,
    'hobs': hobs,
    'oven_slots': ovenSlots,
  };
  factory MenuKitchen.fromJson(Map<String, dynamic> data) {
    final result = MenuKitchen(
      people: data['people'] as int,
      hobs: data['hobs'] as int,
      ovenSlots: data['oven_slots'] as int,
    );
    if (!result.valid) throw const FormatException('Ungültige Küchenkapazität');
    return result;
  }
}
