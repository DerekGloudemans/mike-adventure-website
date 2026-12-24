begin;

create extension if not exists pgcrypto with schema extensions;

drop policy adventure_catalog_read on public.items;
create policy adventure_catalog_read on public.items for select to authenticated
  using ((select public.adventure_role()) = 'editor');

create table adventure_private.viewer_password (
  singleton boolean primary key default true check (singleton),
  password_hash text not null,
  failures integer not null default 0,
  attempt_window timestamptz not null default now()
);

create table adventure_private.viewer_sessions (
  token_hash bytea primary key,
  expires_at timestamptz not null
);
alter table adventure_private.viewer_password enable row level security;
alter table adventure_private.viewer_sessions enable row level security;

create function public.set_adventure_viewing_password(new_password text) returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if public.adventure_role() is distinct from 'editor' then
    raise insufficient_privilege using message = 'Editing access is required.';
  end if;
  if new_password is null or length(new_password) < 12 or octet_length(new_password) > 72 then
    raise sqlstate 'PT400' using message = 'Use at least 12 characters and at most 72 bytes.';
  end if;
  insert into adventure_private.viewer_password (password_hash)
  values (extensions.crypt(new_password, extensions.gen_salt('bf', 10)))
  on conflict (singleton) do update
    set password_hash = excluded.password_hash, failures = 0, attempt_window = now();
  delete from adventure_private.viewer_sessions;
end
$$;

create function public.open_adventure_viewing_session(viewing_password text) returns text
language plpgsql security definer set search_path = ''
as $$
declare
  settings adventure_private.viewer_password;
  session_token text;
begin
  if viewing_password is null or length(viewing_password) < 12 or octet_length(viewing_password) > 72 then
    return null;
  end if;
  select * into settings from adventure_private.viewer_password where singleton for update;
  if not found then return null; end if;
  if settings.attempt_window <= now() - interval '5 minutes' then
    settings.attempt_window := now();
    settings.failures := 0;
  end if;
  if settings.failures >= 10 then
    raise sqlstate 'PT429' using message = 'Too many incorrect viewing passwords. Try again in five minutes.';
  end if;
  if extensions.crypt(viewing_password, settings.password_hash) is distinct from settings.password_hash then
    update adventure_private.viewer_password set failures = settings.failures + 1,
      attempt_window = settings.attempt_window where singleton;
    return null;
  end if;
  update adventure_private.viewer_password set failures = 0, attempt_window = now() where singleton;
  delete from adventure_private.viewer_sessions where expires_at <= now();
  session_token := encode(extensions.gen_random_bytes(32), 'hex');
  insert into adventure_private.viewer_sessions (token_hash, expires_at)
    values (extensions.digest(session_token, 'sha256'), now() + interval '24 hours');
  return session_token;
end
$$;

create function public.read_adventure_viewer_catalog(viewing_token text) returns jsonb
language plpgsql stable security definer set search_path = ''
as $$
begin
  if viewing_token is null or viewing_token !~ '^[0-9a-f]{64}$' or not exists (
    select from adventure_private.viewer_sessions
      where token_hash = extensions.digest(viewing_token, 'sha256') and expires_at > now()
  ) then
    raise sqlstate 'PT401' using message = 'Enter the viewing password to continue.';
  end if;
  return (
    select coalesce(jsonb_agg(to_jsonb(item) || jsonb_build_object(
      'item_progress', to_jsonb(progress),
      'item_photos', photos.records
    ) order by item.sort_order, item.created_at, item.id), '[]'::jsonb)
    from public.items item
    left join public.item_progress progress on progress.item_id = item.id
    left join lateral (
      select coalesce(jsonb_agg(jsonb_build_object(
        'image_url', photo.image_url, 'source_url', photo.source_url,
        'credit', photo.credit, 'sort_order', photo.sort_order
      ) order by photo.sort_order), '[]'::jsonb) as records
      from public.item_photos photo where photo.item_id = item.id and photo.image_url is not null
    ) photos on true
    where item.status = 'published'
  );
end
$$;

create function public.close_adventure_viewing_session(viewing_token text) returns void
language sql security definer set search_path = ''
as $$
  delete from adventure_private.viewer_sessions
    where token_hash = extensions.digest(viewing_token, 'sha256')
$$;

revoke all on function public.set_adventure_viewing_password(text),
  public.open_adventure_viewing_session(text), public.read_adventure_viewer_catalog(text),
  public.close_adventure_viewing_session(text) from public, anon, authenticated;
grant execute on function public.set_adventure_viewing_password(text) to authenticated;
grant execute on function public.open_adventure_viewing_session(text),
  public.read_adventure_viewer_catalog(text), public.close_adventure_viewing_session(text) to anon;

commit;
