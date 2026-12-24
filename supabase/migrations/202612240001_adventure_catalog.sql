begin;

create schema adventure_private;
revoke all on schema adventure_private from public;

create table adventure_private.members (
  user_id uuid primary key references auth.users on delete cascade,
  role text not null check (role in ('viewer', 'editor'))
);
alter table adventure_private.members enable row level security;
create unique index adventure_one_editor on adventure_private.members (role) where role = 'editor';

create function public.adventure_role() returns text
language sql stable security definer set search_path = ''
as $$
  select role from adventure_private.members where user_id = (select auth.uid())
$$;
revoke all on function public.adventure_role() from public, anon, authenticated;
grant execute on function public.adventure_role() to authenticated;

create function adventure_private.valid_coordinates(coords jsonb) returns boolean
language plpgsql immutable strict set search_path = ''
as $$
begin
  if jsonb_typeof(coords) <> 'array' or jsonb_typeof(coords) is null then return false; end if;
  if jsonb_array_length(coords) <> 2 then return false; end if;
  if jsonb_typeof(coords->0) <> 'number' or jsonb_typeof(coords->1) <> 'number' then return false; end if;
  return abs((coords->>0)::numeric) <= 180 and abs((coords->>1)::numeric) <= 90;
end
$$;

create function adventure_private.valid_point(point jsonb) returns boolean
language sql immutable strict set search_path = ''
as $$
  select coalesce(point->>'type' = 'Point' and adventure_private.valid_coordinates(point->'coordinates'), false)
$$;

create function adventure_private.valid_track(track jsonb) returns boolean
language plpgsql immutable strict set search_path = ''
as $$
declare
  feature jsonb;
  shape jsonb;
  lines jsonb;
  segment jsonb;
  coords jsonb;
  point_count integer := 0;
begin
  if track->>'type' is distinct from 'FeatureCollection'
     or jsonb_typeof(track->'features') is distinct from 'array' then return false; end if;
  for feature in select value from jsonb_array_elements(track->'features') loop
    shape := feature->'geometry';
    if feature->>'type' is distinct from 'Feature'
       or jsonb_typeof(shape->'coordinates') is distinct from 'array' then return false; end if;
    case shape->>'type'
      when 'LineString' then lines := jsonb_build_array(shape->'coordinates');
      when 'MultiLineString' then lines := shape->'coordinates';
      else return false;
    end case;
    if jsonb_array_length(lines) = 0 then return false; end if;
    for segment in select value from jsonb_array_elements(lines) loop
      if jsonb_typeof(segment) <> 'array' then return false; end if;
      if jsonb_array_length(segment) < 2 then return false; end if;
      point_count := point_count + jsonb_array_length(segment);
      if point_count > 50000 then return false; end if;
      for coords in select value from jsonb_array_elements(segment) loop
        if not adventure_private.valid_coordinates(coords) then return false; end if;
      end loop;
    end loop;
  end loop;
  return point_count > 0;
end
$$;

create table public.items (
  id text primary key default gen_random_uuid()::text check (id ~ '^[a-z0-9-]{1,100}$'),
  kind text not null check (kind in ('visit', 'route')),
  name text not null check (char_length(btrim(name)) between 1 and 160),
  description text not null default '' check (char_length(description) <= 4000),
  category text not null default '' check (char_length(category) <= 80),
  source_url text not null default '' check (source_url = '' or (source_url ~* '^https?://' and char_length(source_url) <= 2000)),
  bonus_task text not null default '' check (char_length(bonus_task) <= 1000),
  status text not null default 'draft' check (status in ('draft', 'published', 'archived')),
  point jsonb check (adventure_private.valid_point(point)),
  start_point jsonb check (adventure_private.valid_point(start_point)),
  finish_point jsonb check (adventure_private.valid_point(finish_point)),
  turnaround_point jsonb check (adventure_private.valid_point(turnaround_point)),
  path jsonb check (adventure_private.valid_track(path)),
  geometry_status text check (geometry_status in ('provisional', 'verified')),
  gpx_filename text not null default '' check (char_length(gpx_filename) <= 255),
  suggested_distance text not null default '' check (char_length(suggested_distance) <= 100),
  terrain text not null default '' check (char_length(terrain) <= 80),
  difficulty text not null default '' check (char_length(difficulty) <= 80),
  start_description text not null default '' check (char_length(start_description) <= 240),
  sort_order integer not null default 2147483647,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (
    (kind = 'visit' and point is not null and start_point is null and finish_point is null
      and turnaround_point is null and path is null and geometry_status is null)
    or (kind = 'route' and point is null and start_point is not null and finish_point is not null
      and path is not null and geometry_status is not null
      and (turnaround_point is null or finish_point = start_point))
  )
);

create table public.item_photos (
  id bigint generated always as identity primary key,
  item_id text not null references public.items on delete cascade,
  sort_order integer not null default 0,
  image_url text check (image_url ~* '^https?://'),
  object_path text,
  alt_text text not null default '',
  credit text not null default '',
  source_url text check (source_url ~* '^https?://'),
  check ((image_url is null) <> (object_path is null)),
  unique (item_id, sort_order),
  unique (object_path)
);

create table public.item_progress (
  item_id text primary key references public.items on delete cascade,
  completed boolean not null default false,
  bonus_completed boolean not null default false,
  notes text not null default '' check (char_length(notes) <= 1000),
  updated_at timestamptz not null default now()
);

create table adventure_private.completion_events (
  id bigint generated always as identity primary key,
  item_id text not null references public.items on delete cascade,
  task text not null check (task in ('completed', 'bonus')),
  notes text not null,
  created_at timestamptz not null default now()
);
alter table adventure_private.completion_events enable row level security;
create index adventure_events_item on adventure_private.completion_events (item_id);

alter table public.items enable row level security;
alter table public.item_progress enable row level security;
alter table public.item_photos enable row level security;
revoke all on public.items, public.item_progress, public.item_photos from public, anon, authenticated;
grant select on public.items, public.item_progress, public.item_photos to authenticated;

create policy adventure_catalog_read on public.items for select to authenticated using (
  (select public.adventure_role()) = 'editor'
  or ((select public.adventure_role()) = 'viewer' and status = 'published')
);
create policy adventure_progress_read on public.item_progress for select to authenticated using (
  exists (select from public.items where items.id = item_progress.item_id)
);
create policy adventure_photos_read on public.item_photos for select to authenticated using (
  exists (select from public.items where items.id = item_photos.item_id)
);

insert into storage.buckets (id, name, public) values ('adventure-photos', 'adventure-photos', false);
create policy adventure_photo_objects_read on storage.objects for select to authenticated using (
  bucket_id = 'adventure-photos' and (
    (select public.adventure_role()) = 'editor' or
    exists (select from public.item_photos where object_path = storage.objects.name)
  )
);
create policy adventure_photo_objects_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'adventure-photos' and (select public.adventure_role()) = 'editor');
create policy adventure_photo_objects_delete on storage.objects for delete to authenticated
  using (bucket_id = 'adventure-photos' and (select public.adventure_role()) = 'editor');

create function public.save_adventure_item(item_key text, item_kind text, payload jsonb) returns text
language plpgsql security definer set search_path = ''
as $$
declare
  draft public.items;
  saved_id text;
begin
  if public.adventure_role() is distinct from 'editor' then
    raise insufficient_privilege using message = 'Editing access is required.';
  end if;
  draft := jsonb_populate_record(null::public.items, payload);
  if item_key is null then
    insert into public.items (kind, name, description, category, source_url, bonus_task, status,
      point, start_point, finish_point, turnaround_point, path, geometry_status, gpx_filename,
      suggested_distance, terrain, difficulty, start_description)
    values (item_kind, draft.name, draft.description, draft.category, draft.source_url, draft.bonus_task,
      draft.status, draft.point, draft.start_point, draft.finish_point, draft.turnaround_point,
      draft.path, draft.geometry_status, draft.gpx_filename, draft.suggested_distance, draft.terrain,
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
  return saved_id;
end
$$;

create function public.delete_adventure_item(item_key text) returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if public.adventure_role() is distinct from 'editor' then
    raise insufficient_privilege using message = 'Editing access is required.';
  end if;
  delete from public.items where id = item_key;
  if not found then raise sqlstate 'PT404' using message = 'This item was already removed.'; end if;
end
$$;

create function public.save_adventure_progress(item_key text, main_done boolean, bonus_done boolean, editor_notes text)
returns public.item_progress language plpgsql security definer set search_path = ''
as $$
declare
  previous public.item_progress;
  saved public.item_progress;
begin
  if public.adventure_role() is distinct from 'editor' then
    raise insufficient_privilege using message = 'Editing access is required.';
  end if;
  perform 1 from public.items where id = item_key for update;
  if not found then raise sqlstate 'PT404' using message = 'This item was already removed.'; end if;
  select * into previous from public.item_progress where item_id = item_key;
  insert into public.item_progress (item_id, completed, bonus_completed, notes) values
    (item_key, main_done, bonus_done, btrim(editor_notes))
  on conflict (item_id) do update set completed = excluded.completed, bonus_completed = excluded.bonus_completed,
    notes = excluded.notes, updated_at = now()
  returning * into saved;
  if saved.completed and not coalesce(previous.completed, false) then
    insert into adventure_private.completion_events (item_id, task, notes) values (item_key, 'completed', saved.notes);
  end if;
  if saved.bonus_completed and not coalesce(previous.bonus_completed, false) then
    insert into adventure_private.completion_events (item_id, task, notes) values (item_key, 'bonus', saved.notes);
  end if;
  return saved;
end
$$;

revoke all on function public.save_adventure_item(text, text, jsonb), public.delete_adventure_item(text),
  public.save_adventure_progress(text, boolean, boolean, text) from public, anon, authenticated;
grant execute on function public.save_adventure_item(text, text, jsonb), public.delete_adventure_item(text),
  public.save_adventure_progress(text, boolean, boolean, text) to authenticated;

commit;
