import { randomBytes, randomUUID } from 'node:crypto';
import { createServer } from 'node:http';
import { mkdir, readFile } from 'node:fs/promises';
import { DatabaseSync } from 'node:sqlite';
import { emptyProgress, validateItem } from './prototype/catalog.mjs';
import { seedItems } from './seed-data.mjs';

const read = (path) => readFile(new URL(path, import.meta.url));
const dataDir = new URL('./.local/', import.meta.url);
await mkdir(dataDir, { recursive: true });
const localHostedConfig = await readFile(new URL('hosted-config.json', dataDir), 'utf8').then(
  (data) => {
    const { url, publishableKey } = JSON.parse(data);
    if (!url || !publishableKey) throw Error('The local Supabase configuration is incomplete.');
    return `export const supabaseConfig = ${JSON.stringify({ enabled: true, url, publishableKey })};\n`;
  },
  (error) => {
    if (error.code !== 'ENOENT') throw error;
    return null;
  },
);
const db = new DatabaseSync(process.env.ADVENTURE_DB || new URL('progress.sqlite', dataDir));
db.exec(`
  CREATE TABLE IF NOT EXISTS progress (
    id TEXT PRIMARY KEY, completed INTEGER NOT NULL, bonus INTEGER NOT NULL, notes TEXT NOT NULL
  );
  CREATE TABLE IF NOT EXISTS completion_events (
    id INTEGER PRIMARY KEY, item_id TEXT NOT NULL, task TEXT NOT NULL,
    notes TEXT NOT NULL, created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
  );
  CREATE TABLE IF NOT EXISTS catalog (id TEXT PRIMARY KEY, item TEXT NOT NULL);
  CREATE TABLE IF NOT EXISTS catalog_meta (key TEXT PRIMARY KEY);
`);
const getCatalog = db.prepare('SELECT item FROM catalog ORDER BY rowid');
const getItem = db.prepare('SELECT item FROM catalog WHERE id = ?');
const insertItem = db.prepare('INSERT INTO catalog (id, item) VALUES (?, ?)');
const updateItem = db.prepare('UPDATE catalog SET item = ? WHERE id = ?');
const deleteItem = db.prepare('DELETE FROM catalog WHERE id = ?');
const deleteProgress = db.prepare('DELETE FROM progress WHERE id = ?');
const deleteEvents = db.prepare('DELETE FROM completion_events WHERE item_id = ?');
function transaction(change) {
  db.exec('BEGIN IMMEDIATE');
  try {
    const result = change();
    db.exec('COMMIT');
    return result;
  } catch (error) {
    db.exec('ROLLBACK');
    throw error;
  }
}
transaction(() => {
  if (!db.prepare("INSERT OR IGNORE INTO catalog_meta VALUES ('seeded')").run().changes) return;
  for (const item of seedItems) insertItem.run(item.id, JSON.stringify(item));
});
const getProgress = db.prepare('SELECT completed, bonus, notes FROM progress WHERE id = ?');
const getAllProgress = db.prepare('SELECT * FROM progress');
const saveProgress = db.prepare(`
  INSERT INTO progress (id, completed, bonus, notes) VALUES (?, ?, ?, ?)
  ON CONFLICT(id) DO UPDATE SET completed=excluded.completed, bonus=excluded.bonus, notes=excluded.notes
`);
const addEvent = db.prepare('INSERT INTO completion_events (item_id, task, notes) VALUES (?, ?, ?)');

const port = Number(process.env.ADVENTURE_PORT || 8765);
const origin = `http://127.0.0.1:${port}`;
const sitePassword = process.env.ADVENTURE_SITE_PASSWORD || 'local-demo';
const sessions = new Map();
const staticFiles = new Map([
  ['/', ['index.html', 'text/html']],
  ['/app.js', ['app.js', 'text/javascript']],
  ['/basemap.mjs', ['basemap.mjs', 'text/javascript']],
  ['/catalog.mjs', ['catalog.mjs', 'text/javascript']],
  ['/map.mjs', ['map.mjs', 'text/javascript']],
  ['/editor.mjs', ['editor.mjs', 'text/javascript']],
  ['/supabase.mjs', ['supabase.mjs', 'text/javascript']],
  ['/config.mjs', ['config.mjs', 'text/javascript']],
  ['/style.css', ['style.css', 'text/css']],
  ['/rodeo-beach.webp', ['rodeo-beach.webp', 'image/webp']],
]);
const status = ({ completed, bonus, notes } = emptyProgress) => ({ completed: Boolean(completed), bonus: Boolean(bonus), notes });

function json(res, code, value, headers = {}) {
  res.writeHead(code, { 'Content-Type': 'application/json; charset=utf-8', ...headers });
  res.end(JSON.stringify(value));
}

async function body(req, limit = 8192) {
  if (req.headers['content-type'] !== 'application/json') return null;
  const chunks = [];
  let size = 0;
  for await (const chunk of req) {
    size += chunk.length;
    if (size <= limit) chunks.push(chunk);
  }
  if (size > limit) return null;
  try { return JSON.parse(Buffer.concat(chunks)); } catch { return null; }
}

const server = createServer(async (req, res) => {
  res.setHeader('Cache-Control', 'no-store');
  res.setHeader('X-Content-Type-Options', 'nosniff');
  res.setHeader('Referrer-Policy', 'strict-origin-when-cross-origin');
  try {
    if (req.headers.host !== `127.0.0.1:${port}`) return json(res, 400, { error: 'Use the local prototype URL.' });
    const path = new URL(req.url, origin).pathname;
    const photo = /^\/route-photos\/[a-z0-9-]+\.(jpg|png)$/.exec(path);
    const file = staticFiles.get(path) || (photo && [path.slice(1), photo[1] === 'png' ? 'image/png' : 'image/jpeg']);
    if (req.method === 'GET' && file) {
      const bytes = path === '/config.mjs' && localHostedConfig
        ? localHostedConfig : await read(`./prototype/${file[0]}`);
      const contentType = file[1].startsWith('text/') ? `${file[1]}; charset=utf-8` : file[1];
      res.writeHead(200, { 'Content-Type': contentType });
      return res.end(bytes);
    }
    const token = req.headers.cookie?.match(/(?:^|; )adventure_session=([a-f0-9]{64})(?:;|$)/)?.[1];
    const session = sessions.get(token);
    const signedIn = session?.expires > Date.now();
    if (req.method === 'POST' && req.headers.origin !== origin) return json(res, 403, { error: 'Open the prototype to make changes.' });
    if (path === '/api/session' && req.method === 'POST') {
      const input = await body(req);
      if (input?.password !== sitePassword) return json(res, 401, { error: 'That password did not match.' });
      for (const [key, value] of sessions) if (value.expires <= Date.now()) sessions.delete(key);
      sessions.delete(token);
      const nextToken = randomBytes(32).toString('hex');
      sessions.set(nextToken, { expires: Date.now() + 86_400_000 });
      return json(res, 200, {}, {
        'Set-Cookie': `adventure_session=${nextToken}; HttpOnly; SameSite=Strict; Path=/; Max-Age=86400`,
      });
    }
    if (path === '/api/logout' && req.method === 'POST') {
      sessions.delete(token);
      return json(res, 200, {}, { 'Set-Cookie': 'adventure_session=; HttpOnly; SameSite=Strict; Path=/; Max-Age=0' });
    }
    if (!signedIn) return json(res, 401, { error: 'Enter a password to continue.' });
    if (path === '/api/items' && req.method === 'GET') {
      const progress = Object.fromEntries(getAllProgress.all().map((row) => [row.id, status(row)]));
      const items = getCatalog.all().map((row) => JSON.parse(row.item));
      return json(res, 200, { items: items.map((item) => ({ ...item, progress: progress[item.id] || emptyProgress })) });
    }
    if (path === '/api/catalog' && req.method === 'POST') {
      const input = await body(req, 8 * 1024 * 1024);
      if (input?.action === 'delete' && typeof input.id !== 'string') {
        return json(res, 400, { error: 'Choose an item to delete.' });
      }
      if (input?.action === 'delete') {
        const deleted = transaction(() => {
          if (!deleteItem.run(input.id).changes) return false;
          deleteProgress.run(input.id);
          deleteEvents.run(input.id);
          return true;
        });
        return deleted ? json(res, 200, {}) : json(res, 404, { error: 'This item was already removed.' });
      }
      if (input?.action !== 'save') return json(res, 400, { error: 'The catalog request is invalid or too large.' });
      if (input.item?.id != null && typeof input.item.id !== 'string') {
        return json(res, 400, { error: 'Choose an item to edit.' });
      }
      let changes;
      try { changes = validateItem(input.item); }
      catch (error) { return json(res, 400, { error: error.message }); }
      const saved = transaction(() => {
        if (input.item.id) {
          const row = getItem.get(input.item.id);
          if (!row) return null;
          const existing = JSON.parse(row.item);
          if (existing.type !== changes.type) return null;
          const item = { ...existing, ...changes };
          updateItem.run(JSON.stringify(item), item.id);
          return { ...item, progress: status(getProgress.get(item.id)) };
        }
        const item = { ...changes, id: randomUUID() };
        insertItem.run(item.id, JSON.stringify(item));
        return { ...item, progress: emptyProgress };
      });
      return saved ? json(res, 200, { item: saved }) : json(res, 404, { error: 'This item could not be found for editing.' });
    }
    if (path === '/api/progress' && req.method === 'POST') {
      const input = await body(req);
      if (typeof input?.id !== 'string' || typeof input.completed !== 'boolean' || typeof input.bonus !== 'boolean' ||
          typeof input.notes !== 'string' || input.notes.length > 1000) {
        return json(res, 400, { error: 'Choose an item and enter up to 1,000 characters of notes.' });
      }
      const next = { completed: input.completed, bonus: input.bonus, notes: input.notes.trim() };
      const notifications = [];
      const itemExists = transaction(() => {
        const row = getItem.get(input.id);
        if (!row) return false;
        const item = JSON.parse(row.item);
        const previous = status(getProgress.get(item.id));
        saveProgress.run(item.id, Number(next.completed), Number(next.bonus), next.notes);
        for (const [key, task] of [['completed', 'Main task completed'], ['bonus', 'Bonus task completed']]) {
          if (next[key] && !previous[key]) {
            addEvent.run(item.id, key, next.notes);
            notifications.push(`${task} · ${item.name}${next.notes ? '\n' + next.notes : ''}`);
          }
        }
        return true;
      });
      if (!itemExists) return json(res, 404, { error: 'This item was already removed.' });
      return json(res, 200, { progress: next, notifications });
    }
    return json(res, 404, { error: 'Page unavailable.' });
  } catch (error) {
    console.error(error);
    if (!res.headersSent) json(res, 500, { error: 'The local server could not complete the request.' });
    else res.end();
  }
});

server.listen(port, '127.0.0.1', () => console.log(`Adventure Map: ${origin}/`));
