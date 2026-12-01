# 0001. v1 ships on Android only

Status: Accepted (owner, 2026-12-02) · Supersedes: SPEC wording that v1 ships to both stores

## Context
The owner is a solo developer with no Mac and no iPhone. Building for iOS needs macOS (local or
cloud), an Apple Developer Program account, device testing, Sign in with Apple (App Store guideline
4.8 requires it once Google sign-in is offered), Apple's private email relay, and TestFlight review.
Doing all of that in v1 would add cost and work to the riskiest part of the project, without real
devices to verify it on. The target users are mostly on low- and mid-range Android phones (SPEC §2.2).

## Decision
- v1 ships to Google Play only.
- iOS moves to v1.1, proposed as the first sub-phase **v1.1.0**, together with:
  - Sign in with Apple, and Apple token revocation on account deletion
  - the Apple Developer Program account
  - registration with Apple's private email relay
  - iOS build tooling (Codemagic)
  - the App Store listing and TestFlight
  - the privacy manifest
  - handling iOS's limit of 64 pending local notifications
- All code stays cross-platform so iOS needs no rework:
  - every plugin we adopt must support iOS
  - platform-specific code lives only in `mobile/lib/core/platform/`
  - no `Platform` checks elsewhere
  - the `ios/` project stays in the repository

## Consequences
- SPEC updated: §2.2, §3, F2, F32, F37, §11 (iOS), §16 (CI/CD), §17 (App Store), §18, §19.
- CLAUDE.md still says the app ships to both stores, and still lists Apple sign-in in Phase 2. The owner
  needs to approve that edit (PLAN §21.1).
- iOS compilation can't be checked in v1 CI (no macOS runners), so iOS-specific surprises may appear in
  v1.1.0. Plugin choices and the isolation rule above keep that risk small.
- Play's closed-testing requirement for individual accounts (12 testers × 14 days) is the only store
  gate for v1.
