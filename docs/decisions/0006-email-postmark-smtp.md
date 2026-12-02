# 0006. Transactional email: Postmark over SMTP

Status: Accepted (owner, 2026-12-02) · Changes: SPEC §18 D13, §19

## Context
SPEC D13 asked for a reputable transactional provider with good delivery to Gmail and Outlook in
Pakistan. The owner approved Postmark, with payment starting only when staging needs real email.
Postmark's free Developer plan allows 100 emails a month; Basic is $15/month for 10,000 (checked
2026-12-02).

## Decision
- The provider abstraction is implemented with **SMTP through MailKit** (MIT). Mailpit is used locally;
  Postmark's SMTP is used in staging and production with a transactional message stream. One adapter
  serves every environment.
- Templates exist in English and Urdu (RTL): verification, password reset, email-change notices, new
  sign-in alert, password changed, account deletion. They're sent through the outbox (PLAN §3.3).
- The domain gets SPF, DKIM and DMARC (in Phase 2, once the domain exists).
- The free plan is used until staging needs more. Upgrading to a paid plan needs the owner's approval.

## Consequences
- Postmark-specific features (bounce webhooks, templates hosted at Postmark) aren't used in v1. Bounce
  rates are watched in Postmark's dashboard.
- Registering with Apple's private email relay moves to the v1.1 iOS sub-phase (ADR-0001).
- To verify in Phase 2: the SMTP header that selects the message stream, and Postmark's retention of
  sent messages (for the privacy policy).
