# Routes, visits, and shared progress

Use Supabase Postgres as the source of truth for the hosted catalog and progress. GitHub Pages serves the site. Keep database migrations and import scripts in the repository.

## Catalog

Store one row per route or visit in an `items` table. Both types use the same list, progress, and notification logic.

| Fields | Use |
| --- | --- |
| `id`, `kind` | Stable text ID and either `route` or `visit`. Keep the existing IDs for imported runs. |
| `name`, `description`, `category`, `source_url` | Shared content, with a category such as Coffee for a visit. |
| `bonus_task` | Optional prompt displayed beside the bonus checkbox. |
| `status` | Draft, published, or archived. Archive items to remove them from the map while retaining their progress. |
| `point` | Required for visits. A GeoJSON Point, stored as JSONB. |
| `start_point`, `finish_point`, `turnaround_point`, `path` | For routes. Require start, finish, and a GeoJSON LineString or MultiLineString before publishing. Turnaround is optional. Store the geometry as JSONB. |
| `suggested_distance`, `terrain`, `difficulty`, `start_description`, `geometry_status` | Route details. Carry over the imported mileage and label provisional tracks as such. |

Use longitude and latitude in that order for all GeoJSON coordinates. A loop or out-and-back can finish at its start. If an imported out-and-back track contains only the outbound segment, show the turnaround and identify the line as outbound geometry. [Supabase JSONB documentation](https://supabase.com/docs/guides/database/json)

Use an `item_photos` table for photo order, alt text, credit, and source URL. Store uploaded images in a private Supabase Storage bucket and keep their object paths in the table. If retaining an original GPX for download, store it privately and link its object path from the item. Use the normalized GeoJSON path to render the map. [Supabase Storage access controls](https://supabase.com/docs/guides/storage/security/access-control)

## Progress and access

Use an `item_progress` table keyed by item ID with `completed`, `bonus_completed`, `notes`, and `updated_at`. An item with no progress row starts unchecked. Updating a title, location, or track keeps its progress because the ID stays the same. Record Slack events when an editor saves a change from unchecked to checked.

The database stores the shared site password as a hash, limits failed attempts, and returns a 24-hour site session after a successful password check. The site has one Supabase endpoint for reads and writes. The **not mike** mode displays published items and disables editing controls. **mike** enables checklist and catalog edits for anyone signed in. [Supabase row-level security](https://supabase.com/docs/guides/database/postgres/row-level-security)

## Editing workflow

The editor-only **Add item** and **Edit item** forms accept visit coordinates or a GPX track for a run. The GPX import preserves segment boundaries and stores the horizontal path as GeoJSON. It derives endpoints from the track and supports an outbound-only flag for out-and-back runs. Both forms accept a description, source link, and a bonus prompt. Save valid items as drafts for review and publish or archive them from the same form. The editor can also permanently delete the item with its saved progress.

The seed script imports the route catalog with its provisional geometry status and photo references. Manage photo metadata and stored objects in the Supabase Dashboard. [Supabase Table Editor](https://supabase.com/docs/guides/database/tables)
