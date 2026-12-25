begin;

-- Route variants traced from OpenStreetMap paths (ODbL): https://www.openstreetmap.org/copyright
-- These alignments have not been field-verified.
with new_routes (
  id, name, description, category, source_url, suggested_distance, terrain, difficulty,
  start_description, sort_order, photo_filename, photo_source, photo_credit, coordinates
) as (
  values
  ('eagle-pioneer-parks-loop', 'Eagle & Pioneer Parks Loop',
    'A downtown Mountain View loop linking Eagle Park and Pioneer Memorial Park via neighborhood sidewalks.',
    'Mountain View Classics', 'https://www.mountainview.gov/Home/Components/FacilityDirectory/FacilityDirectory/28/671',
    '0.83 mi', 'Park paths and sidewalks', 'Easy', 'Eagle Park near Franklin Street', 104,
    'eagle-park.jpg', 'https://commons.wikimedia.org/wiki/File:Eagle_Park_Mountain_View.jpg', 'Eagle Park · Runner1928 · CC BY-SA 3.0',
    '[[-122.085654,37.389638],[-122.086071,37.389606],[-122.086193,37.389543],[-122.086293,37.389025],[-122.086055,37.388728],[-122.085894,37.388758],[-122.085844,37.388853],[-122.085756,37.388877],[-122.084608,37.388351],[-122.084537,37.388359],[-122.083979,37.389156],[-122.082475,37.38847],[-122.083249,37.388824],[-122.083179,37.389146],[-122.082825,37.389609],[-122.082869,37.389873],[-122.083098,37.390015],[-122.083306,37.390023],[-122.083595,37.389843],[-122.083741,37.389627],[-122.083725,37.389265],[-122.083961,37.389177],[-122.084506,37.388419],[-122.084728,37.388404],[-122.085756,37.388877],[-122.086148,37.388849],[-122.086266,37.388966],[-122.086175,37.389571],[-122.085654,37.389638]]'::jsonb),
  ('shoreline-park-east-lake-loop', 'Shoreline Park East Lake Loop',
    'A short Shoreline Park loop on the east side of Sailing Lake, with views of the lake and the Bay. Check city trail notices for current access.',
    'Mountain View Classics', 'https://www.mountainview.gov/our-city/departments/community-services/parks-and-trails/trails-684?locale=en',
    '1.02 mi', 'Paved and gravel park paths', 'Easy', 'East side of Shoreline Sailing Lake near the parking area', 105,
    'shoreline-lake.jpg', 'https://commons.wikimedia.org/wiki/File:Shoreline_Lake_-_panoramio_(1).jpg', 'Shoreline Lake · Alexey Komarov · CC BY 3.0',
    '[[-122.087602,37.431996],[-122.087971,37.432003],[-122.088125,37.432126],[-122.088155,37.432235],[-122.087862,37.432819],[-122.087791,37.432792],[-122.087718,37.432942],[-122.087663,37.433458],[-122.087409,37.43364],[-122.087356,37.433781],[-122.087407,37.433945],[-122.087959,37.434683],[-122.088352,37.43462],[-122.088686,37.434654],[-122.089208,37.434932],[-122.089406,37.434806],[-122.089749,37.434849],[-122.090861,37.43478],[-122.091016,37.434586],[-122.091307,37.434998],[-122.091281,37.435117],[-122.090549,37.435423],[-122.086204,37.435167],[-122.085965,37.435095],[-122.085875,37.434943],[-122.085921,37.434695],[-122.086422,37.433951],[-122.086689,37.433291],[-122.08692,37.433108],[-122.086786,37.432808],[-122.086794,37.432418],[-122.087092,37.432369],[-122.087227,37.432183],[-122.087602,37.431996]]'::jsonb),
  ('stanford-dish-loop', 'Stanford Dish Loop',
    'A rolling paved loop through the Stanford foothills with views of the radio telescope and the South Bay.',
    'Nearby Runs', 'https://dish.stanford.edu/',
    '3.67 mi', 'Paved hills', 'Moderate', 'Stanford Avenue gate at Junipero Serra Boulevard', 106,
    'stanford-dish.jpg', 'https://commons.wikimedia.org/wiki/File:2019_10_16_stanford-dish-sunrise-walk_057z.jpg', 'Stanford Dish · Doc Searls · CC BY 2.0',
    '[[-122.161226,37.410119],[-122.161318,37.410073],[-122.16235,37.410215],[-122.162531,37.410197],[-122.162898,37.410085],[-122.163335,37.409856],[-122.163861,37.409712],[-122.164065,37.409728],[-122.164423,37.409878],[-122.164597,37.409873],[-122.164783,37.409768],[-122.165276,37.40914],[-122.165534,37.408566],[-122.165558,37.40808],[-122.16549,37.407876],[-122.164786,37.40691],[-122.16452,37.406156],[-122.164162,37.405473],[-122.164123,37.405187],[-122.164192,37.405097],[-122.164959,37.405216],[-122.165626,37.405192],[-122.166839,37.40476],[-122.167315,37.40443],[-122.16819,37.404052],[-122.168517,37.403809],[-122.168801,37.403371],[-122.169592,37.402901],[-122.170024,37.402842],[-122.170608,37.402868],[-122.171373,37.403047],[-122.171913,37.403287],[-122.173747,37.404536],[-122.173988,37.404773],[-122.174944,37.405346],[-122.17525,37.405821],[-122.17676,37.407082],[-122.177395,37.407866],[-122.178381,37.408814],[-122.178626,37.409363],[-122.179078,37.41002],[-122.179386,37.410738],[-122.179896,37.411165],[-122.181169,37.412694],[-122.181835,37.413111],[-122.182311,37.413307],[-122.182923,37.41347],[-122.183324,37.413682],[-122.183656,37.413987],[-122.183758,37.414171],[-122.183833,37.414448],[-122.183798,37.414613],[-122.183669,37.414717],[-122.183401,37.414775],[-122.182332,37.414862],[-122.181251,37.415197],[-122.180876,37.415376],[-122.180249,37.415928],[-122.180118,37.416672],[-122.179941,37.416776],[-122.17897,37.416453],[-122.178748,37.416435],[-122.177637,37.416697],[-122.176179,37.416909],[-122.17596,37.416389],[-122.174955,37.415064],[-122.17479,37.414886],[-122.174594,37.414782],[-122.171764,37.413695],[-122.171035,37.413491],[-122.17069,37.413283],[-122.168405,37.412421],[-122.165734,37.411622],[-122.165758,37.411426],[-122.165548,37.410709],[-122.164838,37.409918],[-122.164783,37.409768],[-122.164482,37.409886],[-122.164065,37.409728],[-122.163771,37.409721],[-122.163335,37.409856],[-122.162809,37.410119],[-122.162426,37.410213],[-122.161318,37.410073],[-122.161226,37.410119]]'::jsonb),
  ('don-edwards-tidelands-loop', 'Don Edwards Refuge Tidelands Trail Loop',
    'Follow the Tidelands Trail near the Don Edwards San Francisco Bay National Wildlife Refuge headquarters in Fremont, with views of salt marsh and tidal channels.',
    'Nearby Runs', 'https://www.fws.gov/refuge/don-edwards-san-francisco-bay/visit-us',
    '1.47 mi', 'Gravel and dirt trails', 'Easy', 'Refuge headquarters off Marshlands Road in Fremont', 107,
    'don-edwards.jpg', 'https://commons.wikimedia.org/wiki/File:San_Francisco_Bay_National_Wildlife_Refuge.jpg', 'Don Edwards refuge · U.S. Fish and Wildlife Service · Public domain',
    '[[-122.073192,37.531116],[-122.072566,37.530949],[-122.071994,37.530724],[-122.071415,37.530589],[-122.070204,37.52972],[-122.069584,37.529466],[-122.069529,37.529293],[-122.069335,37.529326],[-122.069467,37.52905],[-122.069383,37.528903],[-122.069212,37.528903],[-122.067662,37.528323],[-122.067401,37.528175],[-122.067455,37.527953],[-122.067565,37.52791],[-122.068277,37.527874],[-122.069076,37.52772],[-122.06937,37.527735],[-122.069545,37.527901],[-122.069774,37.528656],[-122.071176,37.529559],[-122.071621,37.529726],[-122.071176,37.529559],[-122.069927,37.528773],[-122.069933,37.52868],[-122.069896,37.52875],[-122.069774,37.528656],[-122.069545,37.527901],[-122.06937,37.527735],[-122.069076,37.52772],[-122.068277,37.527874],[-122.067795,37.527879],[-122.067455,37.527953],[-122.067401,37.528175],[-122.067662,37.528323],[-122.069212,37.528903],[-122.069383,37.528903],[-122.069467,37.52905],[-122.069335,37.529326],[-122.069529,37.529293],[-122.069584,37.529466],[-122.070204,37.52972],[-122.071415,37.530589],[-122.071994,37.530724],[-122.072566,37.530949],[-122.073192,37.531116]]'::jsonb),
  ('sunnyvale-bay-trail-east-pond-loop', 'Sunnyvale Bay Trail East Pond Loop',
    'Loop around Sunnyvale’s East Pond on Bay Trail levee paths, with open water and shorebirds along Guadalupe Slough.',
    'Nearby Runs', 'https://scvbirdalliance.org/self-guided-birding/phalaropes-at-sunnyvale-water-pollution-control-plant',
    '1.82 mi', 'Flat levee paths', 'Easy', 'South end of East Pond. Reach the loop via the Bay Trail from the W. Caribbean Drive trailhead.', 108,
    'sunnyvale-bay-trail.jpg', 'https://commons.wikimedia.org/wiki/File:Turkey_vulture_at_Bay_Trail,_Sunnyvale.jpg', 'Sunnyvale Bay Trail · Yobkj · CC0',
    '[[-122.015804,37.424213],[-122.015657,37.424639],[-122.016053,37.425142],[-122.015248,37.425075],[-122.014934,37.425088],[-122.014696,37.425186],[-122.011289,37.428241],[-122.010367,37.429885],[-122.009871,37.430245],[-122.008132,37.431129],[-122.007945,37.431425],[-122.007982,37.4318],[-122.007929,37.431972],[-122.009041,37.432023],[-122.01694,37.431992],[-122.017196,37.426733],[-122.017142,37.42657],[-122.015657,37.424639],[-122.015804,37.424213]]'::jsonb)
), added_routes as (
  insert into public.items (
    id, kind, name, description, category, source_url, status, start_point, finish_point,
    path, geometry_status, suggested_distance, terrain, difficulty, start_description, sort_order
  )
  select id, 'route', name, description, category, source_url, 'published',
    jsonb_build_object('type', 'Point', 'coordinates', coordinates->0),
    jsonb_build_object('type', 'Point', 'coordinates', coordinates->-1),
    jsonb_build_object('type', 'FeatureCollection', 'features', jsonb_build_array(jsonb_build_object(
      'type', 'Feature', 'geometry', jsonb_build_object('type', 'LineString', 'coordinates', coordinates),
      'properties', jsonb_build_object('source', 'OpenStreetMap', 'attribution', '© OpenStreetMap contributors')
    ))),
    'provisional', suggested_distance, terrain, difficulty, start_description, sort_order
  from new_routes
  on conflict (id) do nothing
  returning id
)
insert into public.item_photos (item_id, sort_order, image_url, source_url, credit)
select added_routes.id, 0,
  'https://derekgloudemans.github.io/mike-adventure-website/route-photos/' || new_routes.photo_filename,
  new_routes.photo_source, new_routes.photo_credit
from added_routes join new_routes using (id);

insert into public.items (id, kind, name, description, category, source_url, status, point, sort_order)
values (
  'foothill-college-observatory', 'visit', 'Foothill College Observatory',
  'Free public telescope viewing on clear Friday evenings from 9 to 11 p.m. The observatory is next to Parking Lot 4 and the Krause Center on the Foothill College campus in Los Altos Hills. Check the schedule for weather and holiday changes.',
  'Astronomy', 'https://www.foothill.edu/astronomy/observatory.html', 'published',
  '{"type":"Point","coordinates":[-122.1318,37.36299]}'::jsonb, 109
)
on conflict (id) do nothing;

commit;
