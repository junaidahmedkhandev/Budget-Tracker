# mobile

The Flutter app (internal name Kitaab, ADR-0019). Android only in v1 (ADR-0001). Read
`docs/PLAN.md` §3.4 and §4.3 first; the commands are in the root `CLAUDE.md`.

- Flavors: `dev` (default), `staging`, `prod`. The application ID and display name are placeholders
  until the domain and product name are chosen (ADR-0016).
- Device reach (ADR-0026): minSdk 24; native code for armeabi-v7a, arm64-v8a and x86_64; no required
  hardware. `tool/check_apk_abis.sh` and `tool/check_manifest_reach.sh` check a built APK or AAB, and
  `tool/test/check_scripts_test.sh` tests them.
