"""Original editorial recipe pack; repeatable JSON/SQL generation, never writes live data."""
import json
import re
import unicodedata
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PROFILES = {}
RECIPES = []


def ingredient(key, name, kcal, protein, carbs, fat, allergens='', diet='vegan', unit='g', extra=''):
    PROFILES[key] = dict(name=name, nutrition=[kcal, protein, carbs, fat],
        allergens=allergens.split(',') if allergens else [], diet=diet, unit=unit,
        additional_allergens=extra.split(',') if extra else [])


def slug(value):
    value = value.lower().replace('ä', 'ae').replace('ö', 'oe').replace('ü', 'ue').replace('ß', 'ss')
    return re.sub(r'[^a-z0-9]+', '-', value).strip('-')


def add(name, cuisine, minutes, active, side, dish, main, amounts, steps, photo,
        categories='', method='kochen und braten', flavors='herzhaft,würzig', cost='medium', kind='dinner', servings=2):
    items = []
    for pair in amounts.split(';'):
        key, amount = pair.strip().split(':')
        profile = PROFILES[key]
        items.append(dict(ingredient_id=key, name=profile['name'], quantity=float(amount),
            unit=profile['unit'], step_key=key))
    keys = {item['step_key'] for item in items}
    referenced = set(re.findall(r'@([a-z][a-z0-9-]*)', ' '.join(steps)))
    if referenced != keys:
        raise ValueError(f'{name}: missing references {keys-referenced}; unknown {referenced-keys}')
    steps = [re.sub(r'@([a-z][a-z0-9-]*)', r'{{ingredient:\1}}', step) for step in steps]
    allergens = sorted({a for i in items for a in PROFILES[i['ingredient_id']]['allergens']})
    extras = sorted({a for i in items for a in PROFILES[i['ingredient_id']]['additional_allergens']})
    diets = []
    diet_profiles = [PROFILES[i['ingredient_id']]['diet'] for i in items]
    if all(d in ('vegan', 'vegetarian') for d in diet_profiles):
        diets = ['Vegetarisch'] + (['Vegan'] if all(d == 'vegan' for d in diet_profiles) else [])
    cats = set(filter(None, categories.split(','))) | ({'main'} if kind == 'dinner' else {kind})
    if diets:
        cats.add('vegetarian')
    if 'Vegan' in diets:
        cats.add('vegan')
    if side in ('rice', 'pasta', 'potato', 'bread'):
        cats.add(side)
    if any(PROFILES[i['ingredient_id']]['diet'] == 'meat' for i in items):
        cats.add('meat')
    if any(PROFILES[i['ingredient_id']]['diet'] == 'fish' for i in items):
        cats.add('fish')
    nutrition = [0.0] * 4
    for item in items:
        for n, value in enumerate(PROFILES[item['ingredient_id']]['nutrition']):
            nutrition[n] += value * item['quantity'] / 100 / servings
    # Quantities are edible raw weights, except explicitly cooked/drained products.
    record = dict(id='zutio-20261207-' + slug(name), name=name, cuisine=cuisine, kind=kind,
        prep_minutes=minutes, active_minutes=active, servings=servings, steps=steps,
        ingredients=items, primary_side=side, dish_type=dish, main_ingredient=PROFILES[main]['name'].lower(),
        preparation_method=method, flavors=flavors.split(','), cost_class=cost,
        categories=sorted(cats), verified_allergens=allergens, verified_diets=diets,
        meal_types=['lunch', 'dinner'] if kind == 'dinner' else ['dessert'] if kind == 'dessert' else ['snack'],
        adaptation_rules=[], nutrition_is_estimated=True,
        calories_kcal_per_serving=round(nutrition[0]/5)*5,
        protein_g_per_serving=round(nutrition[1], 1), carbs_g_per_serving=round(nutrition[2], 1),
        fat_g_per_serving=round(nutrition[3], 1), photo_query=photo,
        description=f'{cuisine}: {name}. ' + ('Süßer Nachtisch.' if kind == 'dessert' else 'Als kleine Vorspeise portioniert.' if kind == 'starter' else 'Herzhaftes Hauptgericht für den Abend.'),
        source_metadata=dict(editorial_pack='zutio-expansion-20261207', cuisine=cuisine,
            recipe_type=kind, original_text=True, additional_allergens=extras,
            quantities='Essbare Rohgewichte; gekochte oder abgetropfte Ware ist im Zutatennamen gekennzeichnet.',
            nutrition='Gerundete redaktionelle Schätzung aus den Zutaten, keine Produktanalyse.',
            time_basis='Gesamtzeit einschließlich angegebener Gar-, Ruhe-, Marinier- und Kühlzeit; Arbeitszeit separat.',
            product_review='Ernährungsangaben gelten für die ausdrücklich beschriebenen Produkte; Verpackungsangaben und Spuren gesondert beachten.'))
    if extras:
        record['description'] += ' Weitere enthaltene Allergene: ' + ', '.join(extras) + '.'
    RECIPES.append(record)


# Rounded generic composition values per 100 g (liquids per 100 ml); no live price or nutrition claims.
ingredient('rice', 'Reis, trocken', 360, 7, 79, .7)
ingredient('basmati', 'Basmatireis, trocken', 355, 8, 77, 1)
ingredient('risotto', 'Risottoreis, trocken', 350, 7, 78, .7)
ingredient('sticky-rice', 'Klebreis, trocken', 360, 7, 80, .5)
ingredient('rice-noodle', 'Reisnudeln, trocken (nur Reis und Wasser)', 360, 6, 82, .5)
ingredient('wheat-noodle', 'Weizennudeln ohne Ei, trocken', 350, 12, 70, 2, 'Gluten')
ingredient('soba', 'Soba-Nudeln mit Weizen, trocken', 350, 13, 69, 2, 'Gluten')
ingredient('ramen', 'Ramen-Nudeln ohne Ei, trocken', 350, 12, 70, 2, 'Gluten')
ingredient('spaghetti', 'Spaghetti ohne Ei, trocken', 350, 12, 70, 2, 'Gluten')
ingredient('pasta-small', 'Kleine Hartweizennudeln ohne Ei, trocken', 350, 12, 70, 2, 'Gluten')
ingredient('bulgur', 'Bulgur, trocken', 342, 12, 63, 1.3, 'Gluten')
ingredient('couscous', 'Couscous, trocken', 350, 12, 70, 2, 'Gluten')
ingredient('polenta', 'Polentagrieß, trocken', 350, 8, 75, 1)
ingredient('flour', 'Weizenmehl Type 405', 343, 10, 72, 1, 'Gluten')
ingredient('buckwheat', 'Buchweizenmehl', 340, 12, 65, 3)
ingredient('bread', 'Veganes Weizenbrot (Weizenmehl, Wasser, Hefe, Salz)', 250, 8, 48, 3, 'Gluten')
ingredient('pita', 'Veganes Fladenbrot (Weizenmehl, Wasser, Hefe, Salz)', 260, 8, 50, 3, 'Gluten')
ingredient('naan', 'Naan-Brot mit Joghurt, ohne Ei', 290, 9, 48, 7, 'Gluten,Milch', 'vegetarian')
ingredient('tortilla', 'Mais-Tortillas (nur Mais, Wasser und Salz)', 220, 6, 45, 3)
ingredient('filo', 'Veganer Filoteig (Weizenmehl, Wasser, Öl, Salz)', 300, 8, 58, 4, 'Gluten')
ingredient('crumbs', 'Veganes Weizenpaniermehl', 350, 12, 70, 3, 'Gluten')
ingredient('potato', 'Kartoffeln, geschält', 77, 2, 17, .1)
ingredient('sweet-potato', 'Süßkartoffeln, geschält', 86, 1.6, 20, .1)
ingredient('onion', 'Zwiebeln, geschält', 40, 1.1, 9.3, .1)
ingredient('red-onion', 'Rote Zwiebeln, geschält', 40, 1.1, 9.3, .1)
ingredient('spring-onion', 'Frühlingszwiebeln', 32, 1.8, 7, .2)
ingredient('garlic', 'Knoblauch, geschält', 149, 6.4, 33, .5)
ingredient('ginger', 'Ingwer, geschält', 80, 1.8, 18, .8)
ingredient('carrot', 'Karotten, geschält', 41, .9, 9.6, .2)
ingredient('celery', 'Knollensellerie, geschält', 42, 1.5, 9, .3, extra='Sellerie')
ingredient('celery-stalk', 'Staudensellerie', 16, .7, 3, .2, extra='Sellerie')
ingredient('leek', 'Lauch, geputzt', 31, 1.5, 6, .3)
ingredient('broccoli', 'Brokkoli', 34, 2.8, 6.6, .4)
ingredient('cauliflower', 'Blumenkohl', 25, 2, 5, .3)
ingredient('zucchini', 'Zucchini', 17, 1.2, 3.1, .3)
ingredient('aubergine', 'Auberginen', 25, 1, 6, .2)
ingredient('pepper', 'Paprika, entkernt', 31, 1, 6, .3)
ingredient('tomato', 'Tomaten', 18, .9, 3.9, .2)
ingredient('tinned-tomato', 'Gehackte Tomaten aus der Dose', 24, 1.2, 4, .2)
ingredient('passata', 'Passierte Tomaten', 29, 1.4, 4.5, .2)
ingredient('tomato-paste', 'Tomatenmark', 82, 4, 15, .5)
ingredient('cucumber', 'Gurke', 15, .7, 3.6, .1)
ingredient('lettuce', 'Blattsalat', 15, 1.4, 2, .2)
ingredient('spinach', 'Blattspinat', 23, 2.9, 3.6, .4)
ingredient('pak-choi', 'Pak Choi', 13, 1.5, 2.2, .2)
ingredient('cabbage', 'Weißkohl', 25, 1.3, 5.8, .1)
ingredient('savoy', 'Wirsing', 27, 2, 6, .1)
ingredient('red-cabbage', 'Rotkohl', 31, 1.4, 7, .2)
ingredient('kale', 'Grünkohl', 49, 4.3, 8.8, .9)
ingredient('kohlrabi', 'Kohlrabi, geschält', 27, 1.7, 6.2, .1)
ingredient('mushroom', 'Champignons', 22, 3.1, 3.3, .3)
ingredient('shiitake', 'Shiitake', 34, 2.2, 6.8, .5)
ingredient('pea', 'Erbsen, tiefgekühlt', 81, 5.4, 14, .4)
ingredient('green-bean', 'Grüne Bohnen, geputzt', 31, 1.8, 7, .2)
ingredient('beansprout', 'Mungobohnensprossen', 30, 3, 6, .2)
ingredient('beetroot', 'Rote Bete, gekocht', 44, 1.7, 10, .2)
ingredient('sauerkraut', 'Sauerkraut, abgetropft (Kohl und Salz)', 19, .9, 4, .1)
ingredient('pickle', 'Gewürzgurken, abgetropft (ohne Senfkörner)', 12, .5, 2, .1)
ingredient('kimchi', 'Veganes Kimchi ohne Fisch, mit glutenfreier Sojasauce', 25, 1.5, 4, .5, 'Soja')
ingredient('chickpea', 'Kichererbsen, gekocht und abgetropft', 164, 8.9, 27.4, 2.6)
ingredient('chickpea-dry', 'Kichererbsen, trocken', 364, 20, 61, 6)
ingredient('white-bean', 'Weiße Bohnen, gekocht und abgetropft', 110, 7, 17, .5)
ingredient('kidney', 'Kidneybohnen, gekocht und abgetropft', 110, 8, 16, .5)
ingredient('black-bean', 'Schwarze Bohnen, gekocht und abgetropft', 115, 8, 18, .6)
ingredient('lentil-red', 'Rote Linsen, trocken', 350, 25, 52, 1.5)
ingredient('lentil-brown', 'Braune Linsen, trocken', 340, 24, 52, 1.5)
ingredient('corn', 'Mais, gekocht und abgetropft', 86, 3.3, 14.6, 1.4)
ingredient('hominy', 'Hominy-Mais, gekocht und abgetropft', 72, 1.5, 15, 1)
ingredient('tofu', 'Naturtofu', 125, 13, 1.5, 7, 'Soja')
ingredient('chicken', 'Hähnchenbrust, roh', 120, 22.5, 0, 2.6, diet='meat')
ingredient('chicken-thigh', 'Hähnchenschenkel ohne Knochen und Haut, roh', 150, 19, 0, 8, diet='meat')
ingredient('beef', 'Rindfleisch zum Kurzbraten, roh', 140, 21, 0, 6, diet='meat')
ingredient('beef-stew', 'Rindergulasch, roh', 150, 21, 0, 7, diet='meat')
ingredient('beef-roast', 'Rinderschmorbraten am Stück, roh', 150, 21, 0, 7, diet='meat')
ingredient('beef-roulade', 'Rinderrouladen, roh', 130, 22, 0, 4, diet='meat')
ingredient('mince', 'Rinderhackfleisch, roh', 220, 20, 0, 15, diet='meat')
ingredient('mixed-mince', 'Hackfleisch aus Rind und Schwein, roh', 250, 18, 0, 20, diet='meat')
ingredient('pork', 'Schweinegeschnetzeltes, roh', 150, 21, 0, 7, diet='meat')
ingredient('pork-fillet', 'Schweinefilet, roh', 110, 22, 0, 2, diet='meat')
ingredient('pork-stew', 'Schweinegulasch, roh', 170, 20, 0, 10, diet='meat')
ingredient('veal', 'Kalbsschnitzel, roh', 110, 21, 0, 2.5, diet='meat')
ingredient('bacon', 'Speck, natur (ohne weitere Allergenzutaten)', 350, 20, 0, 30, diet='meat')
ingredient('prosciutto', 'Luftgetrockneter Schinken (Schweinefleisch und Salz)', 250, 27, 0, 16, diet='meat')
ingredient('chorizo', 'Chorizo ohne Milch, Soja und glutenhaltige Zusätze', 440, 24, 2, 37, diet='meat')
ingredient('corned-beef', 'Corned Beef (Rindfleisch, Wasser, Salz und Gewürze)', 200, 26, 0, 10, diet='meat')
ingredient('salmon', 'Lachsfilet, roh', 208, 20, 0, 13, diet='fish', extra='Fisch')
ingredient('cod', 'Kabeljaufilet, roh', 82, 18, 0, .7, diet='fish', extra='Fisch')
ingredient('shrimp', 'Garnelen, roh, geschält und entdarmt', 85, 20, 0, .5, diet='fish', extra='Krebstiere')
ingredient('anchovy', 'Sardellenfilets in Öl, abgetropft', 210, 29, 0, 10, diet='fish', extra='Fisch')
ingredient('egg', 'Vollei ohne Schale', 143, 12.6, .7, 9.5, 'Eier', 'vegetarian')
ingredient('yolk', 'Eigelb', 322, 16, 3.6, 27, 'Eier', 'vegetarian')
ingredient('milk', 'Vollmilch', 64, 3.3, 4.8, 3.6, 'Milch', 'vegetarian', 'ml')
ingredient('cream', 'Sahne, 30 % Fett', 292, 2.4, 3, 30, 'Milch', 'vegetarian', 'ml')
ingredient('butter', 'Butter', 717, .9, .1, 81, 'Milch', 'vegetarian')
ingredient('yogurt', 'Naturjoghurt', 61, 3.5, 4.7, 3.3, 'Milch', 'vegetarian')
ingredient('quark', 'Magerquark', 67, 12, 4, .2, 'Milch', 'vegetarian')
ingredient('sour-cream', 'Schmand', 240, 2.5, 3, 24, 'Milch', 'vegetarian')
ingredient('creme-fraiche', 'Crème fraîche', 300, 2.4, 3, 30, 'Milch', 'vegetarian')
ingredient('paneer', 'Paneer mit pflanzlichem Gerinnungsmittel', 280, 18, 3, 22, 'Milch', 'vegetarian')
ingredient('feta', 'Feta mit mikrobiellem Lab', 265, 14, 4, 21, 'Milch', 'vegetarian')
ingredient('mozzarella', 'Mozzarella mit mikrobiellem Lab', 250, 18, 2, 19, 'Milch', 'vegetarian')
ingredient('hard-cheese', 'Vegetarischer Hartkäse mit mikrobiellem Lab', 390, 32, 0, 29, 'Milch', 'vegetarian')
ingredient('emmental', 'Emmentaler mit mikrobiellem Lab', 380, 28, 0, 30, 'Milch', 'vegetarian')
ingredient('goat-cheese', 'Ziegenweichkäse mit mikrobiellem Lab', 290, 18, 2, 24, 'Milch', 'vegetarian')
ingredient('oil', 'Olivenöl', 804, 0, 0, 91, unit='ml')
ingredient('rapeseed', 'Rapsöl', 804, 0, 0, 91, unit='ml')
ingredient('sesame-oil', 'Sesamöl', 804, 0, 0, 91, unit='ml', extra='Sesam')
ingredient('coconut-milk', 'Kokosmilch ohne Zusätze', 180, 2, 3, 18, unit='ml')
ingredient('broth', 'Vegane, glutenfreie Gemüsebrühe ohne Sellerie und Soja, zubereitet', 5, .3, .7, .1, unit='ml')
ingredient('soy', 'Sojasauce (Soja und Weizen)', 53, 8, 5, 0, 'Gluten,Soja', unit='ml')
ingredient('tamari', 'Glutenfreie Tamari-Sojasauce', 53, 8, 5, 0, 'Soja', unit='ml')
ingredient('miso', 'Reis-Misopaste ohne Gerste', 200, 12, 25, 6, 'Soja')
ingredient('fish-sauce', 'Fischsauce (Fisch, Wasser und Salz)', 35, 7, 2, 0, unit='ml', diet='fish', extra='Fisch')
ingredient('gochujang', 'Gochujang mit Soja und Weizen', 200, 5, 40, 2, 'Gluten,Soja')
ingredient('doubanjiang', 'Doubanjiang aus Ackerbohnen, Chili und Weizen, ohne Soja', 100, 6, 15, 2, 'Gluten')
ingredient('green-curry', 'Vegane grüne Currypaste ohne Fisch, Garnelen und Soja', 100, 2, 12, 5)
ingredient('red-curry', 'Vegane rote Currypaste ohne Fisch, Garnelen und Soja', 100, 2, 12, 5)
ingredient('mustard', 'Senf ohne weitere Allergenzutaten', 70, 4, 6, 4, extra='Senf')
ingredient('tahini', 'Tahin (100 % Sesam)', 595, 17, 12, 54, extra='Sesam')
ingredient('peanut', 'Erdnüsse, ungesalzen', 570, 26, 8, 49, 'Erdnüsse')
ingredient('peanut-butter', 'Erdnussmus (100 % Erdnüsse)', 600, 26, 8, 50, 'Erdnüsse')
ingredient('walnut', 'Walnusskerne', 650, 15, 7, 65, 'Schalenfrüchte')
ingredient('almond', 'Mandelkerne', 580, 21, 7, 50, 'Schalenfrüchte')
ingredient('sesame', 'Sesamsamen', 570, 18, 12, 50, extra='Sesam')
ingredient('olive', 'Oliven ohne Stein, abgetropft', 145, 1, 1, 15)
ingredient('caper', 'Kapern, abgetropft', 23, 2, 2, .9)
ingredient('vinegar', 'Weißweinessig (unter 10 mg/kg Sulfit)', 20, 0, .5, 0, unit='ml')
ingredient('rice-vinegar', 'Reisessig ohne weitere Allergenzutaten', 20, 0, .5, 0, unit='ml')
ingredient('red-wine', 'Rotwein', 85, 0, 2.5, 0, unit='ml', extra='Sulfite')
ingredient('lemon', 'Zitronensaft', 22, .4, 7, .2, unit='ml')
ingredient('lime', 'Limettensaft', 25, .4, 8, .1, unit='ml')
ingredient('orange', 'Orangenfilets', 47, .9, 12, .1)
ingredient('apple', 'Apfel ohne Kerngehäuse', 52, .3, 14, .2)
ingredient('pineapple', 'Ananas, geschält', 50, .5, 13, .1)
ingredient('mango', 'Mango, geschält', 60, .8, 15, .4)
ingredient('melon', 'Honigmelone, geschält und entkernt', 36, .5, 9, .1)
ingredient('pear', 'Birnen ohne Kerngehäuse', 57, .4, 15, .1)
ingredient('raspberry', 'Himbeeren', 52, 1.2, 12, .7)
ingredient('berries', 'Beerenmischung, tiefgekühlt', 45, 1, 8, .5)
ingredient('cherry', 'Sauerkirschen im eigenen Saft, abgetropft', 60, .8, 14, .2)
ingredient('apricot', 'Getrocknete Aprikosen ohne Schwefelung', 240, 3.4, 55, .5)
ingredient('lemon-zest', 'Bio-Zitronenabrieb', 47, 1.5, 16, .3)
ingredient('sugar', 'Zucker', 400, 0, 100, 0)
ingredient('honey', 'Honig', 304, .3, 82, 0, diet='vegetarian')
ingredient('chocolate', 'Zartbitterschokolade ohne Milch, Soja und Nüsse', 550, 6, 46, 38)
ingredient('starch', 'Maisstärke', 350, .3, 86, .1)
ingredient('agar', 'Agar-Agar, rein', 300, 0, 75, 0)
ingredient('chia', 'Chiasamen', 480, 17, 5, 31)
ingredient('oat-drink', 'Haferdrink ohne Soja und Nüsse', 45, 1, 7, 1.5, 'Gluten', unit='ml')
ingredient('coconut-grated', 'Kokosraspeln', 660, 7, 7, 65)
ingredient('salt', 'Salz', 0, 0, 0, 0)
ingredient('black-pepper', 'Schwarzer Pfeffer', 250, 10, 40, 3)
ingredient('paprika', 'Paprikapulver, edelsüß', 280, 14, 20, 13)
ingredient('smoked-paprika', 'Geräuchertes Paprikapulver', 280, 14, 20, 13)
ingredient('cumin', 'Kreuzkümmel, gemahlen', 375, 18, 34, 22)
ingredient('coriander-ground', 'Koriander, gemahlen', 300, 12, 30, 18)
ingredient('turmeric', 'Kurkuma, gemahlen', 310, 10, 44, 3)
ingredient('garam', 'Garam Masala ohne weitere Allergenzutaten', 300, 10, 35, 10)
ingredient('curry-powder', 'Currypulver ohne Senf und Sellerie', 300, 10, 35, 10)
ingredient('cinnamon', 'Zimt, gemahlen', 250, 4, 28, 1)
ingredient('vanilla', 'Vanilleextrakt ohne Zucker', 288, 0, 13, 0, unit='ml')
ingredient('nutmeg', 'Muskatnuss, gemahlen', 525, 6, 28, 36)
ingredient('chili', 'Chili, frisch', 40, 2, 9, .2)
ingredient('chili-flake', 'Chiliflocken', 280, 12, 30, 14)
ingredient('sichuan-pepper', 'Szechuanpfeffer', 250, 10, 40, 3)
ingredient('saffron', 'Safranfäden', 310, 11, 65, 6)
ingredient('star-anise', 'Sternanis', 337, 18, 35, 16)
ingredient('lemongrass', 'Zitronengras, geputzt', 99, 2, 25, .5)
ingredient('lime-leaf', 'Makrut-Limettenblätter', 100, 3, 20, 1)
ingredient('galangal', 'Galgant, geschält', 71, 1, 15, 1)
ingredient('basil', 'Basilikum', 23, 3, 3, .6)
ingredient('thai-basil', 'Thai-Basilikum', 23, 3, 3, .6)
ingredient('coriander', 'Koriandergrün', 23, 2, 4, .5)
ingredient('parsley', 'Petersilie', 36, 3, 6, .8)
ingredient('dill', 'Dill', 43, 3.5, 7, 1)
ingredient('mint', 'Minze', 44, 3, 8, .7)
ingredient('rosemary', 'Rosmarin', 130, 3, 21, 6)
ingredient('sage', 'Salbei', 315, 11, 20, 13)
ingredient('thyme', 'Thymian, getrocknet', 276, 9, 27, 7)
ingredient('oregano', 'Oregano, getrocknet', 265, 9, 27, 4)
ingredient('bay', 'Lorbeerblatt', 310, 8, 49, 8)
ingredient('wakame', 'Wakame, getrocknet', 180, 15, 20, 4)
ingredient('yeast', 'Trockenhefe', 325, 40, 14, 7)


# 30 Asian main dishes. Recipes are original practical home-kitchen versions.
add('Gong-Bao-Hähnchen mit Reis', 'China', 35, 25, 'rice', 'wokgericht', 'chicken',
    'chicken:300;rice:150;pepper:200;spring-onion:50;garlic:10;ginger:10;soy:25;rice-vinegar:15;sugar:8;peanut:25;rapeseed:15;chili:3;starch:8', [
    '@rice mit der doppelten Volumenmenge Wasser nach Packungsangabe garen. @chicken in 2 cm große Würfel schneiden. @pepper würfeln, @spring-onion in Ringe schneiden, @garlic und @ginger hacken.',
    '@soy, @rice-vinegar, @sugar und @starch mit etwas kaltem Wasser glatt rühren. @rapeseed im Wok erhitzen, Hähnchen 5 Minuten unter Wenden anbraten.',
    'Paprika, Knoblauch, Ingwer und klein geschnittene @chili zugeben und 4 Minuten braten. Sauce zugießen und 3 Minuten köcheln. Hähnchen im Kern mindestens 70 °C für 2 Minuten erreichen lassen.',
    '@peanut und Frühlingszwiebeln unterheben und sofort mit dem Reis servieren.'], 'Kung Pao chicken')
add('Mapo-Tofu mit Pilzen und Reis', 'China', 30, 20, 'rice', 'tofuragout', 'tofu',
    'tofu:350;mushroom:150;rice:150;doubanjiang:20;garlic:10;ginger:10;spring-onion:40;soy:15;broth:180;starch:8;rapeseed:15;sichuan-pepper:1', [
    '@rice mit der doppelten Volumenmenge Wasser garen. @tofu würfeln, @mushroom fein hacken, @garlic und @ginger schälen und hacken.',
    '@rapeseed erhitzen und Pilze 5 Minuten kräftig braten. @doubanjiang, Knoblauch und Ingwer zugeben und 1 Minute rösten.',
    '@broth und @soy zugießen. Tofu vorsichtig einlegen und 8 Minuten sanft köcheln lassen. @starch mit wenig kaltem Wasser anrühren und die Sauce damit binden.',
    'Mit zerstoßenem @sichuan-pepper und geschnittener @spring-onion bestreuen und mit Reis servieren.'], 'Mapo tofu')
add('Schweinefleisch süßsauer mit Ananas', 'China', 35, 25, 'rice', 'wokgericht', 'pork',
    'pork:300;rice:150;pineapple:180;pepper:200;onion:100;soy:20;rice-vinegar:25;tomato-paste:30;sugar:15;starch:12;rapeseed:20', [
    '@rice nach Packungsangabe garen. @pork in dünne Streifen schneiden und mit der Hälfte von @starch bestäuben. @pepper, @onion und @pineapple in mundgerechte Stücke schneiden.',
    '@soy, @rice-vinegar, @tomato-paste und @sugar mit wenig Wasser verrühren. @rapeseed erhitzen und das Fleisch 4 Minuten portionsweise braten.',
    'Zwiebel und Paprika zugeben und 5 Minuten braten. Ananas und Sauce zufügen und 4 Minuten köcheln. Restliche Stärke mit kaltem Wasser verrühren und unterrühren.',
    'Fleisch vollständig durchgaren, die Sauce 1 Minute aufkochen lassen und mit Reis servieren.'], 'Sweet and sour pork')
add('Szechuan-Auberginen mit Reis', 'China', 35, 25, 'rice', 'gemüsepfanne', 'aubergine',
    'aubergine:500;rice:150;garlic:12;ginger:12;spring-onion:40;soy:25;rice-vinegar:20;doubanjiang:15;sugar:8;starch:6;rapeseed:25', [
    '@rice garen. @aubergine in fingerdicke Stifte schneiden. @garlic und @ginger hacken, @spring-onion in Ringe schneiden.',
    '@rapeseed in einer großen beschichteten Pfanne erhitzen. Auberginen 10 Minuten braten und regelmäßig wenden; bei Bedarf schluckweise Wasser zugeben.',
    '@doubanjiang, Knoblauch und Ingwer 1 Minute mitbraten. @soy, @rice-vinegar und @sugar mit wenig Wasser verrühren und zugeben. 5 Minuten zugedeckt weich garen.',
    '@starch mit kaltem Wasser anrühren, unterrühren und kurz aufkochen. Frühlingszwiebeln darübergeben und mit Reis anrichten.'], 'Fish fragrant eggplant')
add('Chow Mein mit knackigem Gemüse', 'China', 30, 25, 'pasta', 'nudelpfanne', 'cabbage',
    'wheat-noodle:180;cabbage:200;carrot:150;pepper:150;beansprout:100;garlic:10;soy:30;sesame-oil:10;rapeseed:15;spring-onion:40', [
    '@wheat-noodle nach Packungsangabe garen und abtropfen lassen. @cabbage und @pepper in feine Streifen schneiden, @carrot stifteln, @garlic hacken.',
    '@rapeseed im Wok erhitzen. Karotten und Kohl 4 Minuten braten, Paprika und Knoblauch weitere 3 Minuten mitbraten.',
    '@beansprout zugeben und 3 Minuten vollständig durcherhitzen. Nudeln und @soy unterheben und 2 Minuten unter Wenden braten.',
    'Mit @sesame-oil abschließen und geschnittene @spring-onion darüberstreuen.'], 'Vegetable chow mein')
add('Zwiebel-Rindfleisch mit Reis', 'China', 30, 22, 'rice', 'wokgericht', 'beef',
    'beef:300;rice:150;onion:250;pepper:150;ginger:10;soy:30;rice-vinegar:10;starch:8;rapeseed:20;black-pepper:1', [
    '@rice garen. @beef quer zur Faser dünn schneiden. @onion und @pepper in Streifen schneiden, @ginger hacken.',
    'Fleisch mit @starch und der Hälfte von @soy mischen. @rapeseed stark erhitzen und das Fleisch portionsweise 3 Minuten anbraten, dann herausnehmen.',
    'Zwiebeln, Paprika und Ingwer 6 Minuten braten. Fleisch, übrige Sojasauce, @rice-vinegar und etwas Wasser zugeben und 3 Minuten garen.',
    'Mit @black-pepper würzen und mit Reis heiß servieren.'], 'Chinese beef onion stir fry')
add('Grünes Thai-Curry mit Tofu', 'Thailand', 35, 22, 'rice', 'curry', 'tofu',
    'tofu:300;rice:150;green-curry:25;coconut-milk:300;broccoli:200;zucchini:200;rapeseed:10;lime:20;thai-basil:10;tamari:15', [
    '@rice garen. @tofu in Würfel, @broccoli in kleine Röschen und @zucchini in Halbmonde schneiden.',
    '@rapeseed im Topf erhitzen und @green-curry 1 Minute anschwitzen. @coconut-milk zugeben und aufkochen.',
    'Tofu und Gemüse hinzufügen und 10 Minuten sanft köcheln lassen, bis der Brokkoli bissfest ist.',
    'Mit @tamari und @lime abschmecken, @thai-basil unterheben und mit Reis servieren. Die vorgeschriebene Currypaste ist vegan und enthält keine Fisch- oder Garnelenzutaten.'], 'Thai green curry tofu')
add('Rotes Thai-Curry mit Garnelen', 'Thailand', 30, 20, 'rice', 'curry', 'shrimp',
    'shrimp:300;rice:150;red-curry:25;coconut-milk:300;pepper:200;green-bean:150;rapeseed:10;fish-sauce:15;lime:20;coriander:10', [
    '@rice garen. @pepper in Streifen und @green-bean in kurze Stücke schneiden. Aufgetaute @shrimp trocken tupfen.',
    '@rapeseed erhitzen und @red-curry 1 Minute anschwitzen. @coconut-milk zugießen, Bohnen hinzufügen und 10 Minuten köcheln lassen.',
    'Paprika 4 Minuten mitgaren. Garnelen zugeben und weitere 4 bis 5 Minuten vollständig garen; sie müssen innen und außen durchgehend undurchsichtig sein.',
    'Mit @fish-sauce und @lime abschmecken, mit @coriander bestreuen und Reis dazu servieren.'], 'Thai red curry shrimp')
add('Pad Kra Pao mit Hähnchen und Reis', 'Thailand', 30, 22, 'rice', 'wokgericht', 'chicken',
    'chicken:300;rice:150;green-bean:150;garlic:12;chili:5;thai-basil:20;soy:20;fish-sauce:10;sugar:5;rapeseed:15', [
    '@rice garen. @chicken mit sauberem Messer sehr fein hacken. @green-bean klein schneiden; @garlic und @chili hacken.',
    '@rapeseed erhitzen, Knoblauch und Chili kurz anbraten. Hähnchen zugeben und 5 Minuten krümelig braten.',
    'Bohnen, @soy, @fish-sauce, @sugar und wenig Wasser hinzufügen und 10 Minuten garen. Hähnchen an allen Stellen mindestens 70 °C für 2 Minuten erreichen lassen.',
    '@thai-basil kurz unterheben und sofort mit Reis servieren.'], 'Pad kra pao chicken')
add('Tom Kha Gai mit Reis', 'Thailand', 35, 20, 'rice', 'suppe', 'chicken',
    'chicken:300;rice:120;coconut-milk:300;broth:350;mushroom:150;galangal:20;lemongrass:25;lime-leaf:1;fish-sauce:15;lime:25;chili:3;coriander:10', [
    '@rice garen. @chicken in dünne Streifen und @mushroom in Scheiben schneiden. @galangal in Scheiben schneiden; @lemongrass mit dem Messerrücken andrücken.',
    '@broth, @coconut-milk, Galgant, Zitronengras, @lime-leaf und halbierte @chili aufkochen und 8 Minuten sanft ziehen lassen.',
    'Hähnchen und Pilze zugeben und 8 bis 10 Minuten sanft garen. Hähnchen im Kern mindestens 70 °C für 2 Minuten erreichen lassen.',
    'Zitronengras, Galgant und Limettenblatt entfernen. Mit @fish-sauce und @lime würzen, @coriander aufstreuen und Reis separat dazu reichen.'], 'Tom kha kai', categories='soup')
add('Massaman-Süßkartoffel-Curry', 'Thailand', 40, 20, 'rice', 'curry', 'sweet-potato',
    'sweet-potato:400;chickpea:200;rice:120;onion:100;coconut-milk:300;red-curry:20;cumin:2;cinnamon:1;peanut:30;rapeseed:10;lime:20;tamari:15', [
    '@rice garen. @sweet-potato in 2 cm große Würfel und @onion in Spalten schneiden. @chickpea abspülen und abtropfen lassen.',
    '@rapeseed erhitzen und Zwiebeln 3 Minuten dünsten. @red-curry, @cumin und @cinnamon kurz mitrösten.',
    '@coconut-milk, Süßkartoffeln und bei Bedarf etwas Wasser zugeben. 18 Minuten sanft köcheln, dann Kichererbsen weitere 5 Minuten mitgaren.',
    'Mit @tamari und @lime würzen und mit @peanut bestreut zum Reis servieren.'], 'Massaman curry')
add('Miso-Ramen mit Tofu und Pak Choi', 'Japan', 35, 25, 'pasta', 'nudelsuppe', 'tofu',
    'ramen:180;tofu:250;pak-choi:200;shiitake:120;broth:800;miso:35;soy:15;ginger:10;garlic:8;sesame-oil:10;spring-onion:40', [
    '@tofu würfeln, @pak-choi längs halbieren und @shiitake in Scheiben schneiden. @ginger und @garlic hacken.',
    '@sesame-oil erwärmen, Pilze, Ingwer und Knoblauch 4 Minuten braten. @broth und @soy zugeben und 8 Minuten köcheln.',
    '@ramen separat nach Packungsangabe garen. Tofu und Pak Choi 4 Minuten in der Brühe erhitzen.',
    'Topf vom Herd nehmen, @miso in wenig heißer Brühe auflösen und einrühren. Nudeln in Schalen geben, Brühe und Gemüse darüberfüllen und mit @spring-onion bestreuen.'], 'Miso ramen tofu', categories='soup')
add('Hähnchen-Katsu-Curry mit Reis', 'Japan', 50, 30, 'rice', 'curry', 'chicken',
    'chicken:300;rice:150;onion:150;carrot:150;potato:200;garlic:8;ginger:8;broth:400;curry-powder:8;flour:20;egg:50;crumbs:50;rapeseed:30;soy:15', [
    '@rice garen. @onion, @carrot und @potato klein würfeln; @garlic und @ginger hacken. @chicken in zwei flache Schnitzel schneiden.',
    'Ein Drittel von @rapeseed erhitzen und Zwiebeln 5 Minuten rösten. Knoblauch, Ingwer, Gemüse, @curry-powder und die Hälfte von @flour zufügen. @broth und @soy zugießen und 20 Minuten garen.',
    'Hähnchen zuerst in übrigem Mehl, dann verquirltem @egg und @crumbs wenden. Restliches Öl in einer Pfanne erhitzen und die Schnitzel je Seite 5 bis 6 Minuten braten.',
    'Hähnchen im Kern mindestens 70 °C für 2 Minuten erreichen lassen. Curry nach Wunsch teilweise zerdrücken. Schnitzel aufschneiden und mit Sauce und Reis anrichten.'], 'Chicken katsu curry')
add('Oyakodon – Hähnchen-Ei-Reisschale', 'Japan', 30, 20, 'rice', 'reisschale', 'chicken',
    'chicken:250;rice:150;onion:150;egg:150;broth:200;soy:25;sugar:8;spring-onion:30', [
    '@rice garen. @onion in dünne Halbringe und @chicken in kleine mundgerechte Stücke schneiden.',
    '@broth, @soy und @sugar in einer Pfanne aufkochen. Zwiebel und Hähnchen einlegen und zugedeckt 10 Minuten sanft köcheln. Hähnchen mindestens 70 °C im Kern für 2 Minuten erreichen lassen.',
    '@egg verquirlen und über das Hähnchen gießen. Zugedeckt 4 bis 5 Minuten stocken lassen, bis auch das Ei vollständig gegart ist.',
    'Den Reis auf Schalen verteilen, Hähnchen und Ei mit der Sauce daraufgeben und mit @spring-onion garnieren.'], 'Oyakodon')
add('Yakisoba mit Shiitake und Weißkohl', 'Japan', 30, 25, 'pasta', 'nudelpfanne', 'shiitake',
    'wheat-noodle:180;shiitake:150;cabbage:200;carrot:120;onion:100;soy:30;tomato-paste:20;rice-vinegar:15;sugar:8;rapeseed:15;sesame:8', [
    '@wheat-noodle garen und abtropfen lassen. @shiitake in Scheiben, @cabbage in Streifen, @carrot in Stifte und @onion in Spalten schneiden.',
    '@soy, @tomato-paste, @rice-vinegar und @sugar mit etwas Wasser verrühren. @rapeseed im Wok erhitzen und Pilze 4 Minuten braten.',
    'Karotten, Kohl und Zwiebel zugeben und 6 Minuten unter Wenden braten. Nudeln und Sauce unterheben und 3 Minuten vollständig erhitzen.',
    'Mit @sesame bestreuen und heiß servieren.'], 'Vegetable yakisoba')
add('Teriyaki-Lachs mit Soba und Brokkoli', 'Japan', 35, 25, 'pasta', 'fischgericht', 'salmon',
    'salmon:300;soba:160;broccoli:250;soy:30;rice-vinegar:15;sugar:15;ginger:10;rapeseed:15;sesame:8', [
    '@soy, @rice-vinegar, @sugar und geriebenen @ginger mit wenig Wasser verrühren. @broccoli in Röschen teilen.',
    '@soba nach Packungsangabe garen; Brokkoli separat 7 Minuten dämpfen. @rapeseed in einer beschichteten Pfanne erhitzen.',
    '@salmon zuerst auf der Hautseite 5 Minuten, dann auf der anderen Seite 3 Minuten braten. Sauce zugeben und weitere 2 bis 3 Minuten sanft garen, bis der Fisch vollständig durchgegart ist.',
    'Lachs mit Nudeln, Brokkoli und der eingekochten Sauce anrichten und @sesame darüberstreuen.'], 'Teriyaki salmon')
add('Bibimbap mit Gemüse und Ei', 'Korea', 45, 35, 'rice', 'reisschale', 'egg',
    'rice:160;egg:100;carrot:150;zucchini:150;spinach:150;shiitake:100;beansprout:100;gochujang:25;soy:15;sesame-oil:15;rapeseed:10;rice-vinegar:10;sesame:8', [
    '@rice garen. @carrot und @zucchini stifteln, @shiitake schneiden. @beansprout 3 Minuten in kochendem Wasser vollständig erhitzen und abgießen.',
    'Die Gemüse nacheinander in wenig @sesame-oil braten: Karotte 4 Minuten, Zucchini und Pilze jeweils 3 Minuten, @spinach 2 Minuten. Mit @soy würzen und getrennt bereithalten.',
    '@gochujang mit @rice-vinegar und wenig Wasser zu einer Sauce rühren. @rapeseed erhitzen und @egg als Spiegeleier braten, bis Eiweiß und Eigelb vollständig gestockt sind.',
    'Reis in Schalen geben, Gemüse und Eier darauf anordnen. Sauce dazugeben, mit @sesame bestreuen und erst beim Essen mischen.'], 'Bibimbap')
add('Bulgogi mit Reis und Gurkensalat', 'Korea', 55, 25, 'rice', 'fleischgericht', 'beef',
    'beef:300;rice:150;onion:100;apple:80;garlic:10;ginger:10;soy:30;sugar:10;sesame-oil:10;cucumber:250;rice-vinegar:15;sesame:8;rapeseed:10', [
    '@beef quer zur Faser hauchdünn schneiden. @apple fein reiben, @garlic und @ginger hacken. Mit @soy, @sugar und @sesame-oil mischen und das Fleisch darin 25 Minuten im Kühlschrank marinieren.',
    '@rice garen. @cucumber dünn hobeln, mit @rice-vinegar und @sesame mischen. @onion in Spalten schneiden.',
    '@rapeseed in einer großen Pfanne erhitzen, Zwiebel 3 Minuten braten. Fleisch samt Marinade portionsweise 4 bis 5 Minuten vollständig garen; die Sauce aufkochen lassen.',
    'Bulgogi zusammen mit Reis und Gurkensalat direkt servieren.'], 'Bulgogi')
add('Kimchi-Bokkeumbap mit Tofu', 'Korea', 35, 25, 'rice', 'reispfanne', 'tofu',
    'rice:160;tofu:250;kimchi:200;carrot:120;spring-onion:50;gochujang:15;tamari:15;sesame-oil:10;rapeseed:15;sesame:8', [
    '@rice frisch garen und auf einem großen Teller kurz ausdampfen lassen; direkt weiterverwenden. @tofu und @carrot würfeln, @kimchi grob schneiden.',
    '@rapeseed erhitzen und Tofu 5 Minuten goldbraun braten. Karotte 5 Minuten und Kimchi weitere 3 Minuten mitbraten.',
    'Frisch gegarten Reis, @gochujang und @tamari unterheben. 4 Minuten unter Wenden vollständig erhitzen.',
    '@sesame-oil unterrühren und mit @spring-onion und @sesame servieren. Ausschließlich das angegebene vegane Kimchi ohne Fisch verwenden.'], 'Kimchi fried rice')
add('Pho Ga – vietnamesische Hühnernudelsuppe', 'Vietnam', 50, 25, 'other', 'nudelsuppe', 'chicken',
    'chicken:300;rice-noodle:160;broth:900;onion:150;ginger:25;star-anise:1;cinnamon:1;fish-sauce:20;lime:25;beansprout:100;coriander:15;spring-onion:30', [
    '@onion halbieren und mit geschnittenem @ginger in einem trockenen Topf 4 Minuten anrösten. @broth, @star-anise und @cinnamon zugeben und 15 Minuten köcheln.',
    '@chicken einlegen und 12 bis 15 Minuten sanft garen, bis im Kern mindestens 70 °C für 2 Minuten erreicht sind. Herausnehmen und in Streifen zupfen.',
    '@rice-noodle nach Packungsangabe garen. @beansprout in der Brühe 3 Minuten vollständig erhitzen. Sternanis und Zimt entfernen.',
    'Mit @fish-sauce und @lime abschmecken. Nudeln und Hähnchen in Schalen verteilen, heiße Brühe aufgießen und mit @coriander und @spring-onion garnieren.'], 'Pho ga', categories='soup')
add('Bun Cha mit Schweinehackbällchen', 'Vietnam', 40, 30, 'other', 'nudelschale', 'mixed-mince',
    'mixed-mince:300;rice-noodle:160;cucumber:200;carrot:100;lettuce:100;garlic:10;fish-sauce:25;lime:30;sugar:15;mint:10;coriander:10;rapeseed:10', [
    '@garlic hacken. @mixed-mince mit der Hälfte des Knoblauchs, etwas @fish-sauce und einem Drittel von @sugar verkneten. Kleine flache Bällchen formen.',
    '@rice-noodle garen, abgießen und abspülen. @cucumber und @carrot fein schneiden, @lettuce waschen. Übrige Fischsauce und Zucker mit @lime, restlichem Knoblauch und wenig Wasser zu einem Dressing mischen.',
    '@rapeseed erhitzen und die Bällchen von beiden Seiten je 5 Minuten braten. Sie müssen an allen Stellen mindestens 70 °C für 2 Minuten erreichen.',
    'Nudeln, Gemüse und Bällchen anrichten. @mint und @coriander darüberzupfen und das Dressing dazu reichen.'], 'Bun cha')
add('Vietnamesischer Reisnudelsalat mit Tofu', 'Vietnam', 30, 25, 'other', 'nudelsalat', 'tofu',
    'tofu:300;rice-noodle:160;cucumber:200;carrot:150;lettuce:100;lime:30;tamari:25;sugar:8;garlic:8;mint:10;coriander:10;peanut:25;rapeseed:15', [
    '@rice-noodle nach Packungsangabe garen, kalt abspülen und gründlich abtropfen lassen. @tofu würfeln, @cucumber und @carrot stifteln und @lettuce waschen.',
    '@lime mit @tamari, @sugar, gehacktem @garlic und wenig Wasser verrühren. @rapeseed erhitzen und Tofu 8 Minuten von mehreren Seiten bräunen.',
    'Nudeln und Gemüse mit dem Dressing mischen. Tofu daraufgeben, @mint und @coriander darüberzupfen.',
    '@peanut hacken und kurz vor dem Servieren darüberstreuen.'], 'Vietnamese rice noodle salad tofu', categories='salad')
add('Palak Paneer mit Basmatireis', 'Indien', 40, 25, 'rice', 'curry', 'paneer',
    'paneer:250;spinach:400;basmati:150;onion:100;garlic:10;ginger:10;tomato:150;cream:60;cumin:3;garam:3;turmeric:1;rapeseed:15;salt:3', [
    '@basmati garen. @spinach waschen, 2 Minuten blanchieren und mit wenig Wasser pürieren. @paneer würfeln; @onion, @garlic und @ginger hacken.',
    '@rapeseed erhitzen. Zwiebel 5 Minuten dünsten, Knoblauch und Ingwer kurz mitbraten. Gewürfelte @tomato, @cumin, @garam und @turmeric zugeben und 6 Minuten garen.',
    'Spinatpüree und @cream einrühren. Paneer einlegen und 5 Minuten schonend erhitzen, nicht kräftig rühren.',
    'Mit @salt würzen und mit Basmatireis servieren. Paneer mit pflanzlichem Gerinnungsmittel verwenden.'], 'Palak paneer')
add('Chana Masala mit Basmatireis', 'Indien', 40, 20, 'rice', 'curry', 'chickpea',
    'chickpea:400;basmati:140;onion:150;tinned-tomato:400;garlic:12;ginger:12;cumin:3;coriander-ground:3;garam:3;turmeric:1;chili:3;rapeseed:15;lemon:20;salt:3;coriander:10', [
    '@basmati garen. @onion fein würfeln, @garlic, @ginger und @chili hacken. @chickpea abspülen und abtropfen lassen.',
    '@rapeseed erhitzen und Zwiebel 6 Minuten braten. Knoblauch, Ingwer, Chili, @cumin, @coriander-ground, @garam und @turmeric 1 Minute mitrösten.',
    '@tinned-tomato und Kichererbsen zugeben und 15 Minuten offen köcheln lassen, bei Bedarf Wasser ergänzen.',
    'Mit @salt und @lemon abschmecken, @coriander darübergeben und mit dem Reis servieren.'], 'Chana masala')
add('Dal Tadka mit Basmatireis', 'Indien', 35, 18, 'rice', 'linsencurry', 'lentil-red',
    'lentil-red:180;basmati:140;onion:100;tomato:200;garlic:12;ginger:10;cumin:3;turmeric:2;chili:3;rapeseed:20;lemon:20;salt:3;coriander:10', [
    '@lentil-red abspülen und mit der dreifachen Volumenmenge Wasser und @turmeric 18 Minuten weich köcheln. @basmati separat garen.',
    '@onion würfeln und in der Hälfte von @rapeseed 5 Minuten dünsten. Gewürfelte @tomato und geriebenen @ginger zugeben und 6 Minuten garen, dann unter die Linsen rühren.',
    'Übriges Öl in einer kleinen Pfanne erwärmen. @cumin, dünn geschnittenen @garlic und gehackte @chili darin 1 Minute duftend rösten, ohne den Knoblauch zu verbrennen.',
    'Würzöl zum Dal geben. Mit @salt und @lemon abschmecken, @coriander zugeben und Reis dazu servieren.'], 'Dal tadka')
add('Aloo Gobi mit Naan', 'Indien', 40, 22, 'bread', 'gemüsecurry', 'cauliflower',
    'cauliflower:450;potato:350;naan:160;onion:100;tomato:200;garlic:10;ginger:10;cumin:3;turmeric:2;garam:3;rapeseed:20;salt:3;coriander:10', [
    '@potato in 2 cm große Würfel und @cauliflower in kleine Röschen schneiden. @onion würfeln, @garlic und @ginger hacken.',
    '@rapeseed erhitzen. Zwiebel 4 Minuten dünsten, Knoblauch, Ingwer, @cumin, @turmeric und @garam 1 Minute mitrösten.',
    'Kartoffeln und gewürfelte @tomato zugeben. Wenig Wasser angießen und zugedeckt 10 Minuten garen. Blumenkohl zugeben und weitere 12 Minuten sanft garen, bei Bedarf Wasser ergänzen.',
    'Kartoffeln auf Garheit prüfen, mit @salt und @coriander würzen. @naan nach Packungsangabe erwärmen und dazu servieren.'], 'Aloo gobi')
add('Gemüse-Biryani mit Joghurt', 'Indien', 55, 25, 'rice', 'reisgericht', 'cauliflower',
    'basmati:180;cauliflower:200;carrot:150;pea:100;onion:150;yogurt:150;garlic:10;ginger:10;garam:5;turmeric:2;cumin:3;rapeseed:20;coriander:10;salt:3', [
    '@basmati spülen und 15 Minuten in Wasser einweichen. @onion in Streifen, @carrot in Würfel und @cauliflower in Röschen schneiden. @garlic und @ginger hacken.',
    '@rapeseed in einem schweren Topf erhitzen und Zwiebeln 8 Minuten goldbraun braten. Knoblauch, Ingwer, @garam, @turmeric und @cumin kurz mitrösten.',
    'Blumenkohl, Karotte, @pea und die Hälfte von @yogurt zugeben, 5 Minuten garen. Abgetropften Reis darauf verteilen, knapp die doppelte Reis-Volumenmenge heißes Wasser und @salt zufügen.',
    'Zugedeckt auf kleinster Hitze 15 Minuten garen und ausgeschaltet 10 Minuten ruhen lassen. Mit @coriander und restlichem Joghurt servieren.'], 'Vegetable biryani')
add('Nasi Goreng mit Garnelen', 'Indonesien', 35, 25, 'rice', 'reispfanne', 'shrimp',
    'rice:160;shrimp:250;egg:100;carrot:120;cabbage:150;spring-onion:40;garlic:10;soy:25;sugar:10;chili:3;rapeseed:20;lime:20', [
    '@rice frisch garen, auf einem großen Teller kurz ausdampfen lassen und direkt weiterverwenden. @carrot und @cabbage fein schneiden, @garlic und @chili hacken.',
    'Die Hälfte von @rapeseed erhitzen und @egg darin als dünnes Omelett vollständig stocken lassen. Herausnehmen und in Streifen schneiden.',
    'Übriges Öl erhitzen und @shrimp mit Knoblauch und Chili 3 Minuten braten. Gemüse 5 Minuten mitbraten; Garnelen müssen durchgehend undurchsichtig und vollständig gegart sein.',
    'Reis, @soy und @sugar zufügen und 4 Minuten heiß braten. Eistreifen unterheben und mit @spring-onion und @lime servieren.'], 'Nasi goreng shrimp')
add('Gado Gado mit Erdnusssauce', 'Indonesien', 40, 30, 'potato', 'gemüsesalat', 'tofu',
    'tofu:250;potato:300;green-bean:200;carrot:150;cucumber:150;beansprout:100;peanut-butter:60;tamari:20;lime:30;sugar:10;garlic:8;rapeseed:15', [
    '@potato würfeln und 15 Minuten weich kochen. @green-bean 10 Minuten, geschnittene @carrot 6 Minuten und @beansprout 3 Minuten in kochendem Wasser vollständig garen; abgießen.',
    '@tofu würfeln und in @rapeseed 8 Minuten bräunen. @cucumber in Scheiben schneiden.',
    '@peanut-butter mit @tamari, @lime, @sugar und fein geriebenem @garlic verrühren und mit heißem Wasser zu einer gießfähigen Sauce verdünnen.',
    'Gemüse, Kartoffeln und Tofu lauwarm auf Tellern anrichten und die Erdnusssauce darübergeben.'], 'Gado gado', categories='salad')
add('Laksa mit Hähnchen und Reisnudeln', 'Malaysia', 40, 25, 'other', 'nudelsuppe', 'chicken',
    'chicken:300;rice-noodle:160;coconut-milk:300;broth:600;red-curry:25;ginger:12;garlic:10;lemongrass:20;beansprout:100;fish-sauce:15;lime:25;coriander:10;rapeseed:10', [
    '@ginger und @garlic hacken. @lemongrass andrücken. @chicken auf einem getrennten Brett in dünne Streifen schneiden.',
    '@rapeseed erwärmen. @red-curry, Ingwer und Knoblauch 1 Minute rösten. @broth, @coconut-milk und Zitronengras zugeben und 8 Minuten köcheln.',
    'Hähnchen 10 Minuten in der Suppe garen, bis es im Kern mindestens 70 °C für 2 Minuten erreicht. @beansprout während der letzten 3 Minuten mitgaren. @rice-noodle separat garen.',
    'Zitronengras entfernen, mit @fish-sauce und @lime würzen. Nudeln und Suppe anrichten und mit @coriander bestreuen.'], 'Laksa', categories='soup')


# 20 German main dishes, including realistic simmering and marinating times.
ingredient('dumpling', 'Kartoffelklöße aus Kartoffeln, Kartoffelstärke und Salz (ohne Ei und Milch)', 125, 2, 27, .5)
ingredient('schupfnudel', 'Schupfnudeln aus Kartoffeln, Weizenmehl und Ei (ohne Milch)', 165, 5, 30, 2, 'Gluten,Eier', 'vegetarian')

add('Käsespätzle mit Röstzwiebeln', 'Deutschland', 45, 35, 'pasta', 'spätzle', 'emmental',
    'flour:200;egg:150;milk:50;emmental:120;onion:250;butter:20;salt:4;black-pepper:1;parsley:10', [
    '@flour mit @egg, @milk und der Hälfte von @salt zu einem zähen Teig schlagen. 10 Minuten ruhen lassen. @onion in feine Ringe schneiden und @emmental reiben.',
    '@butter in einer Pfanne erhitzen und Zwiebeln bei mittlerer Hitze 12 bis 15 Minuten goldbraun braten.',
    'Reichlich Wasser mit restlichem Salz zum Kochen bringen. Teig portionsweise durch eine Spätzlepresse hineindrücken. Sobald die Spätzle oben schwimmen, noch 1 Minute garen und abschöpfen.',
    'Heiße Spätzle mit Käse und etwas Kochwasser in einer warmen Pfanne mischen, bis der Käse schmilzt. Mit @black-pepper, Zwiebeln und @parsley servieren.'], 'Käsespätzle', flavors='käsig,herzhaft', cost='low')
add('Königsberger Klopse mit Salzkartoffeln', 'Deutschland', 55, 30, 'potato', 'hackbällchen', 'mixed-mince',
    'mixed-mince:300;potato:500;onion:80;egg:50;crumbs:30;anchovy:12;caper:25;broth:500;cream:80;butter:20;flour:20;lemon:20;salt:3;black-pepper:1', [
    '@onion und @anchovy fein hacken. Mit @mixed-mince, @egg, @crumbs und @black-pepper verkneten. Acht gleich große Klopse formen. @potato schälen und in gesalzenem Wasser 20 Minuten garen; dafür einen Teil von @salt verwenden.',
    '@broth zum Sieden bringen, Klopse einlegen und 15 bis 18 Minuten knapp unter dem Siedepunkt ziehen lassen. Im Kern mindestens 70 °C für 2 Minuten erreichen lassen und herausheben.',
    '@butter in einem zweiten Topf schmelzen und @flour einrühren. Nach und nach die heiße Garbrühe zugeben, glatt rühren und 5 Minuten köcheln. @cream, @caper und @lemon einrühren.',
    'Klopse in der Sauce erhitzen, mit restlichem Salz abschmecken und mit den abgegossenen Kartoffeln servieren. Sardellen enthalten Fisch.'], 'Königsberger Klopse')
add('Rinderrouladen mit Rotkohl und Kartoffeln', 'Deutschland', 155, 40, 'potato', 'schmorgericht', 'beef-roulade',
    'beef-roulade:350;bacon:50;mustard:20;pickle:80;onion:180;carrot:120;tomato-paste:25;broth:500;red-cabbage:400;apple:120;vinegar:20;potato:500;rapeseed:20;salt:4;black-pepper:1', [
    '@beef-roulade flach auslegen, mit @mustard bestreichen und mit @bacon, in Streifen geschnittenen @pickle und etwas gewürfelter @onion belegen. Aufrollen und mit Küchengarn fixieren. Mit einem Teil von @salt und @black-pepper würzen.',
    '@rapeseed im Bräter erhitzen und Rouladen rundherum 8 Minuten anbraten. Übrige Zwiebel und gewürfelte @carrot mitrösten. @tomato-paste kurz mitbraten und @broth zugießen.',
    'Zugedeckt 100 bis 120 Minuten sanft schmoren, bis das Fleisch weich ist. Zwischendurch wenden und bei Bedarf Wasser ergänzen.',
    '@red-cabbage fein hobeln, mit geriebenem @apple, @vinegar und wenig Wasser in einem zweiten Topf 40 Minuten weich dünsten. @potato schälen und 20 Minuten kochen.',
    'Rouladen herausnehmen, Küchengarn entfernen und die Sauce nach Wunsch pürieren. Alles mit restlichem Salz abschmecken und gemeinsam servieren.'], 'Rinderrouladen', method='schmoren und kochen', cost='high')
add('Sauerbraten mit Kartoffelklößen', 'Deutschland', 3050, 40, 'potato', 'schmorgericht', 'beef-roast',
    'beef-roast:450;onion:200;carrot:150;celery:100;vinegar:150;broth:500;bay:1;black-pepper:1;rapeseed:20;tomato-paste:25;sugar:15;starch:15;dumpling:400;salt:4', [
    '@beef-roast als ein großes Schmorstück verwenden. @onion, @carrot und @celery würfeln. @vinegar, die Hälfte von @broth, @bay und @black-pepper aufkochen und vollständig abkühlen lassen.',
    'Fleisch und Gemüse mit der kalten Marinade in einem geschlossenen, nicht metallischen Gefäß 48 Stunden im Kühlschrank marinieren; nach 24 Stunden wenden. Die Gesamtzeit berücksichtigt diese Marinierzeit.',
    'Fleisch herausnehmen und trocken tupfen. Marinade durch ein Sieb gießen und aufbewahren. @rapeseed erhitzen, Fleisch rundherum 8 Minuten anbraten und Gemüse sowie @tomato-paste 4 Minuten mitrösten.',
    'Marinade und restliche Brühe zugießen und aufkochen. Zugedeckt etwa 140 Minuten sanft schmoren, bis das Fleisch weich ist.',
    '@dumpling nach Packungsangabe garen. Fleisch herausnehmen, Sauce passieren und mit @sugar und @salt abschmecken. @starch kalt anrühren, unterrühren und 1 Minute kochen. Fleisch mit Sauce und Klößen servieren.'], 'Sauerbraten', method='marinieren und schmoren', cost='high')
add('Hühnerfrikassee mit Reis', 'Deutschland', 50, 25, 'rice', 'frikassee', 'chicken',
    'chicken:300;rice:150;carrot:150;pea:120;mushroom:150;broth:500;butter:20;flour:20;cream:80;lemon:20;salt:3;black-pepper:1', [
    '@chicken in @broth etwa 15 Minuten sanft garen; im Kern mindestens 70 °C für 2 Minuten erreichen lassen. Herausheben, in Stücke schneiden und die Brühe aufbewahren.',
    '@rice garen. @carrot klein würfeln und in der Garbrühe 8 Minuten kochen. Geschnittene @mushroom und @pea weitere 5 Minuten mitgaren.',
    '@butter in einem zweiten Topf schmelzen, @flour einrühren und 1 Minute anschwitzen. Brühe mit Gemüse nach und nach einrühren und 5 Minuten sanft köcheln.',
    'Hähnchen und @cream zugeben und heiß werden lassen. Mit @lemon, @salt und @black-pepper abschmecken und Reis dazu reichen.'], 'Hühnerfrikassee')
add('Kohlrouladen in Tomatensauce', 'Deutschland', 85, 35, 'potato', 'schmorgericht', 'cabbage',
    'cabbage:600;mixed-mince:300;onion:100;egg:50;crumbs:30;passata:400;broth:250;potato:450;rapeseed:20;paprika:3;salt:4;black-pepper:1', [
    'Von @cabbage vier große Blätter lösen und 4 Minuten in kochendem Wasser blanchieren. Abkühlen lassen und dicke Blattrippen flach schneiden. Übrigen Kohl fein schneiden.',
    '@mixed-mince mit gehackter @onion, @egg, @crumbs, @paprika, einem Teil von @salt und @black-pepper mischen. Auf die Blätter verteilen, Ränder einschlagen und aufrollen; mit Küchengarn fixieren.',
    '@rapeseed im Schmortopf erhitzen und Rouladen rundherum 6 Minuten anbraten. Restlichen Kohl, @passata und @broth zugeben und zugedeckt 40 Minuten sanft schmoren.',
    '@potato schälen und 20 Minuten kochen. Rouladenfüllung im Kern mindestens 70 °C für 2 Minuten erreichen lassen. Garn entfernen, Sauce mit restlichem Salz abschmecken und Kartoffeln dazu servieren.'], 'Kohlrouladen', method='füllen und schmoren')
add('Schupfnudeln mit Sauerkraut', 'Deutschland', 30, 20, 'potato', 'pfannengericht', 'schupfnudel',
    'schupfnudel:400;sauerkraut:400;onion:100;apple:100;butter:20;broth:100;black-pepper:1;parsley:10', [
    '@onion würfeln und @apple grob reiben. Die Hälfte von @butter erhitzen und Zwiebel 4 Minuten dünsten.',
    '@sauerkraut, Apfel und @broth zugeben und zugedeckt 15 Minuten sanft schmoren.',
    'Übrige Butter in einer zweiten Pfanne erhitzen. @schupfnudel darin nach Packungsangabe etwa 8 Minuten von mehreren Seiten goldbraun braten.',
    'Sauerkraut mit @black-pepper würzen, mit Schupfnudeln mischen und mit @parsley bestreuen.'], 'Schupfnudeln Sauerkraut', method='braten und schmoren', flavors='säuerlich,herzhaft', cost='low')
add('Hausgemachte Maultaschen in Gemüsebrühe', 'Deutschland', 80, 55, 'pasta', 'gefüllte nudeln', 'mixed-mince',
    'flour:200;egg:150;mixed-mince:180;spinach:200;onion:80;crumbs:25;rapeseed:10;broth:900;carrot:100;leek:100;salt:4;nutmeg:1', [
    '@flour mit zwei Dritteln von @egg und etwas @salt zu einem glatten Nudelteig kneten; nötigenfalls tropfenweise Wasser zugeben. Zugedeckt 25 Minuten ruhen lassen.',
    '@onion hacken und in @rapeseed 4 Minuten dünsten. @spinach 3 Minuten zusammenfallen lassen, ausdrücken, hacken und abkühlen lassen. Mit @mixed-mince, @crumbs, restlichem Ei, @nutmeg und etwas Salz mischen.',
    'Teig sehr dünn ausrollen und in große Rechtecke schneiden. Füllung portionsweise auf eine Hälfte geben, Ränder mit Wasser befeuchten, zuklappen und fest andrücken.',
    '@broth aufkochen. Fein geschnittene @carrot und @leek zugeben, Maultaschen einlegen und 15 bis 18 Minuten sanft garen. Eine Füllung prüfen: mindestens 70 °C für 2 Minuten im Kern.',
    'Brühe mit restlichem Salz abschmecken und die Maultaschen darin servieren.'], 'Maultaschen soup', categories='soup', method='füllen und ziehen lassen')
add('Senfeier mit Salzkartoffeln', 'Deutschland', 35, 20, 'potato', 'eiergericht', 'egg',
    'egg:200;potato:500;butter:20;flour:20;milk:200;broth:200;mustard:35;salt:3;black-pepper:1;dill:10', [
    '@potato schälen, würfeln und in Wasser mit einem Teil von @salt 20 Minuten garen. Für @egg die entsprechende Eimenge in der Schale 10 Minuten hart kochen, abschrecken und pellen.',
    '@butter schmelzen und @flour unter Rühren 1 Minute anschwitzen. @milk und @broth nach und nach mit dem Schneebesen einrühren und 5 Minuten köcheln.',
    '@mustard einrühren und mit restlichem Salz und @black-pepper würzen. Eier halbieren und in der Sauce erwärmen.',
    'Mit abgegossenen Kartoffeln und gehacktem @dill servieren. Eimengen beziehen sich auf das Gewicht ohne Schale.'], 'Senfeier', flavors='cremig,senfig', cost='low')
add('Bratkartoffeln mit Rührei und Gurkensalat', 'Deutschland', 40, 30, 'potato', 'pfannengericht', 'potato',
    'potato:600;egg:200;onion:120;cucumber:300;yogurt:100;vinegar:15;dill:10;rapeseed:25;salt:4;black-pepper:1', [
    '@potato in gleichmäßige Würfel schneiden, 10 Minuten vorkochen und gründlich ausdampfen lassen. @onion fein würfeln.',
    '@cucumber dünn hobeln und mit @yogurt, @vinegar, gehacktem @dill und einem Teil von @salt und @black-pepper mischen.',
    'Den größten Teil von @rapeseed in einer großen Pfanne erhitzen. Kartoffeln 12 Minuten goldbraun braten, Zwiebel während der letzten 5 Minuten zufügen.',
    '@egg verquirlen und mit restlichem Salz und Pfeffer würzen. Im übrigen Öl unter vorsichtigem Rühren vollständig stocken lassen und mit Kartoffeln sowie Gurkensalat servieren.'], 'Bratkartoffeln Rührei', cost='low')
add('Grüner Bohneneintopf mit Rindfleisch', 'Deutschland', 105, 25, 'potato', 'eintopf', 'green-bean',
    'beef-stew:300;green-bean:350;potato:350;carrot:150;onion:100;broth:800;rapeseed:15;thyme:2;salt:3;black-pepper:1;parsley:10', [
    '@beef-stew klein würfeln. @onion hacken und mit dem Fleisch in @rapeseed 6 Minuten anbraten.',
    '@broth und @thyme zufügen und zugedeckt 65 Minuten sanft schmoren. @potato und @carrot würfeln, @green-bean in kurze Stücke schneiden.',
    'Kartoffeln, Karotten und Bohnen in den Topf geben und weitere 20 Minuten kochen. Die grünen Bohnen müssen vollständig gegart sein.',
    'Fleisch auf Zartheit prüfen und bei Bedarf länger schmoren. Mit @salt, @black-pepper und @parsley abschmecken.'], 'Grüne Bohnensuppe', categories='stew,soup', method='schmoren und köcheln')
add('Wirsing-Hack-Pfanne mit Kartoffeln', 'Deutschland', 40, 25, 'potato', 'pfannengericht', 'savoy',
    'savoy:450;mixed-mince:300;potato:400;onion:100;broth:200;cream:80;rapeseed:15;paprika:3;salt:3;black-pepper:1', [
    '@potato würfeln und 15 Minuten vorkochen. @savoy vom Strunk befreien und fein schneiden, @onion würfeln.',
    '@rapeseed erhitzen und @mixed-mince 6 Minuten krümelig braten. Zwiebel und @paprika 3 Minuten mitbraten.',
    'Wirsing und @broth zugeben und zugedeckt 10 Minuten garen. Abgegossene Kartoffeln und @cream unterheben und weitere 5 Minuten erhitzen.',
    'Hackfleisch vollständig durchgaren und mit @salt und @black-pepper abschmecken.'], 'Wirsing Hackfleisch Pfanne')
add('Labskaus mit Roter Bete und Spiegelei', 'Deutschland', 40, 25, 'potato', 'stampf', 'corned-beef',
    'corned-beef:250;potato:500;beetroot:180;pickle:120;onion:100;egg:100;butter:20;milk:80;rapeseed:10;salt:3;black-pepper:1', [
    '@potato schälen, würfeln und 20 Minuten weich kochen. @onion fein würfeln; die Hälfte von @beetroot und @pickle klein hacken.',
    '@butter erhitzen und die Zwiebel 5 Minuten dünsten. @corned-beef zerbröseln und mit gehackter Roter Bete und Gurke 5 Minuten gründlich erhitzen.',
    'Kartoffeln abgießen, mit warmer @milk stampfen und mit der Fleischmischung vermengen. Mit @salt und @black-pepper würzen.',
    '@rapeseed erhitzen und @egg als Spiegeleier vollständig stocken lassen. Auf dem Labskaus anrichten und restliche Rote Bete und Gurke dazu reichen.'], 'Labskaus')
add('Knuspriger Backfisch mit Kartoffel-Gurken-Salat', 'Deutschland', 50, 35, 'potato', 'fischgericht', 'cod',
    'cod:300;potato:500;cucumber:250;onion:60;egg:50;flour:30;crumbs:60;broth:100;vinegar:20;mustard:15;rapeseed:35;lemon:20;dill:10;salt:4;black-pepper:1', [
    '@potato 20 Minuten garen, kurz abkühlen lassen und in Scheiben schneiden. @cucumber hobeln, @onion fein würfeln. Mit heißer @broth, @vinegar, @mustard und einem Teil von @rapeseed mischen.',
    '@cod trocken tupfen, mit etwas @salt und @black-pepper würzen und zuerst in @flour, dann verquirltem @egg und @crumbs wenden.',
    'Restliches Öl in einer Pfanne erhitzen und Fisch je Seite 4 bis 5 Minuten goldbraun braten, bis er innen vollständig gegart ist und leicht in Lamellen zerfällt.',
    'Salat mit restlichem Salz, Pfeffer und @dill abschmecken. Fisch mit Salat und @lemon servieren.'], 'Backfisch Kartoffelsalat')
add('Frikadellen mit Rahmkohlrabi und Kartoffeln', 'Deutschland', 50, 30, 'potato', 'frikadellen', 'mixed-mince',
    'mixed-mince:300;egg:50;crumbs:30;onion:100;mustard:15;kohlrabi:400;potato:450;broth:150;cream:100;starch:8;rapeseed:20;salt:4;black-pepper:1;parsley:10', [
    '@onion fein hacken und mit @mixed-mince, @egg, @crumbs, @mustard sowie etwas @salt und @black-pepper vermischen. Vier gleich dicke Frikadellen formen.',
    '@potato schälen und 20 Minuten garen. @kohlrabi schälen, stifteln und in @broth 12 Minuten sanft kochen.',
    '@rapeseed erhitzen und Frikadellen bei mittlerer Hitze pro Seite 6 bis 7 Minuten braten; im Kern mindestens 70 °C für 2 Minuten erreichen lassen.',
    '@cream zum Kohlrabi geben. @starch mit kaltem Wasser anrühren, einrühren und 1 Minute aufkochen. Mit restlichem Salz und Pfeffer sowie @parsley würzen und alles servieren.'], 'Frikadellen Kohlrabi')
add('Schwäbische Linsen mit hausgemachten Spätzle', 'Deutschland', 60, 35, 'pasta', 'linsengericht', 'lentil-brown',
    'lentil-brown:180;flour:180;egg:100;onion:100;carrot:100;celery:80;broth:600;tomato-paste:20;vinegar:20;rapeseed:15;bay:1;salt:4;black-pepper:1', [
    '@flour mit @egg, einem Teil von @salt und schluckweise Wasser zu einem zähfließenden Teig schlagen. 15 Minuten ruhen lassen.',
    '@onion, @carrot und @celery klein würfeln. @rapeseed erhitzen und Gemüse 5 Minuten dünsten. @tomato-paste kurz mitrösten, abgespülte @lentil-brown, @broth und @bay zufügen und 35 bis 40 Minuten weich köcheln.',
    'Teig portionsweise durch eine Spätzlepresse in siedendes Wasser drücken. Oben schwimmende Spätzle noch 1 Minute garen und abschöpfen.',
    'Lorbeer entfernen und Linsen mit @vinegar, restlichem Salz und @black-pepper würzen. Mit Spätzle servieren.'], 'Linsen Spätzle', method='köcheln und ziehen lassen', cost='low')
add('Szegediner Gulasch mit Kartoffeln', 'Deutschland', 110, 25, 'potato', 'gulasch', 'pork-stew',
    'pork-stew:350;sauerkraut:400;onion:200;potato:500;tomato-paste:25;paprika:8;broth:400;sour-cream:80;rapeseed:20;salt:3;black-pepper:1', [
    '@pork-stew trocken tupfen und in @rapeseed portionsweise 7 Minuten anbraten. Gewürfelte @onion 5 Minuten mitbraten.',
    '@tomato-paste und @paprika kurz mitrösten, sofort @broth angießen und zugedeckt 65 Minuten sanft schmoren.',
    '@sauerkraut zugeben und weitere 20 Minuten köcheln. Währenddessen @potato schälen und 20 Minuten garen.',
    'Fleisch auf Zartheit prüfen, mit @salt und @black-pepper abschmecken. Mit Kartoffeln und einem Klecks @sour-cream servieren.'], 'Szegediner Gulasch', method='schmoren und kochen')
add('Kartoffel-Lauch-Suppe mit Kräuterquarkbrot', 'Deutschland', 40, 20, 'potato', 'suppe', 'leek',
    'potato:450;leek:300;onion:100;broth:700;cream:80;quark:150;bread:120;parsley:15;rapeseed:15;salt:3;black-pepper:1;nutmeg:1', [
    '@potato und @onion würfeln, @leek gründlich waschen und in Ringe schneiden. @rapeseed erhitzen und Zwiebel und Lauch 5 Minuten dünsten.',
    'Kartoffeln und @broth zufügen und 20 Minuten weich kochen. Etwa die Hälfte der Suppe pürieren und wieder einrühren.',
    '@cream zugeben und mit @nutmeg, einem Teil von @salt und @black-pepper abschmecken.',
    '@quark mit gehackter @parsley, restlichem Salz und Pfeffer verrühren und auf @bread streichen. Zusammen mit der heißen Suppe servieren.'], 'Kartoffel Lauchsuppe', categories='soup', method='köcheln und pürieren', cost='low')
add('Schweinefilet in Pilzrahm mit Semmelknödeln', 'Deutschland', 55, 35, 'bread', 'geschnetzeltes', 'pork-fillet',
    'pork-fillet:300;mushroom:250;bread:180;milk:140;egg:50;onion:120;parsley:15;cream:120;broth:100;butter:20;rapeseed:10;flour:10;salt:4;black-pepper:1', [
    '@bread würfeln und mit erwärmter @milk übergießen. 10 Minuten ziehen lassen. Die Hälfte von @onion fein hacken, in wenig @butter glasig dünsten und mit @egg, einem Teil von @parsley, @flour und etwas @salt zur Brotmasse geben.',
    'Masse gut vermengen, vier Knödel formen und 20 Minuten in knapp siedendem Wasser gar ziehen lassen.',
    '@pork-fillet in Streifen schneiden und in @rapeseed 4 Minuten portionsweise anbraten, herausnehmen. Geschnittene @mushroom und übrige Zwiebel in restlicher Butter 6 Minuten braten.',
    '@broth und @cream zugießen und 5 Minuten köcheln. Fleisch wieder einlegen und vollständig durchgaren. Mit restlichem Salz und @black-pepper würzen und mit Knödeln sowie übriger Petersilie servieren.'], 'Schweinefilet Pilzrahm Semmelknödel')
add('Flammkuchen mit Speck und Zwiebeln', 'Deutschland', 50, 25, 'bread', 'flammkuchen', 'onion',
    'flour:220;oil:20;creme-fraiche:150;bacon:100;onion:200;salt:3;black-pepper:1;parsley:10', [
    '@flour mit @oil, der Hälfte von @salt und ungefähr der halben Mehlmenge lauwarmem Wasser zu einem glatten Teig kneten. Zugedeckt 15 Minuten ruhen lassen.',
    'Backofen mit einem leeren Blech auf 240 °C Ober-/Unterhitze vorheizen. @onion fein hobeln und @bacon in dünne Streifen schneiden.',
    'Teig in zwei sehr dünne Fladen ausrollen. @creme-fraiche mit restlichem Salz und @black-pepper verrühren, darauf verstreichen und Zwiebeln sowie Speck darauf verteilen.',
    'Fladen nacheinander auf Backpapier auf das heiße Blech ziehen und jeweils 10 bis 12 Minuten knusprig backen. Mit @parsley bestreuen.'], 'Flammkuchen', method='backen')


# 10 Spanish main dishes.
add('Paella mit Hähnchen und Garnelen', 'Spanien', 55, 30, 'rice', 'paella', 'chicken',
    'risotto:180;chicken:200;shrimp:180;pepper:200;pea:100;onion:100;garlic:10;tinned-tomato:200;broth:650;saffron:0.1;smoked-paprika:3;oil:25;lemon:20;salt:3', [
    '@chicken würfeln. @onion und @garlic hacken, @pepper in Streifen schneiden. @saffron in etwas warmer @broth einweichen.',
    '@oil in einer breiten Pfanne erhitzen und Hähnchen 5 Minuten anbraten. Zwiebel, Knoblauch und Paprika 5 Minuten mitbraten. @tinned-tomato und @smoked-paprika zugeben und 4 Minuten einkochen.',
    '@risotto einrühren. Restliche Brühe und Safranbrühe zugeben und 15 Minuten bei mäßiger Hitze ohne Rühren offen garen.',
    '@pea und @shrimp auflegen und weitere 6 bis 8 Minuten garen. Garnelen vollständig durchgaren; das Hähnchen muss im Kern mindestens 70 °C für 2 Minuten erreichen. Bei Bedarf etwas heißes Wasser ergänzen.',
    'Mit @salt abschmecken, vom Herd nehmen und 5 Minuten ruhen lassen. Mit @lemon servieren.'], 'Paella chicken shrimp')
add('Tortilla Española mit Blattsalat', 'Spanien', 45, 28, 'potato', 'tortilla', 'potato',
    'potato:500;onion:150;egg:250;oil:35;lettuce:150;tomato:200;vinegar:15;salt:4;black-pepper:1', [
    '@potato schälen und dünn hobeln. @onion in feine Halbringe schneiden. Den größten Teil von @oil in einer beschichteten Pfanne erhitzen und Kartoffeln und Zwiebel bei mittlerer Hitze zugedeckt 18 Minuten weich garen, regelmäßig wenden.',
    '@egg mit einem Teil von @salt und @black-pepper verquirlen und mit dem Kartoffelgemüse mischen. Zurück in die Pfanne geben und zugedeckt 7 Minuten stocken lassen.',
    'Tortilla mithilfe eines großen Tellers wenden und weitere 5 Minuten garen, bis das Ei innen vollständig gestockt ist.',
    '@lettuce und @tomato waschen und schneiden. Mit @vinegar, restlichem Öl, Salz und Pfeffer anmachen und zur Tortilla reichen.'], 'Tortilla española', flavors='herzhaft,mild', cost='low')
add('Patatas a la Riojana', 'Spanien', 45, 18, 'potato', 'eintopf', 'potato',
    'potato:600;chorizo:120;onion:150;pepper:150;garlic:10;tomato-paste:25;broth:600;paprika:4;bay:1;oil:15;parsley:10', [
    '@potato schälen und in grobe Stücke brechen oder schneiden. @chorizo in Scheiben schneiden. @onion, @pepper und @garlic würfeln.',
    '@oil erhitzen und Zwiebel und Paprika 6 Minuten dünsten. Chorizo, Knoblauch und @tomato-paste 3 Minuten mitbraten.',
    '@paprika kurz einrühren, sofort @broth angießen. Kartoffeln und @bay zufügen und 25 Minuten weich köcheln. Einige Kartoffelstücke zerdrücken, damit die Sauce sämig wird.',
    'Lorbeer entfernen und mit @parsley bestreuen. Chorizo und Brühe liefern bereits Salz; vor zusätzlichem Würzen erst probieren.'], 'Patatas a la riojana', categories='stew', method='köcheln')
add('Albondigas in Tomatensauce mit Reis', 'Spanien', 50, 30, 'rice', 'hackbällchen', 'mixed-mince',
    'mixed-mince:300;egg:50;crumbs:30;rice:150;onion:150;garlic:10;passata:500;broth:100;oil:20;paprika:3;parsley:15;salt:4;black-pepper:1', [
    '@mixed-mince mit @egg, @crumbs, der Hälfte der gehackten @garlic und @parsley sowie etwas @salt und @black-pepper verkneten. Zwölf kleine Bällchen formen.',
    '@oil in einer breiten Pfanne erhitzen und Bällchen rundherum 6 Minuten anbraten. Herausnehmen. Gehackte @onion und übrigen Knoblauch 5 Minuten dünsten.',
    '@paprika, @passata und @broth zugeben und aufkochen. Bällchen einlegen und 18 Minuten sanft köcheln; im Kern mindestens 70 °C für 2 Minuten erreichen lassen.',
    '@rice parallel garen. Sauce mit restlichem Salz und Pfeffer abschmecken und alles mit übriger Petersilie servieren.'], 'Albondigas tomato sauce')
add('Kabeljau in spanischer Tomatensauce', 'Spanien', 45, 22, 'potato', 'fischgericht', 'cod',
    'cod:350;potato:500;onion:120;pepper:200;garlic:10;passata:400;olive:40;oil:20;smoked-paprika:2;parsley:10;salt:3;black-pepper:1', [
    '@potato schälen, würfeln und 20 Minuten garen. @onion, @pepper und @garlic fein schneiden.',
    '@oil in einer breiten Pfanne erhitzen. Zwiebel und Paprika 7 Minuten dünsten, Knoblauch und @smoked-paprika kurz mitrösten. @passata und @olive zufügen und 10 Minuten köcheln.',
    '@cod auf Gräten prüfen, trocken tupfen und in große Stücke schneiden. Mit etwas @salt und @black-pepper würzen und in die Sauce legen.',
    'Zugedeckt 8 bis 10 Minuten sanft garen, bis der Fisch vollständig durchgegart ist. Mit restlichem Salz, Pfeffer und @parsley abschmecken und Kartoffeln dazu servieren.'], 'Bacalao con tomate')
add('Arroz al Horno mit Kichererbsen', 'Spanien', 55, 20, 'rice', 'ofengericht', 'chickpea',
    'rice:170;chickpea:250;potato:180;tomato:200;onion:100;garlic:15;broth:450;oil:25;paprika:4;saffron:0.1;salt:3', [
    'Backofen auf 200 °C Ober-/Unterhitze vorheizen. @potato in dünne Scheiben schneiden, @onion hacken und @tomato in Scheiben schneiden. @chickpea abspülen.',
    '@oil in einer ofenfesten Pfanne erhitzen. Kartoffeln 6 Minuten anbraten und herausnehmen. Zwiebel und @garlic 4 Minuten dünsten, @rice und @paprika 1 Minute mitrösten.',
    '@broth mit @saffron erhitzen. Mit Kichererbsen und @salt zum Reis geben. Kartoffeln und Tomaten darauf verteilen.',
    'Im Ofen 28 bis 32 Minuten garen, bis Reis und Kartoffeln weich sind. Bei Bedarf etwas heißes Wasser ergänzen. 5 Minuten ruhen lassen.'], 'Arroz al horno', method='backen', cost='low')
add('Pisto Manchego mit Ei und Brot', 'Spanien', 45, 25, 'bread', 'gemüseragout', 'zucchini',
    'zucchini:300;aubergine:200;pepper:200;onion:150;garlic:10;tinned-tomato:400;egg:100;bread:140;oil:25;salt:3;black-pepper:1', [
    '@zucchini, @aubergine und @pepper klein würfeln. @onion und @garlic fein hacken.',
    'Den größten Teil von @oil erhitzen. Zwiebel und Paprika 6 Minuten dünsten, Aubergine und Zucchini 7 Minuten mitbraten.',
    'Knoblauch und @tinned-tomato zufügen und 18 Minuten offen sanft köcheln. Mit @salt und @black-pepper würzen.',
    '@egg im restlichen Öl zu vollständig gestockten Spiegeleiern braten. Auf dem Gemüse anrichten und @bread dazu reichen.'], 'Pisto manchego', method='schmoren')
add('Pollo al Ajillo mit Ofenkartoffeln', 'Spanien', 55, 20, 'potato', 'ofengericht', 'chicken-thigh',
    'chicken-thigh:400;potato:500;garlic:30;lemon:30;broth:100;oil:25;thyme:2;parsley:10;salt:4;black-pepper:1', [
    'Backofen auf 200 °C Ober-/Unterhitze vorheizen. @potato in kleine Spalten schneiden und mit der Hälfte von @oil und etwas @salt mischen. Auf einem Blech 35 bis 40 Minuten backen.',
    '@chicken-thigh in große Stücke schneiden und trocken tupfen. Restliches Öl in einer ofenfesten Pfanne erhitzen und Fleisch rundherum 7 Minuten bräunen.',
    '@garlic leicht andrücken und 2 Minuten bei reduzierter Hitze mitbraten. @broth, @lemon, @thyme, restliches Salz und @black-pepper zugeben.',
    'Die Pfanne 20 Minuten in den Ofen stellen. Fleisch im Kern mindestens 70 °C für 2 Minuten erreichen lassen, mit @parsley bestreuen und mit Kartoffeln sowie Knoblauchsud servieren.'], 'Pollo al ajillo', method='braten und backen')
add('Garbanzos con Espinacas mit Brot', 'Spanien', 35, 20, 'bread', 'hülsenfruchtgericht', 'chickpea',
    'chickpea:400;spinach:350;bread:160;garlic:15;tomato-paste:25;broth:200;oil:25;cumin:3;smoked-paprika:3;vinegar:15;salt:3', [
    '@chickpea abspülen und abtropfen lassen. @spinach waschen und @garlic fein schneiden. Ein Drittel von @bread würfeln, den Rest zum Servieren beiseitelegen.',
    '@oil erhitzen und Brotwürfel mit Knoblauch 3 Minuten rösten. Mit @cumin, @smoked-paprika und @vinegar in einem Mörser zu einer groben Paste zerdrücken.',
    '@tomato-paste im gleichen Topf kurz anrösten. Kichererbsen, @broth und Würzpaste zugeben und 10 Minuten köcheln.',
    'Spinat portionsweise zufügen und 5 Minuten mitgaren. Mit @salt abschmecken und restliches Brot dazu reichen.'], 'Espinacas con garbanzos', cost='low')
add('Gemüse-Fideuà mit Zitronen-Aioli', 'Spanien', 40, 25, 'pasta', 'nudelpfanne', 'pepper',
    'pasta-small:180;pepper:200;zucchini:200;pea:100;onion:100;garlic:15;tomato-paste:25;broth:600;oil:25;smoked-paprika:3;yogurt:100;lemon:20;salt:3', [
    '@onion und zwei Drittel von @garlic hacken. @pepper und @zucchini klein würfeln. @yogurt mit restlichem geriebenen Knoblauch, @lemon und etwas @salt zu einer leichten Aioli nach Hausart verrühren.',
    '@oil in einer breiten Pfanne erhitzen. Gemüse und Zwiebel 6 Minuten anbraten. Knoblauch, @tomato-paste, @smoked-paprika und @pasta-small 2 Minuten mitrösten.',
    'Heiße @broth angießen und je nach Nudelsorte 10 bis 14 Minuten offen garen, gelegentlich vorsichtig wenden. @pea während der letzten 5 Minuten mitgaren.',
    'Nudeln auf Garheit prüfen, mit restlichem Salz würzen und 3 Minuten ruhen lassen. Aioli dazu reichen.'], 'Vegetable fideua')


# 10 Italian main dishes, distinct from the existing pasta/pizza/risotto catalog.
add('Spaghetti Carbonara', 'Italien', 30, 25, 'pasta', 'pasta', 'bacon',
    'spaghetti:200;bacon:100;egg:100;yolk:40;hard-cheese:70;black-pepper:2;salt:3', [
    '@bacon würfeln und ohne zusätzliches Fett in einer großen Pfanne 7 Minuten knusprig braten. @hard-cheese fein reiben.',
    '@spaghetti in reichlich Wasser mit @salt bissfest kochen. Vor dem Abgießen etwas stärkehaltiges Kochwasser auffangen.',
    '@egg und @yolk mit Käse und @black-pepper verquirlen. Nudeln und etwas Kochwasser zum Speck geben, Pfanne von der heißen Platte nehmen und die Eimischung unter ständigem Rühren einarbeiten.',
    'Bei sehr geringer Hitze unter Rühren cremig binden, ohne zu Rührei zu werden, und sofort servieren. Für Personen, die auf rohe oder nicht vollständig erhitzte Eier verzichten müssen, pasteurisiertes Ei verwenden.'], 'Spaghetti carbonara', flavors='herzhaft,käsig')
add('Spaghetti alla Puttanesca', 'Italien', 30, 20, 'pasta', 'pasta', 'tinned-tomato',
    'spaghetti:200;tinned-tomato:400;olive:70;caper:25;anchovy:25;garlic:12;oil:20;chili-flake:1;parsley:10', [
    '@garlic fein schneiden und @anchovy hacken. @olive und @caper abtropfen lassen. @oil in einer Pfanne erhitzen.',
    'Knoblauch, Sardellen und @chili-flake bei mäßiger Hitze 2 Minuten anschwitzen. @tinned-tomato, Oliven und Kapern zugeben und 15 Minuten offen köcheln.',
    '@spaghetti in reichlich Wasser bissfest kochen, etwas Kochwasser auffangen und die Nudeln abgießen.',
    'Nudeln und nach Bedarf etwas Kochwasser mit der Sauce mischen und mit @parsley servieren. Vor zusätzlichem Salz erst probieren, da Sardellen, Kapern und Oliven bereits salzig sind.'], 'Spaghetti puttanesca', flavors='fruchtig,pikant')
add('Pasta alla Norma', 'Italien', 40, 25, 'pasta', 'pasta', 'aubergine',
    'wheat-noodle:200;aubergine:400;tinned-tomato:400;garlic:10;hard-cheese:50;basil:15;oil:30;salt:3;black-pepper:1', [
    '@aubergine in 2 cm große Würfel schneiden. @garlic hacken, @hard-cheese reiben und @basil grob zupfen.',
    'Den größten Teil von @oil in einer großen beschichteten Pfanne erhitzen und Auberginen 10 bis 12 Minuten goldbraun und weich braten. Herausnehmen.',
    'Übriges Öl und Knoblauch 1 Minute erwärmen. @tinned-tomato zufügen und 15 Minuten köcheln. @wheat-noodle separat bissfest kochen und etwas Kochwasser auffangen.',
    'Auberginen und Nudeln unter die Sauce heben. Mit @salt und @black-pepper würzen, bei Bedarf mit Kochwasser lockern und mit Käse sowie Basilikum servieren.'], 'Pasta alla Norma', flavors='fruchtig,herzhaft')
add('Auberginen-Parmigiana mit Brot', 'Italien', 70, 30, 'bread', 'auflauf', 'aubergine',
    'aubergine:600;passata:500;mozzarella:200;hard-cheese:60;garlic:10;basil:15;oil:30;bread:120;salt:4;black-pepper:1', [
    'Backofen auf 220 °C Ober-/Unterhitze vorheizen. @aubergine längs in dünne Scheiben schneiden, mit zwei Dritteln von @oil bestreichen und auf zwei Blechen 20 Minuten backen; nach der Hälfte der Zeit die Bleche tauschen.',
    'Gehackten @garlic im übrigen Öl anschwitzen. @passata zugeben und 15 Minuten köcheln. Mit @salt, @black-pepper und der Hälfte von @basil würzen.',
    '@mozzarella abtropfen lassen und in Scheiben schneiden. @hard-cheese reiben. Auberginen, Sauce und Käse abwechselnd in eine Form schichten; mit Käse abschließen.',
    'Ofen auf 200 °C reduzieren und den Auflauf 25 Minuten backen. 5 Minuten ruhen lassen, mit restlichem Basilikum bestreuen und @bread dazu reichen. Beide Käsesorten mit mikrobiellem Lab wählen.'], 'Parmigiana di melanzane', categories='casserole', method='backen')
add('Zitronen-Zucchini-Risotto', 'Italien', 40, 30, 'rice', 'risotto', 'zucchini',
    'risotto:180;zucchini:300;onion:100;broth:700;butter:20;hard-cheese:60;lemon:25;lemon-zest:3;oil:10;salt:2;black-pepper:1', [
    '@broth erhitzen und heiß halten. @onion fein würfeln, @zucchini in kleine Würfel schneiden und @hard-cheese reiben.',
    '@oil erhitzen und Zwiebel 4 Minuten glasig dünsten. @risotto 1 Minute mitrösten, dann nach und nach heiße Brühe zugießen.',
    'Reis unter häufigem Rühren 18 bis 22 Minuten bissfest garen. Zucchini nach 10 Minuten zufügen. Immer erst neue Brühe angießen, wenn die vorherige aufgenommen wurde.',
    'Topf vom Herd nehmen, @butter, Käse, @lemon und @lemon-zest einrühren. Mit @salt und @black-pepper abschmecken und 2 Minuten ruhen lassen.'], 'Zucchini lemon risotto', flavors='zitronig,cremig')
add('Cremige Polenta mit Pilzragout', 'Italien', 40, 25, 'other', 'polenta', 'mushroom',
    'polenta:150;mushroom:400;onion:100;garlic:10;broth:600;milk:200;butter:20;hard-cheese:50;oil:15;thyme:2;parsley:10;salt:3;black-pepper:1', [
    'Zwei Drittel von @broth mit @milk aufkochen. @polenta unter Rühren einrieseln lassen und bei kleiner Hitze nach Packungsangabe garen; bei Bedarf Wasser ergänzen.',
    '@mushroom vierteln, @onion und @garlic hacken. @oil erhitzen und Pilze 7 Minuten kräftig braten, dann Zwiebel und Knoblauch 4 Minuten mitbraten.',
    'Übrige Brühe und @thyme zufügen und 6 Minuten einkochen lassen. Mit einem Teil von @salt und @black-pepper würzen.',
    '@butter und geriebenen @hard-cheese unter die Polenta rühren, mit restlichem Salz und Pfeffer abschmecken. Pilzragout daraufgeben und mit @parsley bestreuen.'], 'Polenta mushrooms', flavors='cremig,erdig')
add('Minestrone mit weißen Bohnen und Nudeln', 'Italien', 45, 25, 'pasta', 'gemüsesuppe', 'white-bean',
    'white-bean:300;pasta-small:100;carrot:150;celery-stalk:100;zucchini:200;onion:100;garlic:10;tinned-tomato:400;broth:700;oil:20;oregano:2;basil:10;salt:3;black-pepper:1', [
    '@onion und @garlic hacken, @carrot, @celery-stalk und @zucchini klein würfeln. @white-bean abspülen und abtropfen lassen.',
    '@oil erhitzen und Zwiebel, Karotte und Sellerie 6 Minuten dünsten. Knoblauch, @tinned-tomato, @broth und @oregano zufügen und 12 Minuten köcheln.',
    'Zucchini und @pasta-small zugeben und nach Nudel-Packungsangabe etwa 10 Minuten garen. Bohnen während der letzten 5 Minuten mitgaren.',
    'Mit @salt und @black-pepper abschmecken und mit @basil servieren. Nach Wunsch mit etwas heißem Wasser verdünnen.'], 'Minestrone', categories='soup', method='köcheln', cost='low')
add('Panzanella mit weißen Bohnen', 'Italien', 30, 20, 'bread', 'brotsalat', 'tomato',
    'bread:180;white-bean:250;tomato:350;cucumber:200;red-onion:80;olive:50;oil:25;vinegar:20;basil:15;salt:3;black-pepper:1', [
    'Backofen auf 190 °C Ober-/Unterhitze vorheizen. @bread würfeln, mit wenig @oil mischen und 8 Minuten rösten.',
    '@tomato und @cucumber würfeln, @red-onion fein schneiden. @white-bean abspülen und mit Gemüse und @olive in eine große Schüssel geben.',
    '@vinegar mit restlichem Öl, @salt und @black-pepper verrühren und unter den Salat mischen.',
    'Brot und gezupften @basil unterheben. 10 Minuten ziehen lassen und zeitnah servieren, damit das Brot noch Struktur hat.'], 'Panzanella', categories='salad', method='rösten und mischen', flavors='frisch,fruchtig', cost='low')
add('Saltimbocca mit Rosmarinkartoffeln', 'Italien', 45, 25, 'potato', 'schnitzel', 'veal',
    'veal:300;prosciutto:60;sage:6;potato:500;rosemary:4;butter:20;oil:20;broth:100;lemon:15;flour:15;salt:3;black-pepper:1', [
    'Backofen auf 210 °C Ober-/Unterhitze vorheizen. @potato in kleine Spalten schneiden, mit @oil, @rosemary und etwas @salt mischen und 30 bis 35 Minuten backen.',
    '@veal flach klopfen. Jeweils mit @prosciutto und @sage belegen und mit Zahnstochern fixieren. Unterseiten leicht mit @flour bestäuben und mit @black-pepper würzen.',
    '@butter in einer Pfanne erhitzen. Schnitzel zuerst auf der Fleischseite 3 Minuten, dann vorsichtig auf der belegten Seite 2 Minuten braten, vollständig durchgaren und warm stellen.',
    'Bratensatz mit @broth und @lemon lösen und 3 Minuten einkochen. Mit restlichem Salz abschmecken, Zahnstocher entfernen und alles gemeinsam servieren.'], 'Saltimbocca', cost='high')
add('Ribollita – toskanischer Bohnen-Broteintopf', 'Italien', 55, 25, 'bread', 'eintopf', 'white-bean',
    'white-bean:400;kale:250;carrot:150;celery-stalk:100;onion:100;garlic:10;tinned-tomato:300;broth:650;bread:180;oil:25;thyme:2;salt:3;black-pepper:1', [
    '@onion und @garlic hacken, @carrot und @celery-stalk würfeln. @kale von harten Stielen befreien und fein schneiden. @white-bean abspülen.',
    '@oil erhitzen und Zwiebel, Karotte und Sellerie 6 Minuten dünsten. Knoblauch, @tinned-tomato, @broth und @thyme zufügen und 10 Minuten köcheln.',
    'Grünkohl und Bohnen zugeben und 15 Minuten weich garen. Einen Teil der Bohnen im Topf zerdrücken.',
    '@bread würfeln und 5 Minuten in der Suppe aufweichen lassen. Mit @salt und @black-pepper abschmecken und heiß servieren.'], 'Ribollita', categories='stew,soup', method='köcheln', cost='low')


# 30 further dinners: France 6, Greece 5, Turkey 5, Mexico 5, Levant 4,
# Morocco 2, Portugal 1, Ethiopia 1 and USA 1.
add('Hähnchen auf provenzalische Art', 'Frankreich', 60, 25, 'potato', 'schmorgericht', 'chicken-thigh',
    'chicken-thigh:400;potato:500;tomato:300;onion:150;garlic:15;olive:60;broth:250;oil:25;thyme:3;salt:3;black-pepper:1', [
    'Backofen auf 200 °C Ober-/Unterhitze vorheizen. @potato in Spalten schneiden, mit etwas @oil und @salt mischen und 35 bis 40 Minuten backen.',
    '@chicken-thigh trocken tupfen, grob zerteilen und im übrigen Öl in einer großen Pfanne 7 Minuten anbraten. @onion in Spalten und @garlic fein schneiden und 4 Minuten mitbraten.',
    'Gewürfelte @tomato, @olive, @broth und @thyme zufügen und zugedeckt 25 Minuten sanft schmoren.',
    'Hähnchen im Kern mindestens 70 °C für 2 Minuten erreichen lassen. Mit restlichem Salz und @black-pepper abschmecken und mit Ofenkartoffeln servieren.'], 'Poulet provençal', method='schmoren und backen')
add('Kartoffel-Lauch-Tarte', 'Frankreich', 95, 30, 'potato', 'tarte', 'leek',
    'flour:180;butter:90;egg:150;potato:300;leek:300;cream:150;emmental:60;nutmeg:1;salt:4;black-pepper:1', [
    '@flour mit zwei Dritteln von kalter @butter, einem Drittel von @egg, etwas @salt und wenig kaltem Wasser rasch zu einem Teig verkneten. Abgedeckt 25 Minuten kalt stellen.',
    '@potato schälen, dünn hobeln und 5 Minuten vorkochen. @leek waschen, in Ringe schneiden und in restlicher Butter 6 Minuten dünsten.',
    'Ofen auf 190 °C Ober-/Unterhitze vorheizen. Teig ausrollen, eine kleine Tarteform auslegen und den Boden mehrfach einstechen. 10 Minuten vorbacken.',
    'Übriges Ei mit @cream, geriebenem @emmental, @nutmeg, restlichem Salz und @black-pepper verquirlen. Kartoffeln und Lauch auf dem Boden verteilen und den Guss darübergeben.',
    '35 bis 40 Minuten backen, bis die Füllung vollständig gestockt und die Oberfläche goldbraun ist. 5 Minuten ruhen lassen.'], 'Potato leek tart', categories='casserole', method='backen')
add('Warmer Linsensalat mit Ziegenkäse', 'Frankreich', 45, 25, 'none', 'salat', 'lentil-brown',
    'lentil-brown:180;goat-cheese:120;carrot:150;celery-stalk:100;red-onion:80;tomato:200;mustard:20;vinegar:20;oil:25;parsley:15;salt:3;black-pepper:1', [
    '@lentil-brown abspülen und in reichlich Wasser 25 bis 35 Minuten bissfest kochen. @carrot klein würfeln und die letzten 8 Minuten mitgaren.',
    '@celery-stalk und @red-onion fein schneiden, @tomato würfeln. @mustard, @vinegar und @oil mit @salt und @black-pepper verrühren.',
    'Linsen und Karotten abgießen und noch warm mit dem Dressing und dem rohen Gemüse mischen.',
    '@goat-cheese in Stücke schneiden und mit @parsley auf dem Salat verteilen.'], 'French lentil goat cheese salad', categories='salad', method='kochen und mischen', flavors='säuerlich,erdig')
add('Boeuf Bourguignon mit Kartoffeln', 'Frankreich', 180, 35, 'potato', 'schmorgericht', 'beef-stew',
    'beef-stew:400;bacon:50;carrot:200;onion:180;mushroom:200;garlic:10;tomato-paste:25;red-wine:250;broth:350;potato:500;oil:20;flour:15;thyme:2;bay:1;salt:3;black-pepper:1', [
    '@beef-stew trocken tupfen, mit @flour bestäuben und in @oil portionsweise 8 Minuten kräftig anbraten. Herausnehmen.',
    'Gewürfelten @bacon, gehackte @onion und geschnittene @carrot 6 Minuten rösten. @garlic und @tomato-paste kurz mitbraten. @red-wine zugießen und 4 Minuten aufkochen.',
    'Fleisch, @broth, @thyme und @bay zufügen und zugedeckt etwa 130 Minuten sanft schmoren. @mushroom vierteln und in den letzten 25 Minuten mitgaren.',
    '@potato schälen und 20 Minuten garen. Lorbeer entfernen, Fleisch auf Zartheit prüfen und die Sauce mit @salt und @black-pepper abschmecken. Kartoffeln dazu servieren. Das Gericht enthält Wein; Alkohol wird durch Kochen nicht sicher vollständig entfernt.'], 'Boeuf bourguignon', method='schmoren', cost='high')
add('Bohnen-Cassoulet mit Hähnchen', 'Frankreich', 65, 25, 'none', 'eintopf', 'white-bean',
    'white-bean:400;chicken-thigh:350;carrot:150;celery-stalk:100;onion:150;garlic:12;tinned-tomato:300;broth:300;crumbs:35;oil:25;thyme:3;salt:3;black-pepper:1', [
    'Backofen auf 190 °C Ober-/Unterhitze vorheizen. @chicken-thigh grob zerteilen und in der Hälfte von @oil in einem ofenfesten Topf 7 Minuten bräunen.',
    '@onion, @carrot und @celery-stalk würfeln und 6 Minuten mitdünsten. @garlic hacken und kurz mitrösten.',
    'Abgespülte @white-bean, @tinned-tomato, @broth, @thyme, @salt und @black-pepper zufügen. Offen im Ofen 30 Minuten garen.',
    '@crumbs mit übrigem Öl mischen, auf dem Eintopf verteilen und weitere 10 Minuten goldbraun backen. Hähnchen im Kern mindestens 70 °C für 2 Minuten erreichen lassen.'], 'Chicken cassoulet', categories='stew', method='schmoren und backen')
add('Buchweizen-Galettes mit Pilzen und Spinat', 'Frankreich', 60, 35, 'none', 'galette', 'mushroom',
    'buckwheat:160;egg:100;milk:200;mushroom:300;spinach:200;onion:100;creme-fraiche:100;butter:20;rapeseed:10;salt:3;black-pepper:1', [
    '@buckwheat mit @egg, @milk, etwas @salt und schluckweise Wasser zu einem dünnflüssigen Pfannkuchenteig verrühren. 20 Minuten quellen lassen.',
    '@mushroom schneiden und @onion hacken. @butter erhitzen und beides 8 Minuten braten. @spinach 3 Minuten zusammenfallen lassen und @creme-fraiche einrühren. Mit restlichem Salz und @black-pepper würzen.',
    'Eine große beschichtete Pfanne dünn mit @rapeseed einfetten. Aus dem Teig nacheinander vier dünne Galettes backen, pro Seite etwa 2 Minuten.',
    'Die Pilz-Spinat-Füllung auf die Galettes verteilen, Ränder einklappen und heiß servieren.'], 'Buckwheat galette mushrooms', flavors='erdig,cremig')
add('Moussaka mit Auberginen und Kartoffeln', 'Griechenland', 100, 40, 'potato', 'auflauf', 'aubergine',
    'aubergine:500;potato:350;mince:300;onion:120;garlic:10;passata:400;milk:300;butter:25;flour:25;hard-cheese:50;oil:25;cinnamon:1;oregano:2;nutmeg:1;salt:4;black-pepper:1', [
    'Backofen auf 220 °C Ober-/Unterhitze vorheizen. @aubergine und @potato dünn schneiden, mit @oil bestreichen und auf zwei Blechen 20 Minuten vorgaren; Bleche nach der Hälfte der Zeit tauschen.',
    '@mince in einem Topf 6 Minuten krümelig braten. Gewürfelte @onion und @garlic 4 Minuten mitbraten. @passata, @cinnamon und @oregano zugeben und 15 Minuten köcheln. Mit einem Teil von @salt und @black-pepper würzen.',
    '@butter in einem zweiten Topf schmelzen und @flour einrühren. @milk nach und nach zugeben und 5 Minuten unter Rühren köcheln. Mit @nutmeg und restlichem Salz würzen.',
    'Kartoffeln, Auberginen und Hackragout in eine Auflaufform schichten. Béchamel und geriebenen @hard-cheese darauf verteilen.',
    'Bei 190 °C 35 bis 40 Minuten backen, bis die Kartoffeln weich sind. Vor dem Anschneiden 10 Minuten ruhen lassen.'], 'Moussaka', categories='casserole', method='backen und köcheln')
add('Spanakorizo – griechischer Spinatreis', 'Griechenland', 35, 18, 'rice', 'reisgericht', 'spinach',
    'rice:170;spinach:400;onion:150;spring-onion:50;broth:450;oil:25;lemon:30;dill:15;feta:100;salt:2;black-pepper:1', [
    '@onion würfeln und @spring-onion in Ringe schneiden. @spinach gründlich waschen und grob schneiden.',
    '@oil erhitzen und beide Zwiebelsorten 5 Minuten dünsten. @rice kurz mitrösten und @broth zugießen.',
    'Zugedeckt 10 Minuten sanft köcheln. Spinat portionsweise unterheben und weitere 8 bis 10 Minuten garen, bis der Reis weich ist; bei Bedarf Wasser ergänzen.',
    '@lemon und @dill unterrühren, mit @salt und @black-pepper abschmecken und zerbröselten @feta darübergeben.'], 'Spanakorizo', flavors='frisch,zitronig', cost='low')
add('Hähnchen-Gyros mit Tzatziki und Fladenbrot', 'Griechenland', 55, 25, 'bread', 'gyros', 'chicken',
    'chicken:350;pita:180;yogurt:200;cucumber:250;tomato:200;red-onion:80;garlic:12;lemon:25;oil:20;oregano:3;paprika:3;cumin:2;salt:4;black-pepper:1', [
    '@chicken in Streifen schneiden und mit @oil, der Hälfte von @lemon, @oregano, @paprika, @cumin sowie etwas @salt und @black-pepper mischen. 25 Minuten im Kühlschrank marinieren.',
    'Die Hälfte von @cucumber grob reiben, ausdrücken und mit @yogurt, geriebenem @garlic, restlichem Zitronensaft und etwas Salz zu Tzatziki verrühren.',
    'Übrige Gurke und @tomato schneiden, @red-onion dünn hobeln. @pita nach Packungsangabe erwärmen.',
    'Hähnchen in einer heißen Pfanne portionsweise 7 bis 9 Minuten braten. Im Kern mindestens 70 °C für 2 Minuten erreichen lassen und mit Brot, Tzatziki und Gemüse servieren.'], 'Chicken gyros tzatziki')
add('Gemista – gefüllte Tomaten mit Kräuterreis', 'Griechenland', 80, 25, 'rice', 'ofengericht', 'tomato',
    'tomato:700;rice:150;onion:120;zucchini:150;garlic:10;parsley:15;mint:10;oil:30;broth:250;potato:300;salt:4;black-pepper:1', [
    'Von großen @tomato Deckel abschneiden und das Fruchtfleisch vorsichtig aushöhlen. Fruchtfleisch hacken. @onion und @garlic fein schneiden, @zucchini reiben.',
    'Die Hälfte von @oil erhitzen und Zwiebel, Knoblauch und Zucchini 5 Minuten dünsten. @rice und Tomatenfruchtfleisch zufügen, mit der Hälfte von @broth 8 Minuten vorgaren.',
    'Backofen auf 190 °C Ober-/Unterhitze vorheizen. @parsley und @mint hacken, unter die Füllung mischen und mit etwas @salt und @black-pepper würzen. Tomaten locker füllen und Deckel auflegen.',
    '@potato in kleine Spalten schneiden und mit Tomaten in eine Form setzen. Restliche Brühe, Öl und Salz zufügen. Zugedeckt 35 Minuten und offen weitere 15 Minuten backen, bis Reis und Kartoffeln weich sind.'], 'Gemista tomatoes', method='füllen und backen', cost='low')
add('Gigantes Plaki mit Brot', 'Griechenland', 65, 20, 'bread', 'bohnenauflauf', 'white-bean',
    'white-bean:450;passata:500;onion:150;carrot:150;celery-stalk:100;garlic:12;oil:30;oregano:3;parsley:15;bread:140;salt:3;black-pepper:1', [
    'Backofen auf 190 °C Ober-/Unterhitze vorheizen. @white-bean abspülen und abtropfen lassen. Für dieses Gericht möglichst große weiße Bohnen verwenden.',
    '@onion, @carrot und @celery-stalk würfeln, @garlic hacken. @oil erhitzen und das Gemüse 7 Minuten dünsten.',
    '@passata und @oregano zufügen, mit @salt und @black-pepper würzen und 5 Minuten köcheln. Bohnen unterheben und in eine Auflaufform füllen.',
    '35 bis 40 Minuten offen backen; bei Bedarf etwas heißes Wasser zufügen. Mit @parsley bestreuen und @bread dazu reichen.'], 'Gigantes plaki', categories='casserole', method='backen', cost='low')
add('Türkische Köfte mit Kräuterbulgur', 'Türkei', 45, 30, 'bulgur', 'köfte', 'mince',
    'mince:300;bulgur:150;onion:150;tomato:200;tomato-paste:20;parsley:20;cumin:3;paprika:3;oil:20;broth:350;yogurt:100;salt:4;black-pepper:1', [
    '@mince mit der Hälfte der fein gehackten @onion und @parsley, @cumin, @paprika sowie etwas @salt und @black-pepper verkneten. Acht längliche Köfte formen.',
    'Übrige Zwiebel in der Hälfte von @oil 4 Minuten dünsten. @tomato-paste und gewürfelte @tomato zugeben, @bulgur einrühren und @broth angießen.',
    'Zugedeckt nach Bulgur-Packungsangabe etwa 12 Minuten sanft garen und 5 Minuten quellen lassen.',
    'Köfte im übrigen Öl rundherum 10 bis 12 Minuten braten, bis im Kern mindestens 70 °C für 2 Minuten erreicht sind. Bulgur mit restlichem Salz, Pfeffer und Petersilie würzen und @yogurt dazu reichen.'], 'Turkish kofte bulgur')
add('Imam Bayildi mit Reis', 'Türkei', 80, 25, 'rice', 'gefülltes gemüse', 'aubergine',
    'aubergine:600;onion:250;tomato:350;garlic:15;rice:140;oil:40;parsley:15;lemon:20;sugar:5;salt:4;black-pepper:1', [
    'Backofen auf 200 °C Ober-/Unterhitze vorheizen. @aubergine längs halbieren, Fruchtfleisch rautenförmig einschneiden und mit der Hälfte von @oil bestreichen. 25 Minuten vorbacken.',
    '@onion in Streifen schneiden und @garlic hacken. Im übrigen Öl 10 Minuten weich dünsten. Gewürfelte @tomato, @sugar und einen Teil von @salt und @black-pepper zugeben und 10 Minuten köcheln.',
    'Auberginenfruchtfleisch leicht eindrücken, Tomaten-Zwiebel-Mischung darauf verteilen und wenig Wasser in die Form gießen. Weitere 25 Minuten backen.',
    '@rice parallel garen. Auberginen mit @lemon, restlichem Salz, Pfeffer und @parsley abschmecken und mit Reis servieren.'], 'Imam bayildi', method='füllen und backen', cost='low')
add('Etli Nohut mit Reis', 'Türkei', 115, 20, 'rice', 'eintopf', 'chickpea',
    'beef-stew:300;chickpea:350;rice:140;onion:150;pepper:150;tomato-paste:35;tinned-tomato:250;broth:500;oil:20;paprika:4;cumin:2;salt:3;black-pepper:1', [
    '@beef-stew in kleine Würfel schneiden. @onion hacken und @pepper würfeln. @oil erhitzen und das Fleisch 6 Minuten anbraten.',
    'Zwiebel und Paprika 5 Minuten mitdünsten. @tomato-paste, @paprika und @cumin kurz mitrösten und @tinned-tomato sowie @broth zugießen.',
    'Zugedeckt 75 Minuten sanft schmoren. Abgespülte @chickpea zugeben und weitere 15 Minuten köcheln, bis das Fleisch zart ist.',
    '@rice nach Packungsangabe garen. Eintopf mit @salt und @black-pepper würzen und zum Reis servieren.'], 'Etli nohut', categories='stew', method='schmoren')
add('Lahmacun mit frischem Salat', 'Türkei', 90, 40, 'bread', 'fladen', 'mince',
    'flour:250;yeast:4;mince:200;tomato:250;pepper:150;onion:100;garlic:10;tomato-paste:30;parsley:20;lettuce:150;lemon:25;oil:15;paprika:3;salt:4;black-pepper:1', [
    '@flour mit @yeast, etwas @salt, der Hälfte von @oil und gut der halben Mehlmenge lauwarmem Wasser zu einem weichen Teig kneten. Zugedeckt 45 Minuten gehen lassen.',
    'Die Hälfte von @tomato mit @pepper, @onion und @garlic sehr fein hacken und überschüssigen Saft abgießen. Mit @mince, @tomato-paste, @paprika, der Hälfte von @parsley, restlichem Öl sowie etwas Salz und @black-pepper mischen.',
    'Ofen samt Blech auf 240 °C Ober-/Unterhitze vorheizen. Teig zu vier sehr dünnen Fladen ausrollen und die Hackmasse dünn bis zum Rand darauf verstreichen.',
    'Fladen nacheinander oder auf zwei Blechen mit Blechtausch 8 bis 10 Minuten backen. Hackbelag vollständig durchgaren. @lettuce, restliche Tomaten und Petersilie schneiden, mit @lemon und restlichem Salz mischen und dazu reichen.'], 'Lahmacun', method='backen')
add('Börek mit Spinat und Feta', 'Türkei', 60, 25, 'bread', 'börek', 'spinach',
    'filo:200;spinach:400;feta:180;onion:120;egg:50;yogurt:100;oil:25;sesame:8;salt:2;black-pepper:1', [
    '@onion fein würfeln und in einem Drittel von @oil 5 Minuten dünsten. @spinach 3 Minuten zusammenfallen lassen, gut ausdrücken und abkühlen lassen.',
    '@feta zerbröseln und mit Spinat, @salt und @black-pepper mischen. @egg, @yogurt und übriges Öl verquirlen.',
    'Backofen auf 190 °C Ober-/Unterhitze vorheizen. @filo in einer Form lagenweise auslegen, jede Lage dünn mit dem Guss bestreichen und dazwischen die Füllung verteilen.',
    'Mit Teig und restlichem Guss abschließen, @sesame aufstreuen und 30 bis 35 Minuten goldbraun backen. Vor dem Anschneiden 5 Minuten ruhen lassen.'], 'Spinach feta borek', method='backen')
add('Bohnen-Enchiladas aus dem Ofen', 'Mexiko', 50, 25, 'bread', 'enchiladas', 'black-bean',
    'tortilla:180;black-bean:350;corn:100;pepper:180;onion:120;passata:450;garlic:10;emmental:100;oil:20;cumin:3;smoked-paprika:3;chili-flake:1;salt:3;coriander:10', [
    'Backofen auf 200 °C Ober-/Unterhitze vorheizen. @onion und @garlic hacken, @pepper würfeln. @black-bean und @corn abspülen und abtropfen lassen.',
    '@oil erhitzen und Zwiebel und Paprika 6 Minuten braten. Die Hälfte des Knoblauchs, @cumin, Bohnen und Mais zugeben und 4 Minuten erhitzen; mit etwas @salt würzen.',
    '@passata mit restlichem Knoblauch, @smoked-paprika, @chili-flake und restlichem Salz 8 Minuten köcheln. @tortilla kurz erwärmen, füllen, aufrollen und mit der Naht nach unten in eine Form legen.',
    'Sauce darübergeben, @emmental reiben und darauf verteilen. 20 Minuten backen und mit @coriander servieren.'], 'Black bean enchiladas', method='füllen und backen')
add('Hähnchen-Fajitas mit Paprika', 'Mexiko', 35, 25, 'bread', 'fajitas', 'chicken',
    'chicken:350;tortilla:180;pepper:300;onion:180;lime:30;oil:20;cumin:3;smoked-paprika:3;yogurt:100;tomato:200;coriander:10;salt:3;black-pepper:1', [
    '@chicken, @pepper und @onion in dünne Streifen schneiden. Fleisch mit der Hälfte von @lime, @cumin, @smoked-paprika sowie einem Teil von @salt und @black-pepper mischen.',
    '@oil in einer großen Pfanne erhitzen und Hähnchen 5 Minuten anbraten. Paprika und Zwiebel 7 Minuten mitbraten; Fleisch im Kern mindestens 70 °C für 2 Minuten erreichen lassen.',
    '@tomato fein würfeln und mit restlichem Limettensaft, Salz, Pfeffer und @coriander mischen. @tortilla nach Packungsangabe erwärmen.',
    'Warme Tortillas mit Hähnchen-Paprika-Mischung füllen. Tomatensalsa und @yogurt separat dazu reichen.'], 'Chicken fajitas')
add('Pozole mit Hähnchen und Mais', 'Mexiko', 60, 25, 'none', 'eintopf', 'hominy',
    'chicken-thigh:350;hominy:400;onion:150;garlic:12;passata:300;broth:700;smoked-paprika:4;cumin:3;oregano:2;chili-flake:2;cabbage:120;lime:30;rapeseed:15;coriander:10;salt:2', [
    '@onion und @garlic hacken. @rapeseed in einem Topf erhitzen und Zwiebel 5 Minuten dünsten. Knoblauch, @smoked-paprika, @cumin, @oregano und @chili-flake kurz mitrösten.',
    '@passata und @broth zugießen und @chicken-thigh einlegen. 25 Minuten sanft köcheln, bis das Hähnchen mindestens 70 °C im Kern für 2 Minuten erreicht.',
    'Fleisch herausheben und zerpflücken. Zusammen mit abgespültem @hominy in den Topf geben und weitere 10 Minuten köcheln.',
    '@cabbage sehr fein schneiden. Suppe mit @salt und @lime würzen und mit frischem Kohl sowie @coriander servieren.'], 'Chicken pozole', categories='stew,soup', method='köcheln')
add('Chilaquiles mit Ei und Tomatensalsa', 'Mexiko', 35, 25, 'bread', 'tortillapfanne', 'tortilla',
    'tortilla:180;egg:150;tinned-tomato:400;onion:100;garlic:10;chili:5;feta:60;yogurt:80;rapeseed:20;coriander:10;lime:20;salt:3', [
    'Backofen auf 200 °C Ober-/Unterhitze vorheizen. @tortilla in Dreiecke schneiden, mit der Hälfte von @rapeseed mischen und 10 Minuten knusprig backen.',
    '@onion, @garlic und @chili hacken und in etwas restlichem Öl 4 Minuten anschwitzen. @tinned-tomato und @salt zufügen und 10 Minuten köcheln, dann mit @lime abschmecken.',
    '@egg im übrigen Öl zu vollständig gestockten Spiegeleiern braten. Tortillastücke erst unmittelbar vor dem Essen 1 Minute in der heißen Salsa wenden.',
    'Mit Eiern, zerbröseltem @feta, @yogurt und @coriander anrichten.'], 'Chilaquiles eggs')
add('Süßkartoffel-Burrito-Bowl', 'Mexiko', 45, 25, 'rice', 'bowl', 'sweet-potato',
    'sweet-potato:350;rice:130;black-bean:250;corn:120;tomato:200;red-onion:60;yogurt:100;lime:30;oil:20;cumin:3;smoked-paprika:3;coriander:10;salt:3', [
    'Backofen auf 210 °C Ober-/Unterhitze vorheizen. @sweet-potato würfeln und mit @oil, @cumin, @smoked-paprika sowie einem Teil von @salt mischen. 25 Minuten backen.',
    '@rice garen. @black-bean und @corn abspülen und mit etwas Wasser 5 Minuten erhitzen, dann abtropfen lassen.',
    '@tomato und @red-onion fein würfeln. Mit der Hälfte von @lime, restlichem Salz und @coriander zu Salsa mischen. Restlichen Limettensaft mit @yogurt verrühren.',
    'Reis, Süßkartoffeln, Bohnen, Mais und Salsa in Schalen anrichten und den Joghurt darübergeben.'], 'Sweet potato burrito bowl')
add('Mujaddara mit Röstzwiebeln und Joghurt', 'Levante', 50, 25, 'rice', 'linsenreis', 'lentil-brown',
    'lentil-brown:140;rice:130;onion:350;yogurt:150;oil:30;cumin:3;cinnamon:1;parsley:10;salt:4;black-pepper:1', [
    '@lentil-brown abspülen und in reichlich Wasser 18 Minuten vorkochen. @onion in dünne Halbringe schneiden.',
    '@oil in einer großen Pfanne erhitzen und Zwiebeln bei mittlerer Hitze 20 bis 25 Minuten goldbraun braten. Häufig umrühren und nicht verbrennen lassen.',
    'Linsen abgießen, mit @rice, @cumin, @cinnamon, etwas @salt und @black-pepper in einen Topf geben. Mit der doppelten Reis-Volumenmenge heißem Wasser auffüllen und zugedeckt 15 Minuten garen; nach Bedarf Wasser ergänzen.',
    'Die Hälfte der Zwiebeln unterheben und 5 Minuten ruhen lassen. Mit restlichen Zwiebeln, @yogurt, @parsley und restlichem Salz servieren.'], 'Mujaddara', method='kochen und langsam braten', cost='low')
add('Fatteh mit Kichererbsen und Joghurt', 'Levante', 30, 20, 'bread', 'schichtgericht', 'chickpea',
    'chickpea:400;pita:180;yogurt:250;tahini:35;garlic:10;lemon:25;oil:20;cumin:3;paprika:2;parsley:15;almond:20;salt:3', [
    'Backofen auf 190 °C Ober-/Unterhitze vorheizen. @pita in Stücke zupfen, mit der Hälfte von @oil mischen und 8 Minuten knusprig backen.',
    '@chickpea abspülen und mit wenig Wasser, @cumin und einem Teil von @salt 5 Minuten erhitzen, dann abtropfen lassen.',
    '@yogurt mit @tahini, geriebenem @garlic, @lemon und restlichem Salz verrühren. @almond im restlichen Öl 2 Minuten leicht rösten; @paprika zuletzt kurz einrühren.',
    'Brot, warme Kichererbsen und Joghurtsauce erst unmittelbar vor dem Essen in Schalen schichten. Mandelölmischung und @parsley darauf verteilen.'], 'Chickpea fatteh', flavors='cremig,zitronig')
add('Ofenfalafel mit Tahini-Salat und Fladenbrot', 'Levante', 555, 35, 'bread', 'falafel', 'chickpea-dry',
    'chickpea-dry:200;onion:100;garlic:12;parsley:30;coriander:20;cumin:4;flour:20;tahini:40;lemon:30;cucumber:200;tomato:200;pita:160;oil:25;salt:4', [
    '@chickpea-dry in reichlich kaltem Wasser 8 Stunden im Kühlschrank einweichen, danach abgießen und gründlich abspülen. Für Falafel keine gekochten Dosen-Kichererbsen verwenden.',
    'Eingeweichte Kichererbsen mit @onion, @garlic, @parsley, @coriander, @cumin, @flour und einem Teil von @salt fein zerkleinern. Die Masse soll körnig formbar sein, nicht cremig.',
    'Backofen auf 200 °C Ober-/Unterhitze vorheizen. Aus der Masse 12 flache Taler formen, auf ein Blech legen und mit @oil bestreichen. 30 bis 35 Minuten backen, nach 15 Minuten wenden; bis in die Mitte vollständig durchgaren.',
    '@tahini mit @lemon, restlichem Salz und kaltem Wasser zu einem fließenden Dressing rühren. @cucumber und @tomato würfeln. @pita erwärmen und alles zusammen servieren.'], 'Falafel tahini salad', method='einweichen und backen')
add('Shish Taouk mit Reis und Gurkenjoghurt', 'Levante', 75, 25, 'rice', 'hähnchenspieße', 'chicken',
    'chicken:350;rice:150;yogurt:200;cucumber:250;garlic:12;lemon:30;tomato-paste:20;oil:15;paprika:3;cumin:2;parsley:10;salt:4;black-pepper:1', [
    '@chicken in gleichmäßige Würfel schneiden. Mit der Hälfte von @yogurt und @garlic, @lemon, @tomato-paste, @oil, @paprika, @cumin und einem Teil von @salt und @black-pepper mischen. 40 Minuten im Kühlschrank marinieren.',
    '@rice garen. @cucumber fein reiben und ausdrücken. Mit restlichem Joghurt, Knoblauch, Salz, Pfeffer und @parsley verrühren.',
    'Hähnchenwürfel auf Metallspieße stecken und in einer großen Grillpfanne unter regelmäßigem Wenden 12 bis 15 Minuten vollständig garen.',
    'Mit einem Thermometer prüfen: mindestens 70 °C für 2 Minuten im Kern der dicksten Stücke. Mit Reis und Gurkenjoghurt servieren; rohe Marinade nicht als Sauce verwenden.'], 'Shish taouk', method='marinieren und braten')
add('Kichererbsen-Aprikosen-Tajine mit Couscous', 'Marokko', 50, 20, 'couscous', 'tajine', 'chickpea',
    'chickpea:350;carrot:250;sweet-potato:250;onion:150;apricot:60;tinned-tomato:300;broth:250;couscous:140;oil:20;cumin:3;cinnamon:2;ginger:10;coriander:10;salt:3', [
    '@onion würfeln, @ginger hacken, @carrot und @sweet-potato in gleichmäßige Stücke schneiden. @apricot halbieren.',
    '@oil in einem schweren Topf erhitzen. Zwiebel und Ingwer 5 Minuten dünsten, @cumin und @cinnamon kurz mitrösten.',
    'Gemüse, @tinned-tomato, die Hälfte von @broth und @salt zufügen und zugedeckt 20 Minuten sanft garen. Abgespülte @chickpea und Aprikosen weitere 10 Minuten mitgaren.',
    '@couscous mit der restlichen kochenden Brühe übergießen und nach Packungsangabe quellen lassen; nötigenfalls heißes Wasser ergänzen. Mit @coriander zur Tajine servieren.'], 'Chickpea apricot tagine', method='schmoren')
add('Chermoula-Fisch mit Kartoffeln', 'Marokko', 60, 25, 'potato', 'ofengericht', 'cod',
    'cod:350;potato:500;pepper:200;tomato:250;garlic:12;lemon:35;oil:30;cumin:3;paprika:3;coriander:20;parsley:15;salt:4;black-pepper:1', [
    '@garlic, @coriander und @parsley fein hacken und mit @lemon, @oil, @cumin, @paprika sowie etwas @salt und @black-pepper zur Chermoula verrühren.',
    'Backofen auf 200 °C Ober-/Unterhitze vorheizen. @potato in dünne Scheiben schneiden und 8 Minuten vorkochen. @pepper und @tomato schneiden.',
    'Kartoffeln, Paprika und Tomaten mit der Hälfte der Chermoula und restlichem Salz in eine Form geben. 20 Minuten backen.',
    '@cod auf Gräten prüfen, mit restlicher Chermoula bestreichen und auf das Gemüse legen. Weitere 12 bis 15 Minuten backen, bis Fisch und Kartoffeln vollständig gegart sind.'], 'Chermoula fish', method='backen')
add('Bacalhau à Brás nach Hausart', 'Portugal', 40, 30, 'potato', 'fischpfanne', 'cod',
    'cod:300;potato:450;egg:150;onion:200;garlic:10;olive:50;oil:30;parsley:15;salt:3;black-pepper:1', [
    'Für diese alltagstaugliche Version frischen @cod statt entsalztem Stockfisch verwenden. Fisch 6 bis 8 Minuten in knapp siedendem Wasser vollständig garen und in Stücke zupfen.',
    '@potato schälen und in sehr feine Stifte schneiden. In der Hälfte von @oil in einer großen beschichteten Pfanne etwa 12 bis 15 Minuten goldbraun und weich braten.',
    '@onion in feine Streifen schneiden und mit gehacktem @garlic im restlichen Öl in einer zweiten Pfanne 8 Minuten dünsten. Fisch und Kartoffeln zufügen.',
    '@egg verquirlen und unter Rühren zur Fischmischung geben. Sanft, aber vollständig stocken lassen. Mit @salt, @black-pepper, @olive und @parsley servieren.'], 'Bacalhau à Brás')
add('Misir Wot mit Reis', 'Äthiopien', 45, 22, 'rice', 'linseneintopf', 'lentil-red',
    'lentil-red:200;rice:130;onion:250;garlic:12;ginger:12;tomato-paste:35;tinned-tomato:200;broth:450;rapeseed:25;paprika:5;chili-flake:2;cumin:2;coriander-ground:2;cinnamon:1;salt:3;lemon:20', [
    '@onion sehr fein hacken und ohne Öl mit einem kleinen Schluck Wasser bei mittlerer Hitze 8 Minuten weich dünsten. @garlic und @ginger hacken.',
    '@rapeseed, Knoblauch und Ingwer zufügen und 3 Minuten braten. @paprika, @chili-flake, @cumin, @coriander-ground und @cinnamon kurz mitrösten; diese Mischung ersetzt hier Berbere.',
    '@tomato-paste, @tinned-tomato, abgespülte @lentil-red und @broth zugeben und 20 Minuten weich köcheln. Regelmäßig rühren und nach Bedarf Wasser zufügen.',
    '@rice parallel garen. Linsen mit @salt und @lemon abschmecken und mit Reis servieren.'], 'Misir wot', categories='stew', method='köcheln', cost='low')
add('Jambalaya mit Hähnchen und Paprika', 'USA – Louisiana', 50, 25, 'rice', 'reistopf', 'chicken',
    'chicken:350;rice:180;pepper:250;celery-stalk:100;onion:150;garlic:12;tinned-tomato:300;broth:500;rapeseed:20;smoked-paprika:4;thyme:2;oregano:2;chili-flake:1;parsley:10;salt:3', [
    '@chicken würfeln. @pepper, @celery-stalk und @onion klein schneiden, @garlic hacken.',
    '@rapeseed in einem breiten Topf erhitzen und Hähnchen 5 Minuten anbraten. Gemüse 6 Minuten mitdünsten.',
    '@smoked-paprika, @thyme, @oregano, @chili-flake und @rice zufügen und 1 Minute mitrösten. @tinned-tomato, @broth und @salt zugeben und aufkochen.',
    'Zugedeckt 18 bis 22 Minuten sanft garen, bis der Reis weich ist und das Hähnchen im Kern mindestens 70 °C für 2 Minuten erreicht hat. Bei Bedarf heißes Wasser ergänzen. 5 Minuten ruhen lassen und mit @parsley servieren.'], 'Chicken jambalaya')


# 10 desserts. Chilling, soaking and resting times are included, never dinner slots.
ingredient('cherry-juice', 'Sauerkirschsaft', 50, .3, 12, 0, unit='ml')
ingredient('pomegranate', 'Granatapfelsirup (Granatapfelsaft und Zucker)', 280, 0, 70, 0, unit='ml')
add('Vanille-Panna-cotta mit Himbeeren', 'Italien', 270, 15, 'none', 'dessert', 'cream',
    'cream:300;milk:200;sugar:60;agar:2;vanilla:4;raspberry:200;lemon:10', [
    '@cream, @milk, zwei Drittel von @sugar, @agar und @vanilla mit einem Schneebesen verrühren. Unter Rühren zum Kochen bringen und 2 Minuten sanft kochen. Die Gelierstärke des reinen Agar-Agar anhand der Packungsangabe für die Gesamtflüssigkeit prüfen.',
    'In vier hitzefeste Portionsgläser füllen, etwa 15 Minuten abkühlen lassen und mindestens 4 Stunden im Kühlschrank fest werden lassen.',
    '@raspberry mit restlichem Zucker und @lemon 3 Minuten erhitzen, pürieren und nach Wunsch durch ein Sieb streichen. Abkühlen lassen.',
    'Himbeersauce erst vor dem Servieren auf der gekühlten Panna cotta verteilen.'], 'Panna cotta raspberry', method='aufkochen und kühlen', flavors='vanillig,fruchtig', kind='dessert', servings=4)
add('Crema Catalana', 'Spanien', 210, 25, 'none', 'dessert', 'milk',
    'milk:500;yolk:80;sugar:90;starch:20;lemon-zest:3;cinnamon:1;vanilla:3', [
    '@milk mit @lemon-zest, @cinnamon und @vanilla aufkochen und vom Herd nehmen. @yolk mit zwei Dritteln von @sugar und @starch glatt rühren.',
    'Heiße Milch langsam unter ständigem Rühren zur Eigelbmischung geben. Alles zurück in den Topf gießen und bei geringer bis mittlerer Hitze unter Rühren auf 80 bis 85 °C erhitzen, bis die Creme deutlich andickt; nicht sprudelnd kochen.',
    'In vier flache hitzefeste Förmchen füllen, kurz abkühlen lassen und mindestens 2½ Stunden kalt stellen.',
    'Vor dem Servieren restlichen Zucker dünn aufstreuen und mit einem Küchenbrenner karamellisieren. Alternativ sehr kurz unter dem heißen Backofengrill bräunen und dabei ständig beobachten.'], 'Crema catalana', method='erhitzen, kühlen und karamellisieren', flavors='vanillig,karamellig', kind='dessert', servings=4)
add('Mousse au Chocolat ohne rohes Ei', 'Frankreich', 150, 20, 'none', 'dessert', 'chocolate',
    'chocolate:160;cream:300;vanilla:3', [
    '@chocolate klein hacken. Ein Drittel von @cream erhitzen, vom Herd nehmen und mit der Schokolade zu einer glatten Ganache verrühren. @vanilla zugeben.',
    'Die Schokoladenmischung auf handwarm abkühlen lassen, damit die später untergehobene Sahne nicht schmilzt.',
    'Übrige gut gekühlte Sahne steif schlagen. Zuerst ein Drittel mit der Ganache glatt rühren, dann den Rest vorsichtig unterheben.',
    'In vier Gläser füllen und mindestens 2 Stunden im Kühlschrank fest werden lassen. Die ausdrücklich beschriebene Schokolade ohne Milch-, Soja- und Nusszutaten wählen; das Rezept enthält Milch durch die Sahne.'], 'Chocolate mousse', method='schmelzen und kühlen', flavors='schokoladig,cremig', kind='dessert', servings=4)
add('Zitronen-Posset', 'Großbritannien', 210, 15, 'none', 'dessert', 'cream',
    'cream:350;sugar:70;lemon:50;lemon-zest:3;raspberry:120', [
    '@cream mit @sugar in einem ausreichend großen Topf aufkochen. Unter häufigem Rühren 3 Minuten sanft kochen und aufpassen, dass sie nicht überläuft.',
    'Vom Herd nehmen und @lemon sowie @lemon-zest einrühren. 10 Minuten abkühlen lassen.',
    'Auf vier kleine Gläser verteilen und mindestens 3 Stunden im Kühlschrank fest werden lassen. Die Säure der Zitrone bindet hier die Sahne.',
    'Vor dem Servieren mit gewaschenen @raspberry garnieren.'], 'Lemon posset', method='aufkochen und kühlen', flavors='zitronig,cremig', kind='dessert', servings=4)
add('Milchreis mit Zimt und Kirschen', 'Deutschland', 45, 15, 'rice', 'dessert', 'milk',
    'risotto:120;milk:600;cherry:250;sugar:45;cinnamon:2;vanilla:3;salt:1', [
    '@milk mit zwei Dritteln von @sugar, @vanilla und @salt aufkochen. @risotto einrühren und die Hitze auf niedrigste Stufe reduzieren.',
    'Zugedeckt unter regelmäßigem Rühren 25 bis 30 Minuten weich und cremig garen. Bei Bedarf etwas Milch oder Wasser ergänzen; auf den Topfboden achten.',
    '@cherry abtropfen lassen und in einem kleinen Topf mit wenig Wasser 3 Minuten erwärmen.',
    'Restlichen Zucker mit @cinnamon mischen. Milchreis auf vier Dessertschalen verteilen und mit Kirschen und Zimtzucker servieren.'], 'Rice pudding cherries', method='köcheln', flavors='vanillig,zimtig', kind='dessert', servings=4, cost='low')
add('Mango-Kokos-Klebreis', 'Thailand', 555, 20, 'rice', 'dessert', 'sticky-rice',
    'sticky-rice:160;coconut-milk:250;mango:300;sugar:45;salt:1;sesame:8', [
    '@sticky-rice gründlich spülen und in kaltem Wasser 8 Stunden im Kühlschrank einweichen. Danach abgießen.',
    'Reis in einem mit einem sauberen feuchten Tuch ausgelegten Dämpfeinsatz 25 bis 30 Minuten weich dämpfen. Währenddessen @coconut-milk mit @sugar und @salt unter Rühren erhitzen.',
    'Den heißen Reis mit etwa zwei Dritteln der warmen Kokossauce mischen und zugedeckt 15 Minuten quellen lassen.',
    '@mango in Scheiben schneiden. Klebreis auf vier kleine Teller geben, Mangoscheiben dazu anrichten und mit restlicher Kokossauce und @sesame servieren.'], 'Mango sticky rice', method='einweichen und dämpfen', flavors='fruchtig,kokos', kind='dessert', servings=4)
add('Rote Grütze mit gekochter Vanillesauce', 'Deutschland', 165, 25, 'none', 'dessert', 'berries',
    'berries:500;cherry-juice:250;sugar:70;starch:35;milk:350;yolk:40;vanilla:4', [
    'Für die Grütze @berries mit @cherry-juice und der Hälfte von @sugar aufkochen. Zwei Drittel von @starch mit kaltem Wasser glatt rühren, einrühren und 2 Minuten köcheln. Auf vier Schalen verteilen.',
    'Für die Sauce @milk mit @vanilla erhitzen. @yolk mit restlichem Zucker und restlicher Stärke glatt rühren und die heiße Milch langsam einrühren.',
    'Sauce unter ständigem Rühren bei geringer bis mittlerer Hitze auf 80 bis 85 °C erhitzen, bis sie leicht andickt; nicht sprudelnd kochen.',
    'Grütze und Sauce kurz abkühlen lassen und im Kühlschrank mindestens 2 Stunden kühlen. Sauce separat zur Grütze reichen.'], 'Rote Grütze vanilla sauce', method='aufkochen und kühlen', flavors='fruchtig,vanillig', kind='dessert', servings=4, cost='low')
add('Orangen-Quarkcreme im Glas', 'Deutschland', 45, 15, 'none', 'dessert', 'quark',
    'quark:350;cream:120;orange:300;sugar:35;vanilla:3', [
    '@orange filetieren und den dabei austretenden Saft auffangen. @quark mit @sugar, @vanilla und etwas Orangensaft glatt rühren.',
    '@cream steif schlagen und vorsichtig unter die Quarkmasse heben.',
    'Orangenfilets und Quarkcreme abwechselnd in vier Gläser schichten.',
    'Mindestens 30 Minuten im Kühlschrank durchziehen lassen und gekühlt servieren.'], 'Orange quark dessert', method='aufschlagen und kühlen', flavors='fruchtig,cremig', kind='dessert', servings=4, cost='low')
add('Gebackene Birnen mit Walnüssen und Honig', 'Deutschland', 45, 15, 'none', 'dessert', 'pear',
    'pear:500;walnut:50;honey:35;butter:20;cinnamon:1;yogurt:200', [
    'Backofen auf 180 °C Ober-/Unterhitze vorheizen. @pear längs halbieren und das Kerngehäuse entfernen. Mit der Schnittfläche nach oben in eine kleine Form setzen.',
    '@walnut grob hacken und mit @honey sowie @cinnamon mischen. In die Birnenmulden füllen und @butter in Flöckchen daraufgeben.',
    'Wenig Wasser in die Form gießen und Birnen 25 bis 30 Minuten backen, bis sie weich sind. Bei starkem Bräunen locker abdecken.',
    'Auf vier Dessertteller verteilen und lauwarm mit @yogurt servieren.'], 'Baked pears walnuts honey', method='backen', flavors='fruchtig,nussig', kind='dessert', servings=4)
add('Kokos-Chia-Pudding mit Ananas', 'International', 255, 15, 'none', 'dessert', 'chia',
    'chia:65;coconut-milk:200;oat-drink:250;pineapple:300;sugar:25;vanilla:3;coconut-grated:15', [
    '@coconut-milk mit @oat-drink, @sugar und @vanilla glatt rühren. @chia mit einem Schneebesen gründlich einrühren.',
    'Nach 10 Minuten nochmals sorgfältig umrühren, damit keine Klümpchen bleiben. Auf vier Gläser verteilen und mindestens 4 Stunden im Kühlschrank quellen lassen.',
    '@pineapple klein würfeln. @coconut-grated ohne zusätzliches Fett in einer kleinen Pfanne 1 bis 2 Minuten leicht rösten und abkühlen lassen.',
    'Ananas und Kokosraspeln kurz vor dem Servieren auf dem Pudding verteilen.'], 'Coconut chia pudding pineapple', method='quellen und kühlen', flavors='fruchtig,kokos', kind='dessert', servings=4)


# 10 starters, deliberately portioned for four and excluded from dinner planning.
add('Bruschetta mit Tomaten und Basilikum', 'Italien', 20, 15, 'bread', 'vorspeise', 'tomato',
    'bread:160;tomato:300;garlic:8;oil:20;basil:10;salt:2;black-pepper:0.5', [
    '@tomato fein würfeln und überschüssigen Saft kurz abtropfen lassen. @basil schneiden und mit Tomaten, der Hälfte von @oil, @salt und @black-pepper mischen.',
    '@bread in acht kleine Scheiben schneiden und im Toaster oder unter dem Backofengrill knusprig rösten.',
    'Warme Brotscheiben mit halbiertem @garlic einreiben und mit restlichem Öl beträufeln.',
    'Tomatenmischung direkt vor dem Servieren auf die Brote verteilen.'], 'Tomato bruschetta', method='rösten und belegen', flavors='frisch,fruchtig', kind='starter', servings=4, cost='low')
add('Gazpacho Andaluz', 'Spanien', 135, 15, 'none', 'kalte suppe', 'tomato',
    'tomato:600;cucumber:200;pepper:120;onion:50;garlic:5;bread:40;oil:25;vinegar:20;salt:3;black-pepper:0.5', [
    '@tomato, @cucumber und @pepper waschen und grob schneiden. @onion und @garlic schälen. Einen kleinen Teil von Gurke und Paprika für die Garnitur fein würfeln.',
    '@bread kurz in kaltem Wasser einweichen und ausdrücken. Mit Gemüse, Zwiebel, Knoblauch, @oil, @vinegar, @salt und @black-pepper sehr fein pürieren.',
    'Bei Bedarf mit kaltem Wasser verdünnen und für eine besonders glatte Suppe durch ein Sieb streichen. Mindestens 2 Stunden im Kühlschrank kühlen.',
    'Auf vier kleine Schalen oder Gläser verteilen und mit den zurückbehaltenen Gemüsewürfeln garnieren.'], 'Gazpacho', categories='soup', method='pürieren und kühlen', flavors='frisch,säuerlich', kind='starter', servings=4, cost='low')
add('Gambas al Ajillo', 'Spanien', 20, 15, 'none', 'vorspeise', 'shrimp',
    'shrimp:320;garlic:20;oil:35;chili:3;lemon:20;parsley:10;salt:2', [
    'Aufgetaute @shrimp abtropfen lassen, auf verbliebene Schalenreste prüfen und trocken tupfen. @garlic in dünne Scheiben und @chili in Ringe schneiden.',
    '@oil in einer Pfanne bei mittlerer Hitze erwärmen. Knoblauch und Chili 1 bis 2 Minuten sanft anschwitzen, ohne den Knoblauch braun werden zu lassen.',
    'Garnelen zugeben und je Seite etwa 2 Minuten braten, bis sie durchgehend undurchsichtig und vollständig durchgegart sind.',
    'Mit @salt und @lemon würzen, @parsley unterheben und auf vier kleine Schalen verteilen.'], 'Gambas al ajillo', method='braten', flavors='knoblauch,zitronig', kind='starter', servings=4)
add('Champiñones al Ajillo', 'Spanien', 25, 20, 'none', 'vorspeise', 'mushroom',
    'mushroom:500;garlic:18;oil:25;lemon:20;parsley:15;salt:3;black-pepper:1', [
    '@mushroom putzen und je nach Größe halbieren oder vierteln. @garlic in dünne Scheiben schneiden und @parsley hacken.',
    '@oil in einer großen Pfanne erhitzen. Pilze 8 Minuten kräftig braten und erst wenden, wenn sie Farbe angenommen haben.',
    'Hitze etwas reduzieren und Knoblauch 2 Minuten mitbraten. Mit @lemon ablöschen und mit @salt und @black-pepper würzen.',
    'Petersilie unterheben, auf vier kleine Schalen verteilen und warm servieren.'], 'Champiñones al ajillo', method='braten', flavors='knoblauch,erdig', kind='starter', servings=4, cost='low')
add('Gurken-Wakame-Salat mit Sesam', 'Japan', 25, 15, 'none', 'vorspeisensalat', 'cucumber',
    'cucumber:400;wakame:4;rice-vinegar:25;tamari:15;sugar:8;sesame:12;ginger:5', [
    '@wakame nach Packungsangabe in kaltem Wasser einweichen, gründlich abspülen und abtropfen lassen. Hinweise der Packung zum Jodgehalt und zur geeigneten Verzehrmenge beachten.',
    '@cucumber sehr dünn hobeln. @rice-vinegar mit @tamari, @sugar und fein geriebenem @ginger verrühren.',
    'Gurke und Wakame mit dem Dressing mischen und 10 Minuten im Kühlschrank ziehen lassen.',
    '@sesame ohne zusätzliches Fett 1 Minute leicht rösten und kurz vor dem Servieren auf vier kleine Salatschalen streuen.'], 'Wakame cucumber salad', categories='salad', method='einweichen und mischen', flavors='frisch,säuerlich', kind='starter', servings=4, cost='low')
add('Miso-Suppe mit Tofu und Wakame', 'Japan', 20, 15, 'none', 'vorspeisensuppe', 'tofu',
    'tofu:200;broth:700;miso:35;wakame:3;spring-onion:40;shiitake:100', [
    '@wakame nach Packungsangabe einweichen, abspülen und abtropfen lassen; Verzehrhinweise der Packung beachten. @tofu würfeln, @shiitake in Scheiben und @spring-onion in Ringe schneiden.',
    '@broth aufkochen und Shiitake darin 6 Minuten garen. Tofu und Wakame weitere 3 Minuten darin erwärmen.',
    'Topf vom Herd nehmen. @miso in wenig heißer Brühe glatt rühren und zurück in die Suppe geben; danach nicht mehr sprudelnd kochen.',
    'Auf vier kleine Suppenschalen verteilen und mit Frühlingszwiebeln garnieren.'], 'Miso soup tofu wakame', categories='soup', method='köcheln', flavors='umami,mild', kind='starter', servings=4, cost='low')
add('Karotten-Ingwer-Süppchen', 'International', 35, 18, 'none', 'vorspeisensuppe', 'carrot',
    'carrot:450;onion:100;ginger:15;broth:600;coconut-milk:120;rapeseed:10;lime:20;salt:2;black-pepper:0.5', [
    '@carrot in dünne Scheiben schneiden. @onion und @ginger schälen und hacken.',
    '@rapeseed in einem Topf erwärmen und Zwiebel sowie Ingwer 4 Minuten anschwitzen. Karotten und @broth zufügen und 18 Minuten weich köcheln.',
    '@coconut-milk einrühren, Suppe fein pürieren und bei Bedarf mit heißem Wasser auf die gewünschte Konsistenz bringen.',
    'Mit @lime, @salt und @black-pepper abschmecken und auf vier kleine Suppenschalen verteilen.'], 'Carrot ginger soup', categories='soup', method='köcheln und pürieren', flavors='fruchtig,ingwer', kind='starter', servings=4, cost='low')
add('Zucchini-Carpaccio mit Zitronendressing', 'Italien', 25, 15, 'none', 'vorspeisensalat', 'zucchini',
    'zucchini:400;hard-cheese:50;lemon:30;oil:20;walnut:25;basil:10;salt:2;black-pepper:0.5', [
    '@zucchini waschen und mit einem Gemüsehobel in sehr dünne Scheiben schneiden. Auf vier kleinen Tellern überlappend auslegen. Bitter schmeckende Zucchini nicht verwenden.',
    '@lemon mit @oil, @salt und @black-pepper verrühren und über die Zucchini geben. 10 Minuten im Kühlschrank marinieren.',
    '@walnut ohne zusätzliches Fett 2 Minuten leicht rösten und grob hacken. @hard-cheese mit einem Sparschäler hobeln.',
    'Walnüsse, Käse und gezupften @basil vor dem Servieren auf dem Carpaccio verteilen.'], 'Zucchini carpaccio', categories='salad', method='hobeln und marinieren', flavors='frisch,zitronig', kind='starter', servings=4)
add('Melone mit Prosciutto', 'Italien', 15, 15, 'none', 'kalte vorspeise', 'melon',
    'melon:500;prosciutto:120;basil:8;black-pepper:0.5;lemon:10', [
    '@melon von Schale und Kernen befreien und in zwölf schmale Spalten schneiden. Die Mengenangabe bezieht sich auf das essbare Fruchtfleisch.',
    '@prosciutto in dünne Streifen teilen und locker um die Melonenspalten legen.',
    'Je drei Spalten auf vier kleinen Tellern anrichten. @basil darüberzupfen und mit @black-pepper sowie wenigen Tropfen @lemon abschließen.',
    'Bis zum Servieren gekühlt aufbewahren. Luftgetrockneter Schinken wird in diesem Gericht nicht erhitzt.'], 'Prosciutto melon', method='schneiden und anrichten', flavors='fruchtig,salzig', kind='starter', servings=4)
add('Muhammara – Paprika-Walnuss-Dip', 'Levante', 55, 20, 'bread', 'dip', 'pepper',
    'pepper:500;walnut:80;crumbs:40;pomegranate:25;lemon:20;oil:20;garlic:8;cumin:2;chili-flake:1;pita:120;salt:3', [
    'Backofen auf 230 °C Ober-/Unterhitze vorheizen. @pepper halbieren, entkernen und mit der Hautseite nach oben 20 bis 25 Minuten rösten, bis die Haut dunkle Blasen bekommt.',
    'Paprika in einer abgedeckten Schüssel 10 Minuten abdampfen lassen und die Haut abziehen. @walnut in einer trockenen Pfanne 2 Minuten rösten.',
    'Paprika, Walnüsse, @crumbs, @pomegranate, @lemon, @oil, @garlic, @cumin, @chili-flake und @salt zu einem noch leicht stückigen Dip pürieren.',
    'Dip auf vier kleine Schalen verteilen und @pita in kleinen Stücken dazu reichen.'], 'Muhammara', method='rösten und pürieren', flavors='fruchtig,nussig', kind='starter', servings=4)


ALIASES = {
    'rice': ['Reis'], 'basmati': ['Basmatireis'], 'risotto': ['Risottoreis'],
    'onion': ['Zwiebel'], 'red-onion': ['Rote Zwiebel'], 'garlic': ['Knoblauchzehe', 'Knoblauch'],
    'carrot': ['Karotten', 'Karotte'], 'potato': ['Kartoffeln'], 'sweet-potato': ['Süßkartoffel'],
    'pepper': ['Paprika'], 'aubergine': ['Aubergine'], 'tomato': ['Tomaten', 'Tomate'],
    'cucumber': ['Gurke'], 'leek': ['Lauch'], 'celery': ['Knollensellerie'],
    'pea': ['Erbsen, tiefgekühlt'], 'chicken': ['Hähnchenbrust'], 'egg': ['Ei', 'Eier'],
    'milk': ['Milch'], 'cream': ['Sahne'], 'sour-cream': ['Schmand'],
    'raspberry': ['Himbeeren'], 'sugar': ['Zucker'], 'parsley': ['Petersilie'],
    'spinach': ['Spinat', 'Blattspinat'], 'mushroom': ['Champignons'],
    'zucchini': ['Zucchini'], 'broccoli': ['Brokkoli'], 'oil': ['Olivenöl'],
    'rapeseed': ['Rapsöl'], 'lemon': ['Zitronensaft'], 'tofu': ['Naturtofu'],
    'chickpea': ['Kichererbsen, gekocht und abgetropft'], 'lentil-red': ['Rote Linsen'],
    'lentil-brown': ['Berglinsen'], 'walnut': ['Walnüsse'], 'peanut': ['Erdnüsse'],
    'sesame': ['Sesam'], 'sesame-oil': ['Sesamöl'], 'cinnamon': ['Zimt'],
    'coconut-milk': ['Kokosmilch'], 'corn': ['Mais, abgetropft'],
    'tinned-tomato': ['Gehackte Tomaten'], 'passata': ['Passierte Tomaten'],
    'bulgur': ['Bulgur'], 'couscous': ['Couscous'],
}


def normalized(value):
    return re.sub(r'[^a-z0-9]', '', unicodedata.normalize('NFKD', value.casefold())
        .encode('ascii', 'ignore').decode('ascii'))


def build():
    baseline_path = ROOT / 'supabase/data/zutio_catalog_baseline_20261207.json'
    if not baseline_path.exists():
        raw = json.loads((ROOT / 'build/recipe-audit-source.json').read_text(encoding='utf-8-sig'))
        baseline_ingredients = {item['ingredient_id']: dict(id=item['ingredient_id'], name=item['ingredients']['name'])
            for recipe in raw for item in recipe['recipe_ingredients']}
        baseline_path.write_text(json.dumps(dict(recipes=[dict(id=r['id'], name=r['name']) for r in raw],
            ingredients=list(baseline_ingredients.values())), ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    baseline_data = json.loads(baseline_path.read_text(encoding='utf-8'))
    baseline = baseline_data['recipes']
    existing_names = {normalized(r['name']) for r in baseline}
    names = [normalized(r['name']) for r in RECIPES]
    assert len(RECIPES) == len(set(names)) == len({r['id'] for r in RECIPES}) == 120
    assert not existing_names.intersection(names), 'An existing recipe name was reused'
    counts = Counter(r['kind'] for r in RECIPES)
    assert counts == {'dinner': 100, 'dessert': 10, 'starter': 10}, counts
    cuisines = Counter(r['cuisine'] for r in RECIPES if r['kind'] == 'dinner')
    assert cuisines['Deutschland'] == 20 and cuisines['Spanien'] == 10 and cuisines['Italien'] == 10
    asian = {'China', 'Thailand', 'Japan', 'Korea', 'Vietnam', 'Indien', 'Indonesien', 'Malaysia'}
    assert sum(cuisines[c] for c in asian) == 30
    existing_ingredients = {}
    for item in baseline_data['ingredients']:
        existing_ingredients.setdefault(item['name'].casefold(), item)
    resolved = {}
    for key, profile in PROFILES.items():
        match = next((existing_ingredients[n.casefold()] for n in [profile['name']] + ALIASES.get(key, [])
            if n.casefold() in existing_ingredients), None)
        resolved[key] = dict(id=match['id'] if match else 'zutio-i-' + key,
            name=match['name'] if match else profile['name'], existing=bool(match))
    images = {}
    for state_name in ['zutio-image-jobs.json', 'zutio-dessert-image-jobs.json']:
        state_path = ROOT / 'build' / state_name
        if state_path.exists():
            for entry in json.loads(state_path.read_text(encoding='utf-8-sig'))['completed']:
                images[entry['id']] = entry
    for r in RECIPES:
        for item in r['ingredients']:
            target = resolved[item['step_key']]
            item['ingredient_id'] = target['id']
            item['name'] = target['name']
        suffix = images.get(r['id'], {}).get('asset_suffix', '')
        r['image_url'] = 'https://xeujowhyrwymrgjvfjhz.supabase.co/storage/v1/object/public/km-recipe-images/editorial-20261207-' + r['id'] + suffix + '.webp'
        r['source_metadata']['image'] = dict(type='ai-generated', serving_suggestion=True,
            manifest='zutio_recipe_image_prompts_20261207.json')
    pack = dict(version='zutio-expansion-20261207', reviewed_on='2026-12-07',
        distribution=dict(kinds=dict(counts), dinner_cuisines=dict(cuisines), asian_dinners=30),
        expected_existing_recipes=[dict(id=r['id'], name=r['name']) for r in baseline],
        ingredient_identity=resolved, recipes=RECIPES)
    target = ROOT / 'supabase/data/zutio_recipes_20261207.json'
    target.write_text(json.dumps(pack, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    (ROOT / 'supabase/data/zutio_nutrition_basis_20261207.json').write_text(
        json.dumps(dict(status='Gerundete Autoren-Schätzwerte, keine Produktanalysen.',
            basis='Je 100 g essbarer Zutat; bei ml je 100 ml, Öl mit 0,91 g/ml.',
            fields=['kcal', 'protein_g', 'carbs_g', 'fat_g'], ingredients=PROFILES),
            ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    template = (ROOT / 'tool/zutio_recipe_expansion.sql').read_text(encoding='utf-8')
    payload = json.dumps(pack, ensure_ascii=False, separators=(',', ':'))
    assert '$zutio_payload$' not in payload
    (ROOT / 'supabase/migrations/202612070006_zutio_recipe_expansion.sql').write_text(
        template.replace('/* ZUTIO_DATA */', payload), encoding='utf-8')
    print(f'{len(RECIPES)} original recipes prepared; {len(images)} generated photos recorded. No live data changed.')
    print(json.dumps(pack['distribution'], ensure_ascii=True))


if __name__ == '__main__':
    build()
