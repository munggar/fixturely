# Fixturely

Fixturely shows schedules and results for five European football leagues.
The Flutter app calls a small Cloudflare Worker proxy so provider API keys stay
on the server instead of being embedded in the app.

## Deploy the API proxy

From `backend/`:

1. Run `npm install`, then `npx wrangler login`.
2. Add each configured provider key from the local `keys.json` file as a
   Cloudflare Worker secret. Wrangler prompts for the value; do not put values
   in source code or commit them:

   ```powershell
   npx wrangler secret put API_FOOTBALL_API_KEY
   npx wrangler secret put FOOTBALL_DATA_API_KEY
   npx wrangler secret put SPORTMONKS_API_KEY
   ```

3. Set `ALLOWED_ORIGINS` in `wrangler.jsonc` to the exact production web app
   origin (for example, `https://app.example.com`). When unset, only local
   loopback origins are allowed for development.
4. Run `npm run deploy` and copy the Worker URL from the deployment output.
5. Put that URL in `assets/app_config.json` as `apiBaseUrl`.

`keys.json`, Worker local secrets, and generated Worker files are ignored by
Git. The app config contains only the public Worker URL, never API keys.
The Worker also serves Football-Data team crests with browser-compatible CORS.

For local web development, create the ignored `backend/.dev.vars` file with
the same three key names and values, set `apiBaseUrl` to
`http://localhost:8787`, then run `npm run dev` from `backend/`.
`backend/.dev.vars.example` lists the local variable names with placeholders.

Match detail first uses API-Football when its event detail is available, then
tries TheSportsDB and ESPN public soccer endpoints. Detail results show their
source and retrieval time. These fallback sources may omit particular fields;
unavailable values are shown as unavailable.

RustXNG is not installed or configured in this workspace, so it is not called
by the app. See `backend/RUSTXNG.md` for the verified blocker and integration
requirements. The current notification implementation uses local notifications
on supported mobile platforms; it does not provide remote push delivery.

## Run the Flutter app

After configuring `apiBaseUrl`, run `flutter pub get` and `flutter run`.
The home schedule shows the previous three days and the next 14 days, so leagues
returning from seasonal breaks are not hidden by a short date window. The screen
rechecks data every 90 seconds; background notification polling reuses the
status-based in-memory cache where it is still fresh.
Match kickoff times and date grouping use Asia/Jakarta, regardless of device
timezone.
Favorite-match notifications are checked while the app is running (not on web,
where local notifications are unsupported). Event snapshots are persisted so
score and card changes can be compared after a restart or when the app resumes.
The 90-second timer cannot run reliably while the app is suspended or closed;
guaranteed background delivery still requires a configured push service. Without
a Worker URL, the app displays a configuration error instead of silently showing
an empty schedule.

### Clone and build

```sh
git clone https://github.com/munggar/fixturely.git
cd fixturely
flutter pub get
flutter analyze
flutter test
flutter run
```

The checked-in `assets/app_config.json` contains the public Worker URL. For a
local Worker, follow the setup above and point `apiBaseUrl` to
`http://localhost:8787`. Provider credentials stay in Cloudflare secrets or the
ignored `backend/.dev.vars` file; do not add them to app assets.

Build release artifacts after configuring the platform toolchain with
`flutter build web --release`, `flutter build apk --release`, or
`flutter build ios --release` on macOS. Android signing and Apple signing
credentials are intentionally not stored in this repository.

## Tests

- Flutter: `flutter analyze` and `flutter test`
- Worker: from `backend/`, `npm test`
- CI runs Flutter analysis, unit/widget tests, a web build, and Worker tests on
  pushes and pull requests to `main`.
- Live ESPN lineup probe: `dart run tool/verify_live_lineup.dart ESPN_EVENT_ID`.
  This makes a real public ESPN request and checks both teams' XI counts,
  goalkeeper recognition, formation, and renderability. It is intentionally
  separate from CI because provider data and availability change over time.
