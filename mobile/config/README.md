# App configuration

Non-secret values per flavor, passed with `--dart-define-from-file=config/<flavor>.json`, together with
the matching `--flavor <flavor>`. The app checks at startup that the two agree.

| Key | Meaning |
|---|---|
| `FLAVOR` | `dev`, `staging` or `prod` |
| `API_BASE_URL` | The API. `dev` uses `http://localhost:8080`: the development phone reaches the PC's API over USB with `adb reverse` (run `powershell -NoProfile -ExecutionPolicy Bypass -File tool/dev_phone.ps1`, which also checks the API answers). Cleartext is allowed only to `localhost`, `127.0.0.1` and `10.0.2.2`, and only in `dev` |
| `GOOGLE_SERVER_CLIENT_ID` | Google's **web** client ID (`…apps.googleusercontent.com`), used by Google sign-in on Android. Not a secret: every sign-in request carries it. Empty turns Google sign-in off and hides its button. `dev` has the dev web client's ID (set at 2C stop B, 2026-12-14; its Android client is for `com.example.kitaab.dev` and the debug key's SHA-1 in `docs/PROGRESS.md`); `staging` and `prod` stay empty until Phase 4 |
| `POSTHOG_PROJECT_KEY` | PostHog's **project key** (`phc_…`), the Bearer token of the analytics client (ADR-0004's amendment). **Public**: it ships inside the app, and PostHog accepts it only on its public endpoints (sending events, evaluating flags), never on its private API. Empty turns analytics off (the consent is still recorded). `dev` has the "Kitaab dev" project's key (2D stop A, 2026-12-19); `staging` and `prod` stay empty until Phase 4. The app refuses anything that isn't `phc_…`: **a personal key (`phx_…`) or anything under "Project secret API keys" never goes here, or anywhere in the repo**. Tests and CI pass no key, so they never send an event |

`staging` and `prod` have no API URL until the domain is chosen (before Phase 3's first Play upload,
ADR-0016's amendment); the app refuses to start without an HTTPS URL. **Secrets never go here**: not the
Google client secret (the app doesn't use one), not a DSN. The Sentry DSN is passed separately with
`--dart-define=SENTRY_DSN=…` from a CI secret or a local shell; without it, crash reporting is off.

No emulator is used before release (ADR-0026's amendment); `10.0.2.2` stays allowed for one.
