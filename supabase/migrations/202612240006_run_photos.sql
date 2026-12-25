begin;

create or replace function adventure_private.site_save_item(item_key text, item_kind text, fields jsonb) returns text
language plpgsql set search_path = ''
as $$
declare
  draft public.items := jsonb_populate_record(null::public.items, fields);
  photo jsonb := fields->'photo';
  photo_url text := nullif(btrim(photo->>'image_url'), '');
  photo_order integer;
  saved_id text;
begin
  if item_kind = 'route' and (item_key is null or photo is not null) and photo_url is null then
    raise sqlstate 'PT400' using message = 'Enter a photo URL for this run.';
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

  if item_kind = 'route' and photo_url is not null then
    select coalesce(min(sort_order) filter (where image_url is not null), coalesce(max(sort_order), -1) + 1)
    into photo_order from public.item_photos where item_id = saved_id;
    insert into public.item_photos (item_id, sort_order, image_url, source_url, credit)
    values (saved_id, photo_order, photo_url, nullif(btrim(photo->>'source_url'), ''), coalesce(photo->>'credit', ''))
    on conflict (item_id, sort_order) do update set image_url = excluded.image_url,
      source_url = excluded.source_url, credit = excluded.credit, object_path = null;
  end if;

  return saved_id;
end
$$;

with photos(item_id, filename, source_url, credit) as (
  values
  ('rengstorff-park-loop', 'rengstorff.jpg',
    'https://commons.wikimedia.org/wiki/File:Rengstorff_Park,_Mountain_View,_California,_March_2019.jpg',
    'Rengstorff Park · Steven Baltakatei Sandoval · CC BY-SA 4.0'),
  ('cuesta-park-loop', 'cuesta.jpg',
    'https://commons.wikimedia.org/wiki/File:Cuesta_Park_entrance_-_panoramio.jpg',
    'Cuesta Park entrance · Jonah Probell · CC BY-SA 3.0'),
  ('vista-slope-loop', 'vista.jpg',
    'https://commons.wikimedia.org/wiki/File:Shoreline_Amphitheatre.jpg',
    'Nearby Shoreline Amphitheatre · Coolcaesar · CC BY-SA 3.0'),
  ('crittenden-hill-loop', 'crittenden.jpg',
    'https://commons.wikimedia.org/wiki/File:Shoreline_Park,_Mountain_View,_Kite_Flying_Area_-_panoramio.jpg',
    'Nearby Shoreline Park kite field · Alexey Komarov · CC BY 3.0'),
  ('west-cliff', 'west.jpg',
    'https://commons.wikimedia.org/wiki/File:WestCliffDrive.JPG',
    'West Cliff Drive and Natural Bridges · Larry McElhiney · CC BY-SA 2.5')
)
insert into public.item_photos (item_id, sort_order, image_url, source_url, credit)
select photos.item_id, 0, 'https://derekgloudemans.github.io/mike-adventure-website/route-photos/' || filename,
  photos.source_url, photos.credit
from photos join public.items on items.id = photos.item_id and items.kind = 'route'
on conflict (item_id, sort_order) do update set image_url = excluded.image_url,
  source_url = excluded.source_url, credit = excluded.credit, object_path = null
where item_photos.item_id = 'west-cliff' and item_photos.image_url =
  'https://www.santacruz.org/wp-content/uploads/2022/08/West-Cliff-Sunset-Photo-Credit-Garrick-Ramirez-600x400.jpg';

commit;
