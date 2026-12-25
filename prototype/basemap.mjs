const vectorSource = 'https://tiles.openfreemap.org/planet';

const style = {
  version: 8,
  sources: { streets: { type: 'vector', url: vectorSource } },
  glyphs: 'https://tiles.openfreemap.org/fonts/{fontstack}/{range}.pbf',
  layers: [
    { id: 'land', type: 'background', paint: { 'background-color': '#f3f0e4' } },
    { id: 'parks', type: 'fill', source: 'streets', 'source-layer': 'park',
      paint: { 'fill-color': '#dce5c5', 'fill-opacity': 0.75 } },
    { id: 'woodland', type: 'fill', source: 'streets', 'source-layer': 'landcover', minzoom: 9,
      filter: ['==', ['get', 'class'], 'wood'], paint: { 'fill-color': '#dce5c5', 'fill-opacity': 0.65 } },
    { id: 'water', type: 'fill', source: 'streets', 'source-layer': 'water',
      paint: { 'fill-color': '#ceddd3' } },
    { id: 'streams', type: 'line', source: 'streets', 'source-layer': 'waterway', minzoom: 10,
      paint: { 'line-color': '#a9c6bc', 'line-width': 0.8 } },
    { id: 'paths', type: 'line', source: 'streets', 'source-layer': 'transportation', minzoom: 12,
      filter: ['==', ['get', 'class'], 'path'],
      paint: { 'line-color': '#a9aa8e', 'line-width': 0.9, 'line-dasharray': [2, 1.5] } },
    { id: 'local-streets', type: 'line', source: 'streets', 'source-layer': 'transportation', minzoom: 11,
      filter: ['in', ['get', 'class'], ['literal', ['minor', 'service', 'tertiary']]],
      layout: { 'line-cap': 'round', 'line-join': 'round' }, paint: { 'line-color': '#fffdf6',
        'line-width': ['interpolate', ['linear'], ['zoom'], 11, 0.8, 16, 4.5] } },
    { id: 'main-roads', type: 'line', source: 'streets', 'source-layer': 'transportation', minzoom: 6,
      filter: ['in', ['get', 'class'], ['literal', ['motorway', 'trunk', 'primary', 'secondary']]],
      layout: { 'line-cap': 'round', 'line-join': 'round' }, paint: { 'line-color': '#d2c6a5',
        'line-width': ['interpolate', ['linear'], ['zoom'], 6, 0.4, 12, 1.5, 16, 3.8] } },
    { id: 'places', type: 'symbol', source: 'streets', 'source-layer': 'place',
      filter: ['in', ['get', 'class'], ['literal', ['city', 'town', 'village', 'suburb']]],
      layout: { 'text-field': ['coalesce', ['get', 'name:en'], ['get', 'name']],
        'text-font': ['Noto Sans Regular'], 'text-size': ['interpolate', ['linear'], ['zoom'], 8, 11, 13, 14],
        'text-padding': 7, 'symbol-sort-key': ['coalesce', ['get', 'rank'], 20] },
      paint: { 'text-color': '#4d5444', 'text-halo-color': '#f3f0e4', 'text-halo-width': 1.3 } },
  ],
};

export async function createBasemap(container, onReady, onUnavailable) {
  const { Map } = await import('https://unpkg.com/maplibre-gl@6.23.1/dist/maplibre-gl.mjs');
  const surface = new Map({ container, style, interactive: false, attributionControl: false, trackResize: false,
    renderWorldCopies: false, minZoom: -1, maxZoom: 18 });
  surface.once('idle', () => {
    if (surface.isSourceLoaded('streets')) onReady();
  });
  surface.on('error', () => {
    if (!surface.isStyleLoaded()) onUnavailable();
  });
  surface.on('webglcontextlost', onUnavailable);
  return surface;
}

export function syncBasemap(surface, view) {
  const [x, y] = view.center;
  const latitude = Math.atan(Math.sinh(Math.PI * (1 - 2 * y))) * 180 / Math.PI;
  surface.jumpTo({ center: [x * 360 - 180, latitude], zoom: Math.log2(view.scale / 512) });
}
