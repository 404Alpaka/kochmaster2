begin;

-- Keep the published main dish complete on its own, including for older apps.
alter table public.recipes
  add column if not exists occasion text,
  add column if not exists search_terms text[] not null default '{}',
  add column if not exists side_dish_hint text;

create table if not exists public.recipe_side_dishes (
  recipe_id text not null references public.recipes(id) on delete cascade,
  id text not null check (id ~ '^[a-z0-9_-]+$'),
  label text not null check (btrim(label) <> ''),
  sort_order integer not null default 0,
  selected_by_default boolean not null default false,
  after_step integer not null check (after_step >= 0),
  steps text[] not null check (cardinality(steps) > 0 and array_position(steps,null) is null),
  active_minutes integer not null default 0 check (active_minutes >= 0),
  extra_minutes integer not null default 0 check (extra_minutes >= 0),
  category text,
  primary key (recipe_id,id)
);
-- All amounts refer to the serving count of the main recipe.
create table if not exists public.recipe_side_ingredients (
  recipe_id text not null,
  side_id text not null,
  ingredient_id text not null references public.ingredients(id),
  unit text not null check (unit in ('g','ml','Stück')),
  quantity numeric not null check (quantity > 0 and quantity < 'Infinity'::numeric),
  sort_order integer not null default 0,
  primary key (recipe_id,side_id,ingredient_id,unit),
  foreign key (recipe_id,side_id) references public.recipe_side_dishes(recipe_id,id) on delete cascade
);
create index if not exists recipe_side_ingredient_idx on public.recipe_side_ingredients(ingredient_id);
alter table public.recipe_side_dishes enable row level security;
alter table public.recipe_side_ingredients enable row level security;
revoke all on public.recipe_side_dishes, public.recipe_side_ingredients from public, anon, authenticated;
grant select on public.recipe_side_dishes, public.recipe_side_ingredients to anon, authenticated;

-- Visibility follows the existing recipes policies (published or recipe admin).
drop policy if exists visible_recipe_sides on public.recipe_side_dishes;
create policy visible_recipe_sides on public.recipe_side_dishes for select to anon, authenticated
  using (exists (select 1 from public.recipes r where r.id = recipe_side_dishes.recipe_id));
drop policy if exists visible_recipe_side_items on public.recipe_side_ingredients;
create policy visible_recipe_side_items on public.recipe_side_ingredients for select to anon, authenticated
  using (exists (select 1 from public.recipes r where r.id = recipe_side_ingredients.recipe_id));
drop policy if exists visible_side_ingredients on public.ingredients;
create policy visible_side_ingredients on public.ingredients for select to anon, authenticated
  using (exists (select 1 from public.recipe_side_ingredients si where si.ingredient_id = ingredients.id));

-- A replay must not overwrite edits or republish a withdrawn recipe.
do $seed$
declare
  rid constant text := 'zutio-christmas-duck';
begin
  if exists (select 1 from public.recipes where id=rid) then
    return;
  end if;
  insert into public.ingredients(id,name) values ('zutio-i-ganze-ente','Ganze Ente')
    on conflict (id) do nothing;
  if not exists (select 1 from public.ingredients where id='zutio-i-ganze-ente' and name='Ganze Ente') then
    raise exception 'Unexpected ingredient id for whole duck';
  end if;
  insert into public.recipes (
    id,name,prep_minutes,servings,steps,is_published,image_url,categories,meal_types,
    active_minutes,main_ingredient,cost_class,occasion,search_terms,side_dish_hint
  ) values (
    rid,'Weihnachtsente mit Orangensauce',180,4,array[
      'Backofen auf 170 °C Ober-/Unterhitze vorheizen. {{ingredient:orange}} waschen, einige Scheiben für den Bräter abschneiden und den Rest für die Sauce auspressen. Die Garzeit gilt für eine aufgetaute Ente von etwa 2,4 kg.',
      'Innereien entnehmen. Die Ente nicht waschen. Mit Küchenpapier trocken tupfen, innen und außen salzen und pfeffern. Mit der Brust nach oben in den Bräter legen. Hände, Arbeitsflächen und Geräte gründlich reinigen.',
      'Orangenscheiben und {{ingredient:thyme}} um die Ente verteilen. {{ingredient:water}} angießen. Auf der unteren Schiene etwa 2 Stunden braten. Währenddessen die gewählten Beilagen vorbereiten. Regelmäßig prüfen und bei Bedarf heißes Wasser nachgießen.',
      'Nach insgesamt 2 Stunden Bratzeit die Temperatur auf 210 °C erhöhen und die Haut 15–20 Minuten knusprig bräunen. Bei starker Bräunung locker abdecken.',
      'An den dicksten Stellen von Brust und Keulen abseits vom Knochen messen. Die Ente muss überall mindestens 70 °C für 2 Minuten erreichen. Falls nötig weitergaren und erneut prüfen. Anschließend 10 Minuten ruhen lassen.',
      'Bratensaft durch ein Sieb in einen Topf gießen und das Fett abschöpfen. Orangensaft zugeben und 5–8 Minuten kräftig einkochen. Mit Salz und Pfeffer abschmecken.',
      'Die Ente tranchieren und die Orangensauce separat dazu reichen.'
    ], true, 'https://xeujowhyrwymrgjvfjhz.supabase.co/storage/v1/object/public/recipe-images/editorial-weihnachtsente-v1.png',
    array['meat','main'], array['dinner'],30,'Ente','high','christmas',
    array['Weihnachten','Grillente','Entenbraten','Knödel','Klöße'],
    'Plane etwa eine ganze Ente (2,4 kg) für vier Personen ein. Das Gewicht in der Zutatenliste ist ein Richtwert.'
  );
  insert into public.recipe_ingredients(recipe_id,ingredient_id,quantity,unit,step_key) values
    (rid,'zutio-i-ganze-ente',2400,'g','duck'),
    (rid,'zutio-ing-1b4c9133da73a7113224043144',2,'Stück','orange'),
    (rid,'zutio-ing-9bcf7fafbd9d82cbb26394d884',4,'g','thyme'),
    (rid,'zutio-i-salt',12,'g','salt'),
    (rid,'zutio-ing-29beec32263d62c77ba9fc999b',2,'g','pepper'),
    (rid,'zutio-ing-8bafa567642f12dcf2ccfe06e1',400,'ml','water');

  insert into public.recipe_side_dishes
    (recipe_id,id,label,sort_order,selected_by_default,after_step,steps,active_minutes,category) values
    (rid,'cabbage','Apfelrotkohl',1,true,3,array[
      'Nach 45 Minuten Bratzeit den Rotkohl ohne Strunk fein hobeln, Zwiebeln und entkernte Äpfel würfeln. Zwiebeln in der Butter anschwitzen, Zucker kurz karamellisieren lassen. Kohl und Äpfel unterheben.',
      'Apfelessig und einen Schuss Wasser zum Kohl geben, salzen und zugedeckt 60–75 Minuten sanft schmoren. Gelegentlich umrühren, bei Bedarf Wasser nachgießen und anschließend warm halten.'
    ],15,null),
    (rid,'potatoes','Salzkartoffeln',2,false,3,array[
      'Nach insgesamt 105 Minuten Bratzeit die Kartoffeln schälen, gleich groß schneiden und mit kaltem Salzwasser aufsetzen. Ab dem Aufkochen 18–22 Minuten garen, abgießen und ausdampfen lassen.'
    ],10,'potato'),
    (rid,'dumplings','Kartoffelklöße',3,true,4,array[
      'Während die Ente bräunt, die Kartoffelklöße nach Packungsangabe in einem eigenen Topf gar ziehen lassen. Mit einer Schaumkelle herausheben und warm halten.'
    ],5,'potato');
  insert into public.recipe_side_ingredients(recipe_id,side_id,ingredient_id,quantity,unit,sort_order) values
    (rid,'cabbage','km-ing-9932d25f1d6099025315c5991886999d',800,'g',1),
    (rid,'cabbage','zutio-ing-d2a7cb80b80cc8b7e6581c3a32',100,'g',2),
    (rid,'cabbage','km-ing-d001ae28ec247c79c45902cfe30203eb',200,'g',3),
    (rid,'cabbage','km-ing-d74fdde2944f475adc4a85e349d4ee7b',20,'g',4),
    (rid,'cabbage','km-ing-4635c0015b2084afcc7cb39593545e06',10,'g',5),
    (rid,'cabbage','zutio-ing-bafa13a977513c209c599e337e',30,'ml',6),
    (rid,'cabbage','zutio-i-salt',4,'g',7),
    (rid,'potatoes','potato',800,'g',1),
    (rid,'potatoes','zutio-i-salt',8,'g',2),
    (rid,'dumplings','zutio-i-dumpling',600,'g',1);
end $seed$;
notify pgrst,'reload schema';
commit;
