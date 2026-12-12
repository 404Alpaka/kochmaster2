import 'dart:convert';

import '../../../core/local_store.dart';
import '../../recipes/domain/recipe.dart';
import '../domain/meal_plan.dart';
import '../domain/week_plan.dart';

class PlanningDraft {
  PlanningDraft({
    required this.meals,
    required this.acceptedDays,
    required this.editing,
    required this.allowRepeats,
  });

  final Map<int, PlannedMeal> meals;
  final Set<int> acceptedDays;
  final bool editing, allowRepeats;

  Map<String, dynamic> toJson() => {
    'version': 1,
    'plan': WeeklyPlan(meals: meals).toJson(),
    'accepted': acceptedDays.toList()..sort(),
    'editing': editing,
    'allowRepeats': allowRepeats,
  };

  factory PlanningDraft.fromJson(
    Map<String, dynamic> data,
    List<Recipe> recipes,
  ) => PlanningDraft(
    meals: WeeklyPlan.fromJson(
      Map<String, dynamic>.from(data['plan'] as Map),
      recipes,
    ).meals,
    acceptedDays: (data['accepted'] as List).cast<int>().toSet(),
    editing: data['editing'] == true,
    allowRepeats: data['allowRepeats'] == true,
  );
}

/// A draft is only saved after that exact user/household/week key was restored.
class PlanningDraftStore {
  PlanningDraftStore({
    String? Function(String)? read,
    void Function(String, String?)? write,
  }) : _read = read ?? LocalStore.instance.read,
       _write = write ?? LocalStore.instance.writeLater;

  final String? Function(String) _read;
  final void Function(String, String?) _write;
  String? _loadedKey, _lastJson;
  bool _ready = false;

  void pause() => _ready = false;

  PlanningDraft? restore(String key, List<Recipe> recipes) {
    _loadedKey = key;
    _lastJson = _read(key);
    try {
      if (_lastJson == null) return null;
      final data = jsonDecode(_lastJson!) as Map<String, dynamic>;
      return data['version'] == 1
          ? PlanningDraft.fromJson(data, recipes)
          : null;
    } catch (_) {
      _lastJson = null;
      return null;
    } finally {
      _ready = true;
    }
  }

  void save(String key, PlanningDraft? draft) {
    if (!_ready || _loadedKey != key) return;
    final value = draft == null ? null : jsonEncode(draft.toJson());
    if (_lastJson == value) return;
    _lastJson = value;
    _write(key, value);
  }
}
