-- Run from the SQL Editor as administrator. All changes made by this test roll back.
begin;

insert into adventure_private.viewer_password (password_hash)
values (extensions.crypt('Temporary site permission test', extensions.gen_salt('bf', 10)))
on conflict (singleton) do update set password_hash = excluded.password_hash, failures = 0, attempt_window = now();

set local role anon;
do $$
declare
  site_token text;
  item_key text;
  saved jsonb;
  fields jsonb := '{"name":"Permission test visit","description":"","category":"","source_url":"",
    "bonus_task":"","status":"draft","point":{"type":"Point","coordinates":[-122,37]},
    "gpx_filename":"","suggested_distance":"","terrain":"","difficulty":"","start_description":""}';
begin
  begin
    perform 1 from public.items limit 1;
    raise exception 'The publishable key can read the catalog directly.';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.adventure_site('items', null, '{}');
    raise exception 'A signed-out request could read the catalog.';
  exception when sqlstate 'PT401' then null;
  end;
  begin
    perform public.adventure_site('save-item', null, '{}');
    raise exception 'A signed-out request could write to the catalog.';
  exception when sqlstate 'PT401' then null;
  end;
  if public.adventure_site('session', null, '{"password":"wrong"}')->>'status' is distinct from '401' then
    raise exception 'Incorrect password handling failed.';
  end if;
  site_token := public.adventure_site('session', null, '{"password":"Temporary site permission test"}')->>'token';
  if site_token is null then raise exception 'The site password did not open a session.'; end if;
  saved := public.adventure_site('save-item', site_token, jsonb_build_object('kind', 'visit', 'row', fields));
  item_key := saved->'item'->>'id';
  if item_key is null then raise exception 'The session could not create an item.'; end if;
  if not exists (
    select from jsonb_array_elements(public.adventure_site('items', site_token, '{}')->'items') as item
    where item->>'id' = item_key
  ) then raise exception 'The session could not read the saved item.'; end if;
  saved := public.adventure_site('progress', site_token,
    jsonb_build_object('id', item_key, 'completed', true, 'bonus', true, 'notes', 'Permission test')
  );
  if saved->'progress'->>'completed' is distinct from 'true' then raise exception 'The session could not save progress.'; end if;
  perform public.adventure_site('delete-item', site_token, jsonb_build_object('id', item_key));
  if exists (
    select from jsonb_array_elements(public.adventure_site('items', site_token, '{}')->'items') as item
    where item->>'id' = item_key
  ) then raise exception 'The session could not delete the saved item.'; end if;
  perform public.adventure_site('logout', site_token, '{}');
  begin
    perform public.adventure_site('items', site_token, '{}');
    raise exception 'A revoked session could read the catalog.';
  exception when sqlstate 'PT401' then null;
  end;
end
$$;
rollback;

select 'Passed: site login, reads, progress, catalog writes and sign-out; direct and signed-out access denied.' as result;
