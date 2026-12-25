begin;

-- Keep the images on the publishers' servers and credit the original listings.
update public.item_photos as photo
set image_url = replacement.image_url,
    source_url = replacement.source_url,
    credit = replacement.credit
from (values
  ('cloud9-coffee',
    'https://pub-ba1a74be17d7442a9f2541946eb9510e.r2.dev/shops/081e5afe-94eb-471f-ab60-93d3d8d0ec54/0.jpg',
    'https://joe.coffee/locations/ca/palo-alto/cloud9-coffee-palo-alto/',
    'Cloud9 Coffee patio · joe coffee'),
  ('haraz-coffee-house',
    'https://s3-media0.fl.yelpcdn.com/bphoto/vdpB6lSHO3ErARqu8Jx5IA/o.jpg',
    'https://maps.roadtrippers.com/us/mountain-view-ca/food-drink/haraz-coffee-house-mountain-view-ca--0',
    'Haraz Coffee House, Mountain View · Yelp via Roadtrippers'),
  ('zombierunner-coffee',
    'https://cdn.corner.inc/place-photo/google-gallery/1275236/8db0dada5f76762ae67e65d35d0b2a86.jpeg',
    'https://www.corner.inc/place/pek6jmvFuYT9',
    'ZombieRunner Coffee, Barron Park · ZombieRunner Coffee via Google Maps and Corner'),
  ('covour-coffee',
    'https://i0.wp.com/www.paloaltoonline.com/wp-content/uploads/2024/06/PA_Covour-Coffee_MAY2024_09-1200x800.jpg?resize=780,520&ssl=1',
    'https://www.mv-voice.com/palo-alto/2024/06/11/covour-coffee-a-specialty-coffee-shop-offering-lattes-with-flavors-like-burnt-honey-and-pandan-opens-in-midtown-palo-alto/',
    'Covour Coffee interior · Adrienne Mitchel, Mountain View Voice'),
  ('1-oz-coffee',
    'https://static.wixstatic.com/media/005a6a_e5b1475d8879441c820d5cc9db4d2564~mv2.jpg/v1/fill/w_1000%2Ch_751%2Cal_c%2Cq_85%2Cusm_0.66_1.00_0.01/005a6a_e5b1475d8879441c820d5cc9db4d2564~mv2.jpg',
    'https://www.trybayarea.com/post/morning-coffee-and-pastry-at-1-oz-coffee-in-mountain-view',
    '1 Oz Coffee, Mountain View · Try Bay Area'),
  ('bici-coffee',
    'https://picasso.rosewoodhotelgroup.com/transform/3aaed31c-de28-4d08-90f6-94db32d0ebf2/RWSHR_FOODANDBEVERAGE_DESIGNDETAILS_INTERIORARCHITECTURE_BICICOFFEEORDERCOUNTER?focuspoint=0.53%2C0.56',
    'https://www.rosewoodhotels.com/en/sand-hill-menlo-park/dining/bici-coffee',
    'Bici Coffee counter · Rosewood Sand Hill'),
  ('amandine-lounge',
    'https://images.outside-eats.com/restaurant-photos/los-altos/amandine-lounge-1189-1180-retouch-c8746d64e38c-full.webp',
    'https://outside-eats.com/restaurants/amandine-lounge',
    'Amandine Lounge · Outside Eats'),
  ('sues-gallery-cafe',
    'https://images.squarespace-cdn.com/content/v1/56378eafe4b0604fafeca370/42fcd398-a0a8-4f76-820a-133726edbffb/bay-area-coffeeshop-0001.jpg?format=1000w',
    'https://suesgallerycafe.com/',
    'Sue’s Gallery Cafe')
) as replacement (item_id, image_url, source_url, credit)
where photo.item_id = replacement.item_id and photo.sort_order = 0
  and photo.image_url is null and photo.object_path is null and photo.credit like 'View %';

commit;
