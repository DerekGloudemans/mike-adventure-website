import { routeLines, webUrl } from './catalog.mjs';
import { catalogEditor } from './editor.mjs';
import { supabaseConfig } from './config.mjs';
import { supabaseApi } from './supabase.mjs';
import { mapScaleBar, mapView, milesBetween, visibleTiles, worldPoint } from './map.mjs';
import { createBasemap, syncBasemap } from './basemap.mjs';

const $ = (selector) => document.querySelector(selector);
const dashboard = $('#dashboard');
const landing = $('#landing');
const map = $('#map');
const mapViewport = $('.map-viewport');
const markers = $('#map-overlays');
const basemap = $('#map-basemap');
const mapReference = $('#map-reference');
const scaleBar = $('#map-scale');
const apiBase = new URL('./api/', location.href);
const hostedApi = supabaseConfig?.enabled ? supabaseApi(supabaseConfig) : null;
let items = [];
let selected;
let editing = false;
let filter = 'all';
const routeSort = $('#route-sort');
const classicsCategory = 'Mountain View Classics';
const gemelloPark = [-122.10116, 37.39272]; // OpenStreetMap way 595971479
const difficultyRank = new Map([['easy', 0], ['moderate', 1], ['hard', 2], ['strenuous', 2]]);
let focused = false;
let zoomOffset = 0;
let zoomCenter;
let mapFrame;
let vectorBasemap;
let vectorReady = false;
let vectorStarted = false;
const minimumZoomOffset = -10;
const maximumZoomOffset = 3;

function resetZoom() {
  zoomOffset = 0;
  zoomCenter = undefined;
}

async function api(path, data) {
  if (hostedApi) return hostedApi(path, data);
  const response = await fetch(new URL(path, apiBase), {
    credentials: 'same-origin',
    ...(data && { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(data) }),
  });
  const result = await response.json();
  if (!response.ok) throw Object.assign(new Error(result.error), { status: response.status });
  return result;
}

function el(tag, value, className) {
  const node = document.createElement(tag);
  if (value) node.textContent = value;
  if (className) node.className = className;
  return node;
}

function link(label, href) {
  const node = el('a', label);
  node.href = href;
  node.target = '_blank';
  node.rel = 'noopener';
  return node;
}

function showLanding(message = '') {
  editing = false;
  selected = undefined;
  items = [];
  $('#items').replaceChildren();
  $('#detail').replaceChildren();
  markers.replaceChildren();
  basemap.replaceChildren();
  landing.hidden = false;
  dashboard.hidden = true;
  $('#login-status').textContent = message;
  $('#password').focus();
}

async function load() {
  const result = await api('items');
  ({ items } = result);
  selected = items[0];
  focused = false;
  resetZoom();
  filter = 'all';
  routeSort.value = 'default';
  $('#search').value = '';
  dashboard.hidden = false;
  landing.hidden = true;
  updateMode();
  render();
}

$('#login').addEventListener('submit', async (event) => {
  event.preventDefault();
  const button = event.submitter;
  button.disabled = true;
  $('#login-status').textContent = '';
  try {
    await api('session', { password: $('#password').value });
    $('#password').value = '';
    await load();
    openModeDialog();
  } catch (error) {
    $('#login-status').textContent = error.message;
  } finally {
    button.disabled = false;
  }
});

$('#logout').addEventListener('click', async (event) => {
  const button = event.currentTarget;
  button.disabled = true;
  try {
    await api('logout', {});
    showLanding();
  } catch (error) {
    $('#role').textContent = error.message;
  } finally {
    button.disabled = false;
  }
});

const modeDialog = $('#mode-dialog');
const modeSlider = $('#mode-slider');
const modeOptions = $('#mode-options').children;

function updateMode() {
  $('#role').textContent = editing ? 'Mike' : 'Not Mike';
  $('#catalog-status').textContent = '';
}

function updateModeStatement() {
  const selectedOption = modeOptions[modeSlider.value];
  modeDialog.querySelector('[aria-current]')?.removeAttribute('aria-current');
  selectedOption.setAttribute('aria-current', 'true');
  modeSlider.setAttribute('aria-valuetext', selectedOption.textContent);
}

function openModeDialog() {
  modeSlider.value = modeSlider.defaultValue;
  updateModeStatement();
  modeDialog.showModal();
  modeSlider.focus();
}

modeSlider.addEventListener('input', () => {
  updateModeStatement();
  if (modeSlider.value !== modeSlider.min && modeSlider.value !== modeSlider.max) return;

  editing = modeSlider.value === modeSlider.max;
  updateMode();
  focused = false;
  resetZoom();
  render();
  modeDialog.close();
  $('#change-mode').focus();
});
modeDialog.addEventListener('cancel', (event) => event.preventDefault());
$('#change-mode').addEventListener('click', openModeDialog);

function runMiles(item) {
  const distance = item.suggested_distance?.match(/(\d+(?:\.\d+)?)\s*(?:[-–—]\s*(\d+(?:\.\d+)?)\s*)?(mi(?:les?)?|km|kilometers?)\b/i);
  if (distance) {
    const first = Number(distance[1]);
    const estimate = distance[2] ? (first + Number(distance[2])) / 2 : first;
    return /^(km|kilo)/i.test(distance[3]) ? estimate / 1.609344 : estimate;
  }
  const lines = routeLines(item.geometry);
  if (!lines.length) return Infinity;
  const length = lines.reduce((total, line) => total + line.slice(1).reduce(
    (sum, point, index) => sum + milesBetween(line[index], point), 0), 0);
  return item.turnaround ? length * 2 : length;
}

function milesFromGemello(item) {
  return milesBetween(gemelloPark, item.start);
}

function isLoop(item) {
  return !item.turnaround && item.start.every((coordinate, index) => coordinate === item.end[index]);
}

const sortMetrics = {
  length: runMiles,
  difficulty: (item) => difficultyRank.get(item.difficulty?.trim().toLowerCase()) ?? Infinity,
  nearby: milesFromGemello,
};

function visibleItems() {
  const query = $('#search').value.trim().toLowerCase();
  const visible = items.filter((item) => (editing || item.status === 'published') &&
    (filter === 'all' || item.type === filter ||
      (filter === 'classics' && item.type === 'route' && item.category === classicsCategory)) &&
    [item.name, item.category, item.terrain, item.start_description].some((value) => value?.toLowerCase().includes(query)));
  const metric = sortMetrics[routeSort.value];
  if (!metric || filter === 'visit') return visible;

  const runs = visible.filter((item) => item.type === 'route').map((item) => ({ item, rank: metric(item) }));
  runs.sort((a, b) => a.rank - b.rank || a.item.name.localeCompare(b.item.name));
  return [...runs.map(({ item }) => item), ...visible.filter((item) => item.type === 'visit')];
}

const editor = catalogEditor({
  save: async (item) => (await api('catalog', { action: 'save', item })).item,
  remove: (id) => api('catalog', { action: 'delete', id }),
  onSaved(item) {
    const index = items.findIndex(({ id }) => id === item.id);
    if (index < 0) items.push(item);
    else items[index] = item;
    $('#search').value = '';
    if (filter !== 'all' && !(filter === 'classics' && item.type === 'route' && item.category === classicsCategory)) filter = item.type;
    selected = item;
    focused = false;
    resetZoom();
    render();
    $('#catalog-status').textContent = !editing && item.status !== 'published'
      ? `Item saved as ${item.status}. Switch to Mike to see it.` : '';
    ($('#edit-item') || $('#add-item')).focus();
  },
  onDeleted(id) {
    items = items.filter((item) => item.id !== id);
    selected = undefined;
    focused = false;
    resetZoom();
    render();
    $('#add-item').focus();
  },
});
$('#add-item').addEventListener('click', () => {
  $('#catalog-status').textContent = '';
  editor.open();
});

function select(item, zoom = false) {
  if (item === selected && focused === zoom && (!zoom || (!zoomOffset && !zoomCenter))) return;
  selected = item;
  focused = zoom;
  resetZoom();
  render();
}

const bonusText = (item) => item.bonus_task?.trim() || '';
const completedBonus = (item) => Boolean(bonusText(item) && item.progress.bonus);

function renderList(visible) {
  const rows = visible.map((item) => {
    const row = el('li');
    const button = el('button', item.name);
    button.type = 'button';
    button.dataset.item = item.id;
    button.classList.toggle('item-completed', item.progress.completed);
    if (item === selected) button.setAttribute('aria-current', 'true');
    const label = item.type === 'visit' ? 'Destination' : 'Run';
    const status = item.status === 'published' ? '' : ` · ${item.status === 'draft' ? 'Draft' : 'Archived'}`;
    const runInfo = item.type === 'route' ? [
      routeSort.value === 'nearby' ? `${milesFromGemello(item).toFixed(1)} mi from Gemello Park` : item.suggested_distance,
      item.difficulty,
    ] : [];
    button.append(el('small', [label + status, ...runInfo].filter(Boolean).join(' · ')));
    const badges = el('span', '', 'item-progress');
    for (const [complete, kind, symbol, text] of [
      [item.progress.completed, 'completed', '✓', 'Completed'],
      [completedBonus(item), 'bonus', '★', 'Bonus completed'],
    ]) {
      if (!complete) continue;
      const badge = el('span', '', `progress-badge ${kind}`);
      const icon = el('span', symbol);
      icon.setAttribute('aria-hidden', 'true');
      badge.append(icon, text);
      badges.append(badge);
    }
    if (badges.childElementCount) button.append(badges);
    button.addEventListener('click', () => {
      select(item, window.matchMedia('(max-width: 959px)').matches);
      document.querySelector(`[data-item="${item.id}"]`)?.focus({ preventScroll: true });
    });
    row.append(button);
    return row;
  });
  $('#items').replaceChildren(...(rows.length ? rows : [el('li', 'No matching items.', 'muted')]));
}

const svgNS = 'http://www.w3.org/2000/svg';
function svg(tag, attributes, label) {
  const node = document.createElementNS(svgNS, tag);
  for (const [key, value] of Object.entries(attributes)) node.setAttribute(key, value);
  if (label) node.textContent = label;
  return node;
}

const tileBase = 'https://tile.openstreetmap.org/';
const cities = [
  ['San Francisco', -122.44, 37.752], ['Oakland', -122.27, 37.81], ['Half Moon Bay', -122.43, 37.46],
  ['Mountain View', -122.09, 37.37], ['San José', -121.89, 37.34], ['Santa Cruz', -122.02, 36.94],
];
const point = (item) => item.type === 'visit' ? item.point : item.start;

function updateBasemapStatus() {
  const states = Array.from(basemap.children, (tile) => tile.dataset.state);
  const loaded = states.filter((state) => state === 'loaded').length;
  const failed = states.filter((state) => state === 'failed').length;
  const status = $('#basemap-status');
  const message = !states.length || failed === states.length ? 'Basemap unavailable. Run and destination overlays are still visible.'
    : failed && failed + loaded === states.length ? 'Some basemap tiles are unavailable.' : '';
  status.hidden = !message;
  status.textContent = message;
}

function renderBasemap(view) {
  if (!vectorStarted) {
    vectorStarted = true;
    const useVector = (ready) => {
      if (vectorReady === ready) return;
      vectorReady = ready;
      if (mapFrame) renderBasemap(mapFrame);
    };
    createBasemap($('#vector-basemap'), () => useVector(true), () => useVector(false)).then((surface) => {
      vectorBasemap = surface;
      if (mapFrame) syncBasemap(surface, mapFrame);
    }).catch(() => useVector(false));
  }
  if (vectorBasemap) syncBasemap(vectorBasemap, view);
  mapViewport.classList.toggle('vector-ready', vectorReady);
  if (vectorReady) {
    if (basemap.hasChildNodes()) basemap.replaceChildren();
    $('#basemap-status').hidden = true;
    return;
  }
  const current = new Map(Array.from(basemap.children, (tile) => [tile.dataset.id, tile]));
  for (const tile of visibleTiles(view, view.width, view.height)) {
    const image = current.get(tile.id) || svg('image', { 'data-id': tile.id, 'data-state': 'loading' });
    if (!image.parentNode) {
      for (const [event, state] of [['load', 'loaded'], ['error', 'failed']]) {
        image.addEventListener(event, () => {
          image.dataset.state = state;
          updateBasemapStatus();
        }, { once: true });
      }
      image.setAttribute('href', tileBase + tile.path);
      basemap.append(image);
    }
    image.setAttribute('x', tile.left);
    image.setAttribute('y', tile.top);
    image.setAttribute('width', tile.size);
    image.setAttribute('height', tile.size);
    current.delete(tile.id);
  }
  for (const image of current.values()) image.remove();
  updateBasemapStatus();
}

function renderMap(visible) {
  const width = mapViewport.clientWidth;
  const height = mapViewport.clientHeight;
  if (!width || !height) return;
  const lines = selected?.type === 'route' ? routeLines(selected.geometry) : [];
  const positions = focused && selected
    ? (lines.length ? lines.flat() : [point(selected)])
    : [...visible.map(point), ...lines.flat()];
  const view = mapView(positions, width, height, focused, zoomOffset, zoomCenter);
  mapFrame = view;
  map.setAttribute('viewBox', `0 0 ${width} ${height}`);
  const projection = view.project;
  renderBasemap(view);
  const scale = mapScaleBar(view);
  scaleBar.firstElementChild.textContent = scale.label;
  scaleBar.style.setProperty('--scale-width', `${scale.width}px`);
  scaleBar.hidden = false;
  $('#bonus-legend').hidden = !visible.some(bonusText);
  markers.replaceChildren();
  mapReference.replaceChildren();
  for (const [name, lon, latitude] of cities) {
    const [x, y] = projection([lon, latitude]);
    mapReference.append(svg('text', { x, y, class: 'city' }, name));
  }
  const routeStroke = selected?.progress.completed ? 'var(--completed)' : 'var(--green)';
  for (const line of lines) {
    const attributes = {
      points: line.map(projection).join(' '), fill: 'none', 'vector-effect': 'non-scaling-stroke',
      'stroke-linejoin': 'round', 'stroke-linecap': 'round',
    };
    markers.append(
      svg('polyline', { ...attributes, stroke: 'white', 'stroke-width': 6 }),
      svg('polyline', { ...attributes, class: 'route-line', stroke: routeStroke, 'stroke-width': 3 }),
    );
  }
  if (lines.length && !isLoop(selected)) {
    const [x, y] = projection(selected.turnaround || selected.end);
    const finish = svg('circle', { cx: x, cy: y, r: 6, fill: '#fff', stroke: routeStroke, 'stroke-width': 2, class: 'route-end' });
    finish.append(svg('title', {}, selected.turnaround ? 'Turnaround' : 'Finish'));
    markers.append(finish);
  }
  const mapped = [...visible.filter((item) => item !== selected), ...[selected].filter(Boolean)];
  for (const item of mapped) {
    const [x, y] = projection(point(item));
    if (x < -20 || x > width + 20 || y < -20 || y > height + 20) continue;
    const fill = item.progress.completed ? 'var(--completed)' : item.type === 'visit' ? 'var(--visit)' : 'var(--green)';
    const difficulty = sortMetrics.difficulty(item);
    const radius = item.type === 'visit' ? 7 : [5, 7, 9][difficulty] ?? 7;
    const group = svg('g', { transform: `translate(${x} ${y})`, role: 'button', tabindex: 0,
      'aria-label': item.name, 'data-item-id': item.id });
    const bonusDone = completedBonus(item);
    const progress = [item.progress.completed && 'Completed', bonusDone && 'Bonus completed'].filter(Boolean);
    const description = [item.difficulty, ...progress].filter(Boolean);
    if (description.length) group.setAttribute('aria-description', description.join('. '));
    group.append(svg('title', {}, [item.name, ...description].join(' · ')), svg('circle', { r: 13, fill: 'transparent' }));
    if (item === selected) group.append(svg('circle', { r: radius + 4, fill: 'none', stroke: fill, 'stroke-width': 1.5 }));
    group.append(item.type === 'visit'
      ? svg('rect', { x: -radius * 0.78, y: -radius * 0.78, width: radius * 1.56, height: radius * 1.56,
        transform: 'rotate(45)', fill, stroke: 'white' })
      : svg('circle', { r: radius, fill, stroke: 'white' }));
    if (item.progress.completed) group.append(svg('path', {
      class: 'marker-completed', d: 'M -4 0 L -1 3 L 4 -3', fill: 'none', stroke: 'white',
      'stroke-width': 2, 'stroke-linecap': 'round', 'stroke-linejoin': 'round', 'aria-hidden': 'true',
    }));
    if (bonusDone) group.append(svg('path', {
      class: 'marker-bonus', d: 'M 0 -7 L 2.1 -2.6 L 7 -2.2 L 3.4 1 L 4.5 6 L 0 3.4 L -4.5 6 L -3.4 1 L -7 -2.2 L -2.1 -2.6 Z',
      transform: `translate(${radius + 4} ${-radius - 3})`, fill: '#8b5407', stroke: 'white', 'stroke-width': 1.3,
      'stroke-linejoin': 'round', 'aria-hidden': 'true',
    }));
    const open = () => select(item, true);
    group.addEventListener('click', open);
    group.addEventListener('keydown', (event) => {
      if (event.key === 'Enter' || event.key === ' ') {
        event.preventDefault();
        open();
        [...markers.querySelectorAll('[role="button"]')].find((node) => node.getAttribute('aria-label') === item.name)?.focus();
      }
    });
    markers.append(group);
  }
  const [baseX, baseY] = projection(gemelloPark);
  if (baseX >= -12 && baseX <= width + 12 && baseY >= -12 && baseY <= height + 12) {
    const base = svg('g', { transform: `translate(${baseX} ${baseY})`, class: 'base-marker', 'aria-hidden': 'true' });
    base.append(svg('title', {}, 'Gemello Park · Base'), svg('circle', { r: 9 }),
      svg('path', { d: 'M -3 4 V -4 H 4 L 2 -1 H -3' }), svg('text', { x: 13, y: -10 }, 'Gemello Park'));
    markers.append(base);
  }
  $('#reset-map').hidden = !focused && zoomOffset === 0 && !zoomCenter;
  $('#zoom-out').disabled = zoomOffset <= minimumZoomOffset || view.scaleAt(zoomOffset - 1) === view.scale;
  $('#zoom-in').disabled = zoomOffset >= maximumZoomOffset || view.scaleAt(zoomOffset + 1) === view.scale;
}

function renderDetail() {
  const panel = $('#detail');
  panel.replaceChildren();
  if (!selected) {
    panel.append(el('p', 'Choose a place or route to see its details.'));
    return;
  }
  const item = selected;
  const visit = item.type === 'visit';
  panel.append(el('p', [visit ? 'Destination' : 'Run', item.status === 'published' ? '' : item.status].filter(Boolean).join(' · '), 'eyebrow'),
    el('h2', item.name), el('p', item.description));
  if (!visit && item.category === classicsCategory) panel.append(el('p', classicsCategory, 'eyebrow'));
  if (editing) {
    const edit = el('button', 'Edit item');
    edit.id = 'edit-item';
    edit.type = 'button';
    edit.addEventListener('click', () => editor.open(item));
    panel.append(edit);
  }
  const photoUrl = webUrl(item.photo?.image_url);
  const photoSource = webUrl(item.photo?.source_url);
  if (photoUrl) {
    const photo = el('img');
    photo.alt = `Photo of ${item.name}`;
    photo.loading = 'lazy';
    photo.addEventListener('error', () => { photo.hidden = true; });
    photo.src = photoUrl;
    panel.append(photo);
  }
  if (photoSource) panel.append(link(item.photo.credit || (photoUrl ? 'Photo source' : 'View location photo'), photoSource));
  else if (photoUrl && item.photo.credit) panel.append(el('small', item.photo.credit, 'muted'));
  if (!visit) {
    panel.append(el('p', [item.suggested_distance, item.terrain, item.difficulty].filter(Boolean).join(' · ')),
      el('p', `Start: ${item.start_description}`),
      el('small', `${milesFromGemello(item).toFixed(1)} mi from Gemello Park (straight line).`, 'muted'),
      el('small', item.turnaround ? 'Finish at the start after returning from the marked turnaround.' :
        isLoop(item) ? 'This loop finishes where it starts.' :
        'The hollow marker shows the approximate finish.'),
      el('small', item.geometry_status === 'verified' ? 'Verified route geometry.' : 'Provisional route geometry. Use an authoritative trail map for navigation.', 'muted'));
    const exportLink = el('a', 'Download GeoJSON');
    exportLink.href = 'data:application/geo+json;charset=utf-8,' + encodeURIComponent(JSON.stringify(item.geometry));
    exportLink.download = `${item.id}.geojson`;
    const downloads = el('p');
    downloads.append(exportLink);
    panel.append(downloads);
  }
  if (webUrl(item.information_url)) panel.append(link(visit ? 'Visit website' : 'Route information', item.information_url));
  if (item.id === 'cuesta-park-destination') {
    const picnic = el('p');
    picnic.append(link('Picnic table photos', 'https://www.wisdomportal.com/CuestaPark2016/CuestaPark2016.html'),
      document.createTextNode(' · '), link('Group picnic area photo', 'https://www.bahl.com/Pages/Real_Estate/Sold/2132_Garden_Terrace/Cuesta_Park/group_pincin.html'));
    panel.append(picnic);
  }
  const zoom = el('button', 'Focus on map');
  zoom.type = 'button';
  zoom.addEventListener('click', () => {
    focused = true;
    resetZoom();
    renderMap(visibleItems());
    if (matchMedia('(max-width: 620px)').matches) map.scrollIntoView({ block: 'nearest' });
  });
  panel.append(zoom, progressForm(item));
}

function progressForm(item) {
  const form = el('form');
  function addCheckbox(key, label) {
    const row = el('label');
    const checkbox = el('input', '', `progress-${key}`);
    checkbox.type = 'checkbox';
    checkbox.checked = item.progress[key];
    checkbox.disabled = !editing;
    row.append(checkbox, ` ${label}`);
    form.append(row);
    return checkbox;
  }
  const completed = addCheckbox('completed', 'Completed');
  const prompt = bonusText(item);
  let bonus;
  if (prompt) {
    form.append(el('p', `BONUS: ${prompt}`, 'bonus-prompt'));
    bonus = addCheckbox('bonus', 'Bonus task completed');
  }
  if (!editing) {
    if (item.progress.notes) form.append(el('p', item.progress.notes, 'preview'));
    return form;
  }
  const label = el('label', 'Notes');
  const notes = el('textarea');
  notes.value = item.progress.notes;
  notes.maxLength = 1000;
  notes.rows = 3;
  label.append(notes);
  const save = el('button', 'Save progress', 'primary');
  const feedback = el('p', '', 'feedback');
  feedback.setAttribute('role', 'status');
  const preview = el('div');
  form.append(label, save, feedback, preview);
  form.addEventListener('submit', async (event) => {
    event.preventDefault();
    save.disabled = true;
    feedback.textContent = 'Saving…';
    preview.replaceChildren();
    const controls = [completed, bonus, notes].filter(Boolean);
    controls.forEach((control) => { control.disabled = true; });
    try {
      const result = await api('progress', {
        id: item.id, completed: completed.checked, bonus: bonus?.checked ?? item.progress.bonus, notes: notes.value,
      });
      item.progress = result.progress;
      notes.value = item.progress.notes;
      const visible = visibleItems();
      renderList(visible);
      renderMap(visible);
      feedback.textContent = 'Progress saved.';
      if (result.notifications.length) {
        preview.append(el('small', 'Slack preview · saved locally', 'muted'),
          ...result.notifications.map((notification) => el('p', notification, 'preview')));
      }
    } catch (error) {
      if (error.status === 401) showLanding(error.message);
      else feedback.textContent = error.message;
    } finally {
      save.disabled = false;
      controls.forEach((control) => { control.disabled = false; });
    }
  });
  return form;
}

function render() {
  const visible = visibleItems();
  if (!visible.includes(selected)) selected = visible[0];
  $('#route-sort-label').hidden = filter === 'visit';
  document.querySelectorAll('[data-filter]').forEach((button) =>
    button.setAttribute('aria-pressed', String(button.dataset.filter === filter)));
  renderList(visible);
  renderMap(visible);
  renderDetail();
}

document.querySelectorAll('[data-filter]').forEach((button) => button.addEventListener('click', () => {
  filter = button.dataset.filter;
  focused = false;
  resetZoom();
  render();
}));
routeSort.addEventListener('change', () => renderList(visibleItems()));
$('#search').addEventListener('input', () => {
  focused = false;
  resetZoom();
  render();
});
$('#reset-map').addEventListener('click', () => {
  focused = false;
  resetZoom();
  renderMap(visibleItems());
});
$('#show-base').addEventListener('click', () => {
  focused = false;
  zoomOffset = 2;
  zoomCenter = worldPoint(gemelloPark);
  renderMap(visibleItems());
});
function changeZoom(delta, anchor) {
  const next = Math.max(minimumZoomOffset, Math.min(maximumZoomOffset, zoomOffset + delta));
  if (!mapFrame || next === zoomOffset) return;
  if (mapFrame.scaleAt(next) === mapFrame.scale) return;
  if (anchor) {
    const { width, height, origin, scale, scaleAt } = mapFrame;
    const nextScale = scaleAt(next);
    zoomCenter = anchor.map((pixel, axis) =>
      (pixel - origin[axis]) / scale + ((axis === 0 ? width : height) / 2 - pixel) / nextScale);
  }
  zoomOffset = next;
  renderMap(visibleItems());
}
$('#zoom-out').addEventListener('click', () => changeZoom(-1));
$('#zoom-in').addEventListener('click', () => changeZoom(1));

const pointers = new Map();
let drag;
let pinch;
let ignoreMapClick = false;
function pinchPosition() {
  const [first, second] = Array.from(pointers.values());
  const bounds = map.getBoundingClientRect();
  return {
    midpoint: [(first.x + second.x) / 2 - bounds.left, (first.y + second.y) / 2 - bounds.top],
    distance: Math.max(1, Math.hypot(first.x - second.x, first.y - second.y)),
  };
}

map.addEventListener('pointerdown', (event) => {
  if (event.button !== 0 || !mapFrame || pointers.size === 2 || (pointers.size && event.pointerType !== 'touch')) return;
  const position = { x: event.clientX, y: event.clientY };
  pointers.set(event.pointerId, position);
  if (pointers.size === 1) {
    ignoreMapClick = false;
    drag = { id: event.pointerId, ...position, center: mapFrame.center, scale: mapFrame.scale, moved: false };
    return;
  }

  const { midpoint, distance } = pinchPosition();
  const { origin, scale } = mapFrame;
  const anchor = midpoint.map((pixel, axis) => (pixel - origin[axis]) / scale);
  pinch = { distance, offset: zoomOffset, anchor };
  drag = undefined;
  ignoreMapClick = true;
  for (const id of pointers.keys()) map.setPointerCapture(id);
});
map.addEventListener('pointermove', (event) => {
  if (!pointers.has(event.pointerId)) return;
  pointers.set(event.pointerId, { x: event.clientX, y: event.clientY });
  if (pinch) {
    const { midpoint, distance } = pinchPosition();
    const { width, height, scaleAt } = mapFrame;
    zoomOffset = Math.max(minimumZoomOffset, Math.min(maximumZoomOffset,
      pinch.offset + Math.log2(distance / pinch.distance)));
    const scale = scaleAt(zoomOffset);
    zoomCenter = pinch.anchor.map((value, axis) => Math.max(0, Math.min(1,
      value + ((axis === 0 ? width : height) / 2 - midpoint[axis]) / scale)));
    renderMap(visibleItems());
    return;
  }
  if (!drag || drag.id !== event.pointerId) return;
  const dx = event.clientX - drag.x;
  const dy = event.clientY - drag.y;
  if (!drag.moved) {
    if (Math.hypot(dx, dy) < 5) return;
    map.setPointerCapture(event.pointerId);
    drag.moved = true;
    ignoreMapClick = true;
    map.classList.add('dragging');
  }
  zoomCenter = [drag.center[0] - dx / drag.scale, drag.center[1] - dy / drag.scale]
    .map((value) => Math.max(0, Math.min(1, value)));
  renderMap(visibleItems());
});
function endDrag(event) {
  if (!pointers.delete(event.pointerId)) return;
  pinch = undefined;
  const remaining = pointers.entries().next().value;
  drag = remaining ? { id: remaining[0], ...remaining[1], center: mapFrame.center, scale: mapFrame.scale, moved: true } : undefined;
  map.classList.remove('dragging');
}
window.addEventListener('pointerup', endDrag);
map.addEventListener('pointercancel', endDrag);
map.addEventListener('lostpointercapture', endDrag);
map.addEventListener('click', (event) => {
  if (ignoreMapClick && event.detail) event.stopPropagation();
}, { capture: true });

let wheelDelta = 0;
let lastWheelAt = 0;
map.addEventListener('wheel', (event) => {
  if (event.ctrlKey || !event.deltaY || Math.abs(event.deltaX) > Math.abs(event.deltaY)) return;
  event.preventDefault();
  if (event.timeStamp - lastWheelAt > 180 || wheelDelta * event.deltaY < 0) wheelDelta = 0;
  lastWheelAt = event.timeStamp;
  const units = event.deltaMode === 1 ? 16 : event.deltaMode === 2 ? mapViewport.clientHeight : 1;
  wheelDelta += event.deltaY * units;
  if (Math.abs(wheelDelta) < 45) return;
  const bounds = map.getBoundingClientRect();
  changeZoom(wheelDelta < 0 ? 1 : -1, [event.clientX - bounds.left, event.clientY - bounds.top]);
  wheelDelta = 0;
}, { passive: false });

new ResizeObserver(() => {
  if (!dashboard.hidden) {
    vectorBasemap?.resize();
    renderMap(visibleItems());
  }
}).observe(mapViewport);
load().catch((error) => showLanding(error.status === 401 ? '' : error.message));
