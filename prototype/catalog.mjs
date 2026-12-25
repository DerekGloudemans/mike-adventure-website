export const maxTrackPoints = 50000;
export const emptyProgress = { completed: false, bonus: false, notes: '' };

export function routeLines(geometry) {
  return (geometry?.features ?? []).flatMap(({ geometry: feature }) =>
    feature.type === 'MultiLineString' ? feature.coordinates : [feature.coordinates]);
}

export function isPoint(point) {
  return Array.isArray(point) && point.length === 2 && point.every(Number.isFinite) &&
    Math.abs(point[0]) <= 180 && Math.abs(point[1]) <= 90;
}

export function webUrl(value) {
  if (!value) return '';
  try {
    const url = new URL(value);
    if (url.protocol === 'https:' || url.protocol === 'http:') return url.href;
  } catch { /* Report invalid URLs to the editor. */ }
  return '';
}

export function validateItem(input) {
  if (!input || !['visit', 'route'].includes(input.type)) throw Error('Choose a visit or run.');
  const text = (key, limit) => {
    const value = input[key] ?? '';
    if (typeof value !== 'string' || value.length > limit) throw Error(`Check the length of ${key.replaceAll('_', ' ')}.`);
    return value.trim();
  };
  const name = text('name', 160);
  if (!name) throw Error('Enter a name.');
  const source = text('information_url', 2000);
  if (source && !webUrl(source)) throw Error('Enter a valid website URL starting with https:// or http://.');
  const item = {
    type: input.type, name, description: text('description', 4000), category: text('category', 80),
    information_url: webUrl(source), bonus_task: text('bonus_task', 1000), status: input.status,
  };
  if (!['draft', 'published', 'archived'].includes(item.status)) throw Error('Choose a publication status.');
  if (!input.id || input.photo !== undefined) {
    const { image_url = '', source_url = '', credit = '' } = input.photo || {};
    if (typeof image_url !== 'string' || image_url.length > 2000 || (image_url && !webUrl(image_url))) {
      throw Error('Enter a valid photo URL for this item.');
    }
    if (typeof source_url !== 'string' || source_url.length > 2000 || (source_url && !webUrl(source_url))) {
      throw Error('Enter a valid photo source URL.');
    }
    if (!image_url && (item.type === 'route' || !source_url)) throw Error('Enter a photo URL or a destination photo source page.');
    if (typeof credit !== 'string' || credit.length > 240) throw Error('Keep the photo credit within 240 characters.');
    item.photo = { image_url: webUrl(image_url), source_url: webUrl(source_url), credit: credit.trim() };
  }
  if (item.type === 'visit') {
    if (!isPoint(input.point)) throw Error('Enter valid longitude and latitude coordinates.');
    return { ...item, point: input.point };
  }
  const features = input.geometry?.features;
  if (input.geometry?.type !== 'FeatureCollection' || !Array.isArray(features) || !features.length) {
    throw Error('Upload a GPX file with a route or track.');
  }
  const lines = [];
  let count = 0;
  function addLine(line) {
    if (!Array.isArray(line) || line.length < 2 || !line.every(isPoint)) throw Error('The GPX contains an invalid track segment.');
    count += line.length;
    if (count > maxTrackPoints) throw Error('Use a track with 50,000 points or fewer.');
    lines.push(line);
  }
  for (const feature of features) {
    const geometry = feature?.geometry;
    if (feature?.type !== 'Feature' || !Array.isArray(geometry?.coordinates)) throw Error('The route geometry is invalid.');
    if (geometry.type === 'LineString') addLine(geometry.coordinates);
    else if (geometry.type === 'MultiLineString' && geometry.coordinates.length) geometry.coordinates.forEach(addLine);
    else throw Error('The route geometry must contain lines.');
  }
  const start = lines[0][0];
  const last = lines.at(-1).at(-1);
  const outbound = input.outbound === true;
  const geometryStatus = input.geometry_status ?? 'provisional';
  if (!['provisional', 'verified'].includes(geometryStatus)) throw Error('Choose a track status.');
  const geometry = { type: 'FeatureCollection', features: lines.map((coordinates) => ({
    type: 'Feature', properties: { status: geometryStatus }, geometry: { type: 'LineString', coordinates },
  })) };
  return {
    ...item, geometry, geometry_status: geometryStatus, gpx_filename: text('gpx_filename', 255),
    start, end: outbound ? start : last, turnaround: outbound ? last : null,
    suggested_distance: text('suggested_distance', 100), start_description: text('start_description', 240),
    terrain: text('terrain', 80), difficulty: text('difficulty', 80),
  };
}

export function catalogRow(item, sortOrder = undefined) {
  const point = (coordinates) => coordinates ? { type: 'Point', coordinates } : null;
  return {
    id: item.id, kind: item.type, name: item.name, description: item.description || '',
    category: item.category || '', source_url: item.information_url || '', bonus_task: item.bonus_task || '',
    status: item.status || 'published', point: point(item.point), start_point: point(item.start),
    finish_point: point(item.end), turnaround_point: point(item.turnaround), path: item.geometry ?? null,
    geometry_status: item.geometry_status || (item.type === 'route' ? 'provisional' : null),
    gpx_filename: item.gpx_filename || '', suggested_distance: item.suggested_distance || '',
    terrain: item.terrain || '', difficulty: item.difficulty || '', start_description: item.start_description || '',
    ...(sortOrder === undefined ? {} : { sort_order: sortOrder }),
  };
}
