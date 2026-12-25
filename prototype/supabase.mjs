import { catalogRow, emptyProgress, validateItem } from './catalog.mjs';

function fromProgress(row) {
  return row ? { completed: row.completed, bonus: row.bonus_completed, notes: row.notes } : emptyProgress;
}

function fromRow(row) {
  const photo = row.item_photos?.[0];
  const item = {
    ...row, type: row.kind, information_url: row.source_url,
    point: row.point?.coordinates, start: row.start_point?.coordinates, end: row.finish_point?.coordinates,
    turnaround: row.turnaround_point?.coordinates, geometry: row.path,
    progress: fromProgress(row.item_progress),
  };
  if (photo) item.photo = { image_url: photo.image_url, source_url: photo.source_url, credit: photo.credit };
  return item;
}

export function supabaseApi(config) {
  const endpoint = new URL('/rest/v1/rpc/adventure_site', config.url);
  if (endpoint.protocol !== 'https:') throw Error('Use the HTTPS Supabase project URL.');
  const sessionKey = `adventure-site:${endpoint.origin}`;

  async function request(action, payload = {}) {
    const response = await fetch(endpoint, {
      method: 'POST',
      headers: { apikey: config.publishableKey, 'Content-Type': 'application/json' },
      body: JSON.stringify({ command: action, session_token: sessionStorage.getItem(sessionKey), payload }),
    });
    const result = await response.json();
    if (!response.ok || result.error) {
      const status = result.status || response.status;
      if (status === 401 && action !== 'session') sessionStorage.removeItem(sessionKey);
      throw Object.assign(Error(result.error || result.message || 'Could not complete this request.'), { status });
    }
    return result;
  }

  return async (action, data) => {
    if (action === 'session') {
      const result = await request(action, { password: data.password });
      sessionStorage.setItem(sessionKey, result.token);
      return {};
    }
    if (action === 'logout') {
      try { return await request(action); }
      finally { sessionStorage.removeItem(sessionKey); }
    }
    if (action === 'items') {
      const { items } = await request(action);
      return { items: items.map(fromRow) };
    }
    if (action === 'catalog') {
      if (data.action === 'delete') return request('delete-item', { id: data.id });
      const item = validateItem(data.item);
      const { item: row } = await request('save-item', {
        id: data.item.id ?? null, kind: item.type, row: { ...catalogRow(item), photo: item.photo },
      });
      return { item: fromRow(row) };
    }
    if (action === 'progress') {
      const { progress } = await request(action, data);
      return { progress: fromProgress(progress), notifications: [] };
    }
    throw Error('Unknown adventure API action.');
  };
}
