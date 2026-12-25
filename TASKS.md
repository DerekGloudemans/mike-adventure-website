# Adventure Map task list

## 1. Fix the map and progress display

- [x] **Add a geographic basemap.** The prototype uses OpenStreetMap with visible attribution. Run markers and paths were verified at overview and detail zoom levels in the in-app browser. Route overlays remain visible if tiles fail to load.
- [x] **Make completed items easy to spot.** The list and map use a checkmark for completion and a star for bonus completion. Both states were verified independently and together in the in-app browser, including after a save and reload.

## 2. Set up the repository and shared access

- [ ] **Create and sync the GitHub repository from Windows.** Push the initial commit from this machine, confirm subsequent changes can be pushed, and keep credentials and the local progress database out of Git.
- [ ] **Deploy the Supabase-connected site to GitHub Pages.** Verify the shared password and both slider modes on the hosted site. Confirm that progress survives reload and signed-out visitors cannot retrieve the catalog.
- [x] **Add catalog editing to the prototype.** Provide editor-only forms for visit coordinates, run GPX import, text and bonus prompts, publication status, and confirmed deletion. The hosted deployment still needs Supabase setup and verification. See [the data model](DATA-MODEL.md).

## 3. Update the catalog and bonus tasks

- [ ] **Finalize the run list.** Review the 20 imported candidates, decide which to keep, and add replacements as needed. Check start and finish locations, route geometry, distance, description, and photo or source links for each published run. Keep stable IDs for retained runs.
- [ ] **Replace the sample visits.** Choose the real coffee shops and other stops. Add a verified point, display name, description, and photo or source link for each.
- [ ] **Assign and display bonus tasks.** Write the bonus prompts for runs and visits, and show each item’s prompt beside its bonus checkbox. Verify that the viewing and editing screens both show the prompt and that the bonus checkbox can be saved independently of main completion.

## 4. Add notifications and refine the site

- [x] **Connect Slack in the development channel.** Verified that a destination visit and its bonus challenge each triggered a message with the saved editor note. An unchanged save produced no additional message. Verified the run format in Supabase.
- [x] **Schedule Slack’s launch channel.** The existing webhook handles events before 9:30 a.m. Eastern on December 25, 2026. Events at or after the cutoff use the separate `#main` webhook in Supabase Vault.
- [ ] **Update the site style.** Choose a visual direction for the landing page and dashboard. Apply it to the map, list, and item details, then check that navigation, markers, and progress states are easy to use on desktop and mobile.
