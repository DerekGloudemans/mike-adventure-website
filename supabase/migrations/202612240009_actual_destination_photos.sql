begin;

-- A destination photo may link to the publisher when the image cannot be hosted here.
alter table public.item_photos drop constraint item_photos_check;
alter table public.item_photos add constraint item_photos_content_check check (
  (image_url is not null and object_path is null)
  or (image_url is null and (object_path is not null or source_url is not null))
);

create or replace function adventure_private.site_items(item_key text default null) returns jsonb
language sql stable set search_path = ''
as $$
  select coalesce(jsonb_agg(to_jsonb(item) || jsonb_build_object(
    'item_progress', to_jsonb(progress), 'item_photos', photos.records
  ) order by item.sort_order, item.created_at, item.id), '[]'::jsonb)
  from public.items item
  left join public.item_progress progress on progress.item_id = item.id
  left join lateral (
    select coalesce(jsonb_agg(jsonb_build_object(
      'image_url', photo.image_url, 'source_url', photo.source_url,
      'credit', photo.credit
    ) order by photo.sort_order), '[]'::jsonb) as records
    from public.item_photos photo where photo.item_id = item.id and (photo.image_url is not null or photo.source_url is not null)
  ) photos on true
  where item_key is null or item.id = item_key
$$;

create or replace function adventure_private.site_save_item(item_key text, item_kind text, fields jsonb) returns text
language plpgsql set search_path = ''
as $$
declare
  draft public.items := jsonb_populate_record(null::public.items, fields);
  photo jsonb := fields->'photo';
  photo_url text := nullif(btrim(photo->>'image_url'), '');
  photo_source text := nullif(btrim(photo->>'source_url'), '');
  photo_order integer;
  saved_id text;
begin
  if (item_key is null or photo is not null) and photo_url is null and (item_kind = 'route' or photo_source is null) then
    raise sqlstate 'PT400' using message = 'Enter a photo URL or a destination photo source page.';
  end if;

  if item_key is null then
    insert into public.items (kind, name, description, category, source_url, bonus_task, status,
      point, start_point, finish_point, turnaround_point, path, geometry_status, gpx_filename,
      suggested_distance, terrain, difficulty, start_description)
    values (item_kind, draft.name, draft.description, draft.category, draft.source_url, draft.bonus_task,
      draft.status, draft.point, draft.start_point, draft.finish_point, draft.turnaround_point, draft.path,
      draft.geometry_status, draft.gpx_filename, draft.suggested_distance, draft.terrain,
      draft.difficulty, draft.start_description)
    returning id into saved_id;
  else
    update public.items set (name, description, category, source_url, bonus_task, status, point, start_point,
      finish_point, turnaround_point, path, geometry_status, gpx_filename, suggested_distance, terrain,
      difficulty, start_description, updated_at) =
      (draft.name, draft.description, draft.category, draft.source_url, draft.bonus_task, draft.status,
      draft.point, draft.start_point, draft.finish_point, draft.turnaround_point, draft.path,
      draft.geometry_status, draft.gpx_filename, draft.suggested_distance, draft.terrain, draft.difficulty,
      draft.start_description, now())
    where id = item_key and kind = item_kind returning id into saved_id;
    if not found then raise sqlstate 'PT404' using message = 'This item could not be found for editing.'; end if;
  end if;

  if photo_url is not null or photo_source is not null then
    select coalesce(min(sort_order) filter (where image_url is not null or source_url is not null), coalesce(max(sort_order), -1) + 1)
    into photo_order from public.item_photos where item_id = saved_id;
    insert into public.item_photos (item_id, sort_order, image_url, source_url, credit)
    values (saved_id, photo_order, photo_url, photo_source, coalesce(photo->>'credit', ''))
    on conflict (item_id, sort_order) do update set image_url = excluded.image_url,
      source_url = excluded.source_url, credit = excluded.credit, object_path = null;
  end if;

  return saved_id;
end
$$;

update public.item_photos as photo
set image_url = replacement.image_url, source_url = replacement.source_url, credit = replacement.credit
from (values
  ('boast-coffee', 'https://derekgloudemans.github.io/mike-adventure-website/route-photos/boast-coffee-van.png', null,
    'Boast Coffee van · User-provided photo'),
  ('cloud9-coffee', null, 'https://joe.coffee/locations/ca/palo-alto/cloud9-coffee-palo-alto/',
    'View Cloud9 Coffee patio photos'),
  ('haraz-coffee-house', null, 'https://maps.app.goo.gl/iL3yEZwctVBy2WEf7',
    'View Haraz Mountain View photos on Google Maps'),
  ('zombierunner-coffee', null, 'https://www.corner.inc/place/pek6jmvFuYT9',
    'View ZombieRunner Barron Park photos'),
  ('covour-coffee', null, 'https://www.mv-voice.com/palo-alto/2024/06/11/covour-coffee-a-specialty-coffee-shop-offering-lattes-with-flavors-like-burnt-honey-and-pandan-opens-in-midtown-palo-alto/',
    'View Covour Coffee photos'),
  ('1-oz-coffee', null, 'https://www.trybayarea.com/post/morning-coffee-and-pastry-at-1-oz-coffee-in-mountain-view',
    'View 1 Oz Coffee Mountain View photos'),
  ('bici-coffee', null, 'https://www.rosewoodhotels.com/en/sand-hill-menlo-park/dining/bici-coffee',
    'View Bici Coffee photos'),
  ('amandine-lounge', null, 'https://outside-eats.com/restaurants/amandine-lounge',
    'View Amandine Lounge photo'),
  ('sues-gallery-cafe', null, 'https://suesgallerycafe.com/our-story',
    'View Sue’s Gallery Cafe photos')
) as replacement (item_id, image_url, source_url, credit)
where photo.item_id = replacement.item_id and photo.credit = 'Illustrative photo · Pexels';

commit;
