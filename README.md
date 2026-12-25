# Bay Area Adventure Map

## Run on Windows

From PowerShell in this directory, start the local server.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\start-prototype.ps1
```

Open [the prototype](http://127.0.0.1:8765/). Use the project's shared site password if this machine is connected to Supabase. The standalone SQLite demo uses `local-demo`. Move the six-option slider all the way left to browse or all the way right to edit. Either endpoint applies the choice immediately. Use **Change mode** to switch on the page. The launcher uses Node.js 24 or later when installed, with this machine's VS Code runtime as a fallback. Stop the server with Ctrl+C in its terminal.

The server listens on this computer's loopback interface. In SQLite demo mode, it stores progress in `.local/progress.sqlite` and issues fresh sessions after a restart. The two sample visits are in `prototype/visits.json`. The 20 imported runs use the provisional GeoJSON from `existing-data.json`. Drag to pan, scroll to zoom, or select a map marker for a close-up. Use **Show all** to restore the overview. The map draws its themed vector basemap with MapLibre and OpenFreeMap. Browsers without WebGL use a muted raster fallback. [OpenFreeMap](https://openfreemap.org/) · [OpenStreetMap tile service](https://operations.osmfoundation.org/policies/tiles/)

An editor can set main and bonus completion independently and save optional notes. A viewer sees the saved values on the next load. Saving a newly checked main or bonus task creates a local notification event and shows its Slack message preview. Notes are visible to viewers and are included in any event created by that save.

To define a bonus, choose **Mike**, select the destination or run, and open **Edit item**. Fill in **Bonus task** and choose **Save item**. Leave it blank for items without a bonus.

A checkmark marks completion and a star marks bonus completion on both the list and map. On desktop the list and details scroll within their panels, and the mouse wheel zooms over the map. On phones the page stacks vertically, with **+** and **−** controls for map zoom.

Choose **Mountain View Classics** for the local loops. Runs can be sorted by their listed distance, difficulty, or straight-line distance from Gemello Park to the route start. A listed distance range sorts by its midpoint. When no distance is listed, sorting uses the mapped track length. The Classics are provisional alignments traced from [OpenStreetMap paths](https://www.openstreetmap.org/copyright).

In either mode, use **Add item** to add a destination by coordinates or a run from a GPX track or route file. Enter a photo URL or, for a destination, a photo source page. The editor accepts GPX files up to 8 MB and 50,000 points, retains segment boundaries, and saves the longitude and latitude track as GeoJSON. A GPX replacement starts as provisional. Choose the outbound option if the file only covers the outward leg. In **Mike** mode, **Edit item** changes the existing record and keeps its progress. Choose **Archived** to hide an item from viewers while retaining it, or confirm **Delete item** to remove the item and its saved progress.

## Hosted scope

GitHub Pages will serve the landing page and frontend. Supabase will hold the visit and route catalog, images that need access controls, shared progress, and completion events. Keep protected data behind Supabase even if the repository is private, because a standard GitHub Pages site serves its published assets publicly. [GitHub Pages setup](https://docs.github.com/en/pages/getting-started-with-github-pages/creating-a-github-pages-site)

The static site uses one Supabase publishable key and calls the `adventure_site` database function. The function checks the shared site password, then requires a session for catalog reads and writes. Everyone with the password can choose **I am definitely Mike** to edit. The slider controls the page's editing mode. [Supabase database functions](https://supabase.com/docs/guides/database/functions)

See the [catalog and progress data model](DATA-MODEL.md) for the Supabase fields, file storage, and editor workflow. Confirm the real visit list and bonus tasks and validate or replace the provisional running tracks before using them for navigation.

### Connect a Supabase project

1. Apply the [migrations](supabase/migrations) in order. The site uses the database endpoint for authentication.
2. Set the shared password through the SQL Editor as a project administrator. This replaces the password hash and signs out existing site sessions. Keep this operation out of the frontend and saved SQL snippets.

   ```sql
   begin;
   insert into adventure_private.viewer_password (password_hash)
   values (extensions.crypt('<new-site-password>', extensions.gen_salt('bf', 10)))
   on conflict (singleton) do update
     set password_hash = excluded.password_hash, failures = 0, attempt_window = now();
   delete from adventure_private.viewer_sessions where site_session;
   commit;
   ```

3. If you have the local `existing-data.json` export, you can import the 20 candidate runs by creating a seed SQL file from the repository root and applying it once. The seed preserves their IDs and provisional status. The local demo visits and completion values are omitted.

   ```powershell
   New-Item -ItemType Directory -Force .local | Out-Null
   node .\supabase\export-seed.mjs .\.local\catalog-seed.sql
   ```

4. For the Windows prototype, set `url` and `publishableKey` in the ignored `.local/hosted-config.json` file and restart the server. For GitHub Pages, the build reads the public project settings in `prototype/config.mjs` and enables Supabase in the published copy. Keep the password and all privileged keys out of the frontend.
5. Check both slider directions when you sign in. Run the [SQL smoke test](supabase/verify-permissions.sql) to verify that requests require a valid session. It rolls back its test data.

### Send completion messages to Slack

1. Enable **Incoming Webhooks** in your Slack app. Choose **Add New Webhook to Workspace**, select the destination channel, and approve access. [Slack incoming webhook setup](https://docs.slack.dev/messaging/sending-messages-using-incoming-webhooks/)
2. In Supabase Vault, store the production webhook URL as `adventure_slack_main_webhook_url`. The live site uses the webhook for `#main`. To change channels in the future, create a webhook for the new channel and update this secret. [Supabase Vault](https://supabase.com/docs/guides/database/vault)
3. In the hosted map, check a previously unchecked task and choose **Save progress**. Slack receives one message per newly checked box, with the item name and any notes saved with it. Bonus messages include the challenge text when one is set. Editing notes alone or clearing a box creates no message.

Supabase queues delivery after a successful save. Progress still saves when Slack is unconfigured or unavailable. `adventure_private.completion_events.slack_request_id` identifies the request in `net._http_response` during its retention window. Failed Slack requests currently require manual follow-up. [Supabase pg_net](https://supabase.com/docs/guides/database/extensions/pg_net)

## Create and sync the GitHub repository from Windows

Install Git for Windows and GitHub CLI if needed, then open a new PowerShell session.

```powershell
winget install --id Git.Git -e
winget install --id GitHub.cli -e
```

From the project folder, initialize Git, sign in through the browser, and push the first commit. Review the staged files before committing. If Git prompts for an identity, set your name and GitHub-provided commit email in this repository with `git config user.name` and `git config user.email`.

```powershell
git init -b main
git add .
git diff --cached --stat
git commit -m "Add Adventure Map and GitHub Pages deployment"
gh auth login --hostname github.com --git-protocol https --web
```

Create the repository with `gh repo create mike-adventure-website --public --source=. --remote=origin --push`. If your plan supports Pages on a private repository, you can choose `--private` instead. If the destination repository already exists, check its history before attaching it. Subsequent syncs use `git pull --ff-only` and `git push`. The original handoff, route export, and SQLite data stay local. [GitHub import instructions for Windows](https://docs.github.com/en/migrations/importing-source-code/using-the-command-line-to-import-source-code/adding-locally-hosted-code-to-github?platform=windows)

In **Settings → Pages**, choose **GitHub Actions** as the publishing source. The [Pages workflow](.github/workflows/pages.yml) deploys the static frontend on pushes to `main`. It can also be run manually from the **Actions** tab. [Pages publishing sources](https://docs.github.com/en/pages/getting-started-with-github-pages/configuring-a-publishing-source-for-your-github-pages-site)
