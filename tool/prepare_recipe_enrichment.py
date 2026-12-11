"""Reviewed recipe specifications. Does not connect to or change a database."""
import copy
import hashlib
import json
import re
import unicodedata
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / 'supabase/data/recipe_enrichment_source_20261207.json'
OUTPUT = ROOT / 'supabase/data/recipe_enrichment_20261207.json'
REMOVED = '6838b094-b540-47d7-bc8d-dff8539fc7cd'

# Active time and cost classes are editorial planning estimates, not measured
# cooking trials or current shop prices. All amounts refer to the base portions.
EDITORIAL = '''
example-01|12|pasta|pasta|tomaten|kochen und dünsten|fruchtig,mild|low
example-02|15|rice|pfannengericht|brokkoli|kochen und dünsten|mild,gemüsig|low
example-03|12|none|suppe|rote linsen|köcheln und pürieren|mild,cremig|low
example-04|18|potato|frittata|kartoffeln|kochen und stocken lassen|mild,herzhaft|low
example-05|12|rice|curry|kichererbsen|köcheln|würzig,cremig|low
example-06|12|couscous|salat|gurke und tomaten|quellen und mischen|frisch,zitronig|low
example-07|8|oats|porridge|banane|köcheln|süß,zimtig|low
example-08|10|oats|müsli|apfel|mischen|fruchtig,süß|low
example-09|15|none|eintopf|kidneybohnen|köcheln|würzig,fruchtig|low
example-10|15|pasta|pasta|champignons|kochen und braten|cremig,herzhaft|low
example-11|12|potato|ofengericht|kartoffeln|backen|knusprig,knoblauch|low
example-12|12|rice|reistopf|zucchini|köcheln|fruchtig,mild|low
example-13|10|bread|brotzeit|avocado|kochen und belegen|cremig,zitronig|medium
example-14|15|bread|salat|tomaten|schneiden und anrichten|frisch,mild|medium
example-15|20|rice|pfannengericht|tofu|kochen und braten|herzhaft,soja|medium
example-16|28|rice|risotto|erbsen|rühren und köcheln|cremig,mild|low
example-17|15|bulgur|bulgurgericht|gemüsemischung|köcheln|gemüsig,fruchtig|low
example-18|25|none|pfannkuchen|gemüsemischung|ausbacken|herzhaft,mild|low
example-19|20|potato|auflauf|brokkoli|kochen und backen|cremig,käsig|low
example-20|18|pasta|pasta|rote linsen|köcheln|fruchtig,herzhaft|low
Kichererbsen-Curry|15|rice|curry|kichererbsen|köcheln|würzig,cremig|low
Avocado-Edamame-Bowl|18|rice|bowl|edamame|kochen und anrichten|frisch,soja|medium
Cremige Kürbissuppe|15|none|suppe|hokkaidokürbis|köcheln und pürieren|cremig,mild|low
Rote-Bete-Salat mit Feta|15|none|salat|rote bete|schneiden und mischen|erdig,nussig|medium
Hähnchenschnitzel mit Kartoffelsalat|30|potato|schnitzel|hähnchen|kochen und braten|knusprig,herzhaft|medium
Bunte Ofengemüse-Bowl|15|other|bowl|süßkartoffel|backen und kochen|mild,nussig|medium
Protein-Salat mit Ei und Hähnchen|20|none|salat|hähnchen|kochen und braten|frisch,herzhaft|medium
Pizza Margherita|20|bread|pizza|tomaten|backen|fruchtig,käsig|medium
Lachs-Poke-Bowl|20|rice|bowl|lachs|kochen und braten|frisch,soja|high
Pizza mit Schinken und Rucola|20|bread|pizza|schinken|backen|herzhaft,pfeffrig|medium
Ratatouille|20|none|ofengericht|gemüsemischung|backen|fruchtig,gemüsig|low
Hähnchen-Wrap|20|bread|wrap|hähnchen|braten und rollen|frisch,herzhaft|medium
Schoko-Brownies|20|none|gebäck|schokolade|backen|schokoladig,süß|medium
Klassische Lasagne|30|pasta|auflauf|rindfleisch|köcheln und backen|herzhaft,cremig|medium
Apple Crumble mit Vanilleeis|20|none|dessert|apfel|backen|fruchtig,süß|medium
Quesadillas mit Käse und Gemüse|20|bread|quesadilla|kidneybohnen|braten|käsig,herzhaft|low
Tofu-Teriyaki mit Reis|20|rice|pfannengericht|tofu|braten|süßlich,soja|medium
Herzhafter Linseneintopf|15|potato|eintopf|berglinsen|köcheln|herzhaft,erdig|low
Tomatensuppe mit Brot|15|bread|suppe|tomaten|köcheln und pürieren|fruchtig,cremig|low
Rührei auf Toast|12|bread|brotzeit|ei|stocken lassen und rösten|cremig,mild|low
Hähnchen-Pasta in Sahnesauce|22|pasta|pasta|hähnchen|kochen und braten|cremig,herzhaft|medium
Ofenlachs auf Spinat|12|none|ofengericht|lachs|backen|cremig,zitronig|high
Pancakes mit Beeren|25|none|pfannkuchen|beeren|ausbacken|fruchtig,süß|low
Lachs mit Ofenkartoffeln|18|potato|ofengericht|lachs|backen|zitronig,herzhaft|high
Mac and Cheese|20|pasta|auflauf|käse|kochen und überbacken|cremig,käsig|low
Chili con Carne|20|none|eintopf|rindfleisch|braten und köcheln|herzhaft,fruchtig|medium
Spinat-Quiche|20|bread|quiche|spinat|backen|cremig,käsig|medium
Shakshuka|18|none|eiergericht|ei|köcheln und stocken lassen|fruchtig,herzhaft|low
Rinder-Tacos|25|bread|tacos|rindfleisch|braten und füllen|herzhaft,frisch|medium
Gnocchi in Tomatensauce|15|potato|gnocchi|tomaten|kochen und köcheln|fruchtig,mild|low
Tagliatelle mit Pilzrahm|20|pasta|pasta|champignons|kochen und braten|cremig,herzhaft|medium
Pad Thai mit Hähnchen|25|other|nudelpfanne|hähnchen|braten|nussig,soja,zitronig|medium
Gefüllte Paprika|25|rice|ofengericht|paprika|braten und backen|fruchtig,herzhaft|medium
Pasta mit Schinken und Erbsen|18|pasta|pasta|schinken|kochen und braten|cremig,herzhaft|medium
Pesto-Tagliatelle|15|pasta|pasta|basilikum|kochen und mischen|nussig,kräutrig|medium
Champignon-Risotto|30|rice|risotto|champignons|rühren und köcheln|cremig,herzhaft|medium
Rindfleisch mit Brokkoli|22|rice|pfannengericht|rindfleisch|braten|herzhaft,soja|medium
Spaghetti mit Tomatensauce|15|pasta|pasta|tomaten|kochen und köcheln|fruchtig,kräutrig|low
Gebratener Reis mit Hähnchen|20|rice|pfannengericht|hähnchen|kochen und braten|herzhaft,soja|medium
Tiramisu im Glas|25|none|dessert|mascarpone|schichten und kühlen|kaffee,süß|medium
Gemüse-Frittata|15|none|frittata|gemüsemischung|stocken lassen und backen|herzhaft,mild|low
Caesar Salad mit Hähnchen|25|bread|salat|hähnchen|braten und mischen|frisch,herzhaft|medium
Gnocchi mit Spinat-Sahne|18|potato|gnocchi|spinat|kochen und köcheln|cremig,herzhaft|medium
Butter Chicken|20|rice|curry|hähnchen|braten und köcheln|würzig,cremig|medium
Käse-Omelett mit Gemüse|15|none|omelett|ei|stocken lassen|käsig,mild|low
Griechischer Bauernsalat|15|none|salat|tomaten|schneiden und mischen|frisch,herzhaft|medium
Couscous-Gemüse-Salat|18|couscous|salat|kichererbsen|quellen und mischen|frisch,zitronig|low
Saftiger Cheeseburger|25|bread|burger|rindfleisch|braten und belegen|herzhaft,käsig|medium
Hähnchen-Curry mit Reis|20|rice|curry|hähnchen|braten und köcheln|würzig,cremig|medium
Gebratene Udon-Nudeln|20|pasta|nudelpfanne|tofu|braten|herzhaft,soja|medium
km-quick-broccoli-rice-one-pot|12|rice|reistopf|brokkoli|köcheln|mild,fruchtig|low
km-quick-broccoli-rice-soup|12|rice|suppe|brokkoli|köcheln|mild,gemüsig|low
km-quick-chickpea-rice-tomato-soup|10|rice|suppe|kichererbsen|köcheln|mild,fruchtig|low
km-quick-chickpea-tomato-rice-pot|10|rice|reistopf|kichererbsen|köcheln|mild,fruchtig|low
km-quick-fried-tomato-spinach-pasta|15|pasta|pfannengericht|tomaten|kochen und braten|fruchtig,knoblauch|low
km-quick-potato-carrot-mash|18|potato|stampf|kartoffeln|kochen und braten|mild,süßlich|low
km-quick-potato-carrot-pan|20|potato|pfannengericht|kartoffeln|kochen und braten|herzhaft,mild|low
km-quick-potato-carrot-stew|12|potato|eintopf|kartoffeln|köcheln|mild,süßlich|low
km-quick-roasted-tomato-spinach-pasta|12|pasta|pasta|tomaten|backen und kochen|fruchtig,knoblauch|low
km-quick-spinach-pasta-one-pot|12|pasta|pasta|tomaten|köcheln|fruchtig,knoblauch|low
km-quick-spinach-potato-egg-mash|18|potato|stampf|kartoffeln|kochen und dünsten|mild,cremig|low
km-quick-spinach-potato-egg-soup|15|potato|suppe|kartoffeln|köcheln|mild,cremig|low
km-quick-spinach-potato-scramble|20|potato|pfannengericht|kartoffeln|kochen und braten|herzhaft,mild|low
km-quick-tomato-rice-broccoli|12|rice|reisgericht|brokkoli|kochen und dünsten|mild,fruchtig|low
km-quick-tomato-spinach-noodle-soup|10|pasta|suppe|tomaten|köcheln|fruchtig,knoblauch|low
km-quick-warm-chickpea-rice-salad|12|rice|salat|kichererbsen|kochen und mischen|frisch,fruchtig|low
614d1ae0-abf3-4c47-8845-9167a9e7d1b1|15|none|salat|thunfisch|schneiden und mischen|frisch,zitronig|medium
7ec943e4-f288-422a-b98d-b05aa0415771|20|pasta|pasta|hähnchen|kochen und braten|cremig,herzhaft|medium
'''

PLAIN_PLANTS = set('''Ahornsirup|Apfel|Aubergine|Avocado|Banane|Basilikum|Basmatireis|Beeren|Berglinsen|Blattspinat|Brokkoli|Champignons|Edamame|Erbsen|Erbsen, tiefgekühlt|Espresso|Gehackte Tomaten|Gekochte Rote Bete|Grüne Bohnen|Gurke|Himbeeren|Hokkaidokürbis|Kakaopulver|Karotte|Karotten|Kartoffeln|Kichererbsen|Kichererbsen, gekocht und abgetropft|Kidneybohnen|Kidneybohnen, gekocht und abgetropft|Kirschtomaten|Knoblauch|Knoblauchzehe|Kokosmilch|Kürbiskerne|Lauch|Limette|Mais|Mais, abgetropft|Oliven|Olivenöl|Pak Choi|Paprika|Passierte Tomaten|Petersilie|Pinienkerne|Quinoa|Rapsöl|Reis|Risottoreis|Rote Linsen|Rote Zwiebel|Rotkohl|Rucola|Römersalat|Salat|Salatmix|Schnittlauch|Sesam|Sesamöl|Sushireis|Süßkartoffel|Tomate|Tomaten|Zimt|Zitrone|Zitronensaft|Zucchini|Zucker|Zwiebel|Äpfel'''.split('|'))
DAIRY = set('Butter|Sahne|Kochsahne|Milch|Joghurt|Naturjoghurt|Magerquark|Mascarpone'.split('|'))
MEAT = set('Hähnchenbrust|Rinderhackfleisch|Rindergeschnetzeltes|Rohschinken'.split('|'))
FISH = {'Lachsfilet', 'Thunfisch im eigenen Saft, abgetropft'}
VEGETARIAN_CHEESE = {'Feta','Mozzarella','Gouda','Geriebener Gouda','Cheddar','Frischkäse'}
PASTA = {'Nudeln','Penne','Spaghetti','Makkaroni','Lasagneplatten','Tagliatelle'}
SIX = 'Milch, Eier, Erdnüsse, Schalenfrüchte, glutenhaltiges Getreide und Soja'

def slug(value):
    value = value.lower().replace('ä','ae').replace('ö','oe').replace('ü','ue').replace('ß','ss')
    return re.sub(r'[^a-z0-9]+','-',value).strip('-')

def profile(name):
    """Explicit required product composition; no declarations from dish names."""
    note = ''
    if name in {'Kichererbsen','Kidneybohnen','Mais'}:
        target = name + (', abgetropft' if name == 'Mais' else ', gekocht und abgetropft')
        return target, set(), {'Vegetarisch','Vegan'}, 'Hülsenfrüchte fertig gegart und abgetropft einsetzen; die Rezeptmenge ist das Abtropfgewicht.'
    if name in PLAIN_PLANTS or name == 'Spinat':
        return name, ({'Soja'} if name == 'Edamame' else set()), {'Vegetarisch','Vegan'}, note
    if name in DAIRY:
        return name, {'Milch'}, {'Vegetarisch'}, note
    if name in MEAT or name in FISH:
        return name, set(), set(), note
    if name in {'Ei','Eier'}:
        return name, {'Eier'}, {'Vegetarisch'}, note
    if name in VEGETARIAN_CHEESE:
        return name+' (mikrobielles Lab)', {'Milch'}, {'Vegetarisch'}, 'Käse mit mikrobiellem Lab verwenden.'
    if name == 'Parmesan':
        return name, {'Milch'}, set(), 'Parmesan wird wegen tierischen Labs nicht als vegetarisch freigegeben.'
    if name in PASTA or name == 'Hartweizennudeln ohne Ei':
        target = 'Hartweizennudeln ohne Ei' if name == 'Nudeln' else name
        if target != 'Hartweizennudeln ohne Ei': target += ' aus Hartweizengrieß, ohne Ei'
        return target, {'Gluten'}, {'Vegetarisch','Vegan'}, 'Für die Pasta eine Sorte aus Hartweizengrieß und Wasser ohne Ei verwenden.'
    if name in {'Mehl','Weizenmehl','Bulgur','Couscous','Haferflocken'}:
        return ('Weizenmehl' if name == 'Mehl' else name), {'Gluten'}, {'Vegetarisch','Vegan'}, note
    if name in {'Naturtofu','Tofu'}:
        return 'Naturtofu', {'Soja'}, {'Vegetarisch','Vegan'}, note
    if name in {'Erdnüsse','Walnüsse'}:
        return name, {'Erdnüsse' if name == 'Erdnüsse' else 'Schalenfrüchte'}, {'Vegetarisch','Vegan'}, note
    if name == 'Honig':
        return name, set(), {'Vegetarisch'}, note
    if name == 'Sojasauce':
        return 'Sojasauce aus Soja und Weizen', {'Soja','Gluten'}, {'Vegetarisch','Vegan'}, 'Sojasauce aus Soja und Weizen ohne weitere der aufgeführten Allergene verwenden.'
    if name == 'Teriyakisauce':
        return 'Teriyakisauce, vegan (Soja und Weizen)', {'Soja','Gluten'}, {'Vegetarisch','Vegan'}, 'Eine vegane Teriyakisauce auf Soja-Weizen-Basis ohne Honig verwenden.'
    if name == 'Gemüsebrühe':
        return 'Gemüsebrühe, vegan und glutenfrei', set(), {'Vegetarisch','Vegan'}, 'Gemüsebrühe vegan und ohne '+SIX+' wählen; die Kennzeichnung auf der Packung prüfen.'
    if name in {'Currypaste','Currypulver','Garam Masala','Backpulver','Ketchup'}:
        return name+' (vegan, definierte Zutaten)', set(), {'Vegetarisch','Vegan'}, name+' vegan und ohne '+SIX+' wählen; die Kennzeichnung auf der Packung prüfen.'
    if name in {'Baguette','Vollkornbrot','Vollkorntoast','Burgerbrötchen','Weizentortillas','Semmelbrösel','Croutons','Pizzateig','Udon-Nudeln'}:
        return name+' (Weizen, vegan)', {'Gluten'}, {'Vegetarisch','Vegan'}, name+' auf Weizenbasis ohne Milch, Eier, Erdnüsse, Schalenfrüchte und Soja verwenden.'
    if name == 'Gnocchi':
        return 'Kartoffelgnocchi (Weizen, ohne Ei und Milch)', {'Gluten'}, {'Vegetarisch','Vegan'}, 'Gnocchi aus Kartoffeln und Weizenmehl ohne Ei, Milch, Soja und Nüsse verwenden.'
    if name == 'Reisnudeln':
        return 'Reisnudeln aus Reis und Wasser', set(), {'Vegetarisch','Vegan'}, note
    if name == 'Taco-Schalen':
        return 'Taco-Schalen aus Mais, vegan und glutenfrei', set(), {'Vegetarisch','Vegan'}, 'Taco-Schalen aus Mais ohne '+SIX+' verwenden.'
    if name == 'Quicheteig':
        return 'Quicheteig mit Weizen, Butter und Ei', {'Gluten','Milch','Eier'}, {'Vegetarisch'}, note
    if name == 'Zartbitterschokolade':
        return 'Zartbitterschokolade, vegan, ohne Nüsse und Soja', set(), {'Vegetarisch','Vegan'}, 'Vegane dunkle Schokolade ohne Milch, Ei, Soja, Gluten und Nüsse verwenden.'
    if name == 'Vanilleeis':
        return 'Vanilleeis mit Milch und Ei', {'Milch','Eier'}, {'Vegetarisch'}, 'Vanilleeis mit Milch und Ei ohne weitere der aufgeführten Allergene verwenden.'
    if name == 'Löffelbiskuits':
        return 'Löffelbiskuits mit Weizen, Ei und Milch', {'Gluten','Eier','Milch'}, {'Vegetarisch'}, note
    if name == 'Mayonnaise':
        return 'Mayonnaise aus Ei und Rapsöl', {'Eier'}, {'Vegetarisch'}, 'Mayonnaise aus Ei und Rapsöl ohne Milch, Gluten, Soja und Nüsse verwenden.'
    if name == 'Kochschinken':
        return 'Kochschinken ohne Milch, Ei, Soja und Gluten', set(), set(), 'Ungefüllten Kochschinken ohne Milch, Ei, Soja, Gluten und Nüsse verwenden.'
    if name == 'Basilikumpesto':
        return 'Basilikumpesto mit Cashewkernen und Parmesan', {'Milch','Schalenfrüchte'}, set(), 'Für dieses Rezept Pesto mit Basilikum, Öl, Cashewkernen und Parmesan ohne Ei, Gluten, Soja oder Erdnüsse verwenden.'
    raise ValueError('Unreviewed ingredient: '+name)

def metadata_table():
    result = {}
    for line in EDITORIAL.strip().splitlines():
        key, active, side, dish, main, method, flavors, cost = line.split('|')
        assert key not in result, key
        result[key] = dict(active_minutes=int(active), primary_side=side,
            dish_type=dish,main_ingredient=main,preparation_method=method,
            flavors=flavors.split(','),cost_class=cost)
    return result

def main():
    source = json.loads(SOURCE.read_text(encoding='utf-8-sig'))
    metadata = metadata_table()
    nutrition_basis = json.loads((ROOT / 'supabase/data/recipe_nutrition_estimation_basis_20261207.json').read_text(encoding='utf-8'))
    ingredient_ids = {i['ingredients']['name']: i['ingredient_id'] for r in source for i in r['recipe_ingredients']}
    images = []
    image_manifest = ROOT / 'supabase/data/recipe_image_prompts_20261207.json'
    if image_manifest.exists(): images = json.loads(image_manifest.read_text(encoding='utf-8'))
    recipes = []
    for row in source:
        if row['id'] == REMOVED: continue
        key = row['id'] if row['id'] in metadata else row['name']
        values = metadata[key].copy()
        ingredients = [{'ingredient_id':i['ingredient_id'],'name':i['ingredients']['name'],
            'quantity':i['quantity'],'unit':i['unit'],'step_key':i.get('step_key') or f"editorial-{n}"}
            for n,i in enumerate(row['recipe_ingredients'])]
        steps = list(row['steps'])
        total = row['prep_minutes']
        if row['id'] == '614d1ae0-abf3-4c47-8845-9167a9e7d1b1':
            ingredients = [
                {'name':n,'ingredient_id':ingredient_ids.get(n,'editorial-'+slug(n)),
                 'quantity':q,'unit':u,'step_key':f'editorial-{j}'}
                for j,(n,q,u) in enumerate([
                    ('Thunfisch im eigenen Saft, abgetropft',160,'g'),('Gurke',200,'g'),
                    ('Tomaten',250,'g'),('Rote Zwiebel',0.5,'Stück'),('Mais, abgetropft',100,'g'),
                    ('Olivenöl',20,'ml'),('Zitronensaft',15,'ml')])]
            total = 15
            steps = ['Gurke und Tomaten waschen und in kleine Würfel schneiden. Rote Zwiebel schälen und fein schneiden.',
                'Thunfisch und Mais gut abtropfen lassen. Thunfisch mit einer Gabel zerteilen.',
                'Olivenöl und Zitronensaft verrühren. Alle Zutaten vorsichtig mischen und frisch servieren.']
        if row['id'] == '7ec943e4-f288-422a-b98d-b05aa0415771':
            ingredients = [{'name':n,'ingredient_id':ingredient_ids.get(n,'editorial-'+slug(n)),
                'quantity':q,'unit':u,'step_key':f'editorial-{j}'} for j,(n,q,u) in enumerate([
                    ('Nudeln',200,'g'),('Hähnchenbrust',300,'g'),('Sahne',150,'ml'),
                    ('Zwiebel',1,'Stück'),('Olivenöl',10,'ml')])]
            steps = ['Nudeln nach Packungsangabe in Wasser garen. Vor dem Abgießen etwas Kochwasser auffangen.',
                'Zwiebel schälen und würfeln. Hähnchenbrust in gleich große mundgerechte Stücke schneiden.',
                'Olivenöl in einer Pfanne erhitzen. Hähnchenbrust 6 bis 8 Minuten unter Wenden braten, Zwiebel zugeben und weitere 3 Minuten dünsten.',
                'Sahne angießen und 5 Minuten sanft köcheln. Hähnchen vollständig durchgaren. Nudeln unterheben; bei Bedarf mit etwas Kochwasser lockern.']
        if row['name'] == 'Tiramisu im Glas':
            total = 145
            steps[-1] = 'Biskuits kurz in den abgekühlten Espresso tauchen und abwechselnd mit der Creme in Gläser schichten. Mindestens 120 Minuten im Kühlschrank kühlen. Vor dem Servieren mit Kakaopulver bestäuben.'
        if row['name'] == 'Schoko-Brownies':
            total = 65
            steps[-1] = 'Teig in eine kleine ausgelegte Form geben und bei 175 °C Ober-/Unterhitze etwa 25 Minuten backen. Etwa 20 Minuten abkühlen lassen und mit Himbeeren servieren.'
        if row['name'] == 'Gebratener Reis mit Hähnchen':
            total = 40
            steps[0] = 'Reis nach Packungsangabe garen. Frisch gekochten Reis auf einem sauberen flachen Teller verteilen und kurz ausdampfen lassen; anschließend direkt weiterverarbeiten. Bereits gekochten Reis nur gut gekühlt verwenden und beim Braten vollständig erhitzen.'
        if row['name'] == 'Ofenlachs auf Spinat':
            steps[-1] += ' Zitrone halbieren und den gegarten Fisch mit Zitronensaft beträufeln.'

        nutrient_fields = ['calories_kcal_per_serving','protein_g_per_serving','carbs_g_per_serving','fat_g_per_serving']
        nutrition = {field:row.get(field) for field in nutrient_fields}
        if any(value is None for value in nutrition.values()):
            totals = [0.0]*4
            for item in ingredients:
                original_name = item['name']
                reference = nutrition_basis['values'][original_name]
                amount = item['quantity']
                if item['unit'] == 'Stück':
                    amount *= nutrition_basis['piece_grams'][original_name]
                elif item['unit'] == 'ml' and original_name == 'Olivenöl':
                    amount *= nutrition_basis['oil_density_g_ml']
                for n,value in enumerate(reference): totals[n] += amount*value/100
            nutrition = {field:round(totals[n]/row['servings'],0 if n == 0 else 1) for n,field in enumerate(nutrient_fields)}
        nutrition['nutrition_is_estimated'] = True

        allergens, diets, notes = set(), {'Vegetarisch','Vegan'}, set()
        original_names = []
        for item in ingredients:
            original = item['name']
            original_names.append(original)
            name, present, allowed, note = profile(original)
            if name != original:
                item['ingredient_id'] = ingredient_ids.get(name, 'editorial-'+slug(name))
                item['name'] = name
            allergens.update(present)
            diets.intersection_update(allowed)
            if note: notes.add(note)
        # Ingredient references remain stable even where the required product is
        # made more precise. Existing linked recipes retain their original keys.
        aliases = {'Knoblauchzehe':['Knoblauch'],'Hähnchenbrust':['Hähnchen'],
            'Gemüsebrühe':['Brühe'],'Naturtofu':['Tofu'],'Weizentortillas':['Tortillas'],
            'Hartweizennudeln ohne Ei':['Nudeln'],'Geriebener Gouda':['Käse'],
            'Rinderhackfleisch':['Hackfleisch','Hack'],'Kichererbsen, gekocht und abgetropft':['Kichererbsen'],
            'Kidneybohnen, gekocht und abgetropft':['Kidneybohnen'],'Mais, abgetropft':['Mais'],
            'Thunfisch im eigenen Saft, abgetropft':['Thunfisch'],'Ei':['Eier'],
            'Passierte Tomaten':['passierte Tomaten']}
        linked_steps = []
        for step in steps:
            # Protect existing ingredient tokens from substitutions in plain text.
            parts = re.split(r'(\{\{ingredient:[^}]+\}\})', step)
            for n in range(0,len(parts),2):
                replacements = []
                for original,item in zip(original_names,ingredients):
                    for alias in [original,*aliases.get(original,[])]:
                        replacements.append((alias, '{{ingredient:'+item['step_key']+'}}'))
                lookup = {name.lower():token for name,token in replacements}
                pattern = r'(?<![\wäöüß])(?:'+ '|'.join(re.escape(x) for x in sorted(lookup,key=len,reverse=True))+r')(?![\wäöüß])'
                parts[n] = re.sub(pattern,lambda m:lookup[m.group().lower()],parts[n],flags=re.I)
            linked_steps.append(''.join(parts))
        if not any('{{ingredient:' in s for s in linked_steps):
            linked_steps.insert(0,'Zutaten bereitstellen: '+', '.join('{{ingredient:'+i['step_key']+'}}' for i in ingredients)+'.')
        if any('Hähnchen' in n for n in original_names):
            linked_steps.append('Geflügel vollständig durchgaren; im Kern mindestens 70 °C für 2 Minuten erreichen. Hände und Arbeitsgeräte nach Kontakt mit rohem Geflügel reinigen.')
        if notes:
            linked_steps.append('Produktwahl für diese Rezeptfassung: '+' '.join(sorted(notes)))
        categories = set(row.get('categories') or [])
        categories -= {'vegetarian','vegan','meat','fish'}
        if 'Vegetarisch' in diets: categories.add('vegetarian')
        if 'Vegan' in diets: categories.add('vegan')
        if any(n in MEAT or n == 'Kochschinken' for n in original_names): categories.add('meat')
        if any(n in FISH for n in original_names): categories.add('fish')
        if values['primary_side'] in {'rice','pasta','potato'}: categories.add(values['primary_side'])
        category_for_dish = {'suppe':'soup','eintopf':'stew','salat':'salad','auflauf':'casserole',
            'pfannkuchen':'baking','gebäck':'cake','dessert':'dessert','pizza':'baking','quiche':'baking'}
        if values['dish_type'] in category_for_dish: categories.add(category_for_dish[values['dish_type']])
        image = row.get('image_url')
        if not image:
            image = 'https://xeujowhyrwymrgjvfjhz.supabase.co/storage/v1/object/public/km-recipe-images/editorial-20261207-'+row['id']+'.webp'
        recipe = dict(id=row['id'],name=row['name'],minutes=total,servings=row['servings'],
            image_url=image,ingredients=ingredients,steps=linked_steps,categories=sorted(categories),
            verified_allergens=sorted(allergens),verified_diets=sorted(diets),**values,**nutrition)
        assert 0 <= recipe['active_minutes'] <= recipe['minutes'], recipe['id']
        assert all(i['quantity']>0 and i['unit'] in {'g','ml','Stück'} for i in ingredients)
        recipes.append({'recipe':recipe,'expected_row':{k:v for k,v in row.items() if k != 'recipe_ingredients'},
            'expected_ingredients':sorted([{'ingredient_id':i['ingredient_id'],'name':i['ingredients']['name'],
                'quantity':i['quantity'],'unit':i['unit'],'step_key':i.get('step_key')} for i in row['recipe_ingredients']],key=lambda x:(x['ingredient_id'],x['unit']))})
    pack = dict(reviewed_on='2026-12-07',active_time_basis='editorial estimate for base portions',
        cost_basis='relative editorial class; no current retail prices',
        allergen_scope=['Milch','Eier','Erdnüsse','Schalenfrüchte','Gluten','Soja'],
        sources=['https://www.bzfe.de/presse/pressemeldungen-archiv/oma-app-oder-kochbuch',
            'https://www.lebensmittelklarheit.de/fragen-antworten/zutaten-von-vegetarischem-kaese',
            'https://www.laves.niedersachsen.de/startseite/lebensmittel/kennzeichnung/allergenkennzeichnung-129841.html',
            'https://www.bfr.bund.de/fragen-und-antworten/thema/ausgewaehlte-fragen-und-antworten-zu-gefluegelfleisch/'],
        recipes=recipes,remove=[{'id':REMOVED,'expected_name':'jannic wirs gefeuert','reason':'Explicit user request; recoverable bin only'}])
    OUTPUT.write_text(json.dumps(pack,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    sql = (ROOT / 'tool/recipe_enrichment.sql').read_text(encoding='utf-8').replace('/* EDITORIAL_DATA */',json.dumps(pack,ensure_ascii=False,separators=(',',':')))
    (ROOT / 'supabase/migrations/202612070001_complete_recipe_information.sql').write_text(sql,encoding='utf-8')
    print(f'{len(recipes)} reviewed recipe specifications; {sum(not r.get("image_url") for r in source)} new recipe images; one authorized soft deletion.')

if __name__ == '__main__': main()
