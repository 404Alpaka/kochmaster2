import 'dart:ui' show ImageFilter;

import '../../recipes/data/cached_recipe_repository.dart';
import '../../shopping/application/shopping_state.dart';
import '../../shopping/domain/shopping_assistant.dart';
import '../application/planning_draft_store.dart';
import '../application/pantry_state.dart';
import '../domain/prepared_meal.dart';
import '../domain/pantry_item.dart';
import '../domain/pantry_inventory.dart';
import 'app_navigation.dart';
import '../../recipes/presentation/recipe_summary.dart';
import '../../../core/formatters.dart';

import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart' show sha256;

import '../../auth/data/session_storage.dart';

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/config/app_config.dart';
import '../../../core/quantities.dart';
import '../../../core/local_store.dart';
import '../../../core/pantry_reminders.dart';
import '../../../core/web_push.dart';
import '../../../core/household_device_notices.dart';

import 'package:flutter/foundation.dart'
    show kIsWeb, compute, SynchronousFuture, listEquals;

import '../../../core/connection_failure.dart';
import '../data/offline_cache.dart';
import 'app_bottom_navigation.dart';
import 'food_preferences_page.dart';
import 'recipe_category_icon.dart';

import '../../recipes/data/admin_recipe_repository.dart';
import '../../recipes/data/supabase_recipe_repository.dart';
import '../../recipes/data/recipe_link_importer.dart';
import '../../recipes/presentation/admin_recipes_page.dart';
import '../../recipes/presentation/recipe_editor_page.dart';

import 'package:supabase/supabase.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../auth/presentation/account_page.dart';
import '../../auth/presentation/auth_messages.dart';
import '../data/weekly_plan_repository.dart';
import '../data/receipt_reader.dart';
import '../domain/receipt_parser.dart';
import '../domain/receipt_packs.dart';
import '../domain/receipt_history.dart';
import '../domain/receipt_archive.dart';
import '../domain/shopping_forecast.dart';
import '../domain/pantry_cooking.dart';
import '../domain/meal_plan.dart';
import '../domain/weekly_planner.dart';
import '../domain/planning_resources.dart';
import '../domain/planning_offers.dart';
import '../../shopping/domain/shopping_pantry.dart';
import '../domain/cooking_timer.dart';
import '../domain/cooking_progress.dart';
import '../domain/cooking_step_context.dart';
import 'cooking_session.dart';
import '../../../core/cooking_runtime.dart';
import '../domain/planning_diner.dart';
import '../domain/household_meal_options.dart';
import 'household_diners_page.dart';
import 'household_meal_settings_page.dart';
import '../../recipes/domain/recipe.dart';
import '../../recipes/domain/recipe_quality.dart';
import '../../recipes/presentation/recipe_planning_fields.dart';
import '../../recipes/presentation/recipe_meal_types.dart';
import '../../recipes/presentation/recipe_image.dart';
import '../../recipes/presentation/recipe_nutrition_facts.dart';
import '../../account_data/data/account_data_repository.dart';
import '../../account_data/data/account_data_management_repository.dart';
import '../../account_data/data/account_data_exporter.dart';
import '../../households/data/household_repository.dart';
import '../../households/data/household_live_source.dart';
import '../../households/data/household_pending_write.dart';
import '../../households/domain/household_merge.dart';
import '../../households/presentation/household_notices_page.dart';
import '../../households/data/household_wishes_repository.dart';
import '../../households/presentation/household_wishes_page.dart';

import 'package:flutter/services.dart'
    show Clipboard, ClipboardData, PlatformException, HapticFeedback;

import '../../shopping/domain/build_shopping_list.dart';
import '../../shopping/domain/grocery_catalog.dart';
import '../../shopping/domain/ingredient_dictionary.dart';
import '../../shopping/domain/price_product_matcher.dart';
import '../../shopping/domain/retail_products.dart';
import '../../shopping/data/retail_product_repository.dart';
import '../../shopping/presentation/retail_admin_page.dart';
import 'quantity_inputs.dart';
import 'edit_sheet.dart';
import 'recipe_speed_dial.dart';
import 'top_toast.dart';
import '../../shopping/domain/shopping_categories.dart';
import '../../shopping/domain/everyday_shopping.dart';
import '../../offers/data/market_offers_repository.dart';
import '../../offers/domain/market_offer.dart';
import '../../offers/domain/rewe_catalog.dart';
import '../../offers/domain/price_policy.dart';
import '../../offers/presentation/rewe_catalog_page.dart';
import '../../offers/presentation/market_offers_controller.dart';
import '../../offers/presentation/market_offers_widgets.dart';
import '../../shopping/presentation/recurring_shopping_page.dart';
import '../../shopping/presentation/purchase_review_page.dart';
import '../domain/pantry_recipe_matcher.dart';
import '../domain/home_recipe_suggestion.dart';
import '../domain/meal_alternatives.dart';
import 'meal_swap_page.dart';
import '../../recipes/presentation/ingredient_replacement_page.dart';
import '../../cooking_assistant/domain/cooking_conversation.dart';
import '../../cooking_assistant/presentation/cooking_assistant_page.dart';
import '../../guest_menus/domain/menu_event.dart';
import '../../guest_menus/domain/menu_reuse.dart';
import '../../guest_menus/domain/menu_leftovers.dart';
import '../../guest_menus/data/household_menu_repository.dart';
import '../../guest_menus/data/menu_demo_recipes.dart';
import '../../guest_menus/presentation/menu_events_page.dart';

part 'mise_views.dart';
part 'home_views.dart';
part 'home_overview.dart';
part 'home_discovery.dart';
part 'profile_views.dart';
part 'data_management_views.dart';
part 'week_action_card.dart';
part 'week_overview.dart';
part 'meal_drag.dart';
part 'recipe_discovery_views.dart';
part 'recipe_search_page.dart';
part 'offline_catalog_notice.dart';
part 'account_sync.dart';
part 'offline_views.dart';
part 'offline_edit_views.dart';
part 'connected_household_views.dart';
part 'planning_survey.dart';
part 'planning_budget_demo.dart';
part 'planning_proposal.dart';
part 'swap_gallery.dart';
part 'shopping_views.dart';
part 'shopping_list_views.dart';
part 'shopping_offer_views.dart';
part 'planning_offer_views.dart';
part 'pantry_views.dart';
part 'pantry_overview_views.dart';
part 'pantry_inventory_views.dart';
part 'pantry_product_views.dart';
part 'pantry_expiry_views.dart';
part 'receipt_import_views.dart';
part 'receipt_review.dart';
part 'receipt_pack_views.dart';
part 'receipt_history_views.dart';
part 'price_coverage.dart';
part 'open_estimates.dart';
part 'receipt_budget_views.dart';
part 'week_template_views.dart';
part 'household_views.dart';
part 'household_rules.dart';
part 'cooking_views.dart';
part 'prepared_meal_views.dart';
part 'recipe_collection_views.dart';
part 'weekly_review_views.dart';
part 'recipe_admin_actions.dart';
part 'onboarding_state.dart';
part 'shopping_everyday_views.dart';
part 'pantry_reminder_views.dart';
part 'household_wish_views.dart';
part 'cooking_assistant_views.dart';
part 'guest_menu_views.dart';
part 'guest_access.dart';
part 'tab_cache.dart';
part 'guest_menu_extensions.dart';
part 'meal_adaptation_views.dart';
part 'household_live_views.dart';

class PlanningPage extends StatefulWidget {
  const PlanningPage({
    super.key,
    required this.recipes,
    this.catalogRepository,
    required this.isDemo,
    this.client,
    this.user,
    this.store,
    this.adminRepository,
    this.recipeLinkImporter,
    this.menuRepository,
    this.liveSource,
    this.offersRepository,
    this.dataExporter = const AccountDataExporter(),
  });
  final SupabaseClient? client;
  final User? user;
  final WeeklyPlanRepository? store;
  final AdminRecipeRepository? adminRepository;
  final RecipeLinkImporter? recipeLinkImporter;
  final HouseholdMenuRepository? menuRepository;
  final HouseholdLiveSource? liveSource;
  final MarketOffersRepository? offersRepository;
  final AccountDataExporter dataExporter;
  final RecipeRepository? catalogRepository;
  final List<Recipe> recipes;
  final bool isDemo;
  @override
  State<PlanningPage> createState() => _PlanningPageState();
}

class _PlanningPageState extends State<PlanningPage>
    with WidgetsBindingObserver {
  List<Recipe>? refreshedCatalog;
  String? homeInspirationRecipeId;
  bool admin = false;
  bool adminActionBusy = false;
  final _tabs = _TabCache();
  List<Recipe> get recipes {
    final base = refreshedCatalog ?? widget.recipes;
    // Personal edits replace the snapshot record rather than mutating it.
    if (!listEquals(_tabs.personalRecords, personalRecipes)) {
      _tabs.personalRecords = List.of(personalRecipes);
    }
    return _tabs.catalog.read(
      (base, _tabs.personalRecords),
      () => [
        ...base,
        for (final record in personalRecipes)
          recipeFromSnapshot(
            Map<String, dynamic>.from(record['recipe'] as Map),
          ),
      ],
    );
  }

  List<Recipe> get dinnerRecipes => recipes.where(isDinnerRecipe).toList();
  final personalRecipes = <Map<String, dynamic>>[];
  CollectionScreen collectionPage = CollectionScreen.discovery;
  CollectionScreen collectionImportReturnPage = CollectionScreen.discovery;
  String? recipeCategory;
  final collectionFilters = <String>{};
  String collectionQuery = '';
  Map<String, dynamic> personalRecipeDraft = {};
  String? personalRecipeError;
  String recipeImportText = '';
  String recipeImportSource = '';
  bool recipeImportLinkMode = false;
  bool recipeImportLoading = false;
  String? recipeLoadedFrom;
  bool importedPreview = false;
  final plan = <int, PlannedMeal>{};
  final menuEvents = <MenuEvent>[];
  final sharedMenuEvents = <MenuEvent>[];
  final menuTemplates = <MenuTemplate>[];
  HouseholdMenuRepository? connectedMenuRepository;
  String? sharedMenuError;
  bool sharedMenusReady = false;
  bool menuBusy = false;
  String? menuLoadError;
  Object? unreadableMenuData;
  final checked = <(String, String)>{};
  static const days = [
    'Montag',
    'Dienstag',
    'Mittwoch',
    'Donnerstag',
    'Freitag',
    'Samstag',
    'Sonntag',
  ];
  final cookingSession = CookingSession();
  SharedPreferencesAsync? _cookingProgressStore;
  SharedPreferencesAsync get cookingProgressStore =>
      _cookingProgressStore ??= SharedPreferencesAsync();
  Future<void> cookingProgressWrite = Future<void>.value();
  final pantryState = PantryState();
  List<PreparedMeal> get preparedMeals => pantryState.preparedMeals;
  AppSection tab = AppSection.home;
  ShoppingScreen shoppingPage = ShoppingScreen.basket;
  int selectedMarket = 0;
  bool shoppingExample = false;
  bool shoppingOffersVisible = false;
  MarketOffersController? _marketOffers;
  void offersChanged() {
    if (mounted) setState(() {});
  }

  bool basketDelivery = false;
  final demoShoppingChecked = <String>{};
  bool showAllDemoProducts = false;
  bool includeOatDrink = true;
  String deliveryAddress = 'Zuhause · 10115 Berlin';
  String deliverySlot = 'Morgen · 18–20 Uhr';
  int servings = 2;
  int surveyStep = 0;
  bool surveyCompleted = false;
  final preferredSupermarkets = <String>{};
  final exclusions = <String>{};
  String diet = 'Ohne Einschränkung';
  int planningDays = 7;
  int maxMinutes = 30;
  int startDay = 0;
  Set<int>? selectedPlanningDays;
  List<int> get planningDayIndices =>
      (selectedPlanningDays ??
              {
                for (
                  var day = startDay;
                  day < startDay + planningDays && day < 7;
                  day++
                )
                  day,
              })
          .toList()
        ..sort();
  bool shoppingUseStock = true;
  bool shoppingShowCompleted = false;
  bool recipeShowPreparation = false;
  final planningDraftStore = PlanningDraftStore();
  Map<String, dynamic>? pendingGuestPlan;
  Map<int, PlannedMeal>? draft;
  final acceptedDays = <int>{};
  final proposalExpandedDays = <int>{};
  PlannerResult? plannerResult;
  int plannerSeed = 0;
  bool allowPlanRepeats = false;
  final recipeRatings = <String, int>{};
  final recipeNotes = <String, String>{};
  final selfChosenRecipes = <String>{};
  final weeklyHidden = <String, Set<String>>{};
  final lessOften = <String>{};
  String get weeklyHiddenKey => '$offlineScope:${dateKey(week)}';
  Set<String> get deferredRecipes =>
      weeklyHidden[weeklyHiddenKey] ?? const <String>{};
  final effortFeedback = <String, int>{};
  final dislikeFeedback = <String, int>{};
  final dayTimeLimits = <String, int>{};
  final householdDinerRules = <String, Map<String, dynamic>>{};
  HouseholdMealSettings householdMealSettings = const HouseholdMealSettings();
  final recipeCostEstimates = <String, double>{};
  String? budgetCostClass;
  bool usePlanningStock = true;
  bool proposalConfirmed = false;
  bool editingPlan = false;
  int? swappingDay;
  final changedProposalDays = <int>{};

  String get query => recipeSearchInput.text;
  int discoveryVisibleLimit = 12;
  int recipeFilter = 0;
  bool _discoveryAutoLoadPending = false;
  final recipeCategoryAnchor = GlobalKey();
  final rememberedRecipes = <String>{};
  final favoriteRecipes = <String>{};

  /// Eigene Rezeptordner: {'id', 'name', 'recipes': [Rezept-IDs]}.
  final recipeFolders = <Map<String, dynamic>>[];

  /// Geöffneter Ordner auf der Gemerkt-Seite (null = Ordnerübersicht).
  String? openRecipeFolder;
  final hiddenRecipes = <String>{};
  int selectedDay = DateTime.now().weekday - 1;
  final weekOverviewScrollController = ScrollController();
  final recipeDiscoveryScrollController = ScrollController();
  AppSection? _recipeReturnTab;
  CollectionScreen? _recipeReturnCollectionPage;
  double? _recipeDiscoveryReturnOffset;
  double? _weekOverviewReturnOffset;
  double budget = 75;
  double? planBudget;
  bool planBudgetInitialized = false;
  final budgetDemoSelections = <int>{0, 1, 2, 3};
  final weeklyReviews = <String, Map<String, dynamic>>{};
  final nextWeekHints = <String, Map<String, dynamic>>{};
  final cookingHistory = <Map<String, dynamic>>[];
  Map<String, dynamic> reviewDraft = {};
  final reviewSuggestions = <String>{};
  String? reviewError;
  String reviewReasonDraft = '';
  final weeklyExpenses = <String, double>{};
  final productMappings = <String, String>{};
  final receiptPackHints = <String, String>{};
  _ReceiptFilter receiptFilter = _ReceiptFilter.all;
  final receiptArchive = <ArchivedReceipt>[];
  final receiptScanIds = <String, String>{};
  String? pendingScanKey;
  bool receiptReplay = false;
  bool saveReceiptArticles = true;
  (String?, String)? receiptDraftScope;
  String? receiptAcknowledgedStock;
  final receiptExpenses = <String, Map<String, dynamic>>{};
  final weekTemplates = <Map<String, dynamic>>[];
  bool receiptRecordExpense = false;
  String receiptExpenseAmount = '';
  DateTime? receiptExpenseWeek;
  double? get expenses {
    final manual = weeklyExpenses[dateKey(week)];
    final receipts = receiptExpensesForWeek;
    return manual == null && receipts.isEmpty
        ? null
        : (manual ?? 0) + receiptExpenseTotal;
  }

  set expenses(double? value) {
    if (value == null) {
      weeklyExpenses.remove(dateKey(week));
    } else {
      weeklyExpenses[dateKey(week)] = value;
    }
  }

  HouseholdScreen householdPage = HouseholdScreen.profile;
  bool householdDemoJoined = true;
  String demoAlexRole = 'Mitglied';
  String pendingMemberRole = 'Mitglied';
  bool roleConfirmed = false;
  bool leaveConfirmed = false;
  String invitationEmail = '';
  String invitationRole = 'Mitglied';
  String? invitationError;
  final householdInvitations = <Map<String, dynamic>>[];
  bool separateHouseholdMeals = true;
  Recipe? firstHouseholdRecipe;
  Recipe? secondHouseholdRecipe;
  int firstHouseholdPortions = 2;
  int secondHouseholdPortions = 1;
  int householdMealDay = 5;
  final personalExclusions = <String>{};
  final personalDislikes = <String>{};
  String? originalRule;
  String ruleName = '';
  bool personalRule = false;
  String dislikeName = '';
  String? originalDislike;
  bool dislikeActive = true;
  String? ruleError;
  String householdName = 'Zuhause';
  String preferences = 'Noch keine Vorlieben hinterlegt';
  String pantryFilter = 'Alle';
  final pantrySearch = TextEditingController();
  final collapsedStorage = <String>{};
  final selectedStock = <StockRow>{};
  StockOrder stockOrder = StockOrder.original;
  String? recentReceiptId;
  (String?, String)? inventoryScope;
  ({String name, String? id})? pantryRecipeTarget;
  final localWeekCache = <String, WeeklyPlan>{};
  bool preparedBusy = false;
  String? selectedPreparedId;
  PreparedMeal preparedEditor = PreparedMeal.fromJson({
    'id': 'new',
    'name': '',
    'portions': 1,
    'location': 'Kühlschrank',
  });
  DateTime? preparedPlanDate;
  int preparedPlanPortions = 1;
  String? preparedError;
  PantryScreen pantryPage = PantryScreen.overview;
  int pantrySuggestionPortions = 2;
  bool pantryUseLeftovers = false;
  PantryCookingFilter pantrySuggestionFilter = PantryCookingFilter.all;
  final preferredPantryItems = <String>{};
  int? pantryMaxExtraCents;
  int pantrySuggestionMaxMinutes = 0;
  final shoppingState = ShoppingState();
  List<IngredientAmount> get pantryShoppingItems =>
      shoppingState.pantryShoppingItems;
  Map<String, String> get shoppingCategories =>
      shoppingState.shoppingCategories;
  Map<String, double> get shoppingPackageSizes =>
      shoppingState.shoppingPackageSizes;
  Set<String> get shoppingTransfers => shoppingState.shoppingTransfers;
  List<RecurringShoppingItem> get recurringShoppingItems =>
      shoppingState.recurringShoppingItems;
  Map<String, List<RecurringShoppingItem>> get recurringWeekLists =>
      shoppingState.recurringWeekLists;
  Map<String, double> get shoppingPurchaseLedger =>
      shoppingState.shoppingPurchaseLedger;
  Set<String> get importedReceiptIds => shoppingState.importedReceiptIds;
  bool shoppingTransferBusy = false;
  List<Map<String, dynamic>> receiptDraft = [];
  bool receiptIsDemo = true;
  String receiptSource = 'Beispiel-Bon';
  String? receiptFingerprint;
  String? receiptDay, receiptMarketKey;
  String receiptMerchant = 'Kassenbon';
  bool rememberBonPrices = true;
  int leftoverRecipeIndex = 0;
  List<Map<String, dynamic>> get pantry => pantryState.items;
  set pantry(List<Map<String, dynamic>> value) => pantryState.items = value;
  final recipeSearchInput = TextEditingController();
  final recipeSearchFocus = FocusNode();
  bool recipeSearchOpen = false;

  bool get accountConnected => widget.client != null && widget.user != null;
  AccountDataRepository? accountRepository;
  HouseholdRepository? householdRepository;
  List<ConnectedHousehold> connectedHouseholds = [];
  String? activeHouseholdId;
  ConnectedHousehold? get activeHousehold {
    for (final household in connectedHouseholds) {
      if (household.id == activeHouseholdId) return household;
    }
    return null;
  }

  bool get readOnlyShared => activeHousehold?.role == 'viewer';
  HouseholdWeeklyPlanRepository? sharedWeekRepository;
  WeeklyPlanRepository? get weekRepository =>
      sharedWeekRepository ?? widget.store;
  Map<String, dynamic> personalCloudData = {};
  Map<String, dynamic> defaultAccountData = {};
  Map<String, dynamic> lastSharedData = {};
  int personalRevision = 0;
  int sharedRevision = 0;
  bool accountLoading = false;
  bool accountReady = false;
  bool accountOffline = false;
  bool weekOffline = false;
  String? offlineNotice;
  bool get cloudOffline => accountOffline || weekOffline;
  bool get readOnlyPlanning => readOnlyShared || cloudOffline;
  late final offlineCache = OfflineCache(
    project: widget.client?.rest.url ?? (widget.isDemo ? 'demo' : 'local'),
    user: widget.user?.id ?? 'guest',
  );
  String get offlineScope => activeHouseholdId ?? 'private';
  String? accountError;
  int accountPending = 0;
  Future<void> accountSaveTail = Future.value();
  bool householdBusy = false;
  bool dataActionBusy = false;
  String? householdError;

  String get preferencesKey => 'mise-preferences-${widget.user?.id ?? 'guest'}';
  String get cookingProgressKey =>
      'kochmaster-cooking-progress-${widget.user?.id ?? 'guest'}-${activeHouseholdId ?? 'private'}';

  void updateUi(VoidCallback change) => setState(change);

  void updatePlanning(VoidCallback change) {
    updateUi(change);
    savePlanningDraft();
  }

  void revealMoreDiscoveryRecipes() {
    if (mounted) setState(() => discoveryVisibleLimit += 12);
  }

  Map<String, dynamic> preferencesData() => {
    'activeHouseholdId': activeHouseholdId,
    'menuEvents': menuLoadError == null
        ? menuEvents.map((e) => e.toJson()).toList()
        : unreadableMenuData,
    'menuTemplates': menuTemplates.map((t) => t.toJson()).toList(),
    'rememberedRecipes': rememberedRecipes.toList(),
    'favoriteRecipes': favoriteRecipes.toList(),
    'recipeFolders': recipeFolders,
    'hiddenRecipes': hiddenRecipes.toList(),
    'weeklyHidden': weeklyHidden.map((key, ids) => MapEntry(key, ids.toList())),
    'lessOften': lessOften.toList(),
    'planBudget': planBudget,
    'planBudgetInitialized': planBudgetInitialized,
    'budget': budget,
    'weeklyExpenses': weeklyExpenses,
    if (receiptPackHints.isNotEmpty)
      'receiptPackHints': Map.of(receiptPackHints),
    if (productMappings.isNotEmpty) 'productMappings': Map.of(productMappings),
    if (receiptScanIds.isNotEmpty) 'receiptScanIds': Map.of(receiptScanIds),
    if (receiptArchive.isNotEmpty)
      'receiptArchive': receiptArchive.map((entry) => entry.toJson()).toList(),
    'receiptExpenses': receiptExpenses,
    'weekTemplates': weekTemplates,
    'weeklyReviews': weeklyReviews,
    'nextWeekHints': nextWeekHints,
    'cookingHistory': cookingHistory,
    'recipeRatings': recipeRatings,
    'selfChosenRecipes': selfChosenRecipes.toList(),
    'effortFeedback': effortFeedback,
    'dislikeFeedback': dislikeFeedback,
    'dayTimeLimits': dayTimeLimits,
    'householdDinerRules': householdDinerRules,
    'householdMealSettings': householdMealSettings.toJson(),
    'recipeCostEstimates': recipeCostEstimates,
    'budgetCostClass': budgetCostClass,
    'usePlanningStock': usePlanningStock,
    'shoppingUseStock': shoppingUseStock,
    'recipeNotes': recipeNotes,
    'plannerSeed': plannerSeed,
    'household': householdName,
    'householdDemoJoined': householdDemoJoined,
    'demoAlexRole': demoAlexRole,
    'householdInvitations': householdInvitations,
    'servings': servings,
    'preferences': preferences,
    'personalExclusions': personalExclusions.toList(),
    'personalDislikes': personalDislikes.toList(),
    ...pantryState.toJson(),
    ...shoppingState.toJson(),
    'personalRecipes': personalRecipes,
    'cookedEntries': cookingSession.cookedEntries.toList(),
    'survey': {
      'completed': surveyCompleted,
      'supermarkets': preferredSupermarkets.toList(),
      'exclusions': exclusions.toList(),
      'diet': diet,
      'days': planningDays,
      'minutes': maxMinutes,
      'startDay': startDay,
      'selectedDays': selectedPlanningDays?.toList(),
    },
  };

  void savePreferences() {
    unawaited(syncPantryReminders());
    final data = preferencesData();
    if (!accountConnected) {
      writeSession(preferencesKey, jsonEncode(data));
      return;
    }
    if (cloudOffline) {
      accountSaveTail = saveOfflinePreferences(data);
      return;
    }
    if (!accountReady || accountLoading || accountError != null) return;
    queueAccountSave(data);
  }

  void restorePreferences() {
    try {
      final raw = readSession(preferencesKey);
      if (raw == null) return;
      applyPreferences(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      /* Invalid browser data stays local. */
    }
  }

  void applyPreferences(Map<String, dynamic> data) {
    if (receiptDraftScope != null && receiptDraftScope != receiptScope) {
      receiptDraft = [];
      receiptDraftScope = null;
      receiptAcknowledgedStock = null;
      receiptFingerprint = null;
      receiptReplay = false;
      if (pantryPage == PantryScreen.receipt) {
        pantryPage = PantryScreen.overview;
      }
    }
    weekTemplates
      ..clear()
      ..addAll(
        (data['weekTemplates'] as List? ?? []).map(
          (row) => Map<String, dynamic>.from(row as Map),
        ),
      );
    receiptPackHints
      ..clear()
      ..addAll(
        Map<String, String>.from(data['receiptPackHints'] as Map? ?? {}),
      );
    productMappings
      ..clear()
      ..addAll(Map<String, String>.from(data['productMappings'] as Map? ?? {}));
    receiptScanIds
      ..clear()
      ..addAll(Map<String, String>.from(data['receiptScanIds'] as Map? ?? {}));
    receiptArchive
      ..clear()
      ..addAll(ArchivedReceipt.read(data['receiptArchive']));
    receiptExpenses
      ..clear()
      ..addAll({
        for (final entry in (data['receiptExpenses'] as Map? ?? {}).entries)
          entry.key as String: Map<String, dynamic>.from(entry.value as Map),
      });
    restoreMenuEvents(data);
    rememberedRecipes.clear();
    selfChosenRecipes
      ..clear()
      ..addAll(List<String>.from(data['selfChosenRecipes'] as List? ?? []));
    for (final entry in {
      'effortFeedback': effortFeedback,
      'dislikeFeedback': dislikeFeedback,
      'dayTimeLimits': dayTimeLimits,
    }.entries) {
      entry.value
        ..clear()
        ..addAll(
          (data[entry.key] as Map? ?? {}).map(
            (k, v) => MapEntry(k as String, (v as num).toInt()),
          ),
        );
    }
    householdDinerRules
      ..clear()
      ..addAll(
        (data['householdDinerRules'] as Map? ?? {}).map(
          (k, v) => MapEntry(k as String, Map<String, dynamic>.from(v as Map)),
        ),
      );
    householdMealSettings = HouseholdMealSettings.fromJson(
      Map<String, dynamic>.from(data['householdMealSettings'] as Map? ?? {}),
    );
    recipeCostEstimates
      ..clear()
      ..addAll(
        (data['recipeCostEstimates'] as Map? ?? {}).map(
          (k, v) => MapEntry(k as String, (v as num).toDouble()),
        ),
      );
    budgetCostClass = data['budgetCostClass'] as String?;
    usePlanningStock = data['usePlanningStock'] != false;
    shoppingUseStock = data['shoppingUseStock'] != false;
    weeklyHidden.clear();
    if (data['weeklyHidden'] case final Map entries) {
      for (final item in entries.entries) {
        if (item.key is String && item.value is List) {
          weeklyHidden[item.key as String] = (item.value as List)
              .whereType<String>()
              .toSet();
        }
      }
    }
    lessOften
      ..clear()
      ..addAll((data['lessOften'] as List? ?? []).whereType<String>());
    recipeRatings
      ..clear()
      ..addAll(
        (data['recipeRatings'] as Map? ?? {}).map(
          (k, v) => MapEntry(k as String, (v as num).toInt()),
        ),
      );
    recipeNotes
      ..clear()
      ..addAll(
        (data['recipeNotes'] as Map? ?? {}).map(
          (k, v) => MapEntry(k as String, v as String),
        ),
      );
    plannerSeed = (data['plannerSeed'] as num?)?.toInt() ?? 0;
    favoriteRecipes.clear();
    recipeFolders.clear();
    hiddenRecipes.clear();
    weeklyReviews.clear();
    nextWeekHints.clear();
    cookingHistory.clear();
    weeklyExpenses.clear();
    householdInvitations.clear();
    personalExclusions.clear();
    personalDislikes.clear();
    exclusions.clear();
    cookingSession.cookedEntries.clear();
    personalRecipes.clear();

    rememberedRecipes.addAll(
      List<String>.from(data['rememberedRecipes'] as List? ?? []),
    );
    favoriteRecipes.addAll(
      List<String>.from(data['favoriteRecipes'] as List? ?? []),
    );
    // Favoriten sind ein Ordner innerhalb von „Gemerkt“.
    rememberedRecipes.addAll(favoriteRecipes);
    for (final folder in data['recipeFolders'] as List? ?? const []) {
      if (folder is! Map) continue;
      recipeFolders.add({
        'id': folder['id'] as String? ?? 'f${recipeFolders.length}',
        'name': folder['name'] as String? ?? 'Ordner',
        'recipes': List<String>.from(folder['recipes'] as List? ?? []),
      });
    }
    hiddenRecipes.addAll(
      List<String>.from(data['hiddenRecipes'] as List? ?? []),
    );
    planBudget = (data['planBudget'] as num?)?.toDouble();
    planBudgetInitialized = data['planBudgetInitialized'] == true;
    budget = (data['budget'] as num?)?.toDouble() ?? 75;
    weeklyReviews.addAll(
      (data['weeklyReviews'] as Map<String, dynamic>? ?? {}).map(
        (k, v) => MapEntry(k, Map<String, dynamic>.from(v as Map)),
      ),
    );
    nextWeekHints.addAll(
      (data['nextWeekHints'] as Map<String, dynamic>? ?? {}).map(
        (k, v) => MapEntry(k, Map<String, dynamic>.from(v as Map)),
      ),
    );
    cookingHistory.addAll(
      (data['cookingHistory'] as List? ?? []).map(
        (v) => Map<String, dynamic>.from(v as Map),
      ),
    );
    final storedExpenses =
        data['weeklyExpenses'] as Map<String, dynamic>? ?? {};
    weeklyExpenses.addAll(
      storedExpenses.map(
        (key, value) => MapEntry(key, (value as num).toDouble()),
      ),
    );
    householdDemoJoined = data['householdDemoJoined'] as bool? ?? true;
    demoAlexRole = data['demoAlexRole'] as String? ?? 'Mitglied';
    householdInvitations.addAll(
      (data['householdInvitations'] as List? ?? []).map(
        (v) => Map<String, dynamic>.from(v as Map),
      ),
    );
    householdName = data['household'] as String? ?? 'Zuhause';
    servings = data['servings'] as int? ?? 2;
    personalExclusions.addAll(
      List<String>.from(data['personalExclusions'] as List? ?? []),
    );
    personalDislikes.addAll(
      List<String>.from(data['personalDislikes'] as List? ?? []),
    );
    preferences = data['preferences'] as String? ?? preferences;
    final survey = data['survey'] as Map<String, dynamic>? ?? {};
    surveyCompleted = survey['completed'] == true;
    preferredSupermarkets
      ..clear()
      ..addAll((survey['supermarkets'] as List? ?? []).whereType<String>());
    exclusions.addAll(List<String>.from(survey['exclusions'] as List? ?? []));
    diet = survey['diet'] as String? ?? diet;
    planningDays = (survey['days'] as int? ?? 7).clamp(1, 7);
    maxMinutes = survey['minutes'] as int? ?? 30;
    startDay = (survey['startDay'] as int? ?? 0).clamp(0, 6);
    selectedPlanningDays = (survey['selectedDays'] as List?)
        ?.whereType<int>()
        .where((day) => day >= 0 && day < 7)
        .toSet();
    if (selectedPlanningDays?.isEmpty == true) selectedPlanningDays = null;
    cookingSession.cookedEntries.addAll(
      List<String>.from(data['cookedEntries'] as List? ?? []),
    );
    personalRecipes.addAll(
      (data['personalRecipes'] as List? ?? []).map(
        (r) => Map<String, dynamic>.from(r as Map),
      ),
    );
    selectedStock.clear();
    if (inventoryScope != receiptScope) {
      inventoryScope = receiptScope;
      recentReceiptId = null;
      pantryRecipeTarget = null;
      resetPantryView();
    }
    pantryState.restore(data);
    shoppingState.restore(data);
  }

  @override
  void dispose() {
    _marketOffers?.dispose();
    if (widget.offersRepository == null) _marketOffers?.repository.dispose();
    WidgetsBinding.instance.removeObserver(this);
    liveRefreshTimer?.cancel();
    unawaited(liveSource?.dispose());
    unawaited(PantryReminders.sync(reminderScope, const [], false));
    cookingSession.dispose();
    unawaited(CookingRuntime.disableKeepScreenOn());
    pantrySearch.dispose();
    recipeSearchInput.dispose();
    recipeSearchFocus.dispose();
    weekOverviewScrollController.dispose();
    recipeDiscoveryScrollController
      ..removeListener(loadMoreDiscoveryRecipes)
      ..dispose();
    super.dispose();
  }

  DateTime week = mondayOf(DateTime.now());
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(syncPantryReminders());
      scheduleHouseholdRefresh();
      if (mounted) updateUi(() {});
    }
  }

  bool loading = false;
  bool saving = false;
  String? loadError;
  String? saveError;
  bool weekConflict = false;
  HouseholdWeekConflict? sharedWeekConflict;
  HouseholdLiveSource? liveSource;
  String liveHouseholds = '';
  Timer? liveRefreshTimer;
  bool liveRefreshing = false, liveRefreshPending = false;
  int householdEditEpoch = 0;
  bool retrySharedWhenOnline = false;
  HouseholdPendingWriteStore get pendingHouseholdWrites =>
      HouseholdPendingWriteStore(widget.client!.rest.url, widget.user!.id);
  String? liveSyncError, householdNoticesError;
  bool householdNoticesReady = false;
  List<HouseholdNotice> householdNotices = [];
  final seenHouseholdNotices = <String>{};
  bool weekSaveUncertain = false;
  bool saved = false;
  @override
  void initState() {
    super.initState();
    recipeDiscoveryScrollController.addListener(loadMoreDiscoveryRecipes);
    WidgetsBinding.instance.addObserver(this);
    final invitation = Uri.base.queryParameters['household_invite'];
    if (invitation != null) {
      writeSession('mise-pending-household-invite', invitation);
    }
    defaultAccountData =
        jsonDecode(jsonEncode(preferencesData())) as Map<String, dynamic>;
    restorePreferences();
    if (accountConnected) {
      final client = widget.client!;
      tab = _afterSignIn[client] ?? tab;
      _afterSignIn[client] = null;
    }
    personalCloudData = copyAccountData(preferencesData());
    if (accountConnected) {
      initializeAccountData();
    } else {
      if (!isGuest) unawaited(restoreCookingProgress());
      if (weekRepository == null) {
        localWeekCache.addAll(offlineCache.readWeeks(offlineScope));
      }
      loadWeek();
    }
    if (widget.adminRepository != null) {
      admin = true;
    } else if (widget.user != null) {
      checkAdmin();
    }
  }

  Future<void> checkAdmin() async {
    try {
      final allowed = await widget.client!
          .rpc('is_recipe_admin')
          .timeout(const Duration(seconds: 15));
      if (mounted) setState(() => admin = allowed == true);
    } catch (_) {
      if (mounted) setState(() => admin = false);
    }
  }

  Future<void> manageRecipes() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AdminRecipesPage(
          repository: SupabaseAdminRecipeRepository(widget.client!),
        ),
      ),
    );
    if (!mounted) return;
    try {
      final updated = await SupabaseRecipeRepository(widget.client!).getAll();
      if (mounted) setState(() => refreshedCatalog = updated);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Katalog konnte nicht aktualisiert werden. Bitte lade die Seite neu.',
            ),
          ),
        );
      }
    }
  }

  String displayDate(DateTime date) => formatDisplayDate(date);
  Future<void> loadWeek() async {
    setState(() {
      loading = true;
      loadError = null;
      saveError = null;
    });
    try {
      final result = await loadAvailableWeek();
      if (!mounted) return;
      setState(() {
        saved = true;
        plan
          ..clear()
          ..addAll(result.meals);
        checked
          ..clear()
          ..addAll(
            normalizeCheckedItems(
              result.meals.values,
              result.checksForMenuAmounts(menuCheckedAmounts),
              additionalItems: shoppingAdditionalItems,
            ),
          );
        weekConflict = false;
        sharedWeekConflict = null;
        weekSaveUncertain = false;
        draft = null;
        proposalConfirmed = false;
        swappingDay = null;
        proposalExpandedDays.clear();
      });
      restorePlanningDraft();
      ensureRecurringWeek();
      unawaited(syncPantryReminders());
    } catch (error) {
      if (mounted) {
        final missingRevision =
            error is PostgrestException &&
            error.code == '42703' &&
            error.message.contains('revision');
        setState(
          () => loadError = missingRevision
              ? 'Für das Laden und Speichern fehlt die Datenbankmigration 202611180001_private_week_plan_revisions.sql. Bitte im Supabase SQL Editor ausführen und den Wochenplan erneut laden.'
              : 'Dein Wochenplan konnte nicht geladen werden. Prüfe die Verbindung. Möglicherweise ist ein geplantes Rezept nicht mehr verfügbar.',
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> account() async {
    if (widget.user == null) prepareGuestPlanHandoff();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AccountPage(client: widget.client!),
      ),
    );
    if (mounted && widget.client?.auth.currentUser == null) {
      writeSession(guestPlanHandoffKey, null);
    }
  }

  Future<void> signOut() async {
    try {
      if (browserPushDevice.isNotEmpty) {
        try {
          await widget.client!
              .from('household_push_subscriptions')
              .delete()
              .eq('user_id', widget.user!.id)
              .eq('device', browserPushDevice);
        } catch (_) {
          /* Browser revocation also invalidates an unreachable endpoint. */
        }
        await unsubscribeBrowserPush();
      }
      await widget.client!.auth.signOut();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Abmeldung fehlgeschlagen. Bitte erneut versuchen.'),
          ),
        );
      }
    }
  }

  Future<bool> persist(
    Map<int, PlannedMeal> nextPlan,
    Set<(String, String)> nextChecked,
  ) async {
    if (weekConflict ||
        readOnlyShared ||
        (accountConnected && (!accountReady || accountError != null)) ||
        saving ||
        loading ||
        loadError != null) {
      return false;
    }
    setState(() {
      saving = true;
      saveError = null;
    });
    householdEditEpoch++;
    final normalizedChecked = normalizeCheckedItems(
      nextPlan.values,
      nextChecked,
      additionalItems: shoppingAdditionalItems,
    );
    try {
      if (cloudOffline) {
        return await saveOfflineChecks(nextPlan, normalizedChecked);
      }
      if (weekRepository == null) {
        await offlineCache.saveWeek(
          week,
          offlineScope,
          WeeklyPlan(
            meals: nextPlan,
            checked: normalizedChecked,
            checkedMenuAmounts: menuCheckedAmounts,
          ),
          extras: shoppingAdditionalItems,
        );
      }
      await weekRepository?.save(
        week,
        WeeklyPlan(
          meals: nextPlan,
          checked: normalizedChecked,
          checkedMenuAmounts: menuCheckedAmounts,
        ),
      );
      if (weekRepository != null) {
        final actual =
            sharedWeekRepository?.savedPlan(week) ??
            WeeklyPlan(
              meals: nextPlan,
              checked: normalizedChecked,
              checkedMenuAmounts: menuCheckedAmounts,
            );
        await cacheWeekSafely(actual);
      }
      if (!mounted) return false;
      final actual =
          sharedWeekRepository?.savedPlan(week) ??
          WeeklyPlan(
            meals: nextPlan,
            checked: normalizedChecked,
            checkedMenuAmounts: menuCheckedAmounts,
          );
      setState(() {
        saved = true;
        plan
          ..clear()
          ..addAll(actual.meals);
        checked
          ..clear()
          ..addAll(actual.checked);
      });
      syncPreparedReservations(week, actual.meals);
      savePreferences();
      return true;
    } catch (error) {
      if (isConnectionFailure(error) &&
          error is! TimeoutException &&
          offlineCache.readWeek(week, offlineScope) != null) {
        if (await saveOfflineChecks(nextPlan, normalizedChecked)) return true;
      }
      if (mounted) {
        setState(() {
          weekSaveUncertain = error is TimeoutException;
          sharedWeekConflict = error is HouseholdWeekConflict ? error : null;
          weekConflict =
              weekSaveUncertain ||
              error is HouseholdWeekConflict ||
              (error is PostgrestException && error.code == '40001');
          saveError = error is HouseholdWeekConflict
              ? 'Gleichzeitige Änderungen an ${error.days.map((d) => days[d]).join(', ')}. Vergleiche beide Vorschläge und wähle, was bleiben soll.'
              : weekSaveUncertain
              ? 'Die Datenbank hat nicht rechtzeitig geantwortet. Ob die Änderung gespeichert wurde, ist noch unklar. Lade den Wochenplan erneut, bevor du weitere Änderungen speicherst.'
              : weekConflict
              ? 'Dieser Wochenplan wurde auf einem anderen Gerät oder in einem anderen Tab geändert. Deine Änderung wurde nicht gespeichert. Lade den aktuellen Wochenplan über den Aktualisieren-Knopf und führe deine Änderung danach erneut aus.'
              : 'Die Änderung wurde nicht gespeichert. Dein letzter gespeicherter Stand bleibt erhalten. Bitte versuche die Änderung erneut.';
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              weekSaveUncertain
                  ? 'Speicherstand unklar. Bitte den Wochenplan neu laden.'
                  : weekConflict
                  ? 'Wochenplan wurde zwischenzeitlich geändert. Bitte den aktuellen Stand neu laden.'
                  : 'Nicht gespeichert. Bitte prüfe deine Verbindung und versuche es erneut.',
            ),
          ),
        );
      }
      return false;
    } finally {
      if (mounted) setState(() => saving = false);
      if (mounted && liveRefreshPending) scheduleHouseholdRefresh();
    }
  }

  Future<void> changeWeek(int delta) async {
    if (saving || loading || preparedBusy || delta == 0) return;
    if (draft != null) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Woche wechseln?'),
          content: const Text(
            'Dein Entwurf bleibt auf diesem Gerät gespeichert. Du kannst ihn in dieser Woche später fortsetzen.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Hier bleiben'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Woche wechseln'),
            ),
          ],
        ),
      );
      if (discard != true || !mounted || saving || loading) return;
    }
    final previousSurveyStep = surveyStep;
    localWeekCache[dateKey(week)] = WeeklyPlan(
      meals: Map<int, PlannedMeal>.from(plan),
      checked: Set<(String, String)>.from(checked),
      checkedMenuAmounts: menuCheckedAmounts,
    );
    setState(() {
      week = DateTime(week.year, week.month, week.day + delta * 7);
      selectedDay = dateKey(week) == dateKey(mondayOf(pantryToday))
          ? pantryToday.weekday - 1
          : 0;
      draft = null;
      editingPlan = false;
      allowPlanRepeats = false;
      plannerResult = null;
      swappingDay = null;
      acceptedDays.clear();
      changedProposalDays.clear();
      proposalConfirmed = false;
      surveyStep = 0;
      plan.clear();
      checked.clear();
    });
    await loadWeek();
    if (mounted &&
        previousSurveyStep > 0 &&
        previousSurveyStep <= 5 &&
        loadError == null) {
      updatePlanning(() => surveyStep = previousSurveyStep);
    }
  }

  Future<void> addRecipe(Recipe recipe, {int? portions}) async {
    if (promptGuest(AppSection.plan)) return;
    if (readOnlyPlanEdits) {
      offlineEditMessage();
      return;
    }
    if (readOnlyShared) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Dieser Haushalt ist für dich nur lesbar.'),
        ),
      );
      return;
    }
    if (saving || loading || loadError != null) return;
    final day = await showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Tag auswählen'),
        children: [
          for (var i = 0; i < days.length; i++)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, i),
              child: Text(
                '${days[i]}${plan.containsKey(i) ? ' · Gericht ersetzen' : ''}',
              ),
            ),
        ],
      ),
    );
    if (day == null || !mounted) return;
    if (!matchesVerifiedRestrictions(recipe, diet, {
          ...exclusions,
          ...personalExclusions,
        }) ||
        planningDiners
            .where((d) => d.participates)
            .any((d) => !d.allows(recipe))) {
      final accepted = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Konflikt mit deinen festen Regeln'),
          content: const Text(
            'Dieses Rezept enthält ausgeschlossene Allergene, passt nicht zur Ernährungsweise oder hat keine verlässlich geprüften Angaben. Bitte prüfe die Zutaten und Produktkennzeichnung.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Abbrechen'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Bewusst selbst einplanen'),
            ),
          ],
        ),
      );
      if (accepted != true || !mounted) return;
    }
    final next = Map<int, PlannedMeal>.from(plan)
      ..[day] = PlannedMeal(recipe, portions ?? servings);
    if (!await saveMeals(next)) return;
    selfChosenRecipes.add(recipe.id);
    savePreferences();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${recipe.name} für ${days[day]} geplant')),
    );
  }

  Future<bool> saveMeals(Map<int, PlannedMeal> next) => persist(
    next,
    retainCheckedItems(
      plan.values,
      next.values,
      checked,
      additionalItems: shoppingAdditionalItems,
    ),
  );

  Future<void> adjustServings(int day, int delta) async {
    final meal = plan[day];
    if (meal == null || meal.servings + delta < 1 || meal.preparedConsumed) {
      return;
    }
    if (meal.preparedMealId != null) {
      final stored = findPreparedMeal(meal.preparedMealId!);
      if (stored == null ||
          meal.servings + delta >
              preparedAvailable(
                stored,
                exceptDate: dateKey(week.add(Duration(days: day))),
              )) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Nicht genug freie Portionen vorhanden.'),
          ),
        );
        return;
      }
    }
    final next = Map<int, PlannedMeal>.from(plan)
      ..[day] = meal.withServings(meal.servings + delta);
    await saveMeals(next);
  }

  Recipe? openedRecipe;
  int detailServings = 2;

  void details(Recipe recipe, {int? portions}) {
    if (recipeDiscoveryActive && recipeSearchOpen) {
      rememberRecipeSearch(query);
      recipeSearchFocus.unfocus();
    }
    if (openedRecipe == null) {
      _recipeReturnTab = tab;
      _recipeReturnCollectionPage = collectionPage;
      _recipeDiscoveryReturnOffset =
          tab == AppSection.recipes &&
              collectionPage == CollectionScreen.discovery &&
              recipeDiscoveryScrollController.hasClients
          ? recipeDiscoveryScrollController.offset
          : null;
      _weekOverviewReturnOffset =
          weekOverviewActive && weekOverviewScrollController.hasClients
          ? weekOverviewScrollController.offset
          : null;
    }
    updateUi(() {
      tab = AppSection.recipes;
      openedRecipe = recipe;
      detailServings = portions ?? recipe.servings;
      recipeShowPreparation = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          openedRecipe?.id != recipe.id ||
          !recipeDiscoveryScrollController.hasClients ||
          recipeDiscoveryScrollController.positions.length != 1) {
        return;
      }
      recipeDiscoveryScrollController.jumpTo(0);
    });
  }

  void closeRecipeDetails() {
    final returnTab = _recipeReturnTab ?? tab;
    final returnCollectionPage = _recipeReturnCollectionPage ?? collectionPage;
    final discoveryOffset = _recipeDiscoveryReturnOffset;
    final overviewOffset = _weekOverviewReturnOffset;
    _recipeReturnTab = null;
    _recipeReturnCollectionPage = null;
    _recipeDiscoveryReturnOffset = null;
    _weekOverviewReturnOffset = null;
    updateUi(() {
      openedRecipe = null;
      tab = returnTab;
      collectionPage = returnCollectionPage;
    });
    _restoreRecipeReturnPosition(
      recipeDiscoveryScrollController,
      discoveryOffset,
      returnTab,
    );
    _restoreRecipeReturnPosition(
      weekOverviewScrollController,
      overviewOffset,
      returnTab,
    );
  }

  void _restoreRecipeReturnPosition(
    ScrollController controller,
    double? offset,
    AppSection returnTab,
  ) {
    if (offset == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          tab != returnTab ||
          openedRecipe != null ||
          !controller.hasClients ||
          controller.positions.length != 1) {
        return;
      }
      final position = controller.position;
      controller.jumpTo(
        offset
            .clamp(position.minScrollExtent, position.maxScrollExtent)
            .toDouble(),
      );
    });
  }

  String get recipeReturnLabel => switch (_recipeReturnTab) {
    AppSection.plan => 'Plan',
    AppSection.pantry => 'Vorrat',
    AppSection.shopping => 'Einkauf',
    AppSection.profile => 'Haushalt',
    AppSection.home => 'Start',
    _ =>
      collectionPage != CollectionScreen.discovery
          ? 'Meine Sammlung'
          : 'Rezepte',
  };

  @override
  Widget build(BuildContext context) => PopScope(
    canPop:
        !dataActionBusy &&
        !preparedBusy &&
        tab == AppSection.home &&
        cookingSession.page == 0 &&
        openedRecipe == null,
    onPopInvokedWithResult: (didPop, _) {
      if (didPop) return;
      if (dataActionBusy || preparedBusy) return;
      if (cookingSession.page > 0) {
        // Leaving the cooking view keeps its persisted progress available.
        selectTab(AppSection.home);
      } else if (openedRecipe != null) {
        closeRecipeDetails();
      } else if (pantryOverviewActive && selectedStock.isNotEmpty) {
        updateUi(selectedStock.clear);
      } else if (tab == AppSection.pantry &&
          pantryPage != PantryScreen.overview) {
        updatePlanning(() => pantryPage = PantryScreen.overview);
      } else if (tab == AppSection.shopping &&
          (shoppingExample || shoppingPage != ShoppingScreen.basket)) {
        updatePlanning(() {
          shoppingExample = false;
          shoppingPage = ShoppingScreen.basket;
        });
      } else {
        // Draft plans stay in state and can be resumed from the Plan tab.
        selectTab(AppSection.home);
      }
    },
    child: Stack(
      children: [
        AbsorbPointer(
          absorbing: dataActionBusy || preparedBusy,
          child: accountConnected
              ? accountDataScaffold()
              : isGuest &&
                    tab.isSharedArea &&
                    !(tab == AppSection.shopping && shoppingOffersVisible)
              ? guestArea()
              : miseScaffold(),
        ),
        if (dataActionBusy)
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(),
          ),
      ],
    ),
  );
}
