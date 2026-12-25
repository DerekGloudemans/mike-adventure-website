import { copyFile, cp, mkdir, writeFile } from 'node:fs/promises';
import { supabaseConfig } from './prototype/config.mjs';

const out = new URL('./_site/', import.meta.url);
await mkdir(out, { recursive: true });
for (const name of ['index.html', 'style.css', 'rodeo-beach.webp', 'app.js', 'basemap.mjs', 'catalog.mjs', 'editor.mjs', 'map.mjs', 'supabase.mjs']) {
  await copyFile(new URL(`./prototype/${name}`, import.meta.url), new URL(name, out));
}
await cp(new URL('./prototype/route-photos/', import.meta.url), new URL('route-photos/', out), { recursive: true });
const config = { enabled: true, url: supabaseConfig.url, publishableKey: supabaseConfig.publishableKey };
await writeFile(new URL('config.mjs', out), `export const supabaseConfig = ${JSON.stringify(config)};\n`);
