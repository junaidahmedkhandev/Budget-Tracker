# 0008. Generated code is committed and verified in CI

Status: Accepted (owner, 2026-12-02) · Changes: SPEC §18 D17

## Context
`build_runner` (Drift, Riverpod, freezed, json_serializable) and `swagger_parser` generate Dart code,
and the backend build generates `contracts/openapi.json`. SPEC D17 asked us to either commit the
outputs or regenerate them in CI. Fresh sessions resume from the repository alone (CLAUDE.md), and
reproducible builds matter.

## Decision
- **Commit every generated file:**
  - `*.g.dart`, `*.freezed.dart`, and Drift and Riverpod outputs
  - the `swagger_parser` output under `mobile/lib/core/api/generated/`
  - `contracts/openapi.json`
- `.gitattributes` marks them `linguist-generated=true`, so GitHub collapses them in diffs.
- **CI regenerates and checks:**
  - `dart run build_runner build --delete-conflicting-outputs`, the swagger_parser run, and the OpenAPI
    export
  - then `git diff --exit-code`, which fails if anything committed is stale

## Consequences
- A fresh clone analyzes and builds without running code generation first.
- Pull requests are larger, but the generated parts are collapsed.
- Contributors (and Claude sessions) must run code generation before committing. The CI check catches
  anyone who forgets.
