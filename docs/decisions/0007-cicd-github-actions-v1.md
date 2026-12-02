# 0007. Build and release: GitHub Actions only in v1

Status: Accepted (owner, 2026-12-02) · Changes: SPEC §18 D16, §16

## Context
SPEC D16 offered GitHub Actions with Fastlane, or Codemagic for iOS builds without a Mac. v1 is
Android-only (ADR-0001), so v1 needs no macOS builds.

## Decision
- **v1: GitHub Actions only.**

  | Workflow | Does |
  |---|---|
  | backend | build, format, tests including Testcontainers, coverage, license and vulnerability gates, OpenAPI export and breaking-change check, image build, Trivy, deploy |
  | mobile | code-generation diff, format, analyze, tests and goldens, APK build, 16 KB alignment check, OSV-Scanner, license gate |
  | website | static site deploy |
  | security | gitleaks, Dependabot configuration |
  | release-android | runs on `v*` tags: signed AAB, then **Gradle Play Publisher** uploads it to the internal track |

- **No Fastlane or Ruby in v1.**
- **Production backend deploys** run only through a manual `workflow_dispatch` that the owner starts.
  Required-reviewer protection isn't available for private repositories on the GitHub Free plan.
- **Saving minutes:** path filters, dependency caches, and Android emulator integration tests only on
  tags and weekly.
- **Codemagic** (or another macOS service) arrives with the v1.1 iOS sub-phase (ADR-0001).

## Consequences
- The Free plan's Actions allowance for private repositories must be checked in Phase 1 (sources
  disagreed in December 2026) and watched afterwards.
- Actions are pinned by commit SHA. Dependabot updates them.
