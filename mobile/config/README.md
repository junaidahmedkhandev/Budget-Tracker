# App configuration

Non-secret values per flavor, passed with `--dart-define-from-file=config/<flavor>.json`, together with
the matching `--flavor <flavor>`. The app checks at startup that the two agree.

| Key | Meaning |
|---|---|
| `FLAVOR` | `dev`, `staging` or `prod` |
| `API_BASE_URL` | The API. `dev` uses `http://10.0.2.2:8080`, the host machine as seen from the Android emulator (cleartext is allowed only to `10.0.2.2`, `localhost` and `127.0.0.1`, and only in `dev`). On a phone, run `adb reverse tcp:8080 tcp:8080` and pass `--dart-define=API_BASE_URL=http://localhost:8080` after the file |

`staging` and `prod` stay empty until the domain is chosen (ADR-0016, before Phase 2); the app refuses
to start without an HTTPS URL. **Secrets never go here.** The Sentry DSN is passed separately with
`--dart-define=SENTRY_DSN=…` from a CI secret or a local shell; without it, crash reporting is off.
