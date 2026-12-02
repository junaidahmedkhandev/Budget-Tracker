# 0019. "Kitaab" is the permanent internal name

Status: Accepted (owner, 2026-12-02, Phase 0 review) · Changes: PLAN header, §2, §5; ADR-0016

## Context
The product name isn't decided (ADR-0016). Code needs a name from the first commit of Phase 1: the .NET
solution and namespaces, the Dart package, database and container names, CI job names. If those used a
temporary name, choosing the product name later would mean renaming the code. That's a large diff in
Dart, because every `package:` import includes the package name.

## Decision
- **Kitaab** is the permanent internal name. It stays the same whatever the product is called.
  - .NET: `Kitaab.Domain`, `Kitaab.Application`, `Kitaab.Infrastructure`, `Kitaab.Api`, plus the test
    projects.
  - Dart: package `kitaab`.
  - Android: the Gradle `namespace` and Kotlin package **`kitaab.app`** (chosen in Phase 1, independent
    of the application ID; the placeholder application ID is `com.example.kitaab`).
  - Local infrastructure: the docker compose project and the local database name.
- **The product name** appears only in:
  - display strings (the `appName` key in the ARB files, email templates, the website)
  - the store listing
  - the application ID, which is chosen with the domain (ADR-0016)
- Users never see "Kitaab", unless it later becomes the product name too.

## Consequences
- Choosing the product name changes strings, the store listing and the application ID. It changes no
  code identifiers.
- Phase 1 uses a placeholder application ID (`applicationId` only). The real ID is set before Phase 2.
