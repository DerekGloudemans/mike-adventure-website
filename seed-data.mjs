import { readFile } from 'node:fs/promises';

const json = async (path) => JSON.parse(await readFile(new URL(path, import.meta.url), 'utf8'));
const imported = await json('./existing-data.json').catch((error) => {
  if (error.code === 'ENOENT') return { routes: [] };
  throw error;
});
const visits = await json('./prototype/visits.json');
const routes = imported.routes.map(({ provisional_geojson: geometry, ...route }) => {
  const line = geometry.features[0].geometry.coordinates;
  const outAndBack = geometry.features[0].properties.suggested_out_and_back;
  return {
    ...route, type: 'route', status: 'published', geometry_status: 'provisional',
    start: line[0], end: outAndBack ? line[0] : line.at(-1),
    turnaround: outAndBack ? line.at(-1) : null, geometry,
  };
});
export const seedItems = [
  ...visits.map((item) => ({ ...item, status: 'published' })),
  ...routes,
];
