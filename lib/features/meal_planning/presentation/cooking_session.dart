import 'package:flutter/foundation.dart';

import 'dart:async';
import 'dart:convert';

import '../domain/cooking_timer.dart';
import '../../recipes/domain/recipe.dart';

class CookingUse {
  CookingUse(this.item, this.used, this.unit) : original = jsonEncode(item);
  final String original;
  bool get unchanged => original == jsonEncode(item);

  final Map<String, dynamic> item;
  double used;
  final String unit;
}

class CookingSession extends ChangeNotifier {
  int page = 0;
  Recipe? recipe;
  int portions = 2;
  int step = 0;
  bool started = false;
  int get resumePage => started ? 2 : 1;
  int? day;
  DateTime? date;
  String key = '';
  Timer? ticker;
  final timers = <int, CookingTimer>{};
  final uses = <CookingUse>[];
  bool deductStock = true;
  int remainingCookedPortions = 0;
  String cookedStorage = 'Kühlschrank';
  DateTime? cookedOn;
  final cookedEntries = <String>{};

  void refreshTimers() => notifyListeners();

  @override
  void dispose() {
    ticker?.cancel();
    super.dispose();
  }
}
