begin;

-- Curated food synonyms, independent of retailer SKUs and package sizes.
-- No private receipt lines or user corrections are collected here.
create table if not exists public.receipt_ingredient_aliases (
  label text not null check(length(btrim(label)) between 3 and 90 and label !~ '[[:cntrl:]]'),
  label_key text generated always as (trim(regexp_replace(
    replace(replace(replace(replace(lower(label),'ä','ae'),'ö','oe'),'ü','ue'),'ß','ss'),
    '[^a-z0-9]+',' ','g'))) stored primary key,
  ingredient_id text not null references public.ingredients(id) on delete cascade,
  check(length(label_key) >= 3)
);
create index if not exists receipt_ingredient_aliases_ingredient
  on public.receipt_ingredient_aliases(ingredient_id);
alter table public.receipt_ingredient_aliases enable row level security;
revoke all on public.receipt_ingredient_aliases from public, anon, authenticated;
grant select on public.receipt_ingredient_aliases to anon, authenticated;
drop policy if exists visible_receipt_aliases on public.receipt_ingredient_aliases;
create policy visible_receipt_aliases on public.receipt_ingredient_aliases
  for select to anon, authenticated using (exists (
    select 1 from public.ingredients i where i.id = receipt_ingredient_aliases.ingredient_id
  ));

-- Resolve against this installation's own ingredient IDs, skipping ambiguous names.
with vocabulary(name,aliases) as (values
  ('Rinderhackfleisch',array['Rind Hackfl','Rinderhackfl','Rd Hackfl','Hackfl Rind','Rind Gehacktes','Rinder Hack']),
  ('Hackfleisch aus Rind und Schwein, roh',array['Hackfl Gemischt','Hackfl Gem','Gem Hackfl','Hackfleisch halb halb']),
  ('Hähnchenbrustfilet',array['Hähnchen Brustfilet','Hähnchenbr Filet','Hähnchen Brustf','Hähnchenbrustfilets']),
  ('Ganze Ente',array['Grill Ente','Grillente','Bratente','Ente küchenfertig','Ente bratfertig']),
  ('Eier',array['Freilandeier','Eier Freiland','Eier Bodenhaltung','Hühnereier','Eier FH','Eier BH']),
  ('Sahne',array['Schlagrahm','Schlag Sahne','Schlagsahne','Schlagsahne 30 Fett']),
  ('Magerquark',array['Speisequark Magerstufe','Speiseq Mager','Mager Quark','Quark Magerstufe']),
  ('Quark',array['Speisequark','Speise Quark']),
  ('Naturjoghurt',array['Joghurt natur','Natur Joghurt','Naturjogurt','Jogurt natur']),
  ('Joghurt',array['Jogurt','Yoghurt']),
  ('Milch',array['H Milch','Haltbare Vollmilch','Frische Vollmilch']),
  ('Butter',array['Deutsche Markenbutter','Marken Butter','Süßrahmbutter']),
  ('Geriebener Gouda',array['Gouda gerieben','Gouda ger','Reibekäse Gouda']),
  ('Kartoffeln',array['Speisekartoffeln','Speise Kartoffeln','Kartoffeln festkochend','Kartoffeln mehligkochend']),
  ('Frühlingszwiebeln',array['Lauchzwiebeln','Bundzwiebeln','Frühl Zwiebeln']),
  ('Zwiebeln',array['Speisezwiebeln','Speise Zwiebeln']),
  ('Rote Zwiebel',array['Zwiebeln rot','Zwiebel rot']),
  ('Karotten',array['Möhren','Speisemöhren','Bundmöhren','Mohrrüben']),
  ('Tomaten',array['Rispentomaten','Tomaten Rispe','Strauchtomaten']),
  ('Kirschtomaten',array['Cherry Tomaten','Cherrytomaten','Cherry Rispen Tomaten']),
  ('Passierte Tomaten',array['Tomaten passiert','Tomatenpassata','Passata di Pomodoro']),
  ('Lorbeerblatt',array['Lorbeerblätter']),
  ('Paprika',array['Paprikaschoten','Gemüsepaprika']),
  ('Rote Paprika',array['Paprika rot','Paprikaschote rot']),
  ('Blumenkohl',array['Karfiol']),
  ('Lauch',array['Porree','Porreestange']),
  ('Feldsalat',array['Rapunzel Salat','Vogerlsalat']),
  ('Aubergine',array['Melanzani']),
  ('Erbsen, TK',array['TK Erbsen','Tiefkühlerbsen','Erbsen tiefgefroren']),
  ('Weizenmehl Type 405',array['Weizenmehl 405','Weizen Mehl T405','Weizenmehl Typ 405']),
  ('Weizenmehl Type 550',array['Weizenmehl 550','Weizen Mehl T550','Weizenmehl Typ 550']),
  ('Semmelbrösel',array['Paniermehl','Semmelmehl']),
  ('Basmatireis',array['Basmati Reis']),
  ('Olivenöl',array['Olivenöl nativ extra','Natives Olivenöl extra']),
  ('Weizentortilla',array['Weizentortillas','Weizen Tortillas'])
), targets as (
  select lower(name) as normalized,min(id) as id from public.ingredients
  group by lower(name) having count(*)=1
)
insert into public.receipt_ingredient_aliases(label,ingredient_id)
select a.label,t.id from vocabulary v
join targets t on t.normalized=lower(v.name)
cross join lateral unnest(v.aliases) as a(label)
on conflict (label_key) do nothing;
notify pgrst,'reload schema';
commit;
