begin;

create or replace function adventure_private.site_save_item(item_key text, item_kind text, fields jsonb) returns text
language plpgsql set search_path = ''
as $$
declare
  draft public.items := jsonb_populate_record(null::public.items, fields);
  photo jsonb := fields->'photo';
  photo_url text := nullif(btrim(photo->>'image_url'), '');
  photo_order integer;
  saved_id text;
begin
  if (item_key is null or photo is not null) and photo_url is null then
    raise sqlstate 'PT400' using message = 'Enter a photo URL for this item.';
  end if;

  if item_key is null then
    insert into public.items (kind, name, description, category, source_url, bonus_task, status,
      point, start_point, finish_point, turnaround_point, path, geometry_status, gpx_filename,
      suggested_distance, terrain, difficulty, start_description)
    values (item_kind, draft.name, draft.description, draft.category, draft.source_url, draft.bonus_task,
      draft.status, draft.point, draft.start_point, draft.finish_point, draft.turnaround_point, draft.path,
      draft.geometry_status, draft.gpx_filename, draft.suggested_distance, draft.terrain,
      draft.difficulty, draft.start_description)
    returning id into saved_id;
  else
    update public.items set (name, description, category, source_url, bonus_task, status, point, start_point,
      finish_point, turnaround_point, path, geometry_status, gpx_filename, suggested_distance, terrain,
      difficulty, start_description, updated_at) =
      (draft.name, draft.description, draft.category, draft.source_url, draft.bonus_task, draft.status,
      draft.point, draft.start_point, draft.finish_point, draft.turnaround_point, draft.path,
      draft.geometry_status, draft.gpx_filename, draft.suggested_distance, draft.terrain, draft.difficulty,
      draft.start_description, now())
    where id = item_key and kind = item_kind returning id into saved_id;
    if not found then raise sqlstate 'PT404' using message = 'This item could not be found for editing.'; end if;
  end if;

  if photo_url is not null then
    select coalesce(min(sort_order) filter (where image_url is not null), coalesce(max(sort_order), -1) + 1)
    into photo_order from public.item_photos where item_id = saved_id;
    insert into public.item_photos (item_id, sort_order, image_url, source_url, credit)
    values (saved_id, photo_order, photo_url, nullif(btrim(photo->>'source_url'), ''), coalesce(photo->>'credit', ''))
    on conflict (item_id, sort_order) do update set image_url = excluded.image_url,
      source_url = excluded.source_url, credit = excluded.credit, object_path = null;
  end if;

  return saved_id;
end
$$;

-- Public street-address pins matched to the destinations’ published addresses.
insert into public.items (id, kind, name, description, category, source_url, status, point, sort_order)
values
  ('cloud9-coffee', 'visit', 'Cloud9 Coffee',
    'Palo Alto coffee roaster and café at 1901 Embarcadero Road, suite 103, near the Baylands.',
    'Coffee', 'https://cloud9coffee.net/', 'published',
    '{"type":"Point","coordinates":[-122.114011,37.454908]}'::jsonb, 110),
  ('haraz-coffee-house', 'visit', 'Haraz Coffee House',
    'Yemeni coffee, tea and pastries at The Landsby, 2580 California Street, suite H, Mountain View.',
    'Coffee', 'https://toast.app/r/harazcoffeemv', 'published',
    '{"type":"Point","coordinates":[-122.109676,37.406075]}'::jsonb, 111),
  ('zombierunner-coffee', 'visit', 'ZombieRunner Coffee',
    'A local roaster that started inside a running shop. This pin is for the Barron Park café at 3990 El Camino Real, suite C, Palo Alto.',
    'Coffee', 'https://www.zombierunner.com/pages/locations', 'published',
    '{"type":"Point","coordinates":[-122.12901,37.415481]}'::jsonb, 112),
  ('covour-coffee', 'visit', 'Covour Coffee',
    'A neighborhood coffee stop at 2706 Middlefield Road in Palo Alto.',
    'Coffee', 'https://covourcoffee.com/', 'published',
    '{"type":"Point","coordinates":[-122.129585,37.433147]}'::jsonb, 113),
  ('boast-coffee', 'visit', 'Boast Coffee',
    'A mobile coffee van often parked by The Midwife and the Baker at 846 Independence Avenue in Mountain View. Verify the van’s current location and hours before heading over.',
    'Mobile coffee', 'https://www.restaurantji.com/ca/mountain-view/boast-coffee-/', 'published',
    '{"type":"Point","coordinates":[-122.097663,37.416473]}'::jsonb, 114),
  ('1-oz-coffee', 'visit', '1 Oz Coffee',
    'Espresso, cold brew and tea at the downtown Mountain View café, 650 Castro Street, suite 130.',
    'Coffee', 'https://www.1ozcoffee.com/s/order', 'published',
    '{"type":"Point","coordinates":[-122.082968,37.387811]}'::jsonb, 115),
  ('bici-coffee', 'visit', 'Bici Coffee',
    'A cyclist-friendly coffee stop at Rosewood Sand Hill, 2825 Sand Hill Road, Menlo Park, with Cat & Cloud coffee and Manresa Bread pastries.',
    'Coffee', 'https://www.rosewoodhotels.com/en/sand-hill-menlo-park/dining/bici-coffee', 'published',
    '{"type":"Point","coordinates":[-122.212077,37.419364]}'::jsonb, 116),
  ('amandine-lounge', 'visit', 'Amandine Lounge',
    'A well-regarded evening cocktail lounge at 235 First Street in downtown Los Altos. Expect a different atmosphere from the daytime coffee stops.',
    'Cocktail bar', 'https://business.losaltoschamber.org/list/member/amandine-project-10645', 'published',
    '{"type":"Point","coordinates":[-122.118005,37.378482]}'::jsonb, 117),
  ('sues-gallery-cafe', 'visit', 'Sue’s Gallery Cafe',
    'Specialty coffee served in Sue’s handmade ceramics at 14665 Big Basin Way in downtown Saratoga. Plan on a drive if you’re starting in Mountain View.',
    'Coffee', 'https://suesgallerycafe.com/', 'published',
    '{"type":"Point","coordinates":[-122.037469,37.255798]}'::jsonb, 118),
  ('cuesta-park-destination', 'visit', 'Cuesta Park',
    'A picnic stop at 615 Cuesta Drive in Mountain View, with shady tables, group BBQ areas, lawns and walking paths. Reservations are available for designated picnic sites.',
    'Park', 'https://www.mountainview.gov/our-city/departments/community-services/recreation/facilities-rentals/bbq-picnic-reservations', 'published',
    '{"type":"Point","coordinates":[-122.08305,37.37307]}'::jsonb, 119),
  ('mountain-view-public-library', 'visit', 'Mountain View Public Library',
    'The downtown library at 585 Franklin Street, next to Pioneer Memorial Park. Stop in for books, community programs or a quiet break.',
    'Library', 'https://library.mountainview.gov/visit/hours-location', 'published',
    '{"type":"Point","coordinates":[-122.083437,37.390315]}'::jsonb, 120)
on conflict (id) do nothing;

-- Byxbee trail variant traced from OpenStreetMap paths (ODbL): https://www.openstreetmap.org/copyright
-- The East Bayshore Road connection is part of the published loop. This trace is provisional.
insert into public.items (
  id, kind, name, description, category, source_url, status, start_point, finish_point,
  path, geometry_status, suggested_distance, terrain, difficulty, start_description, sort_order
)
select 'baylands-byxbee-adobe-creek-loop', 'route', 'Baylands & Byxbee Park Adobe Creek Loop',
  'A longer clockwise loop from Byxbee Park through the Palo Alto Baylands. Follow Mayfield and Charleston sloughs and Adobe Creek, then return along East Bayshore Road and Matadero Creek. Check the preserve alerts for tide, flooding or construction closures.',
  'Nearby Runs', 'https://www.paloalto.gov/Departments/Community-Services/Parks-Open-Space-Golf-Division/Neighborhood-Parks/Baylands-Nature-Preserve', 'published',
  jsonb_build_object('type', 'Point', 'coordinates', coordinates->0),
  jsonb_build_object('type', 'Point', 'coordinates', coordinates->-1),
  jsonb_build_object('type', 'FeatureCollection', 'features', jsonb_build_array(jsonb_build_object(
    'type', 'Feature', 'geometry', jsonb_build_object('type', 'LineString', 'coordinates', coordinates),
    'properties', jsonb_build_object('source', 'OpenStreetMap', 'attribution', '© OpenStreetMap contributors')
  ))),
  'provisional', '5.75 mi', 'Mostly flat gravel and pavement', 'Moderate', 'Byxbee Park parking lot off Embarcadero Road', 121
from (values ('[[-122.107741,37.4514],[-122.107545,37.451428],[-122.106728,37.451182],[-122.106308,37.451124],[-122.105611,37.451216],[-122.104742,37.451514],[-122.104062,37.452434],[-122.103639,37.453657],[-122.103533,37.453792],[-122.102804,37.45442],[-122.102519,37.454539],[-122.101974,37.45466],[-122.101762,37.454774],[-122.101608,37.454977],[-122.101402,37.455593],[-122.101269,37.455707],[-122.101147,37.455731],[-122.100314,37.455486],[-122.098489,37.454299],[-122.096378,37.453774],[-122.096241,37.453471],[-122.096378,37.453774],[-122.095607,37.453645],[-122.09406,37.453201],[-122.092833,37.452752],[-122.092125,37.452429],[-122.091555,37.451985],[-122.091102,37.45137],[-122.090782,37.450583],[-122.090663,37.449824],[-122.090614,37.448988],[-122.090831,37.448254],[-122.090668,37.447549],[-122.090815,37.447237],[-122.091138,37.446936],[-122.091552,37.44676],[-122.092948,37.446498],[-122.093762,37.446149],[-122.094136,37.44583],[-122.094455,37.44524],[-122.094529,37.444825],[-122.094412,37.44433],[-122.094189,37.44403],[-122.093296,37.443423],[-122.09297,37.443137],[-122.092699,37.44259],[-122.092681,37.442248],[-122.093013,37.441406],[-122.093351,37.441087],[-122.093707,37.440914],[-122.094207,37.440806],[-122.095245,37.440768],[-122.095638,37.440697],[-122.096408,37.440305],[-122.096645,37.440061],[-122.097126,37.439258],[-122.097592,37.438783],[-122.098457,37.437703],[-122.099253,37.437006],[-122.099487,37.436275],[-122.099395,37.436187],[-122.099509,37.436084],[-122.099615,37.435763],[-122.100313,37.435444],[-122.101908,37.434867],[-122.102481,37.434519],[-122.103582,37.433645],[-122.104207,37.433071],[-122.105018,37.432171],[-122.113633,37.440371],[-122.113,37.440576],[-122.110448,37.441115],[-122.110304,37.441255],[-122.10996,37.442207],[-122.109694,37.442227],[-122.108712,37.442067],[-122.108566,37.442122],[-122.108076,37.443873],[-122.107793,37.444132],[-122.106871,37.444356],[-122.106693,37.44431],[-122.106257,37.443998],[-122.106044,37.443252],[-122.105948,37.44311],[-122.10561,37.442924],[-122.105009,37.442804],[-122.104772,37.44281],[-122.103726,37.443078],[-122.103388,37.443318],[-122.103114,37.443697],[-122.102891,37.445044],[-122.102977,37.445215],[-122.103837,37.446049],[-122.104011,37.446323],[-122.104061,37.446564],[-122.104006,37.446824],[-122.103881,37.446986],[-122.103193,37.447594],[-122.102995,37.447887],[-122.102909,37.44818],[-122.102818,37.449903],[-122.102721,37.450347],[-122.102266,37.45128],[-122.10224,37.451539],[-122.102274,37.451791],[-122.102764,37.452656],[-122.103533,37.453792],[-122.103639,37.453657],[-122.104062,37.452434],[-122.104742,37.451514],[-122.105611,37.451216],[-122.106308,37.451124],[-122.106728,37.451182],[-122.107545,37.451428],[-122.107741,37.4514]]'::jsonb)) as trace(coordinates)
on conflict (id) do nothing;

insert into public.item_photos (item_id, sort_order, image_url, source_url, credit)
values
  ('cloud9-coffee', 0, 'https://derekgloudemans.github.io/mike-adventure-website/route-photos/cloud9-coffee.jpg',
    'https://www.pexels.com/photo/espresso-with-coffee-beans-on-wooden-table-32728020/', 'Illustrative photo · Pexels'),
  ('haraz-coffee-house', 0, 'https://derekgloudemans.github.io/mike-adventure-website/route-photos/haraz-coffee-house.jpg',
    'https://www.pexels.com/photo/close-up-shot-of-a-glass-of-cappuccino-5112649/', 'Illustrative photo · Pexels'),
  ('zombierunner-coffee', 0, 'https://derekgloudemans.github.io/mike-adventure-website/route-photos/zombierunner-coffee.jpg',
    'https://www.pexels.com/photo/coffee-beans-and-drink-on-table-11299735/', 'Illustrative photo · Pexels'),
  ('covour-coffee', 0, 'https://derekgloudemans.github.io/mike-adventure-website/route-photos/covour-coffee.jpg',
    'https://www.pexels.com/photo/mug-of-cappuccino-on-table-with-coffee-beans-2288845/', 'Illustrative photo · Pexels'),
  ('boast-coffee', 0, 'https://derekgloudemans.github.io/mike-adventure-website/route-photos/boast-coffee.jpg',
    'https://www.pexels.com/photo/cozy-outdoor-coffee-van-in-modern-urban-setting-30987504/', 'Illustrative photo · Pexels'),
  ('1-oz-coffee', 0, 'https://derekgloudemans.github.io/mike-adventure-website/route-photos/1-oz-coffee.jpg',
    'https://www.pexels.com/photo/cozy-cafe-setting-with-espresso-cup-32573009/', 'Illustrative photo · Pexels'),
  ('bici-coffee', 0, 'https://derekgloudemans.github.io/mike-adventure-website/route-photos/bici-coffee.jpg',
    'https://www.pexels.com/photo/cozy-cafe-breakfast-with-cappuccinos-and-croissants-36545993/', 'Illustrative photo · Pexels'),
  ('amandine-lounge', 0, 'https://derekgloudemans.github.io/mike-adventure-website/route-photos/amandine-lounge.jpg',
    'https://www.pexels.com/photo/cocktails-standing-on-a-bar-counter-19510302/', 'Illustrative photo · Pexels'),
  ('sues-gallery-cafe', 0, 'https://derekgloudemans.github.io/mike-adventure-website/route-photos/sues-gallery-cafe.jpg',
    'https://www.pexels.com/photo/bread-and-coffee-on-table-18262239/', 'Illustrative photo · Pexels'),
  ('cuesta-park-destination', 0, 'https://derekgloudemans.github.io/mike-adventure-website/route-photos/cuesta.jpg',
    'https://commons.wikimedia.org/wiki/File:Cuesta_Park_entrance_-_panoramio.jpg', 'Cuesta Park entrance · Jonah Probell · CC BY-SA 3.0'),
  ('mountain-view-public-library', 0, 'https://derekgloudemans.github.io/mike-adventure-website/route-photos/mountain-view-public-library.jpg',
    'https://commons.wikimedia.org/wiki/File:City_of_Mountain_View_Public_Library_exterior.jpg', 'Mountain View Public Library · Runner1928 · CC BY-SA 3.0'),
  ('foothill-college-observatory', 0, 'https://derekgloudemans.github.io/mike-adventure-website/route-photos/foothill-observatory.jpg',
    'https://commons.wikimedia.org/wiki/File:FoothillObservatory_wbIMG_1299.jpg', 'Foothill Observatory · Elf · CC BY-SA 3.0'),
  ('baylands-byxbee-adobe-creek-loop', 0, 'https://derekgloudemans.github.io/mike-adventure-website/route-photos/byxbee-baylands.jpg',
    'https://commons.wikimedia.org/wiki/File:Byxbee_Park,_Palo_Alto,_California_(34324819115).jpg', 'Byxbee Park · Igor Krivokon · CC BY 2.0')
on conflict (item_id, sort_order) do nothing;

update public.items
set bonus_task = 'Send a picture from this excursion!', updated_at = now()
where bonus_task is distinct from 'Send a picture from this excursion!';

commit;
