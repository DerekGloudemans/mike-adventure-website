import { writeFile } from 'node:fs/promises';
import { seedItems } from '../seed-data.mjs';
import { catalogRow, webUrl } from '../prototype/catalog.mjs';

const target = process.argv[2];
if (!target) throw Error('Usage: node supabase/export-seed.mjs .local/catalog-seed.sql');
const rows = seedItems.filter((item) => item.type === 'route').map(catalogRow);
if (!rows.length) throw Error('Place the local existing-data.json export in the project folder first.');
const photos = seedItems.filter((item) => item.type === 'route' && webUrl(item.photo?.image_url)).map((item) => ({
  item_id: item.id, sort_order: 0, image_url: webUrl(item.photo.image_url), credit: item.photo.credit,
  source_url: webUrl(item.photo.source_url) || null,
}));
const literal = (value) => JSON.stringify(value).replaceAll("'", "''");
const columns = Object.keys(rows[0]).join(', ');
await writeFile(target, `begin;
with added as (
  insert into public.items (${columns})
  select ${columns} from jsonb_populate_recordset(null::public.items, '${literal(rows)}')
  on conflict (id) do nothing returning id
)
insert into public.item_photos (item_id, sort_order, image_url, credit, source_url)
select photo.item_id, photo.sort_order, photo.image_url, photo.credit, photo.source_url
from jsonb_populate_recordset(null::public.item_photos, '${literal(photos)}') photo
join added on added.id = photo.item_id;
commit;
`, { flag: 'wx' });
