begin;

-- Webhook values stay in Vault. Select the destination using the completion event time.
create or replace function adventure_private.queue_slack_completion() returns trigger
language plpgsql security definer set search_path = ''
as $$
declare
  webhook_url text;
  item public.items;
  message text;
begin
  select decrypted_secret into webhook_url
  from vault.decrypted_secrets
  where name = case when new.created_at >= timestamptz '2026-12-25 09:30:00 America/New_York'
    then 'adventure_slack_main_webhook_url' else 'adventure_slack_webhook_url' end;
  if webhook_url is null or webhook_url !~ '^https://hooks[.]slack[.]com/services/[A-Za-z0-9]+/[A-Za-z0-9]+/[A-Za-z0-9]+$' then
    return new;
  end if;

  select * into strict item from public.items where id = new.item_id;
  message := case
    when new.task = 'bonus' then 'Mike completed a new bonus challenge'
    when item.kind = 'route' then 'Mike completed a new run'
    else 'Mike completed a new destination visit'
  end || E'\n' || item.name;
  if new.task = 'bonus' and btrim(item.bonus_task) <> '' then
    message := message || E'\n' || item.bonus_task;
  end if;
  if new.notes ~ '[^[:space:]]' then
    message := message || E'\nNotes: ' || new.notes;
  end if;

  -- Escape Slack control characters in editor-authored text.
  message := replace(replace(replace(message, '&', '&amp;'), '<', '&lt;'), '>', '&gt;');
  new.slack_request_id := net.http_post(
    url := webhook_url,
    body := jsonb_build_object('text', message, 'mrkdwn', false,
      'unfurl_links', false, 'unfurl_media', false),
    timeout_milliseconds := 5000
  );
  return new;
exception when others then
  -- Keep progress saves available even when the notification cannot be queued.
  raise warning 'Could not queue Slack notification for completion event % (SQLSTATE %)', new.id, sqlstate;
  return new;
end
$$;

commit;
