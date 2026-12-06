import '../../recipes/domain/recipe.dart';

/// Extra sample courses for the explicitly enabled demo preview only.
const menuDemoRecipes = [
  Recipe(
    id: 'demo-menu-soup',
    name: 'Tomaten-Basilikum-Suppe',
    minutes: 25,
    servings: 2,
    categories: {'starter', 'soup', 'vegan'},
    verifiedAllergens: {},
    verifiedDiets: {'Vegetarisch', 'Vegan'},
    ingredients: [
      IngredientAmount('tomato', 'Tomaten', 400, 'g'),
      IngredientAmount('onion', 'Zwiebel', 1, 'Stück'),
      IngredientAmount('oil', 'Olivenöl', 10, 'ml'),
      IngredientAmount('water', 'Wasser', 250, 'ml'),
      IngredientAmount('basil', 'Basilikum', 5, 'g'),
    ],
    steps: [
      'Zwiebel schälen, fein schneiden und in Olivenöl glasig dünsten.',
      'Tomaten würfeln, dazugeben und mit dem Wasser 15 Minuten köcheln lassen.',
      'Basilikum dazugeben und fein pürieren.',
    ],
  ),
  Recipe(
    id: 'demo-menu-dessert',
    name: 'Beeren-Joghurt im Glas',
    minutes: 10,
    servings: 2,
    categories: {'dessert', 'vegetarian'},
    verifiedAllergens: {'Milch'},
    verifiedDiets: {'Vegetarisch'},
    ingredients: [
      IngredientAmount('yogurt', 'Naturjoghurt', 300, 'g'),
      IngredientAmount('berries', 'Frische Beeren', 200, 'g'),
      IngredientAmount('sugar', 'Zucker', 10, 'g'),
    ],
    steps: [
      'Frische Beeren waschen und verlesen.',
      'Joghurt mit Zucker verrühren.',
      'Joghurt und Beeren abwechselnd in Gläser schichten und bis zum Servieren kalt stellen.',
    ],
  ),
];
