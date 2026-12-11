"""Prepare original quick dinners and an additive import; never writes live data."""
import copy
import json
from pathlib import Path

import build_zutio_recipe_expansion as base

ROOT = Path(__file__).resolve().parents[1]
VERSION = 'quick-dinners-20261210'
base.RECIPES.clear()


def food(key, name, nutrition, unit='g'):
    base.ingredient(key, name, *nutrition, unit=unit)


# Ready-cooked ingredients are distinct from dry/raw ingredients. Values are
# rounded author estimates per 100 g/ml, not product analyses or shop prices.
food('ready-rice', 'Reis, fertig gegart (Reis, Wasser, Salz; glutenfrei)', [130, 2.7, 28, .3])
food('ready-quinoa', 'Quinoa, fertig gegart (Quinoa, Wasser, Salz; glutenfrei)', [120, 4.4, 21, 1.9])
food('ready-potato', 'Kartoffeln, fertig gegart und geschält (Kartoffeln, Wasser, Salz)', [76, 2, 17, .1])
food('ready-lentil', 'Linsen, gekocht und abgetropft (Linsen, Wasser, Salz; glutenfrei)', [110, 8, 17, .5])
food('ready-green-bean', 'Grüne Bohnen, vollständig gegart aus dem Glas (Bohnen, Wasser, Salz)', [25, 1.5, 3.5, .2])
food('instant-polenta', 'Instant-Polenta, glutenfrei (Maisgrieß; 2–3 Minuten Kochzeit)', [350, 8, 75, 1])
food('lentil-pasta', 'Rote-Linsen-Pasta, glutenfrei (100 % rote Linsen; höchstens 8 Minuten Kochzeit)', [350, 25, 52, 1.5])
food('buckwheat-noodle', 'Buchweizennudeln, glutenfrei (100 % Buchweizen; höchstens 6 Minuten Kochzeit)', [350, 12, 68, 3])
food('corn-pasta', 'Mais-Reis-Spaghetti, glutenfrei (Mais und Reis; höchstens 8 Minuten Kochzeit)', [355, 7, 77, 1])
food('rice-paper', 'Reispapier, glutenfrei (Reis, Tapioka, Wasser, Salz)', [340, 3, 82, .2])
food('glass-noodle', 'Glasnudeln, glutenfrei (Mungbohnenstärke und Wasser; höchstens 5 Minuten Quellzeit)', [350, .2, 87, .1])
food('chickpea-flour', 'Kichererbsenmehl, glutenfrei (100 % Kichererbsen)', [360, 20, 52, 6])
food('arugula', 'Rucola', [25, 2.6, 3.7, .7])
food('avocado', 'Avocadofruchtfleisch', [160, 2, 8.5, 14.7])
food('radish', 'Radieschen', [16, .7, 3.4, .1])
food('dill', 'Dill', [43, 3.5, 7, 1.1])
food('coriander-leaf', 'Koriandergrün', [23, 2.1, 3.7, .5])
food('mango', 'Mangofruchtfleisch', [60, .8, 15, .4])
food('marjoram', 'Majoran, getrocknet', [271, 12, 60, 7])
food('black-pepper', 'Schwarzer Pfeffer, gemahlen', [250, 10, 39, 3])
food('paprika-spice', 'Paprikapulver, edelsüß (reines Gewürz)', [280, 14, 54, 13])
food('chili', 'Chiliflocken (reines Gewürz)', [280, 12, 50, 14])
food('olive', 'Oliven, entsteint (Oliven, Wasser, Salz)', [145, 1, 4, 15])
food('pointed-cabbage', 'Spitzkohl', [25, 1.3, 5.8, .1])


def add(name, minutes, active, side, dish, main, amounts, steps, categories='', flavors='herzhaft,frisch'):
    base.add(name, 'Alltagsküche', minutes, active, side, dish, main,
             amounts, steps, '', categories=categories, cost='low',
             method='schnelle Alltagszubereitung', flavors=flavors)


add('Zitronen-Kichererbsen-Pfanne mit Spinat', 15, 12, 'rice', 'pfannengericht', 'chickpea',
    'chickpea:320;spinach:200;garlic:8;lemon:30;oil:20;ready-rice:300;salt:3;black-pepper:1', [
    '@chickpea abspülen und abtropfen lassen. @spinach waschen. @garlic schälen und fein hacken.',
    '@oil in einer großen Pfanne erhitzen. Knoblauch 30 Sekunden anschwitzen, Kichererbsen zugeben und 4 Minuten braten.',
    'Spinat portionsweise zufügen und 2 Minuten zusammenfallen lassen. @ready-rice und 3 EL Wasser unterheben und weitere 3 Minuten unter Rühren vollständig erhitzen.',
    'Mit @lemon, @salt und @black-pepper abschmecken und auf zwei Teller verteilen.'])

add('Chili-Limetten-Reis mit schwarzen Bohnen und Mais', 12, 10, 'rice', 'reispfanne', 'black-bean',
    'ready-rice:300;black-bean:320;corn:150;tomato-paste:30;lime:30;coriander-leaf:10;chili:1;oil:15;salt:3', [
    '@black-bean und @corn abspülen und abtropfen lassen. @coriander-leaf waschen und hacken.',
    '@oil in einer großen Pfanne erhitzen. @tomato-paste und @chili darin 30 Sekunden anrösten. 100 ml Wasser einrühren.',
    'Bohnen, Mais und @ready-rice zugeben und unter Rühren 5–6 Minuten erhitzen, bis alles gleichmäßig heiß ist.',
    '@lime, @salt und das Koriandergrün unterheben und sofort servieren.'], flavors='würzig,zitronig')

add('Reisnudeln mit Ingwer-Pak-Choi und Erbsen', 15, 12, 'pasta', 'nudelpfanne', 'pak-choi',
    'rice-noodle:160;pak-choi:300;pea:200;ginger:15;garlic:8;lemon:25;oil:20;salt:3', [
    'Wasser im Wasserkocher erhitzen. @rice-noodle in einem Topf mit dem kochenden Wasser bedecken und nach Packungsangabe in höchstens 5 Minuten garen; anschließend abgießen.',
    'Währenddessen @pak-choi waschen und in schmale Streifen schneiden. @ginger und @garlic schälen und fein reiben.',
    '@oil in einer großen Pfanne erhitzen. Ingwer, Knoblauch, Pak-Choi-Stiele und @pea mit 80 ml Wasser 5 Minuten zugedeckt garen. Die Blätter zufügen und 2 Minuten mitgaren.',
    'Die gegarten Nudeln unterheben, 1 Minute durchschwenken und mit @lemon und @salt abschmecken.'])

add('Rote-Linsen-Pasta mit Tomaten und Rucola', 15, 10, 'pasta', 'pasta', 'tomato',
    'lentil-pasta:180;tomato:300;arugula:80;garlic:8;oil:20;salt:3;black-pepper:1', [
    'Wasser im Wasserkocher erhitzen und in einen Topf geben. @lentil-pasta nach Packungsangabe in höchstens 8 Minuten garen.',
    'Inzwischen @tomato und @arugula waschen. Die Tomaten klein würfeln. @garlic schälen und hacken.',
    '@oil in einer Pfanne erhitzen. Knoblauch 30 Sekunden anschwitzen. Tomaten und @salt zugeben und 5 Minuten weich dünsten.',
    'Pasta abgießen, dabei 80 ml Nudelwasser auffangen. Pasta und Nudelwasser zur Sauce geben. Rucola und @black-pepper kurz unterheben und servieren.'])

add('Weiße-Bohnen-Suppe mit Rosmarin und Zitrone', 15, 10, 'none', 'suppe', 'white-bean',
    'white-bean:480;carrot:150;garlic:8;rosemary:3;lemon:30;oil:20;salt:3', [
    '500 ml Wasser im Wasserkocher erhitzen. @white-bean abspülen und abtropfen lassen. @carrot schälen und grob reiben. @garlic schälen und hacken. @rosemary waschen und die Nadeln fein hacken.',
    '@oil in einem Topf erhitzen. Knoblauch, Karotten und Rosmarin 2 Minuten anschwitzen.',
    'Bohnen und das heiße Wasser zugeben. Aufkochen und 6 Minuten sanft köcheln. Etwa ein Drittel mit dem Stabmixer pürieren, sodass die Suppe bindet.',
    'Mit @lemon und @salt abschmecken, kurz aufkochen und heiß servieren.'], categories='soup')

add('Instant-Polenta mit Champignons und Thymianbohnen', 15, 12, 'other', 'polentagericht', 'mushroom',
    'instant-polenta:150;mushroom:300;white-bean:240;thyme:2;garlic:8;oil:20;salt:3;black-pepper:1', [
    '600 ml Wasser im Wasserkocher erhitzen. @mushroom putzen und dünn schneiden. @garlic schälen und hacken. @white-bean abspülen und abtropfen lassen.',
    '@oil in einer großen Pfanne erhitzen. Pilze 5 Minuten kräftig braten. Knoblauch, Bohnen, @thyme und 80 ml Wasser zufügen und 3 Minuten erhitzen.',
    'Parallel das heiße Wasser mit der Hälfte von @salt in einen Topf geben. @instant-polenta unter Rühren einrieseln lassen und gemäß Packung 2–3 Minuten quellen lassen.',
    'Pilze mit restlichem Salz und @black-pepper würzen. Auf der Polenta anrichten.'])

add('Kartoffel-Gurken-Salat mit Dill und Kidneybohnen', 12, 12, 'potato', 'salat', 'potato',
    'ready-potato:500;cucumber:250;kidney:320;lemon:35;oil:20;dill:15;salt:3;black-pepper:1', [
    '@ready-potato in Scheiben schneiden. @kidney abspülen und abtropfen lassen.',
    '@cucumber und @dill waschen. Die Gurke klein würfeln und den Dill hacken.',
    '@lemon, @oil, @salt, @black-pepper und 3 EL Wasser zu einem Dressing verrühren.',
    'Kartoffeln, Bohnen und Gurke gründlich mit dem Dressing mischen. Mit Dill bestreuen und direkt servieren.'], categories='salad')

add('Mais-Tacos mit Kidneybohnen und Avocado', 15, 12, 'other', 'tacos', 'kidney',
    'tortilla:180;kidney:320;avocado:150;tomato:200;lime:30;coriander-leaf:10;cumin:2;oil:15;salt:3', [
    '@kidney abspülen. @tomato und @coriander-leaf waschen und klein schneiden. @avocado würfeln.',
    '@oil in einer Pfanne erhitzen. Bohnen mit @cumin, der Hälfte von @salt und 60 ml Wasser 5 Minuten erhitzen. Einige Bohnen mit dem Pfannenwender zerdrücken.',
    'Währenddessen @tortilla in einer zweiten trockenen Pfanne nach Packungsangabe kurz erwärmen.',
    'Tomaten und Avocado mit @lime, restlichem Salz und Koriander mischen. Die warmen Tortillas mit Bohnen und der Salsa füllen und servieren.'])

add('Quinoa-Bowl mit Roter Bete und weißen Bohnen', 12, 12, 'other', 'bowl', 'beetroot',
    'ready-quinoa:300;beetroot:250;white-bean:320;orange:150;oil:20;parsley:15;salt:3', [
    '@white-bean abspülen und abtropfen lassen. @beetroot würfeln. @parsley waschen und hacken.',
    '@orange in Stücke schneiden und austretenden Saft auffangen.',
    '@ready-quinoa mit Bohnen und Roter Bete auf zwei Schalen verteilen. Orangensaft mit @oil und @salt verrühren.',
    'Dressing, Orangenstücke und Petersilie darübergeben. Direkt bei Raumtemperatur servieren; gegarte Zutaten bis zur Verwendung gekühlt lagern.'])

add('Buchweizennudeln mit Spitzkohl und Ingwer', 15, 12, 'pasta', 'nudelpfanne', 'pointed-cabbage',
    'buckwheat-noodle:180;pointed-cabbage:300;pea:150;ginger:15;garlic:8;lime:25;oil:20;salt:3', [
    'Wasser im Wasserkocher erhitzen. @buckwheat-noodle nach Packungsangabe in höchstens 6 Minuten garen und abgießen.',
    'Währenddessen @pointed-cabbage waschen, den Strunk entfernen und die Blätter sehr fein schneiden. @ginger und @garlic schälen und reiben.',
    '@oil in einer großen Pfanne erhitzen. Kohl, Ingwer und Knoblauch 3 Minuten anbraten. @pea und 100 ml Wasser zufügen und 4 Minuten zugedeckt garen.',
    'Nudeln unterheben, 1 Minute erhitzen und mit @lime und @salt abschmecken.'])

add('Paprika-Kichererbsen-Ragout auf Schnellreis', 15, 12, 'rice', 'ragout', 'pepper',
    'ready-rice:300;chickpea:320;pepper:300;passata:250;garlic:8;paprika-spice:2;oil:15;salt:3', [
    '@pepper waschen, entkernen und in kleine Würfel schneiden. @garlic schälen und hacken. @chickpea abspülen und abtropfen lassen.',
    '@oil in einer großen Pfanne erhitzen. Paprika und Knoblauch 3 Minuten anbraten. @paprika-spice kurz mitrösten.',
    '@passata, Kichererbsen und @salt zufügen und 6 Minuten zugedeckt köcheln lassen.',
    'Parallel @ready-rice nach Packungsangabe in einem Topf mit einem Schuss Wasser oder in der Mikrowelle vollständig erhitzen. Ragout auf dem Reis servieren.'])

add('Erbsen-Minz-Suppe mit knusprigen Maisstreifen', 15, 12, 'other', 'suppe', 'pea',
    'pea:500;onion:60;garlic:8;tortilla:140;mint:10;lemon:25;oil:20;salt:3', [
    '500 ml Wasser im Wasserkocher erhitzen. @onion und @garlic schälen und fein würfeln. @mint waschen.',
    'Die Hälfte von @oil in einem Topf erhitzen. Zwiebel und Knoblauch 2 Minuten anschwitzen. @pea und das heiße Wasser zugeben und 6 Minuten köcheln lassen.',
    'Währenddessen @tortilla in schmale Streifen schneiden. In einer Pfanne mit dem übrigen Öl 3–4 Minuten unter Wenden knusprig braten.',
    'Erbsen mit Minze, @lemon und @salt pürieren. Die Suppe mit den Maisstreifen servieren.'], categories='soup')

add('Zucchini-Mais-Puffer mit Tomatensalsa', 15, 15, 'other', 'gemuesepuffer', 'zucchini',
    'zucchini:250;corn:120;chickpea-flour:120;tomato:250;lime:25;oil:25;salt:3;cumin:2', [
    'Zwei große beschichtete Pfannen bereithalten. @zucchini waschen, grob reiben und mit den Händen kräftig ausdrücken. @corn abtropfen lassen.',
    'Zucchini und Mais mit @chickpea-flour, @cumin, der Hälfte von @salt und 120 ml Wasser zu einem dicken Teig verrühren.',
    '@oil auf beide Pfannen verteilen und erhitzen. Vier flache, höchstens 1 cm dicke Puffer formen. Auf mittlerer Hitze pro Seite 4 Minuten vollständig durchbacken; rohen Teig nicht probieren.',
    'Während die Puffer garen, @tomato waschen und würfeln. Mit @lime und restlichem Salz mischen und zu den fertigen Puffern reichen.'])

add('Mediterrane Linsenpfanne mit Oliven und Basilikum', 15, 12, 'none', 'linsenpfanne', 'ready-lentil',
    'ready-lentil:480;tomato:300;olive:60;garlic:8;basil:15;lemon:25;oil:20;salt:2', [
    '@ready-lentil abspülen und abtropfen lassen. @tomato waschen und würfeln. @garlic schälen und fein hacken. @olive grob schneiden.',
    '@oil in einer großen Pfanne erhitzen. Knoblauch 30 Sekunden anschwitzen. Tomaten zufügen und 4 Minuten dünsten.',
    'Linsen, Oliven und 80 ml Wasser zugeben und 4 Minuten vollständig erhitzen.',
    '@basil waschen und grob zupfen. Mit @lemon und @salt unterheben und servieren.'])

add('Reisblattrollen mit Mango, Gurke und weißen Bohnen', 15, 15, 'other', 'sommerrollen', 'white-bean',
    'rice-paper:80;white-bean:320;mango:200;cucumber:180;carrot:100;lime:30;mint:10;oil:15;salt:2', [
    '@white-bean abspülen und abtropfen lassen. Mit @oil, @salt, der Hälfte von @lime und 2 EL Wasser grob zerdrücken.',
    '@cucumber und @mint waschen. @carrot schälen. Gurke, Karotte und @mango in feine Stifte schneiden. Übrigen Limettensaft mit 2 EL Wasser als Dip verrühren.',
    'Eine große Schale mit lauwarmem Wasser bereitstellen. @rice-paper einzeln nach Packungsangabe kurz einweichen und auf einen feuchten Teller legen.',
    'Bohnencreme, Gemüse, Mango und Minze auf acht Reisblätter verteilen. Die Seiten einschlagen, fest aufrollen und mit dem Limettendip sofort servieren.'])

add('Kartoffel-Brokkoli-Pfanne mit Zitronenkräutern', 15, 12, 'potato', 'gemuesepfanne', 'broccoli',
    'ready-potato:500;broccoli:300;white-bean:240;garlic:8;lemon:30;parsley:15;oil:20;salt:3', [
    '@broccoli waschen und in kleine Röschen von etwa 2 cm teilen. Den zarten Stiel schälen und dünn schneiden. @ready-potato würfeln. @white-bean abspülen.',
    '@oil in einer großen Pfanne erhitzen. Kartoffeln 3 Minuten anbraten. Brokkoli und 100 ml Wasser zugeben und zugedeckt 5 Minuten dünsten.',
    '@garlic schälen und hacken. Zusammen mit den Bohnen zugeben und 3 Minuten erhitzen, bis Brokkoli bissfest und die Kartoffeln durchgehend heiß sind.',
    '@parsley waschen und hacken. Mit @lemon und @salt unterheben und servieren.'])

add('Glasnudelsalat mit Rotkohl, Kichererbsen und Limette', 15, 15, 'pasta', 'nudelsalat', 'red-cabbage',
    'glass-noodle:150;red-cabbage:200;chickpea:320;carrot:120;coriander-leaf:10;lime:40;oil:20;salt:3', [
    'Wasser im Wasserkocher erhitzen. @glass-noodle in einer Schüssel nach Packungsangabe in höchstens 5 Minuten quellen lassen und abgießen.',
    '@red-cabbage waschen und sehr fein hobeln. Mit der Hälfte von @salt 1 Minute kräftig kneten. @carrot schälen und fein reiben.',
    '@chickpea abspülen und abtropfen lassen. @coriander-leaf waschen und hacken. @lime, @oil, restliches Salz und 3 EL Wasser verrühren.',
    'Nudeln mit einer Küchenschere etwas kürzen. Mit Kohl, Karotte, Kichererbsen und Dressing mischen. Mit Koriander bestreuen und sofort servieren.'], categories='salad')

add('Kartoffel-Erbsen-Stampf mit gebratenen Pilzen', 15, 12, 'potato', 'stampfgericht', 'potato',
    'ready-potato:500;pea:250;mushroom:300;white-bean:200;onion:60;oil:20;lemon:20;salt:3', [
    '250 ml Wasser im Wasserkocher erhitzen. @ready-potato klein schneiden und mit @pea sowie dem heißen Wasser in einen Topf geben. Aufkochen und 6 Minuten zugedeckt garen.',
    'Währenddessen @mushroom putzen und in dünne Scheiben schneiden. @onion schälen und fein würfeln.',
    'Die Hälfte von @oil in einer großen Pfanne erhitzen. Pilze und Zwiebel 7 Minuten unter Wenden braten.',
    '@white-bean abspülen und zu den Kartoffeln geben. Weitere 2 Minuten erhitzen. Mit restlichem Öl, @lemon und @salt grob stampfen; bei Bedarf etwas heißes Wasser ergänzen. Pilze darauf anrichten.'])

add('Schnellcurry mit Blumenkohl, Kichererbsen und Kokosmilch', 15, 12, 'rice', 'curry', 'cauliflower',
    'cauliflower:350;chickpea:320;coconut-milk:200;ready-rice:300;ginger:12;garlic:8;turmeric:2;cumin:2;lime:25;oil:10;salt:3', [
    '@cauliflower waschen und in sehr kleine Röschen von 1–2 cm teilen. @ginger und @garlic schälen und fein reiben. @chickpea abspülen.',
    '@oil in einer großen Pfanne erhitzen. Ingwer, Knoblauch, @turmeric und @cumin 30 Sekunden anschwitzen.',
    'Blumenkohl, Kichererbsen, @coconut-milk und 100 ml Wasser zugeben. Zugedeckt 8 Minuten sanft köcheln lassen, bis die kleinen Röschen weich sind.',
    'Parallel @ready-rice nach Packungsangabe vollständig erhitzen. Das Curry mit @lime und @salt abschmecken und mit Reis servieren.'], flavors='würzig,cremig')

add('Zitronen-Polenta mit Tomaten-Bohnen-Kompott', 15, 12, 'other', 'polentagericht', 'tomato',
    'instant-polenta:150;white-bean:320;tomato:350;garlic:8;basil:15;lemon:30;oil:20;salt:3', [
    '600 ml Wasser im Wasserkocher erhitzen. @tomato waschen und klein würfeln. @garlic schälen und hacken. @white-bean abspülen.',
    'Die Hälfte von @oil in einer Pfanne erhitzen. Knoblauch kurz anschwitzen. Tomaten und Bohnen zugeben und mit der Hälfte von @salt 7 Minuten köcheln lassen.',
    'Parallel das heiße Wasser mit restlichem Salz in einen Topf geben. @instant-polenta einrieseln lassen und nach Packungsangabe 2–3 Minuten rühren. Restliches Öl und @lemon unterheben.',
    '@basil waschen und zupfen. Polenta mit dem Kompott und Basilikum anrichten.'])

add('Avocado-Reisbowl mit Gurke und Radieschen', 12, 12, 'rice', 'bowl', 'avocado',
    'ready-rice:300;chickpea:320;avocado:150;cucumber:200;radish:150;lime:35;oil:15;dill:10;salt:3', [
    '@chickpea abspülen und abtropfen lassen. @cucumber, @radish und @dill waschen. Gurke würfeln, Radieschen in feine Scheiben schneiden und Dill hacken.',
    '@avocado würfeln und sofort mit der Hälfte von @lime mischen.',
    '@ready-rice, Kichererbsen und Gemüse auf zwei Schalen verteilen. @oil mit restlichem Limettensaft, @salt und 2 EL Wasser verrühren.',
    'Dressing und Dill über die Bowls geben. Direkt servieren; gegarten Reis bis zur Verwendung gekühlt lagern.'])

add('Herzhafte Kichererbsen-Pfannkuchen mit Spinat', 15, 15, 'other', 'pfannkuchen', 'spinach',
    'chickpea-flour:140;spinach:160;white-bean:240;lemon:30;oil:25;cumin:2;salt:3', [
    'Zwei große beschichtete Pfannen bereithalten. @spinach waschen und sehr fein hacken. @chickpea-flour mit 220 ml Wasser, Spinat, @cumin und der Hälfte von @salt glatt verrühren.',
    '20 ml von @oil auf die Pfannen verteilen und erhitzen. Vier dünne Pfannkuchen formen und bei mittlerer Hitze pro Seite 4 Minuten vollständig durchbacken; rohen Teig nicht probieren.',
    'Währenddessen @white-bean abspülen und abtropfen lassen. Mit @lemon, restlichem Öl, Salz und 3 EL Wasser zu einer groben Creme pürieren.',
    'Fertige Pfannkuchen mit der Bohnencreme servieren.'])

add('Rote-Bete-Kartoffel-Pfanne mit Apfel und Majoran', 15, 12, 'potato', 'pfannengericht', 'beetroot',
    'ready-potato:450;beetroot:250;white-bean:240;apple:150;marjoram:2;lemon:25;oil:20;salt:3', [
    '@ready-potato und @beetroot klein würfeln. @apple waschen, entkernen und würfeln. @white-bean abspülen und abtropfen lassen.',
    '@oil in einer großen Pfanne erhitzen und die Kartoffeln 4 Minuten braten.',
    'Rote Bete, Apfel, Bohnen, @marjoram und 60 ml Wasser zugeben. Zugedeckt 5 Minuten garen und zwischendurch wenden.',
    'Deckel abnehmen, 1 Minute weiterbraten und mit @lemon und @salt abschmecken.'])

add('Tomaten-Reis-Suppe mit weißen Bohnen', 15, 10, 'rice', 'suppe', 'tomato',
    'ready-rice:300;tinned-tomato:500;white-bean:320;onion:60;garlic:8;basil:15;oil:15;salt:3', [
    '300 ml Wasser im Wasserkocher erhitzen. @onion und @garlic schälen und fein würfeln. @white-bean abspülen.',
    '@oil in einem Topf erhitzen. Zwiebel und Knoblauch 2 Minuten anschwitzen.',
    '@tinned-tomato, Bohnen, @ready-rice und das heiße Wasser zugeben. Aufkochen und 7 Minuten sanft köcheln, bis der Reis vollständig heiß ist.',
    '@basil waschen und hacken. Mit @salt unterrühren und die Suppe servieren.'], categories='soup')

add('Cremige Karotten-Linsen-Suppe mit Ingwer', 15, 12, 'none', 'suppe', 'carrot',
    'ready-lentil:360;carrot:300;ginger:15;coconut-milk:150;lemon:30;oil:15;salt:3', [
    '350 ml Wasser im Wasserkocher erhitzen. @carrot schälen und fein reiben. @ginger schälen und reiben. @ready-lentil abspülen.',
    '@oil in einem Topf erhitzen. Karotten und Ingwer 2 Minuten anschwitzen.',
    'Linsen, @coconut-milk und das heiße Wasser zugeben. Aufkochen und 6 Minuten köcheln lassen.',
    'Mit einem Stabmixer cremig pürieren. Mit @lemon und @salt abschmecken und noch einmal kurz aufkochen.'], categories='soup', flavors='würzig,cremig')

add('Mikrowellen-Süßkartoffeln mit Bohnen-Salsa', 15, 12, 'potato', 'bowl', 'sweet-potato',
    'sweet-potato:450;kidney:320;corn:150;tomato:150;lime:30;coriander-leaf:10;oil:20;salt:3', [
    'Eine Mikrowelle mit 800 Watt und ein geeignetes Gefäß mit locker aufliegendem Deckel bereithalten. @sweet-potato schälen und in gleichmäßige Würfel von höchstens 1 cm schneiden.',
    'Süßkartoffeln mit 4 EL Wasser in das Gefäß geben, abdecken und bei 800 Watt 8 Minuten garen. Umrühren und weitere 2–3 Minuten garen, bis sie sich leicht mit einer Gabel zerdrücken lassen.',
    'Währenddessen @kidney und @corn abspülen und abtropfen lassen. @tomato und @coriander-leaf waschen und klein schneiden.',
    'Bohnen, Mais und Tomaten mit @lime, @oil und @salt mischen. Auf den weichen Süßkartoffeln anrichten und mit Koriander bestreuen.'])

add('Pilz-Reis-Pfanne mit Erbsen und Petersilie', 15, 12, 'rice', 'reispfanne', 'mushroom',
    'ready-rice:300;mushroom:300;pea:200;onion:60;oil:20;lemon:25;parsley:15;salt:3', [
    '@mushroom putzen und dünn schneiden. @onion schälen und fein würfeln.',
    '@oil in einer großen Pfanne erhitzen. Pilze und Zwiebel 5 Minuten unter Wenden braten.',
    '@pea, @ready-rice und 100 ml Wasser zugeben. Zugedeckt 5 Minuten erhitzen und zwischendurch umrühren, bis alles vollständig heiß ist.',
    '@parsley waschen und hacken. Mit @lemon und @salt unter die Pfanne heben und servieren.'])

add('Quinoa-Orangen-Salat mit Kichererbsen und Rucola', 12, 12, 'other', 'salat', 'chickpea',
    'ready-quinoa:300;chickpea:320;carrot:150;orange:200;arugula:80;oil:20;lemon:20;cumin:1;salt:3', [
    '@chickpea abspülen und abtropfen lassen. @carrot schälen und grob reiben. @arugula waschen und trocken schütteln.',
    '@orange in Stücke schneiden und austretenden Saft auffangen.',
    'Orangensaft mit @oil, @lemon, @cumin und @salt verrühren.',
    '@ready-quinoa mit Kichererbsen, Karotten und Orangenstücken mischen. Dressing und Rucola unterheben und direkt servieren.'], categories='salad')

add('Zucchini-Reisnudeln mit Kichererbsen-Zitronen-Creme', 15, 12, 'pasta', 'pasta', 'zucchini',
    'rice-noodle:140;zucchini:350;chickpea:320;lemon:40;garlic:6;basil:15;oil:20;salt:3', [
    'Wasser im Wasserkocher erhitzen. @rice-noodle nach Packungsangabe in höchstens 5 Minuten garen und abgießen.',
    '@zucchini und @basil waschen. Zucchini mit einem Sparschäler in dünne Bänder schneiden. @chickpea abspülen und @garlic schälen.',
    'Kichererbsen mit Knoblauch, @lemon, der Hälfte von @oil, @salt und 150 ml heißem Wasser cremig pürieren.',
    'Restliches Öl in einer großen Pfanne erhitzen. Zucchinibänder 2 Minuten dünsten. Nudeln und Kichererbsencreme unterheben und 2 Minuten erwärmen. Basilikum darübergeben und servieren.'])

add('Grüne-Bohnen-Pfanne mit Kartoffeln und Tomaten', 15, 12, 'potato', 'gemuesepfanne', 'ready-green-bean',
    'ready-green-bean:300;ready-potato:500;tomato:250;white-bean:240;rosemary:3;garlic:8;oil:20;salt:3', [
    'Nur vollständig gegarte @ready-green-bean verwenden und abtropfen lassen. @white-bean abspülen. @ready-potato in dünne Scheiben schneiden.',
    '@tomato waschen und würfeln. @garlic schälen und hacken. @rosemary waschen und die Nadeln fein hacken.',
    '@oil in einer großen Pfanne erhitzen. Kartoffeln 4 Minuten anbraten. Knoblauch, Rosmarin und Tomaten zufügen und 2 Minuten mitbraten.',
    'Beide Bohnensorten und 60 ml Wasser zugeben und 4 Minuten vollständig erhitzen. Mit @salt abschmecken.'])

add('Maisspaghetti mit Erbsen-Basilikum-Creme', 15, 12, 'pasta', 'pasta', 'pea',
    'corn-pasta:180;pea:300;white-bean:200;basil:20;lemon:30;garlic:6;oil:20;salt:3', [
    'Wasser im Wasserkocher erhitzen und in einen Topf geben. @corn-pasta nach Packungsangabe in höchstens 8 Minuten garen.',
    'Parallel @pea mit 150 ml heißem Wasser in einem kleinen Topf 5 Minuten garen. @white-bean abspülen, zugeben und weitere 2 Minuten erhitzen.',
    '@basil waschen und @garlic schälen. Zusammen mit @lemon, @oil und @salt zu den Erbsen geben und cremig pürieren.',
    'Pasta abgießen und mit der Erbsencreme mischen. Bei Bedarf etwas Nudelwasser unterrühren und direkt servieren.'])

add('Reisnudelsuppe mit Pak Choi und Kichererbsen', 15, 12, 'pasta', 'suppe', 'pak-choi',
    'rice-noodle:140;pak-choi:300;chickpea:320;carrot:120;ginger:15;garlic:8;lime:30;oil:15;salt:4', [
    '800 ml Wasser im Wasserkocher erhitzen. @pak-choi waschen und fein schneiden. @carrot schälen und grob reiben. @ginger und @garlic schälen und fein hacken.',
    '@oil in einem Topf erhitzen. Ingwer, Knoblauch, Karotte und die Pak-Choi-Stiele 2 Minuten anschwitzen.',
    '@chickpea abspülen. Zusammen mit dem heißen Wasser und @salt zugeben und 4 Minuten köcheln lassen.',
    '@rice-noodle und die Pak-Choi-Blätter zufügen. Nach Nudel-Packungsangabe weitere 3–5 Minuten garen, bis die Nudeln weich sind. Mit @lime abschmecken und servieren.'], categories='soup')


def build():
    source = json.loads((ROOT / 'build/recipe-audit-source.json').read_text(encoding='utf-8-sig'))
    baseline = [r for r in source if not r['id'].startswith('quick-20261210-')]
    existing_names = {r['name'].strip().casefold() for r in baseline}
    existing_ingredients = {i['ingredient_id']: i['ingredients']['name']
                            for r in baseline for i in r['recipe_ingredients']}
    by_name = {}
    for iid, name in sorted(existing_ingredients.items()):
        by_name.setdefault(name.strip().casefold(), (iid, name))
    identity = {}
    records = copy.deepcopy(base.RECIPES)
    assert len(records) == 32
    used = {i['ingredient_id'] for r in records for i in r['ingredients']}
    for key in sorted(used):
        profile = base.PROFILES[key]
        assert profile['diet'] == 'vegan' and not profile['allergens'] and not profile['additional_allergens'], key
        match = by_name.get(profile['name'].strip().casefold())
        iid, name = match or ('quick-20261210-ingredient-' + key, profile['name'])
        identity[key] = dict(id=iid, name=name, existing=bool(match))
    product_note = (
        'Verarbeitete Zutaten nur glutenfrei gekennzeichnet und ohne Milch, Ei, Erdnüsse, '
        'Schalenfrüchte oder Soja laut Zutatenliste verwenden; individuelle Spurenangaben '
        'separat prüfen. Angegebene gegarte Zutaten sind bereits verzehrfertig; '
        'die Herstellung aus trockener oder roher Ware ist nicht in der Gesamtzeit enthalten.')
    for recipe in records:
        assert recipe['name'].casefold() not in existing_names, recipe['name']
        recipe['id'] = 'quick-20261210-' + base.slug(recipe['name'])
        recipe.pop('photo_query', None)
        recipe['image_url'] = None
        recipe['steps'].append(product_note)
        recipe['description'] = recipe['name'] + '. ' + product_note
        recipe['source_metadata'].update(
            editorial_pack=VERSION, reviewed_on='2026-12-10',
            review_scope='Zutatenbezogene redaktionelle Prüfung der konkret beschriebenen Rezeptur für die sechs App-Allergengruppen; keine Prüfung realer Handelsprodukte oder Spuren.',
            time_basis='Redaktioneller Zeitplan ab den ausdrücklich angegebenen verzehrfertigen Zutaten; Kochversuche wurden nicht durchgeführt.',
            product_review=product_note,
            references=[
                'https://www.dzg-online.de/start-ein-glutenfreies-leben',
                'https://www.laves.niedersachsen.de/startseite/lebensmittel/kennzeichnung/allergenkennzeichnung-129841.html',
                'https://www.dm.de/p/d/1639533/davert-griess-2-minuten-polenta-glutenfrei',
            ])
        assert recipe['verified_allergens'] == []
        assert set(recipe['verified_diets']) == {'Vegan', 'Vegetarisch'}
        assert 0 < recipe['active_minutes'] <= recipe['prep_minutes'] <= 15
        for item in recipe['ingredients']:
            item.update(ingredient_id=identity[item['ingredient_id']]['id'],
                        name=identity[item['step_key']]['name'])
    assert len({r['name'].casefold() for r in records}) == 32
    pack = dict(version=VERSION, reviewed_on='2026-12-10',
                ingredient_identity=identity, recipes=records,
                expected_existing_recipes=[dict(id=r['id'], name=r['name']) for r in baseline])
    (ROOT / 'supabase/data/quick_dinners_20261210.json').write_text(
        json.dumps(pack, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    (ROOT / 'supabase/data/quick_dinner_nutrition_basis_20261210.json').write_text(
        json.dumps({key: base.PROFILES[key] for key in sorted(used)}, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    template = (ROOT / 'tool/zutio_recipe_expansion.sql').read_text(encoding='utf-8')
    template = template.replace('zutio-recipe-expansion-20261207', VERSION)
    template = template.replace('<> 120', '<> 32').replace('exactly 120', 'exactly 32')
    sql = template.replace('/* ZUTIO_DATA */', json.dumps(pack, ensure_ascii=False, separators=(',', ':')))
    sql += "\nselect count(*) as imported_recipes, min(prep_minutes) as min_minutes, max(prep_minutes) as max_minutes from public.recipes where id like 'quick-20261210-%' and is_published and deleted_at is null;\n"
    (ROOT / 'supabase/migrations/202612100001_quick_dinner_coverage.sql').write_text(sql, encoding='utf-8')
    # Full API-shaped merged snapshot for the real Dart planner, without a write.
    merged = copy.deepcopy(baseline)
    for recipe in records:
        merged.append({**recipe, 'is_published': True, 'deleted_at': None,
            'recipe_ingredients': [{**i, 'ingredients': {'name': i['name']}}
                                   for i in recipe['ingredients']]})
    (ROOT / 'build/quick-dinners-proposed-catalog.json').write_text(
        json.dumps(merged, ensure_ascii=False), encoding='utf-8')
    (ROOT / 'build/quick-dinners-before.json').write_text(
        json.dumps(baseline, ensure_ascii=False), encoding='utf-8')
    print(f'Prepared {len(records)} original quick dinners, {len(used)} ingredients; live catalog unchanged.')


if __name__ == '__main__':
    build()
