import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase/supabase.dart';
import 'package:kochmaster/core/local_store.dart';
import 'package:kochmaster/core/theme/app_theme.dart';
import 'package:kochmaster/features/auth/data/session_storage.dart';
import 'package:kochmaster/features/cooking_assistant/domain/cooking_assistant.dart';
import 'package:kochmaster/features/cooking_assistant/domain/ingredient_vocabulary.dart';
import 'package:kochmaster/features/cooking_assistant/presentation/cooking_assistant_page.dart';
import 'package:kochmaster/features/meal_planning/presentation/planning_page.dart';
import 'package:kochmaster/features/recipes/domain/recipe.dart';

import 'scroll_helpers.dart';

const creamy = Recipe(
  id: 'creamy',
  name: 'Kartoffelcremesuppe',
  minutes: 30,
  servings: 2,
  categories: {'vegetarian', 'soup'},
  verifiedAllergens: {'Milch'},
  verifiedDiets: {'Vegetarisch'},
  ingredients: [
    IngredientAmount('potato', 'Kartoffeln', 500, 'g'),
    IngredientAmount('milk', 'Milch', 200, 'ml'),
  ],
  steps: [
    'Kartoffeln garen.',
    '{{ingredient:milk%7Cml}} zugeben und die Suppe pürieren.',
  ],
);
const plain = Recipe(
  id: 'plain',
  name: 'Kartoffelpfanne',
  minutes: 20,
  servings: 2,
  categories: {'vegan'},
  verifiedAllergens: {},
  verifiedDiets: {'Vegetarisch', 'Vegan'},
  ingredients: [
    IngredientAmount('potato', 'Kartoffeln', 500, 'g'),
    IngredientAmount('carrot', 'Karotten', 200, 'g'),
  ],
  steps: ['Gemüse garen.'],
);
const meat = Recipe(
  id: 'meat',
  name: 'Kartoffeln mit Hähnchen',
  minutes: 25,
  servings: 2,
  categories: {'meat'},
  verifiedAllergens: {},
  verifiedDiets: {},
  ingredients: [
    IngredientAmount('potato', 'Kartoffeln', 500, 'g'),
    IngredientAmount('chicken', 'Hähnchen', 200, 'g'),
  ],
  steps: ['Alles garen.'],
);
const coconut = Recipe(
  id: 'coconut',
  name: 'Kokosreis',
  minutes: 20,
  servings: 2,
  categories: {'vegan'},
  verifiedAllergens: {},
  verifiedDiets: {'Vegetarisch', 'Vegan'},
  ingredients: [
    IngredientAmount('rice', 'Reis', 180, 'g'),
    IngredientAmount('coconut', 'Kokosmilch', 200, 'ml'),
  ],
  steps: ['Reis garen.'],
);
const recipes = [creamy, plain, meat, coconut];
CookingAssistant engine({List<Recipe> catalog = recipes, bool drafts = true}) =>
    CookingAssistant(
      catalog: catalog,
      allowCatalog: (_) => true,
      allowDraft: (_) => drafts,
    );
Widget app({
  List<Recipe> catalog = recipes,
  bool dark = false,
  String? owner,
}) => MaterialApp(
  theme: dark ? AppTheme.dark : AppTheme.light,
  home: PlanningPage(
    recipes: catalog,
    isDemo: true,
    user: owner == null
        ? null
        : User.fromJson({
            'id': owner,
            'aud': 'authenticated',
            'app_metadata': <String, dynamic>{},
            'user_metadata': <String, dynamic>{},
            'created_at': '2026-12-03T10:00:00Z',
          }),
  ),
);
Future<void> message(WidgetTester tester, String text) async {
  await tester.enterText(
    find.byKey(const ValueKey('cooking-assistant-input')),
    text,
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('cooking-assistant-send')));
  await tester.pumpAndSettle();
}

void main() {
  test('Conversation retains potatoes, excludes milk and reverses only the missing ingredient', () {
    final bot = engine(catalog: [creamy, plain]);
    expect(
      bot.respond('Kartoffeln').suggestions.any((s) => s.recipe.id == 'creamy'),
      isTrue,
    );
    final reply = bot.respond('aber ich habe keine Milch mehr');
    expect(bot.request.wanted, {'kartoffel'});
    expect(bot.request.missing, {'milch'});
    expect(reply.suggestions.any((s) => s.recipe.id == 'creamy'), isFalse);
    expect(reply.suggestions.any((s) => s.recipe.id == 'plain'), isTrue);
    bot.respond('Milch habe ich doch wieder');
    expect(bot.request.missing, isEmpty);
    expect(bot.request.wanted, {'kartoffel'});
    expect(
      bot
          .respond('Vorschläge aktualisieren')
          .suggestions
          .any((s) => s.recipe.id == 'creamy'),
      isTrue,
    );
  });
  test(
    'Ingredient negation works within one message and after the ingredient',
    () {
      final bot = engine();
      bot.respond('Kartoffeln ohne Milch und Eier');
      expect(bot.request.wanted, {'kartoffel'});
      expect(bot.request.missing, {'milch', 'ei'});
      bot.respond('Sahne habe ich keine mehr');
      expect(bot.request.missing, contains('sahne'));
      bot.respond('lieber Reis');
      expect(bot.request.wanted, {'reis'});
      expect(bot.request.missing, contains('milch'));
    },
  );
  test(
    'Vocabulary handles spelling, coconut milk and rice without confusing eggs',
    () {
      final words = IngredientVocabulary(recipes);
      expect(words.find('Karoffeln'), {'kartoffel'});
      expect(words.find('Kokosmilch'), {'kokosmilch'});
      expect(words.find('Reis'), {'reis'});
      final reply = engine().respond('Reis ohne Milch und Eier');
      expect(reply.suggestions.any((s) => s.recipe.id == 'coconut'), isTrue);
    },
  );
  test('Diet, time and portions remain active across follow-ups', () {
    final bot = engine();
    bot.respond('Kartoffeln');
    bot.respond('vegetarisch für 4 Personen höchstens 20 Minuten');
    final reply = bot.respond('ohne Milch');
    expect(bot.request.portions, 4);
    expect(bot.request.maxMinutes, 20);
    expect(bot.request.diet, 'Vegetarisch');
    expect(reply.suggestions.map((s) => s.recipe.id), ['plain']);
    bot.respond('Zeit egal');
    expect(bot.request.maxMinutes, isNull);
    bot.respond('nicht vegetarisch');
    expect(bot.request.diet, isNull);
  });
  test('New ideas have complete editable recipes and never claim reviewed allergen data', () {
    final bot = engine(catalog: []);
    bot.respond('Kartoffeln für 4 Personen');
    final reply = bot.respond('Neue Rezeptidee');
    expect(reply.suggestions, isNotEmpty);
    for (final suggestion in reply.suggestions) {
      expect(suggestion.isDraft, isTrue);
      expect(suggestion.recipe.servings, 4);
      expect(suggestion.recipe.ingredients.first.quantity, 1000);
      expect(suggestion.recipe.verifiedAllergens, isNull);
      expect(suggestion.recipe.verifiedDiets, isNull);
      expect(suggestion.recipe.steps, isNotEmpty);
    }
  });
  test(
    'Milk variants retain ingredient references and leave the original intact',
    () {
      final bot = engine(catalog: [creamy]);
      bot.respond('Kartoffeln');
      final reply = bot.respond('ohne Milch');
      final variant = reply.suggestions.firstWhere((s) => s.kind == 'variant');
      expect(variant.recipe.ingredients.any((i) => i.name == 'Milch'), isFalse);
      expect(renderedRecipeSteps(variant.recipe).join(' '), contains('Wasser'));
      expect(
        renderedRecipeSteps(variant.recipe).join(' '),
        isNot(contains('[Zutat entfernt]')),
      );
      expect(creamy.ingredients.last.name, 'Milch');
      expect(creamy.verifiedAllergens, {'Milch'});
    },
  );
  test('Unknown messages ask for clarification and allergy statements never alter the conversation', () {
    final bot = engine();
    bot.respond('Kartoffeln');
    expect(bot.respond('Wie war dein Wochenende?').suggestions, isEmpty);
    bot.respond('Ich bin allergisch gegen Milch');
    expect(bot.request.wanted, {'kartoffel'});
    expect(bot.request.missing, isEmpty);
  });
  test('A missing rule never bypasses the supplied eligibility checks', () {
    final bot = CookingAssistant(
      catalog: [creamy],
      allowCatalog: (_) => false,
      allowDraft: (_) => false,
    );
    expect(bot.respond('Kartoffeln ohne Milch').suggestions, isEmpty);
  });
  test(
    'Pantry preference ranks sufficient unexpired inputs supplied by the app',
    () {
      final bot = CookingAssistant(
        catalog: [creamy, plain],
        allowCatalog: (_) => true,
        allowDraft: (_) => false,
        pantry: [
          {'ingredientId': 'milk', 'amount': '1 l'},
          {'ingredientId': 'potato', 'amount': '1 kg'},
        ],
      );
      bot.respond('Kartoffeln');
      final reply = bot.respond('Aus meinem Vorrat');
      expect(reply.suggestions.first.recipe.id, 'creamy');
    },
  );
  for (final width in [320.0, 390.0, 1280.0]) {
    testWidgets('Assistant icon is above the navigation on home at $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(app(dark: width == 390));
      await tester.pumpAndSettle();
      final button = find.byKey(const ValueKey('home-cooking-assistant'));
      expect(
        tester.getRect(button).bottom,
        lessThan(
          tester.getRect(find.byKey(const ValueKey('app-bottom-dock'))).top,
        ),
      );
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.byType(CookingAssistantPage), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rezepte'));
      await tester.pumpAndSettle();
      expect(button, findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets(
    'Chat persists its context across closing without changing actual stock',
    (tester) async {
      writeSession(
        'mise-preferences-guest',
        jsonEncode({
          'pantry': [
            {'name': 'Milch', 'amount': '1 l', 'location': 'Kühlschrank'},
          ],
        }),
      );
      final original = readSession('mise-preferences-guest');
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('home-cooking-assistant')));
      await tester.pumpAndSettle();
      await message(tester, 'Kartoffeln');
      await message(tester, 'keine Milch mehr');
      expect(find.widgetWithText(InputChip, 'Kartoffeln'), findsOneWidget);
      expect(find.widgetWithText(InputChip, 'Ohne Milch'), findsOneWidget);
      expect(readSession('mise-preferences-guest'), original);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('home-cooking-assistant')));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(InputChip, 'Ohne Milch'), findsOneWidget);
      final saved = jsonDecode(
        LocalStore.instance.read('mise-cooking-chat:demo:guest:private')!,
      ) as Map;
      expect((saved['turns'] as List).length, 2);
      await tester.tap(find.byTooltip('Neues Gespräch'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Neu beginnen'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(InputChip, 'Ohne Milch'), findsNothing);
      expect(
        LocalStore.instance.read('mise-cooking-chat:demo:guest:private'),
        isNull,
      );
      expect(readSession('mise-preferences-guest'), original);
    },
  );
  testWidgets('Different accounts never restore each other’s conversations', (
    tester,
  ) async {
    await tester.pumpWidget(app(owner: 'local-a'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('home-cooking-assistant')));
    await tester.pumpAndSettle();
    await message(tester, 'Kartoffeln ohne Milch');
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    await LocalStore.instance.flush();
    await tester.pumpWidget(app(owner: 'local-b'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('home-cooking-assistant')));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(InputChip, 'Ohne Milch'), findsNothing);
    expect(
      LocalStore.instance.read('mise-cooking-chat:demo:local-a:private'),
      isNotNull,
    );
    expect(
      LocalStore.instance.read('mise-cooking-chat:demo:local-b:private'),
      isNull,
    );
  });
  testWidgets(
    'New replies start visibly and chat text and filters expose accessible actions',
    (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        tester.view.physicalSize = const Size(390, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(app());
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('home-cooking-assistant')));
        await tester.pumpAndSettle();
        await message(tester, 'Kartoffeln');
        await message(tester, 'Ich habe keine Milch mehr');
        final newest = find.bySemanticsLabel('Ich habe keine Milch mehr');
        expect(tester.getRect(newest).top, greaterThan(80));
        expect(tester.getRect(newest).bottom, lessThan(700));
        final filter = find.bySemanticsLabel('Filter Ohne Milch entfernen');
        expect(
          tester
              .getSemantics(filter)
              .getSemanticsData()
              .hasAction(ui.SemanticsAction.tap),
          isTrue,
        );
        expect(
          find.bySemanticsLabel(RegExp('Hier sind Vorschläge mit Kartoffeln')),
          findsWidgets,
        );
        await tester.tap(filter);
        await tester.pumpAndSettle();
        expect(find.widgetWithText(InputChip, 'Ohne Milch'), findsNothing);
        expect(find.widgetWithText(InputChip, 'Kartoffeln'), findsOneWidget);
      } finally {
        semantics.dispose();
      }
    },
  );
  testWidgets('A new recipe opens as a reviewable draft before any save', (
    tester,
  ) async {
    await tester.pumpWidget(app(catalog: []));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('home-cooking-assistant')));
    await tester.pumpAndSettle();
    await message(tester, 'Kartoffeln für 4 Personen ohne Milch');
    await reveal(tester, find.text('Entwurf prüfen').first);
    await tester.tap(find.text('Entwurf prüfen').first);
    await tester.pumpAndSettle();
    expect(find.text('Rezeptidee prüfen.'), findsOneWidget);
    expect(
      tester
          .widget<TextFormField>(
            find.widgetWithText(TextFormField, 'Portionen'),
          )
          .initialValue,
      '4',
    );
    expect(readSession('mise-preferences-guest'), isNull);
    await tester.tap(find.text('Mit Prüfhinweis speichern'));
    await tester.pumpAndSettle();
    final saved = jsonDecode(readSession('mise-preferences-guest')!) as Map;
    expect((saved['personalRecipes'] as List).single['kind'], 'assistant');
  });
  testWidgets(
    'Fixed exclusions suppress unchecked drafts while keeping verified catalog matches',
    (tester) async {
      writeSession(
        'mise-preferences-guest',
        jsonEncode({
          'survey': {
            'exclusions': ['Milch'],
          },
        }),
      );
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('home-cooking-assistant')));
      await tester.pumpAndSettle();
      await message(tester, 'Kartoffeln');
      final stored = jsonDecode(
        LocalStore.instance.read('mise-cooking-chat:demo:guest:private')!,
      ) as Map;
      final suggestions = stored['turns'][0]['reply']['suggestions'] as List;
      expect(suggestions.every((s) => s['kind'] == 'catalog'), isTrue);
      expect(suggestions.any((s) => s['recipe']['id'] == 'creamy'), isFalse);
      expect(suggestions.any((s) => s['recipe']['id'] == 'plain'), isTrue);
    },
  );
  testWidgets(
    'Composer remains visible on a narrow screen with the keyboard open',
    (tester) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('home-cooking-assistant')));
      await tester.pumpAndSettle();
      await message(
        tester,
        'Kartoffeln ohne Milch und Eier vegetarisch für 4 Personen bis 30 Minuten',
      );
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        tester
            .getRect(find.byKey(const ValueKey('cooking-assistant-send')))
            .bottom,
        lessThanOrEqualTo(400),
      );
    },
  );
}
