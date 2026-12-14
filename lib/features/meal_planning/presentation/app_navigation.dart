enum AppSection {
  recipes,
  plan,
  pantry,
  shopping,
  profile,
  home;

  bool get isSharedArea => this == plan || this == pantry || this == shopping;
  bool get isPlanningOrPantry => this == plan || this == pantry;
}

enum PantryScreen {
  overview,
  expiry,
  receipt,
  leftovers,
  prepared,
  storage,
  replan,
  suggestions;

  bool get isPreparedFlow =>
      this == prepared || this == storage || this == replan;
}

enum ShoppingScreen { basket, list, delivery }

enum CollectionScreen {
  discovery,
  folders,
  personalEditor,
  importRecipe,
  importPreview,
}

enum HouseholdScreen {
  profile,
  members,
  invite,
  role,
  leave,
  preferences,
  meals,
  rules,
  ruleEditor,
  hiddenRecipes,
  dislikeEditor,
  review,
  reviewEditor,
  nextWeek,
  connected,
  household;

  bool get isConnected => this == connected || this == household;
  bool get isReview =>
      this == review || this == reviewEditor || this == nextWeek;
  bool get isRules =>
      this == rules ||
      this == ruleEditor ||
      this == hiddenRecipes ||
      this == dislikeEditor;
  bool get isSettings => isRules || isReview;
  bool get isProfileOrDemo => !isSettings && !isConnected;
  bool get availableWithoutDemo =>
      this == preferences || this == meals || isSettings || isConnected;
}
