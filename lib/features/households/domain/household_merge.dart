import 'dart:convert';

import '../../../core/quantities.dart';
import '../../meal_planning/data/weekly_plan_repository.dart';
import '../../meal_planning/domain/meal_plan.dart';
import '../../shopping/domain/build_shopping_list.dart';

dynamic _ordered(dynamic value) {
  if (value is Map) {
    final keys = value.keys.cast<String>().toList()..sort();
    return {for (final key in keys) key: _ordered(value[key])};
  }
  if (value is List) return value.map(_ordered).toList();
  return value;
}

bool householdValueEqual(dynamic a, dynamic b) =>
    jsonEncode(_ordered(a)) == jsonEncode(_ordered(b));

class HouseholdWeekConflict implements Exception {
  HouseholdWeekConflict(this.days, this.local, this.remote, this.proposal);
  final Set<int> days;
  final WeeklyPlan local, remote, proposal;
}

dynamic _meal(PlannedMeal? meal) =>
    meal == null ? null : WeeklyPlan(meals: {0: meal}).toJson()['meals'];

WeeklyPlan mergeHouseholdWeek(
  WeeklyPlan base,
  WeeklyPlan local,
  WeeklyPlan remote, {
  Map<int, bool> localChoices = const {},
}) {
  final meals = <int, PlannedMeal>{};
  final conflicts = <int>{};
  for (final day in {
    ...base.meals.keys,
    ...local.meals.keys,
    ...remote.meals.keys,
  }) {
    final before = base.meals[day],
        mine = local.meals[day],
        theirs = remote.meals[day];
    PlannedMeal? chosen;
    if (householdValueEqual(_meal(mine), _meal(before))) {
      chosen = theirs;
    } else if (householdValueEqual(_meal(theirs), _meal(before)) ||
        householdValueEqual(_meal(mine), _meal(theirs))) {
      chosen = mine;
    } else {
      if (!localChoices.containsKey(day)) conflicts.add(day);
      chosen = localChoices[day] == false ? theirs : mine;
    }
    if (chosen != null) meals[day] = chosen;
  }
  Map<(String, String), double> amounts(WeeklyPlan plan) => {
    for (final i in buildShoppingList(plan.meals.values))
      (i.ingredientId, i.unit): i.quantity,
  };
  final before = amounts(base), mine = amounts(local), theirs = amounts(remote);
  final next = amounts(WeeklyPlan(meals: meals));
  Set<(String, String)> checks(WeeklyPlan value) {
    final recipeIds = value.meals.values
        .expand((m) => m.shoppingIngredients)
        .map((i) => i.ingredientId)
        .toSet();
    return {
      ...normalizeCheckedItems(value.meals.values, value.checked),
      for (final key in value.checked)
        if (!recipeIds.contains(key.$1))
          (key.$1, canonicalQuantityUnit(key.$2)),
    };
  }

  final oldChecks = checks(base),
      localChecks = checks(local),
      remoteChecks = checks(remote);
  final checked = <(String, String)>{};
  final menuAmounts = <(String, String), double>{};
  for (final key in {...oldChecks, ...localChecks, ...remoteChecks}) {
    final localTouched = localChecks.contains(key) != oldChecks.contains(key);
    final source = localTouched ? local : remote;
    final sourceAmounts = localTouched ? mine : theirs;
    final sourceChecks = localTouched ? localChecks : remoteChecks;
    if (!sourceChecks.contains(key)) continue;
    // Unknown extra rows stay independent. Known recipe rows may retain a
    // check only if the purchased quantity still covers exactly that row.
    if ({
          ...before.keys,
          ...mine.keys,
          ...theirs.keys,
          ...next.keys,
        }.contains(key) &&
        (!next.containsKey(key) ||
            !sameQuantity(sourceAmounts[key] ?? 0, next[key]!))) {
      continue;
    }
    if (localTouched &&
        !sameQuantity(
          local.checkedMenuAmounts[key] ?? 0,
          remote.checkedMenuAmounts[key] ?? 0,
        )) {
      continue;
    }
    checked.add(key);
    if (source.checkedMenuAmounts.containsKey(key)) {
      menuAmounts[key] = source.checkedMenuAmounts[key]!;
    }
  }
  final merged = WeeklyPlan(
    meals: meals,
    checked: checked,
    checkedMenuAmounts: menuAmounts,
  );
  if (conflicts.isNotEmpty) {
    throw HouseholdWeekConflict(conflicts, local, remote, merged);
  }
  return merged;
}

class HouseholdDataConflict implements Exception {
  HouseholdDataConflict(this.paths, [this.values = const {}]);
  final List<String> paths;
  final Map<String, (dynamic, dynamic)> values;
}

/// Three-way document merge. List rows with stable identities merge separately;
/// competing edits of the same stock lot remain an explicit conflict.
Map<String, dynamic> mergeHouseholdData(
  Map<String, dynamic> base,
  Map<String, dynamic> local,
  Map<String, dynamic> remote, {
  Map<String, bool> localChoices = const {},
}) {
  final conflicts = <String>[];
  final values = <String, (dynamic, dynamic)>{};
  final missing = Object();
  String? rowId(dynamic row, String path) {
    if (row is! Map) return null;
    if (row['id'] != null) return '${row['id']}';
    if (path == 'pantry' && row['name'] != null) {
      return jsonEncode([
        row['ingredientId'],
        row['name'],
        row['location'],
        row['expires'],
      ]);
    }
    return null;
  }

  dynamic merge(dynamic before, dynamic mine, dynamic theirs, String path) {
    bool same(dynamic a, dynamic b) =>
        identical(a, missing) || identical(b, missing)
        ? identical(a, b)
        : householdValueEqual(a, b);
    if (same(mine, before)) return theirs;
    if (same(theirs, before) || same(mine, theirs)) return mine;
    if (identical(before, missing) && mine is Map && theirs is Map) {
      before = <String, dynamic>{};
    }
    if (identical(before, missing) && mine is List && theirs is List) {
      before = <dynamic>[];
    }
    if (before is Map && mine is Map && theirs is Map) {
      final result = <String, dynamic>{};
      for (final key in {
        ...before.keys,
        ...mine.keys,
        ...theirs.keys,
      }.cast<String>()) {
        final value = merge(
          before.containsKey(key) ? before[key] : missing,
          mine.containsKey(key) ? mine[key] : missing,
          theirs.containsKey(key) ? theirs[key] : missing,
          path.isEmpty ? key : '$path.$key',
        );
        if (!identical(value, missing)) result[key] = value;
      }
      return result;
    }
    if (before is List && mine is List && theirs is List) {
      if (path == 'cookedEntries' &&
          [...before, ...mine, ...theirs].every((v) => v is String)) {
        return {
          ...theirs.where((v) => !before.contains(v) || mine.contains(v)),
          ...mine.where((v) => !before.contains(v)),
        }.toList();
      }
      Map<String, dynamic>? index(List values) {
        final result = <String, dynamic>{};
        for (final value in values) {
          final id = rowId(value, path);
          if (id == null || result.containsKey(id)) return null;
          result[id] = value;
        }
        return result;
      }

      final a = index(before), b = index(mine), c = index(theirs);
      if (a != null && b != null && c != null) {
        return (merge(a, b, c, path) as Map).values.toList();
      }
    }
    if (localChoices.containsKey(path)) {
      return localChoices[path]! ? mine : theirs;
    }
    conflicts.add(path);
    values[path] = (
      identical(mine, missing) ? null : mine,
      identical(theirs, missing) ? null : theirs,
    );
    return mine;
  }

  final result = Map<String, dynamic>.from(
    merge(base, local, remote, '') as Map,
  );
  if (conflicts.isNotEmpty) throw HouseholdDataConflict(conflicts, values);
  return result;
}
