# 0014. Dependency and native-library policy

Status: Accepted (owner, 2026-12-02) · Changes: SPEC §10 (dependencies), §11 (Android), §13 (uploads), §16 (CI), §18 D2

## Context
Several popular packages changed their licensing in 2025–2026. MediatR, AutoMapper, FluentAssertions 8
and MassTransit 9 went commercial, and Polly adopted an Open Source Maintenance Fee for direct
references to its next major version. QuestPDF and ImageSharp aren't permissively licensed. MinIO and
`phosphor_flutter` became unmaintained. Google Play requires 16 KB page support for apps targeting
Android 15 and later. The Dart code generators all pin the same `analyzer` package.

## Decision
- **Not allowed** without a new ADR:
  - QuestPDF and ImageSharp (any server-side PDF or image library needs owner approval first)
  - MediatR, AutoMapper, FluentAssertions 8+, MassTransit 9+
  - a direct `Polly` package reference
- **Polly** is used only indirectly, through `Microsoft.Extensions.Http.Resilience` (currently Polly 8.x).
- **Images.**
  - The device compresses images (longest side ≤ 2048 px) and re-encodes them without metadata.
  - The server validates magic bytes and size, and scans JPEG APP1 "Exif" segments and WebP "EXIF"
    chunks with our own small parser. It rejects files that carry metadata. No image library is used.
- **Code generation.**
  - The Dart generators are pinned as one compatible set: today `analyzer 14.x`, `build 5.0.x`,
    `source_gen 4.x`, `dart_style 3.x`.
  - The set is upgraded only as a whole, in its own commit, and must pass the D17 regeneration check.
- **16 KB pages.** CI checks every 64-bit `.so` (arm64-v8a, x86_64) in every APK and AAB for 16 KB ELF
  segment alignment, and fails otherwise. 32-bit libraries are exempt, because devices with 16 KB pages
  are 64-bit only (amended by ADR-0026, which adds armeabi-v7a).
- **ABIs** (ADR-0026). A dependency with native code must ship armeabi-v7a, arm64-v8a and x86_64.
- **License gates** in CI enforce the allowlist in PLAN §4.1.
- **Icons:** Lucide (`flutter_lucide`, MIT; icons ISC) replaces Phosphor.

## Consequences
- D2's server-side PDF fallback would need a separately approved, permissively licensed library.
- A dependency outside the allowlist fails CI until the owner approves it and it's added to the
  exception list with an ADR.
