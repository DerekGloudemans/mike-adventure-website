import { isPoint, maxTrackPoints, routeLines, validateItem } from './catalog.mjs';

function importGpx(xml) {
  if (/<!DOCTYPE/i.test(xml)) throw Error('GPX files must not contain a document type declaration.');
  const root = new DOMParser().parseFromString(xml, 'application/xml').documentElement;
  if (root.localName !== 'gpx' || root.getElementsByTagName('parsererror').length) {
    throw Error('Choose a valid GPX file.');
  }
  const children = (node, name) => [...node.children].filter((child) => child.localName === name);
  const tracks = children(root, 'trk').flatMap((track) => children(track, 'trkseg'));
  const routes = children(root, 'rte');
  const lines = tracks.length
    ? tracks.map((segment) => children(segment, 'trkpt'))
    : routes.map((route) => children(route, 'rtept'));
  let count = 0;
  const features = [];
  for (const line of lines) {
    const coordinates = line.map((node) => {
      const lon = node.getAttribute('lon')?.trim();
      const lat = node.getAttribute('lat')?.trim();
      const point = [Number(lon), Number(lat)];
      if (!lon || !lat || !isPoint(point)) throw Error('The GPX contains a point with invalid coordinates.');
      return point;
    });
    if (coordinates.length < 2) continue;
    count += coordinates.length;
    if (count > maxTrackPoints) throw Error('Use a GPX with 50,000 points or fewer.');
    features.push({ type: 'Feature', properties: {}, geometry: { type: 'LineString', coordinates } });
  }
  if (!features.length) throw Error('The GPX needs a route or track segment with at least two points.');
  return { type: 'FeatureCollection', features };
}

export function catalogEditor({ save, remove, onSaved, onDeleted }) {
  const dialog = document.querySelector('#catalog-editor');
  const form = dialog.querySelector('form');
  const field = (name) => form.elements.namedItem(name);
  const visit = dialog.querySelector('#visit-fields');
  const route = dialog.querySelector('#route-fields');
  const feedback = dialog.querySelector('#edit-status');
  const summary = dialog.querySelector('#track-summary');
  const requestDelete = dialog.querySelector('#request-delete');
  const confirmDelete = dialog.querySelector('#confirm-delete');
  const deleteButton = dialog.querySelector('#delete-item');
  const saveButton = dialog.querySelector('[type=submit]');
  const cancelButton = dialog.querySelector('#cancel-edit');
  let current;
  let geometry;
  let filename;
  let pending = false;
  let fileVersion = 0;
  const textFields = ['name', 'description', 'category', 'information_url', 'bonus_task', 'status',
    'geometry_status', 'suggested_distance', 'terrain', 'difficulty', 'start_description'];

  function switchType() {
    const isVisit = field('type').value === 'visit';
    visit.hidden = visit.disabled = !isVisit;
    route.hidden = route.disabled = isVisit;
    field('latitude').required = field('longitude').required = isVisit;
    field('gpx').required = !isVisit && !geometry;
    field('photo_url').required = !isVisit;
  }

  function showTrack() {
    const lines = routeLines(geometry);
    const count = lines.reduce((sum, line) => sum + line.length, 0);
    summary.textContent = count
      ? `${filename || 'Existing track'} · ${count.toLocaleString()} points across ${lines.length} segment${lines.length === 1 ? '' : 's'}`
      : 'Choose a GPX track or route file.';
    switchType();
  }

  function busy(value) {
    pending = value;
    saveButton.disabled = cancelButton.disabled = deleteButton.disabled = requestDelete.disabled = value;
  }

  field('type').addEventListener('change', switchType);
  field('gpx').addEventListener('change', async () => {
    const ticket = ++fileVersion;
    const file = field('gpx').files[0];
    if (!file) return;
    saveButton.disabled = true;
    feedback.textContent = '';
    try {
      if (file.size > 8 * 1024 * 1024) throw Error('Choose a GPX file of 8 MB or less.');
      const parsed = importGpx(await file.text());
      if (ticket !== fileVersion) return;
      geometry = parsed;
      filename = file.name;
      field('geometry_status').value = 'provisional';
      field('outbound').checked = false;
      showTrack();
    } catch (error) {
      if (ticket !== fileVersion) return;
      field('gpx').value = '';
      feedback.textContent = geometry
        ? `${error.message} The previous track is still selected.`
        : error.message;
    } finally {
      if (ticket === fileVersion) saveButton.disabled = false;
    }
  });

  form.addEventListener('submit', async (event) => {
    event.preventDefault();
    if (pending || saveButton.disabled) return;
    const input = Object.fromEntries(textFields.map((key) => [key, field(key).value]));
    input.id = current?.id;
    input.type = field('type').value;
    const photo = { image_url: field('photo_url').value, credit: field('photo_credit').value,
      source_url: field('photo_source').value };
    if (!current || current.photo || input.type === 'route' || Object.values(photo).some(Boolean)) input.photo = photo;
    if (input.type === 'visit') input.point = [field('longitude').valueAsNumber, field('latitude').valueAsNumber];
    else Object.assign(input, {
      geometry, gpx_filename: filename, outbound: field('outbound').checked,
    });
    busy(true);
    feedback.textContent = 'Saving…';
    try {
      validateItem(input);
      const item = await save(input);
      dialog.close();
      onSaved(item);
    } catch (error) {
      feedback.textContent = error.message;
    } finally {
      busy(false);
    }
  });

  cancelButton.addEventListener('click', () => dialog.close());
  dialog.addEventListener('cancel', (event) => { if (pending) event.preventDefault(); });
  dialog.addEventListener('close', () => { fileVersion++; });
  requestDelete.addEventListener('click', () => {
    dialog.querySelector('#delete-message').textContent = `Permanently delete “${current.name}” and its saved progress?`;
    confirmDelete.hidden = false;
    dialog.querySelector('#cancel-delete').focus();
  });
  dialog.querySelector('#cancel-delete').addEventListener('click', () => {
    confirmDelete.hidden = true;
    requestDelete.focus();
  });
  deleteButton.addEventListener('click', async () => {
    if (!current || pending) return;
    busy(true);
    feedback.textContent = 'Deleting…';
    try {
      await remove(current.id);
      dialog.close();
      onDeleted(current.id);
    } catch (error) {
      feedback.textContent = error.message;
    } finally {
      busy(false);
    }
  });

  return {
    open(item) {
      current = item;
      form.reset();
      field('type').value = item?.type || 'visit';
      field('type').disabled = Boolean(item);
      if (!item) field('bonus_task').value = 'Send a picture from this excursion!';
      for (const key of textFields) if (item?.[key] != null) field(key).value = item[key];
      field('photo_url').value = item?.photo?.image_url || '';
      field('photo_credit').value = item?.photo?.credit || '';
      field('photo_source').value = item?.photo?.source_url || '';
      if (item?.point) [field('longitude').value, field('latitude').value] = item.point;
      field('outbound').checked = Boolean(item?.turnaround);
      geometry = item?.geometry;
      filename = item?.gpx_filename;
      feedback.textContent = '';
      dialog.querySelector('#editor-title').textContent = item ? 'Edit item' : 'Add item';
      confirmDelete.hidden = true;
      requestDelete.hidden = !item;
      busy(false);
      showTrack();
      dialog.showModal();
    },
  };
}
