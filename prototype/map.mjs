const tilePixels = 256;
const mercatorLimit = 85.05112878;
const earthRadiusMiles = 3958.76;
const feetPerMile = 5280;

export function milesBetween([longitude, latitude], [otherLongitude, otherLatitude]) {
  const radians = Math.PI / 180;
  const latitudeDelta = (otherLatitude - latitude) * radians;
  const longitudeDelta = (otherLongitude - longitude) * radians;
  const angle = Math.sin(latitudeDelta / 2) ** 2 +
    Math.cos(latitude * radians) * Math.cos(otherLatitude * radians) * Math.sin(longitudeDelta / 2) ** 2;
  return 2 * earthRadiusMiles * Math.asin(Math.sqrt(Math.min(1, angle)));
}

export function worldPoint([longitude, latitude]) {
  const bounded = Math.max(-mercatorLimit, Math.min(mercatorLimit, latitude));
  const radians = bounded * Math.PI / 180;
  return [(longitude + 180) / 360, (1 - Math.asinh(Math.tan(radians)) / Math.PI) / 2];
}

export function worldLatitude(y) {
  return Math.atan(Math.sinh(Math.PI * (1 - 2 * y))) * 180 / Math.PI;
}

export function mapScaleBar(view) {
  const maxWidth = Math.min(108, view.width / 3);
  const latitude = worldLatitude(view.center[1]) * Math.PI / 180;
  const milesPerPixel = 2 * Math.PI * earthRadiusMiles * Math.cos(latitude) / view.scale;
  const maxMiles = maxWidth * milesPerPixel;
  const useMiles = maxMiles >= 1;
  const unitsPerPixel = useMiles ? milesPerPixel : milesPerPixel * feetPerMile;
  const capacity = maxWidth * unitsPerPixel;
  const magnitude = 10 ** Math.floor(Math.log10(capacity));
  const distance = ([5, 2].find((factor) => factor * magnitude <= capacity) ?? 1) * magnitude;
  return { width: distance / unitsPerPixel, label: `${distance.toLocaleString('en-US')} ${useMiles ? 'mi' : 'ft'}` };
}

export function mapView(coordinates, width, height, close, zoomOffset, zoomCenter) {
  let [left, top] = [Infinity, Infinity];
  let [right, bottom] = [-Infinity, -Infinity];
  for (const coordinate of coordinates) {
    const [x, y] = worldPoint(coordinate);
    left = Math.min(left, x);
    right = Math.max(right, x);
    top = Math.min(top, y);
    bottom = Math.max(bottom, y);
  }
  const center = zoomCenter || (coordinates.length ? [(left + right) / 2, (top + bottom) / 2] : worldPoint([-122.3, 37.45]));
  const minimumSpan = close ? 0.00012 : 0.0004;
  const fit = Math.min((width - Math.min(100, width * 0.22)) / Math.max(right - left, minimumSpan),
    (height - Math.min(105, height * 0.22)) / Math.max(bottom - top, minimumSpan));
  const scaleAt = (offset) => Math.max(tilePixels,
    Math.min(tilePixels * 2 ** 18, (coordinates.length ? fit : 2 ** 17) * 2 ** offset));
  const scale = scaleAt(zoomOffset);
  const origin = [width / 2 - center[0] * scale, height / 2 - center[1] * scale];
  const projectWorld = ([x, y]) => [origin[0] + x * scale, origin[1] + y * scale];
  return { width, height, center, scale, scaleAt, origin, projectWorld, project: (coordinate) => projectWorld(worldPoint(coordinate)) };
}

export function visibleTiles(view, width, height) {
  const zoom = Math.round(Math.log2(view.scale / tilePixels));
  const count = 2 ** zoom;
  const size = view.scale / count;
  const [originX, originY] = view.origin;
  const firstX = Math.floor(-originX / size);
  const firstY = Math.max(0, Math.floor(-originY / size));
  const lastX = Math.ceil((width - originX) / size) - 1;
  const lastY = Math.min(count - 1, Math.ceil((height - originY) / size) - 1);
  const tiles = [];
  for (let y = firstY; y <= lastY; y++) {
    for (let x = firstX; x <= lastX; x++) {
      const column = ((x % count) + count) % count;
      const [left, top] = view.projectWorld([x / count, y / count]);
      tiles.push({ id: `${zoom}/${x}/${y}`, path: `${zoom}/${column}/${y}.png`, left, top, size });
    }
  }
  return tiles;
}
