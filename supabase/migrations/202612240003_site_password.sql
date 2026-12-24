begin;

-- Separate website sessions from any tokens issued by the retired viewer flow.
alter table adventure_private.viewer_sessions add column site_session boolean not null default false;

create function adventure_private.site_items(item_key text default null) returns jsonb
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
    from public.item_photos photo where photo.item_id = item.id and photo.image_url is not null
  ) photos on true
  where item_key is null or item.id = item_key
$$;

create function adventure_private.site_save_item(item_key text, item_kind text, fields jsonb) returns text
language plpgsql set search_path = ''
as $$
declare
  draft public.items := jsonb_populate_record(null::public.items, fields);
  saved_id text;
begin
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

create function adventure_private.site_save_progress(item_key text, main_done boolean, bonus_done boolean, editor_notes text)
returns public.item_progress language plpgsql set search_path = ''
as $$
declare
  previous public.item_progress;
  saved public.item_progress;
begin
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

create function public.adventure_site(command text, session_token text, payload jsonb) returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  settings adventure_private.viewer_password;
  password text;
  new_token text;
  session_digest bytea;
  saved_id text;
begin
  if command = 'session' then
    password := payload->>'password';
    if password is null or octet_length(password) not between 1 and 72 then
      return jsonb_build_object('error', 'That password did not match.', 'status', 401);
    end if;
    select * into settings from adventure_private.viewer_password where singleton for update;
    if not found then raise sqlstate 'PT503' using message = 'The site password has not been set.'; end if;
    if settings.attempt_window <= now() - interval '5 minutes' then
      settings.attempt_window := now();
      settings.failures := 0;
    end if;
    if settings.failures >= 10 then
      raise sqlstate 'PT429' using message = 'Too many incorrect passwords. Try again in five minutes.';
    end if;
    if extensions.crypt(password, settings.password_hash) is distinct from settings.password_hash then
      update adventure_private.viewer_password set failures = settings.failures + 1,
        attempt_window = settings.attempt_window where singleton;
      return jsonb_build_object('error', 'That password did not match.', 'status', 401);
    end if;
    update adventure_private.viewer_password set failures = 0, attempt_window = now() where singleton;
    delete from adventure_private.viewer_sessions where expires_at <= now();
    new_token := encode(extensions.gen_random_bytes(32), 'hex');
    insert into adventure_private.viewer_sessions (token_hash, expires_at, site_session)
      values (extensions.digest(new_token, 'sha256'), now() + interval '24 hours', true);
    return jsonb_build_object('token', new_token);
  end if;

  if session_token is not null and session_token ~ '^[0-9a-f]{64}$' then
    session_digest := extensions.digest(session_token, 'sha256');
  end if;
  if command = 'logout' then
    delete from adventure_private.viewer_sessions as session where session.token_hash = session_digest
      and session.site_session;
    return '{}'::jsonb;
  end if;
  if not exists (
    select 1 from adventure_private.viewer_sessions as session
    where session.token_hash = session_digest and session.site_session and session.expires_at > now()
  ) then
    raise sqlstate 'PT401' using message = 'Enter the site password to continue.';
  end if;

  case command
    when 'items' then return jsonb_build_object('items', adventure_private.site_items());
    when 'save-item' then
      saved_id := adventure_private.site_save_item(payload->>'id', payload->>'kind', payload->'row');
      return jsonb_build_object('item', adventure_private.site_items(saved_id)->0);
    when 'delete-item' then
      delete from public.items where id = payload->>'id';
      if not found then raise sqlstate 'PT404' using message = 'This item was already removed.'; end if;
      return '{}'::jsonb;
    when 'progress' then
      return jsonb_build_object('progress', adventure_private.site_save_progress(
        payload->>'id', (payload->>'completed')::boolean, (payload->>'bonus')::boolean, payload->>'notes'
      ));
    else raise sqlstate 'PT400' using message = 'Unknown site command.';
  end case;
end
$$;

revoke all on function adventure_private.site_items(text), adventure_private.site_save_item(text, text, jsonb),
  adventure_private.site_save_progress(text, boolean, boolean, text) from public, anon, authenticated;
revoke all on function public.adventure_site(text, text, jsonb) from public, anon, authenticated;
revoke all on function public.set_adventure_viewing_password(text),
  public.open_adventure_viewing_session(text), public.read_adventure_viewer_catalog(text),
  public.close_adventure_viewing_session(text), public.save_adventure_item(text, text, jsonb),
  public.delete_adventure_item(text), public.save_adventure_progress(text, boolean, boolean, text)
  from public, anon, authenticated;
revoke all on public.items, public.item_progress, public.item_photos from public, anon, authenticated;
alter policy adventure_photo_objects_read on storage.objects using (false);
alter policy adventure_photo_objects_insert on storage.objects with check (false);
alter policy adventure_photo_objects_delete on storage.objects using (false);
grant execute on function public.adventure_site(text, text, jsonb) to anon;

commit;
