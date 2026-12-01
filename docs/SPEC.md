# [App Name]: Product & Technical Spec

Status: draft for Phase 0 · Last updated: 2026-12-02 · Owner: [your name]

## 1. How to Use This Spec
- This file is the source of truth for what we build. The owner approves every
  change; deviations are recorded as ADRs in `docs/decisions/`.
- Every feature has an ID (F1, F2, …) and a release tag:
  - **[v1]**: first public release.
  - **[v1.1]**: first update after launch (team books, multi-currency, more
    export formats, automation, and AI).
  - **[later]**: backlog.
- The schema, sync protocol, and API must support [v1.1] and [later] features
  without breaking changes. Design for them up front; build them later.
- Open choices are collected in §18 with recommended defaults. Accounts the
  owner must create are listed in §19.
- `[Brackets]` are placeholders for the owner to fill in.

## 2. Product

### 2.1 Vision
The fastest and most private way for people in Pakistan to track their money,
alone, with family, or with flatmates. It works fully offline, never needs a
bank login, and keeps core features free.

### 2.2 Target Users
- **Individuals** (salaried or freelance) tracking daily cash, wallet, and card
  spending.
- **Households**: couples and families sharing one household book [v1.1].
- **Flatmates and friends** splitting shared costs [v1.1].
- **Side-business owners** keeping a separate business book.

Typical device: a low- or mid-range Android phone (2–4 GB RAM) on prepaid data
with patchy connectivity. iPhone is a smaller share but fully supported.

### 2.3 Principles
1. **Entry speed first**: adding a transaction takes ≤ 3 taps and ≤ 5 seconds.
2. **Offline-first**: every core feature works with no internet, including in
   guest mode.
3. **Private by default**: no bank logins, no ad tracking, on-device processing
   first, AI and analytics only with consent.
4. **Fair free tier**: core tracking is never paywalled.
5. **Local fit**: PKR, Urdu (RTL), Roman Urdu input, lakh/crore formatting,
   local wallets and utility bills.
6. **Trustworthy numbers**: exact integer money, deterministic rounding, and
   tools to reconcile balances.

### 2.4 Non-Goals
- No bank linking, open banking, or screen scraping. We never ask for bank
  credentials.
- We never move money: no payments, transfers, or stored value. The app only
  records.
- No financial, investment, tax, or credit advice; no loan offers.
- No social feed and no ads for financial products.
- No Facebook login.
- No desktop app. A web client is [later].

### 2.5 Competitor Reference
Main reference: **Money Tracker: Expense & Budget** by Horoscope365 (Google
Play `com.freeman.moneymanager`, iOS id6444122615; 5M+ downloads, ~4.8★).
Researched from its store listing, website (money.quhou123.com), four feature
guides, and privacy policy. It was not installed, so screen-level details are
unknown. Secondary reference for the calendar view and custom month start:
Realbyte's **Money Manager**.

**What it has** (all covered here): income/expense/transfer with double-entry
style accounts; budgets; recurring; reports; multi-currency; CSV/XLS/PDF
export; bills; debts; receipts; templates; tags; geo-tags; shopping lists; PIN
lock; calculator; books (personal, team, split/AA with settle-up, data
sharing); AI entry by voice, photo, and text; AI chat assistant; Android
notification auto-entry; statement import (CSV, XLSX, PDF, JSON, images);
guest mode.

**How we win:**
- **Fair free tier.** It charges for app lock, team books, sending share
  invites, notification import, statement import, and more than 3 recurring
  transactions, and users leave over it. Those are free here (AI beyond a quota
  may be premium).
- **Privacy.** Its policy lists AdMob, Facebook, Google Analytics for Firebase,
  and Adjust, shares personal info and device IDs, and sends voice, photo,
  notification, and import content to an AI provider. We use no ad SDKs, parse
  on-device first, and keep AI opt-in.
- **Real offline-first sync** across devices (and book members from v1.1).
  Its guest data lives on one phone only.
- **Local fit**: parsers for Pakistani banks and wallets, Roman Urdu quick
  entry, Urdu from v1, lakh/crore formatting, variable utility bills.

### 2.6 Success Metrics
Targets are set from real numbers after the closed test (§17) and reviewed
monthly after launch.
- **Activation**: share of new installs that save a first transaction within
  24 hours.
- **Retention**: share of new users who save a transaction in their second
  week (days 7–13) and their second month (days 30–59).
- **Habit**: median number of days with at least one entry per weekly active
  user.
- **Entry speed**: median time from tapping **+** to saving (goal ≤ 5 s,
  §2.3).
- **Quick-entry quality**: share of quick-text entries saved without edits.
- **Backup adoption**: share of guests who create an account or a local backup
  within 30 days.
- **Quality**: crash-free sessions (§15), store rating, sync conflicts per
  1,000 changes.

How it's measured:
- Privacy-friendly product analytics (§18 D8), asked during onboarding with a
  clear yes/no and changeable in Settings. The numbers cover consenting users
  only.
- Events carry a name and a few allowed properties (e.g. `entry_saved` with
  `method: quick_text`). They never contain amounts, notes, payees, custom
  names, or notification/SMS text.
- A random install ID, never linked to the account's email, reset when the
  user turns analytics off.
- Crash-free sessions and sync conflicts come from crash reporting and server
  metrics, not product analytics.
- Phase 0 defines the event list, the allowed properties, and how each metric
  is calculated.

### 2.7 Look & Feel
- **Owner inputs**: [app name, logo if any, preferred colors, 2–3 apps whose
  look you like]. Without them, Phase 0 proposes 2–3 visual directions to
  choose from.
- **Direction**: calm, clean, and trustworthy. Each screen has one clear job
  and no clutter (one review summary calls the competitor's interface dated
  and cluttered).
- **Numbers first**: amounts are the most prominent text on a screen and use
  tabular (fixed-width) figures so columns line up.
- **Never color alone**: income and expense use signs and icons as well as
  color, so they work for color-blind users, and colors meet contrast targets
  in light and dark (§15).
- **Bilingual type**: a Latin typeface and an Urdu typeface paired with
  matching sizes and line heights, tested with long Urdu category names.
- **One icon set** for categories and accounts, with consistent stroke and
  size.
- **Dark mode is designed**, not just inverted.
- **Subtle motion**: short transitions and a haptic tap on save; respects the
  system's reduce-motion setting.
- **Deliverables**: Phase 0 turns the chosen direction into design tokens
  (color, type scale, spacing, radius, elevation) and a component list (amount
  display, keypad, category grid, transaction row, budget bar, chart style).
  The app icon, store screenshots, and feature graphic follow the same
  direction.

## 3. Project Settings (owner fills in)
| Setting | Value |
|---|---|
| App name | [fill in] |
| Android applicationId / iOS bundle ID | [e.g. com.yourco.budget]. Can't change after the first store release |
| Domain | [e.g. yourapp.pk]. Needed for email, app links, privacy policy |
| Team | [solo developer]. Favor simple operations and managed services |
| Hosting | [see §18 D12] |
| Default currency | PKR |
| Languages | English and Urdu; more [later] |
| Exchange rates [v1.1] | Frankfurter v2 (§18 D3) |
| AI provider [v1.1] | [see §18 D10] |
| Monetization | [free / freemium]; ads [yes / no] (F36) |
| Brand inputs | [logo, colors, apps whose look you like]; see §2.7 |

## 4. Architecture Overview

### 4.1 Device vs Server Responsibilities
The phone's local database is the source of truth for everything the user
sees. The server holds the synced copy for backup, multiple devices, sharing,
and server-only features.

| Capability | Device | Server |
|---|---|---|
| Storage | Drift (SQLite); the UI reads only from here | PostgreSQL; authoritative for sync, sharing, backup |
| Writes | Saved locally first, queued for sync | Validates and applies sync pushes |
| Balances, reports, budget progress, calendar, insights, search | Computed locally (SQL aggregates, FTS5) | Only what AI assistant tools need [v1.1] |
| Recurring occurrences | Generated locally with deterministic IDs | Backstop generator [v1.1, for the AI assistant] |
| Reminders and budget alerts | Local notifications | None |
| Shared-book activity [v1.1] | Shown as push notifications | Sent via FCM from an outbox |
| Exchange rates [v1.1] | Last-known rates cached; manual override | Fetched daily; anonymous endpoint; rate history |
| Export: CSV [v1]; XLSX/PDF [v1.1] | Generated on device | Full account export (JSON) only |
| Receipts | Captured, compressed, queued | Private object storage; presigned URLs |
| Accounts, sessions, books, invites [v1.1], entitlements | None | Owned by the server |
| Notification/SMS parsing [v1.1] | On device | Serves parser definitions |
| AI [v1.1] | Consent, UI, on-device speech-to-text and OCR | AI gateway and quotas |

### 4.2 Components
Flutter app (Android, iOS) · ASP.NET Core API (modular monolith) with Hangfire
jobs · PostgreSQL · S3-compatible object storage · Firebase Cloud Messaging [v1.1] ·
transactional email provider · small static website (privacy policy, terms,
support, invite and email-link pages, app-link association files).

### 4.3 Repository Layout
```
backend/     .NET solution
mobile/      Flutter app
contracts/   openapi.json (generated), sync-protocol.md, test-vectors/
website/     static site
infra/       docker-compose and deployment config
docs/        SPEC.md, PLAN.md, PROGRESS.md, decisions/
```

## 5. Features

### 5.1 Onboarding & Identity
**F1. Onboarding [v1]**
Language (English / اردو) → default currency (PKR preselected) → number format
→ "Start without an account" or "Sign in / Sign up" → starting accounts from
presets (Cash, JazzCash, Easypaisa, bank, credit card) with opening balances →
optional monthly budget → "Help improve the app" (analytics yes/no, §2.6) →
home. Takes under 60 seconds; every step after currency can be skipped.
Permissions are requested in context, never at launch.

**F2. Authentication [v1]**
- Email and password on ASP.NET Core Identity. Minimum 10 characters, no
  composition rules, common and known-breached passwords blocked.
- Email verification, forgot/reset password, change password, and change email
  (the new address is verified).
- Google sign-in; Sign in with Apple on iOS (Android: §18 D18).
- Any account can add a password in Settings → Account, so someone who signed
  up with Apple on an iPhone can still sign in on Android.
- Emails to Apple "Hide My Email" addresses arrive only if our sending domain
  is registered with Apple's private email relay (§19).
- Accounts are linked only when both sides have a verified email.
- Tokens: JWT access token (~15 min) plus a rotating refresh token, stored
  hashed and bound to the device. Reusing an old refresh token revokes that
  whole session.
- Sessions screen lists devices with last activity; sign out one or all.
- Existing and unknown emails get the same responses (no account enumeration).
  Rate limits and progressive delays apply to failed logins.
- One signed-in account per device.
- Two-factor authentication (TOTP) [later].

**F3. Guest Mode [v1]**
- The full app works without an account. Data stays on the device, with a
  persistent "Not backed up" indicator and periodic reminders.
- Guests call only anonymous endpoints (app config; exchange rates and parser
  definitions from v1.1). No financial or personal data leaves the device;
  only opt-in analytics events, which never contain it (§2.6).
- An encrypted local backup file (F31) lets guests move phones.
- **Sign up as a new account**: local books upload through normal sync and
  keep their IDs.
- **Sign in to an existing account that has data**: the user chooses to merge
  guest data into the account (seeded categories matched by system key, custom
  ones by name), keep it as a separate book, or discard it.
- Guests can't join shared books or use AI.

**F4. App Lock [v1, free]**
PIN (4–6 digits, salted hash, attempt limits with backoff) and/or biometrics;
auto-lock timeout; content hidden in the app switcher; optional screenshot
blocking.

### 5.2 Books & Sharing
**F5. Books [v1]**
- All data belongs to a book. A personal book is created at onboarding; users
  can add more (e.g. "Business").
- Book settings shared by every member: currency, month start day, week start
  day.
- Book currency can be changed only until the first transaction exists.
  Re-converting history is [later].
- Book switcher in the header. A combined "All books" view is [later].
- Types: personal [v1]; team and split [v1.1]. The schema includes the book
  type, membership, and split tables from the start.
- The owner can archive or delete a book. Deletion has a 30-day grace period
  and members are notified.

**F6. Team Books [v1.1]**
v1 ships with personal books only, but the schema and sync engine support
members from day one.
- Invite by link or code (random, ≥ 10 characters, expires after 7 days,
  revocable, rate-limited) or by email. The owner approves join requests.
- Roles: owner (exactly one; can transfer ownership), editor, viewer. Member
  limit 10 (configurable).
- Every transaction shows who created it and who last edited it.
- Removing a member, or a member leaving, takes effect immediately. That
  member's devices delete the book's local data on their next sync.
- Push notifications for member activity, batched, configurable per type.

**F7. Split (AA) Books [v1.1]**
- Each expense records the total, who paid, and who takes part. Split equally,
  by exact amounts, by shares, or by percentage (must total 100%).
- Members record payments to each other. A balance summary shows who owes whom,
  and **settle-up** suggests the fewest transfers.
- Remainders are allocated deterministically (§8.1).
- Placeholder members who don't use the app [later].

**F8. Data Sharing [later]**
Show a partner's book read-only next to your own on the home screen. Either
side can stop sharing.

### 5.3 Money
**F9. Accounts [v1]**
- Types: cash, bank, debit card, credit card, e-wallet (presets: JazzCash,
  Easypaisa, SadaPay, NayaPay; USD wallets such as PayPal or Payoneer come with
  multi-currency [v1.1]), savings, investment, loan, and receivable/payable
  (used by debts, F17). Crypto [later].
- Fields: name, type, currency (in v1, always the book's currency; F14),
  opening balance and date, icon, color, group, include-in-totals flag,
  archived flag, sort order.
- Generic icons and names only. Bank and wallet logos aren't shipped without
  permission.
- Credit cards and loans are liabilities (negative balances). Paying a card is
  a transfer, not an expense.
- Credit cards also have a limit, statement day, and due day, which give the
  outstanding balance, available credit, and a due reminder.
- **Reconcile**: the user enters the real balance and the app records a
  balance adjustment for the difference (excluded from income and expense).
- Balance = opening balance + transactions. It is always derived and never
  stored as truth (§8.9).

**F10. Transactions [v1]**
- Kinds: expense, income, transfer, adjustment.
- **Refunds**: an income marked as a refund, with an expense category, offsets
  that category's spending.
- **Transfers**: from/to accounts in the same book, with an optional fee
  (reported as an expense in the system category "Fees & charges").
  Cross-currency transfers store both amounts [v1.1].
- Fields:
  - amount, account, category/subcategory
  - local date and optional time (§8.2)
  - note (≤ 500 characters), payee (autocomplete from history), tags (≤ 10)
  - attachments (≤ 5)
  - original amount and currency, for foreign spending [v1.1]
  - source (manual / template / recurring / notification / sms / import / ai),
    external reference, debt link
- Edit, duplicate, delete with undo. Bulk select to recategorize, tag, or
  delete.
- On-device full-text search (note, payee, tags, category) and filters (date,
  account, category, tag, payee, amount range, kind, source; member [v1.1]).
  Saved filters [later].
- Geo-tag and map view [later].

**F11. Fast Entry [v1]**
- The center **+** opens the entry screen: keypad with a calculator
  (+ − × ÷), category grid with recent categories first, last-used account
  preselected, today's date, and "Save & add another".
- **Quick text entry** (on-device, rule-based): `chai 80`, `petrol 3000
  jazzcash`, `salary 150k`, `rent 1.2 lakh`, `5 hazar groceries`.
  - Amount shorthand: k, hazar, lakh/lac, crore.
  - Category and account keywords in English, Roman Urdu, and Urdu script.
  - Relative dates such as "yesterday" or "kal". The parsed result is always
    shown for confirmation.
  - Learns from corrections: keyword → category rules, stored per book and
    synced.
- Templates for one-tap entries, plus "Repeat last".
- Category suggestions from history (matching payee or note).
- Home-screen quick-add widget [later].
- Targets: the entry screen opens in < 300 ms and saves in < 100 ms.

**F12. Categories [v1]**
- Separate expense and income sets, each with one level of subcategories.
  Icon and color; reorder, hide, archive.
- **Merge** reassigns every reference in one operation.
- Seeded defaults fit Pakistan. Each has a system key and localized names.
  - Expense examples: groceries (kiryana/sabzi), food & dining, fuel &
    transport, mobile load & internet, utilities (electricity, gas, water),
    rent, school fees & education, health & medicine, clothes & shopping,
    family, gifts & weddings, charity (sadqa/zakat), domestic help, committee
    payments, personal care, entertainment, travel.
  - Income examples: salary, business, freelance, gifts, profit/interest.
- System categories that can't be deleted: Fees & charges, Balance
  adjustment, Uncategorized.

**F13. Tags [v1]**
Per book. Type `#tag` in a note or pick from a list. Rename and merge; reports
by tag.

**F14. Multi-Currency [v1.1]**
- **In v1**, every account uses its book's currency. The rate fields below
  already exist in the schema and are always 1, so v1.1 needs no data
  migration.
- Each account has a currency. Each transaction stores its rate to the book's
  currency and the rate's date (§8.1).
- Rates come from the server daily (Frankfurter v2, with State Bank of Pakistan
  data for PKR) and are cached locally. Offline, the last known rate is used
  and its date is shown.
- Manual rate override per transaction. Backdated entries use historical rates
  (the server keeps a daily history).
- Foreign spending on a local card records the original amount and currency
  plus the amount actually charged.

**F15. Attachments [v1]**
- Receipt photos and PDFs on transactions, from the camera, the gallery, or
  "share to app".
- Compressed on the device (longest side ≤ 2048 px) with EXIF/GPS metadata
  removed.
- Saved locally first, then uploaded from a queue (optional "Wi-Fi only").
- Stored in private object storage behind short-lived presigned URLs. Other
  devices download on demand and cache.
- Limits: 5 per transaction, 10 MB each before compression.
- Warranty end dates with reminders [later].

### 5.4 Planning
**F16. Budgets [v1]**
- Weekly, monthly, or yearly periods, aligned to the book's week and month
  start days.
- Scope: overall, or a set of categories (a parent includes its
  subcategories). The amount is in the book's currency.
- Amount changes are effective-dated, so past periods keep their old amounts.
- Rollover: none, unspent only, or unspent and overspent.
- Progress bar, pace indicator, and "You can spend Rs X per day for the rest of
  this period".
- Alerts at 80% and 100% (configurable):
  - Evaluated on the device whenever transactions change locally or arrive by
    sync.
  - Each alert fires at most once per user for each budget, period, and
    threshold, using the synced alert log.
  - A rare duplicate across two devices is acceptable.
- Counting rules follow §8.4: refunds offset spending; transfers, adjustments,
  and debt movements are excluded.

**F17. Debts [v1]**
- Each debt is a receivable (money lent) or payable (money borrowed) account
  for one person.
- Lending is a transfer from a cash or bank account into the receivable;
  repayments are transfers back. Balances and net worth stay correct, and debts
  never count as income or expense.
- Due date, reminder, partial repayments, settled state. Interest [later].

**F18. Recurring Transactions & Bills [v1]**
- One model: a **recurring rule** holds a transaction template, a schedule, a
  posting mode (auto or confirm-first), a fixed or variable amount, a reminder
  offset, and an end (date, count, or never).
- Schedules:
  - Daily; weekly on chosen weekdays; yearly; every N days, weeks, or months.
  - Monthly on a given day (clamped to the month's last day) or on "last day".
  - Rules can be paused, and single occurrences skipped.
- **Occurrences** have deterministic IDs (§9), so any device or the server can
  generate them without duplicates.
  - A missed backlog is generated when the app opens (capped).
  - Editing one occurrence changes only that one. Editing the rule changes
    future occurrences only.
- **Bills** are rules in confirm-first mode, with:
  - an upcoming list, and due and overdue states
  - "Mark paid", which posts the transaction
  - variable-amount bills (K-Electric, SNGPL, PTCL) that ask for the actual
    amount
- No limit on the number of rules.
- Cash-flow forecast for the next 30/90 days [v1.1].

**F19. Goals & Local Extras [later]**
Savings goals (target, date, linked account); committee (ROSCA) tracker; zakat
calculator; shopping lists (per book, convert to transaction).

### 5.5 Insight
**F20. Home [v1]**
Total balance (net worth, with liabilities shown separately); income and
expense this period; budget progress; bills due in the next 7 days; recent
transactions; one insight card; quick add. Privacy mode hides amounts.

**F21. Calendar & Reviews [v1]**
Month calendar with daily income and expense totals; tap a day to see its
transactions. Daily, weekly, monthly, and yearly reviews. The calendar shows
calendar months; review and report "months" follow the book's month start day.

**F22. Reports [v1]**
- Category donut with top categories; income vs expense trend; monthly report
  (budget, expense, income, balance); net worth trend.
- Breakdowns by account, tag, payee, and member [v1.1]; comparison with the
  previous period; drill-down to transactions.
- Each chart has an accessible table view. Everything is computed on the
  device.

**F23. Insights [v1]**
Rule-based, on-device, dismissible cards: spending spikes vs the previous
period, budget pace, upcoming bills, unusually large transactions. Subscription
detection [later].

### 5.6 Automation & AI [v1.1]
**F24. Android Notification Auto-Entry [v1.1]**
- Uses `NotificationListenerService`, after a prominent disclosure screen and
  explicit consent.
- **What it reads**: notifications from bank and wallet apps only.
  - Messaging/SMS apps are always excluded, because Google Play forbids getting
    SMS data through other routes. SMS support is F25.
  - Android 15+ hides OTP notifications from apps like ours. We never need,
    read, or store OTPs.
- **Pending queue**: the native side keeps an encrypted queue and the app
  imports it when opened. Items expire after 72 hours.
- **Review**: confirm, edit, or ignore (with undo). Nothing is saved without
  confirmation unless the user turns on auto-save for a trusted parser.
- **Matching**:
  - Duplicate detection by amount, time window, reference, and last 4 card
    digits.
  - Account mapping rules (e.g. "card ending 1234 → HBL Visa").
  - Per-app allow/block list.
- **Parsers** are declarative data (regex plus field-mapping JSON), versioned,
  signed, and served by the server, so formats update without an app release.
  They contain no executable code.
- "Report unrecognized format" sends a sample that the user reviews and redacts
  first.
- An in-app guide covers OEM battery settings (Xiaomi, Oppo, Vivo, Infinix,
  Tecno) that can stop the listener.
- iOS has no equivalent. A Shortcuts automation that opens a pre-filled entry
  through a deep link is [later].

**F25. SMS Auto-Entry, Android [v1.1, needs Google Play approval]**
Most Pakistani bank alerts arrive by SMS. Google Play allows READ_SMS and
RECEIVE_SMS only for default SMS apps or approved exceptions, and the
exceptions include "SMS-based money management". Plan:
- Apply through the Play Console permissions declaration.
- Keep these permissions out of the manifest until approved, and ship SMS
  support as its own release.
- Process only messages from known bank and wallet sender IDs. Discard
  everything else without storing it.
- Use the same queue, parsers, dedupe, and consent as F24.

If Google doesn't approve it, F24 is the only automatic path.

**F26. AI Entry [v1.1]**
Requires an account and AI consent.
- **Voice**: on-device speech-to-text (English/Urdu), then AI parsing (e.g.
  `lunch 450, chai 80`).
- **Photo**: receipts and payment screenshots. On-device OCR runs first for
  total, date, and merchant; AI handles itemized or hard receipts (§18 D11).
- **Text**: lines the rule-based parser can't handle.
- Results always appear as editable cards; nothing is saved until the user
  confirms.

**F27. AI Assistant Chat [v1.1]**
- Answers questions about the user's own data (e.g. "How much did I spend on
  food in November?") and proposes transactions as cards to confirm.
- Syncs before answering, then uses read-only server-side tools scoped to the
  user's books.
- Never gives financial, investment, tax, or credit advice.
- Chat history is stored only on the device.

**F28. Statement Import [v1.1]**
- CSV/XLSX import with column mapping, saved as per-bank profiles (rule-based,
  free).
- PDF statements (including password-protected ones; the password is used once
  and never stored) and screenshots, via AI with opt-in.
- Runs as a background job with progress. The review list has a duplicates
  filter and reports any skipped rows.
- "Undo this import" removes the whole batch.
- Limits: 10 MB per file and a daily quota by plan. Files are deleted after
  processing.

### 5.7 Data Portability
**F29. Export [v1 CSV; v1.1 XLSX and PDF]**
- **CSV [v1]**: generated on the device for a chosen book, date range, and
  filters, and shared through the system share sheet.
  - UTF-8 with a byte-order mark, so Excel shows Urdu text correctly.
  - Text cells starting with `=`, `+`, `-`, or `@` are prefixed with an
    apostrophe to prevent spreadsheet formula injection.
- **XLSX and PDF [v1.1]**: same filters. PDFs must render Urdu correctly
  (§18 D2).

**F30. Full Data Export [v1]**
A server-side JSON export (zipped) of all account data, offered as a
time-limited download for privacy requests.

**F31. Local Backup & Restore [v1]**
A password-encrypted backup file of all local books that can be restored on
any device. Guests are reminded to back up regularly.

### 5.8 Notifications
**F32. Notifications [v1]**
- **Local** [v1]: bill, credit card, and debt reminders; budget alerts.
- **Email** [v1]: security alerts (new sign-in, password or email changed).
- **Push via FCM** [v1.1, with team books]: shared-book activity (batched),
  security alerts, and silent sync "tickles".
- Per-type preferences and quiet hours.
- The Android 13+ notification permission is requested in context. Scheduling
  is inexact; reminders don't need exact alarms.
- iOS caps pending local notifications at 64, so the app schedules only the
  next 30 days and reschedules when opened.

### 5.9 Settings, Language & Support
**F33. Settings [v1]**
- **User level**:
  - Theme (light/dark/system) and language (English/Urdu).
  - Number grouping: international (1,000,000) or South Asian (10,00,000).
  - Currency display (Rs / PKR / ₨) and decimals on or off per currency (off
    for PKR by default); date format; default account.
  - App lock, privacy mode, notification preferences, analytics on/off
    (§2.6), AI settings [v1.1].
  - Sync: sync now, Wi-Fi-only attachments, and the sync issues inbox.
  - Legal and about.
- **Book level**: currency, month start day, week start day.

**F34. Urdu & RTL [v1]**
- Every string is localized (English and Urdu), and layouts are fully mirrored
  in RTL.
- Western digits by default in Urdu. A bundled Urdu font with tested line
  heights.
- A native speaker reviews Urdu translations before release.

**F35. Help & Feedback [v1]**
- Localized help/FAQ screens.
- "Send feedback" with optional diagnostics that the user can review first.
- A rate-app prompt after positive moments (rate-limited).
- A forced-update screen driven by remote config (§16).

### 5.10 Monetization, Account & Privacy
**F36. Monetization [v1 entitlements; v1.1 subscriptions]**
- Server-side **entitlements** (plan → feature flags and quotas) exist from
  the start [v1], and the client caches them.
- **Always free**: manual tracking; unlimited accounts, categories, budgets,
  and recurring rules; reports; bills; debts; team books [v1.1]; app lock; exports;
  local backup; CSV/XLSX import [v1.1]; on-device notification and SMS parsing
  [v1.1].
- **Premium candidates** [v1.1]: AI entry and chat beyond a free daily quota,
  AI statement import, smart settle-up, extra receipt storage, ad removal (if
  ads are used).
- **Subscriptions** [v1.1]: Google Play Billing and StoreKit, verified on the
  server (§18 D9). Includes restore purchases, grace periods, and webhooks that
  update entitlements.
- If ads are used: non-personalized only, never on entry, lock, or onboarding
  screens, and removed by Premium.

**F37. Account Management & Privacy [v1]**
- **Delete account** in the app:
  - The user re-authenticates and is offered a data export first.
  - Owned shared books (from v1.1) must be transferred to another member or
    deleted.
  - The account is deactivated immediately; server data and files are purged
    within 30 days.
  - Sign in with Apple tokens are revoked through Apple's REST API.
  - The user's other devices are signed out and remove the account's data the
    next time they reach the server.
- **Sign out** syncs first, then removes that account's data from the device,
  with a warning if unsynced changes remain.
- Privacy policy and terms are in the app and on the website.
- Consent records (feature, timestamp, policy version) for AI, notification and
  SMS access, and analytics. Every consent can be withdrawn.

## 6. App Structure
- Bottom navigation: **Home · Transactions** (list ⇄ calendar) **· + Add ·
  Reports · More**.
- More: Accounts, Budgets, Bills & recurring, Debts, Categories, Tags,
  Templates, Books & members, Import/Export/Backup, Settings, Help.
- Always available: book switcher (header), search, sync status, privacy-mode
  toggle.
- Key flows designed in Phase 0 (text wireframes are enough): onboarding;
  add/edit transaction; transfer; reconcile; create budget; mark a bill paid;
  invite and join a book [v1.1]; guest → account; resolve a sync conflict;
  delete account.

## 7. Domain Model Overview
Phase 0 turns this into the full schema.
- **Synced, book-scoped**: Book, BookMember, Account, Category, Tag,
  Transaction (with tags, attachment metadata, split shares [v1.1]),
  RecurringRule, Budget + BudgetAmount (effective-dated), Template,
  KeywordRule.
- **Synced, user-scoped**: UserSettings, NotificationPreferences,
  ConsentRecord, BudgetAlertLog.
- **Server-only**: User (Identity), Session/RefreshToken, Invite [v1.1],
  Entitlement/Subscription, FxRate history [v1.1], CurrencyMeta,
  ParserDefinition [v1.1], SyncState (per-book sequence), Outbox, AuditEvent,
  ImportBatch [v1.1], AiUsage [v1.1].
- **Device-only**: sync queue, sync issues inbox, pending auto-entries
  [v1.1], FTS index, cached rates, derived aggregates.

## 8. Domain Rules (apply everywhere)

### 8.1 Money
- **Representation**:
  - Amounts are int64 **minor units** plus an ISO 4217 code.
  - Each currency's exponent (PKR 2, JPY 0, KWD 3) comes from a currency table
    that is seeded on the server and bundled in the app. Changes to it are
    migrations.
  - No float or double anywhere money flows. C# uses `long`/`decimal`; Dart
    uses `int`, plus an exact decimal type for rates.
- **Limits and sign**: amounts are stored as positive values, and direction
  comes from the transaction kind. |amount| ≤ 2^53 − 1 minor units, so values
  stay safe in JSON and in a future Flutter web build.
- **Exchange rates** are decimal **strings** with up to 10 decimal places,
  never JSON numbers.
- **Conversion**: `minor_to = round(minor_from × rate × 10^(exp_to − exp_from))`.
  - Rounding is **half away from zero**, applied once, at the end.
  - C# must pass `MidpointRounding.AwayFromZero` explicitly, because its
    default is banker's rounding. Dart implements the same rule explicitly.
- **Allocation** (splits, rollover shares) uses the largest-remainder method
  with a deterministic tie-break (member order), so the parts always add up to
  the total.
- **Shared test vectors** in `contracts/test-vectors/` run in both the C# and
  Dart test suites.

### 8.2 Time
- System timestamps (createdAt, updatedAt, deletedAt, server events) are UTC
  instants.
- A transaction's date is stored as **local date + optional local time + the
  UTC offset at entry**. Reports group by local date, so a transaction never
  moves to another day when the user travels or changes time zone.
- Periods (weeks, months with custom start days, years) are calculated on
  local dates. "Today" comes from the device's time zone.
- Code never reads the clock directly. It uses an injected clock
  (`TimeProvider` in .NET, a clock abstraction in Dart).

### 8.3 Recurrence
- Month-day schedules clamp to the month's last day.
- Date arithmetic is on local dates, which keeps it DST-safe.
- Occurrence ID = UUIDv5(rule ID, occurrence date).
- Shared test vectors cover schedule expansion.

### 8.4 What Counts in Reports and Budgets
- Income and expense exclude transfers, adjustments, and debt movements.
  Transfer fees count as expenses; refunds offset their category.
- Foreign amounts are converted at the rate stored on each transaction.
- "Exclude from totals" removes an account from total balance and net worth
  only.
- Archived accounts and deleted categories still appear in history.
- Wherever the server needs aggregates (AI tools [v1.1]), it uses these same
  rules, checked against the same test vectors.

### 8.5 Data Isolation & Authorization
- Every read and write is scoped to books the user belongs to and limited by
  role (viewer = read-only).
- Enforced with EF Core global query filters and authorization policies.
  `IgnoreQueryFilters` is allowed only in the admin module, with a comment.
- Tests prove that, for every endpoint and every synced entity, non-members
  can't read or write and viewers can't write.

### 8.6 Deletes & Retention
- Soft delete with tombstones. Tombstones are kept ≥ 180 days; a device whose
  sync cursor is older must do a full resync (§9).
- References to soft-deleted rows stay valid, and the UI shows those rows as
  deleted or archived.
- Hard deletes happen only for account deletion, book purge, and retention
  jobs.
- Unique constraints ignore soft-deleted rows (partial indexes).

### 8.7 Provenance
Every synced row has createdBy, updatedBy, createdAt, updatedAt, source, and
deviceId.

### 8.8 Idempotency & Dedupe
- Automated sources (recurring, notification, SMS, import, AI) carry an
  external key that is unique per book, source, and key. The same event can
  never create two transactions.
- Sync pushes carry idempotency keys.

### 8.9 Derived Data Is Never Synced
Balances, report aggregates, budget progress, and search indexes are computed
by each side from synced facts.

### 8.10 One Set of Validation Rules
Domain validation runs on the device (for instant feedback) and on the server
(authoritative), built from the same written rules and test cases.

## 9. Sync Protocol Requirements
Phase 0 writes the full protocol in `contracts/sync-protocol.md`: message
formats, sequence diagrams, and test scenarios.

**Structure**
- **Scopes**: one change stream per book, plus one per user for user-scoped
  data.
- **Unit of sync**: an aggregate (e.g. a transaction with its tags, split
  shares, and attachment metadata) is versioned and synced as one unit.

**IDs**
- Client-generated UUIDv7.
- Deterministic UUIDv5 for recurring occurrences, seeded categories, tags and
  keyword rules (from their normalized text), and budget-alert log entries.
- Account and category names aren't unique-constrained. Duplicates created
  offline are allowed, and the user can merge them.

**Ordering**
- Every committed change, from any writer (sync push, server jobs, admin
  actions), gets a per-book `changeSeq`.
- The sequence is assigned under a per-book lock held until commit, so
  sequence order equals commit order.
- Timestamps are never used as cursors, because they can skip rows that commit
  late.

**Pull**
- `GET /v1/books/{bookId}/changes?after={seq}&limit={n}` returns upserts and
  tombstones, plus `nextSeq` and `hasMore`.
- The book list and the user's roles come from `GET /v1/books`.
- If the cursor is older than tombstone retention, the server returns
  `410 Gone`. The device then pushes any unsynced changes and does a full
  resync. Changes to rows that were purged go to the sync issues inbox.

**Push**
- A batch of ≤ 500 changes with an idempotency key. Each change has the entity,
  ID, `baseVersion`, and only the changed fields as `{field: {base, new}}` (or
  a create or delete).
- The server applies a batch in one database transaction, with dependency
  ordering, after the same validation and authorization as any command.
- Each change gets a result: applied, merged, conflict (with the server's
  values), or rejected (with an error code).

**Merge rules**
- Three-way, per field. If the server's current value equals the client's
  `base`, the change applies. Otherwise that field conflicts: the server value
  wins, and the device keeps its own value in a **Sync issues** inbox (keep
  mine / keep theirs).
- Delete vs edit: the delete wins, and the edit goes to the inbox with a
  "Restore" option.
- Generated rows (occurrences, seeded categories) are pushed with their
  generated values as `base`, so creating an ID that already exists merges
  field by field instead of failing.
- Only changed fields are pushed, so an older app version never erases fields
  it doesn't know about.

**Triggers and transfer**
- Devices pull on app open and foreground, after each push, and periodically
  on Android (WorkManager). From v1.1 (team books), they also pull when an FCM
  silent "tickle" arrives; tickles are coalesced to at most one per book per
  30 seconds. No websockets.
- Initial sync is paginated and gzip-compressed, with a progress UI.

**Access, guests, and attachments**
- **Access loss**: a `403` for a book makes the device delete that book's local
  data. Unsynced changes in that book are discarded.
- **Guest upgrade**: the first push uploads all local books (F3).
- **Attachments**: metadata syncs with the transaction. The file is uploaded
  separately through a presigned URL after the change is applied, and a job
  cleans up orphaned files.

**Versioning**
The protocol version travels in a header. The server supports the current and
previous versions, and the minimum app version comes from remote config (§16).

**Required scenario tests**
- Two devices editing offline: same field and different fields.
- Delete vs edit.
- Interrupted and repeated pushes.
- A member removed mid-sync.
- Guest upgrade, to a new account and to an existing account.
- Cursor expiry with unsynced local changes.
- Deterministic-ID collisions.
- Dependencies out of order within a batch.

## 10. Backend Requirements
**Architecture**
- .NET 10 (LTS) and ASP.NET Core, as a **modular monolith**. Modules:
  Identity, Books, Ledger, Sync, Attachments, Rates, Notifications,
  Entitlements, Admin; AI and Import [v1.1].
- Clean Architecture layers (Domain, Application, Infrastructure, Api).
  Architecture tests enforce the dependency rules.
- CQRS with plain handler classes; FluentValidation; manual mapping (or
  Mapster).
- No MediatR or AutoMapper: both moved to commercial licensing in 2025 (free
  tier for small companies), and we avoid them to keep licensing simple.

**Dependencies**
Permissive licenses only (MIT/BSD/Apache; LGPL is acceptable for Hangfire).
Check every package in Phase 0, because several popular .NET packages changed
licenses in 2025–2026.

**Data**
EF Core 10 + Npgsql. Migrations deploy as bundles. Optimistic concurrency via a
version column; partial unique indexes; indexes on `(book_id, change_seq)` and
`(book_id, local_date)`.

**API surface (kept small)**
- Endpoints:
  - auth and sessions
  - books and members
  - sync push/pull
  - attachment presigning
  - app config (anonymous: minimum app version, feature flags, parser
    versions, notices)
  - entitlements
  - data export
  - account deletion
  - admin
  - [v1.1] invites, exchange rates (anonymous), device push tokens, parser
    definitions (anonymous), AI gateway, imports, subscription webhooks
- **No per-entity CRUD endpoints for ledger data.** All ledger writes go
  through sync.
- URL versioning (`/v1`).
- OpenAPI via Microsoft.AspNetCore.OpenApi with Scalar (outside production
  only). `openapi.json` is exported to `contracts/` on build.
- Errors are ProblemDetails (RFC 9457) with a stable, machine-readable `code`
  that the app maps to localized messages.

**Background work**
- A transactional outbox handles side effects (push, email), dispatched by
  Hangfire.
- Hangfire jobs:
  - outbox dispatch
  - retention purges (tombstones, deleted accounts, deleted books)
  - orphaned-file cleanup
  - [v1.1] recurring backstop (for the AI assistant), daily exchange-rate
    fetch, invite expiry, imports, AI jobs

**Security and operations**
- Middleware: rate limiting (per user, IP, and endpoint class), CORS (website
  origin only), HSTS, security headers, request size limits.
- Observability: Serilog structured JSON without PII; OpenTelemetry traces,
  metrics, and logs; liveness and readiness checks; correlation IDs.
- Email through a provider abstraction (Mailpit locally) with English and Urdu
  templates. Push through FCM HTTP v1 [v1.1].
- Config: appsettings, environment variables, user secrets (dev), and a secret
  store (prod). Options are validated at startup.

**Tests**
xUnit with Shouldly or AwesomeAssertions; Testcontainers (PostgreSQL);
architecture tests; authorization-matrix tests; sync scenario tests; the shared
test vectors.

## 11. Flutter Requirements
**Stack**
Latest stable Flutter/Dart; Riverpod (latest stable) with riverpod_generator;
go_router; Dio; Drift (with FTS5); freezed + json_serializable;
flutter_secure_storage; local_auth; flutter_local_notifications;
firebase_messaging [v1.1]; fl_chart; table_calendar (or similar); gen-l10n (ARB).
Exact versions and licenses are pinned in Phase 0.

**Structure**
Feature-first folders (data / domain / presentation). A shared core holds
money, time, the sync engine, and the design system. No business logic in
widgets.

**Local database**
- Drift is the only data source for the UI (streams). Every write is one local
  transaction plus a sync-queue entry.
- Schema migrations are tested against snapshots.
- Encryption per §18 D1. A restored backup or reinstall must never leave an
  unreadable database: either exclude the database and key from Android Auto
  Backup, or recover by resyncing.

**Background work**
Drift access across isolates; periodic sync through WorkManager on Android; no
reliance on iOS background execution.

**Notification listener [v1.1]**
A Kotlin service plus a platform channel; a native encrypted queue that is
imported on resume.

**API client**
Per §18 D6.

**UI**
- Material 3 design tokens; light and dark themes; text scaling up to 200%;
  full RTL; 48 dp touch targets; screen-reader labels; table views behind
  charts.
- Skeleton loading, empty states with a clear action, error states with
  retry, offline and sync indicators, haptics.

**Performance**
Narrow provider rebuilds, paged and virtualized lists, deferred startup work.
Profile on a low-end Android phone.

**Flavors**
dev, staging, and prod, each with its own app ID, API URL, and (when Firebase
is used) Firebase project (`--dart-define-from-file`).

**Android**
- Target the API level Google Play currently requires; minSdk per §18 D15.
- Every native library must support 16 KB page sizes.
- Edge-to-edge and predictive back.
- R8 with obfuscation and split debug info; publish as an App Bundle.

**iOS**
Minimum version per §18 D15; a privacy manifest (including third-party SDK
manifests); Sign in with Apple; push entitlement. The app does no tracking, so
there's no App Tracking Transparency prompt.

**Crash reporting and analytics**
Per §18 D7–D8, with PII scrubbed. Never send amounts, notes, payees, or
notification/SMS text.

**Tests**
- Unit: domain logic, parsers, and the sync engine against a fake server.
- Widget, including golden tests across light/dark × LTR/RTL × text scale
  1.0/2.0.
- Integration: onboarding, offline add → sync, guest upgrade, conflict
  resolution.
- Drift migration tests.

## 12. AI Requirements [v1.1]
**Access and providers**
- All AI calls go through our backend AI gateway; there are no provider keys
  in the app.
- AI requires an account, for quotas and abuse control.
- A provider abstraction (interface plus adapter) selected in config. Only
  provider plans whose terms say inputs aren't used for training.
- A cheap, fast model for parsing and a stronger model for chat (§18 D10).
  Token and image-size caps on every request.

**Output and data handling**
- **Structured output** is validated against a JSON schema: amount in minor
  units, currency, date, category and account IDs from the user's own lists,
  payee. Invalid output becomes "Couldn't read this", never a guess.
- **Data minimization**: send only what the task needs (e.g. category names,
  not history). Assistant tools are read-only server queries scoped to the
  user's books and follow §8.4.

**Consent, limits, and safety**
- Consent is per feature and recorded (F37). AI is off until the user opts in.
- Quotas per entitlement; rate limits; cost and latency metrics with budget
  alarms. Prompts and responses aren't logged by default.
- **Prompt-injection safety**: receipt, notification, statement, and chat
  content is treated as data. Tools are read-only plus "propose transaction",
  and nothing is saved without user confirmation.
- No financial, investment, tax, or credit advice.

**Quality**
An evaluation set (receipts, notifications, Roman Urdu lines) with an agreed
accuracy target before launch. CI uses recorded responses.

## 13. Security Requirements
- **Baselines**: OWASP ASVS Level 2 for the API; OWASP MASVS (L1 profile, plus
  L2 storage and authentication controls) for the app. Both are reviewed
  during hardening.
- **Authentication**: per F2. JWTs are signed with asymmetric keys (ES256)
  carrying a key ID for rotation; the keys live in the secret store.
- **Authorization**: per §8.5, implemented in one place and tested for every
  endpoint and synced entity.
- **Transport**: TLS 1.2+; HSTS; cleartext traffic disabled (Android network
  security config). Certificate pinning per §18 D14.
- **Device**:
  - Tokens in Keychain/Keystore; app lock per F4; local database per §18 D1.
  - Rooted or jailbroken devices get a warning only.
- **Uploads**: file type checked by magic bytes; size limits; EXIF stripped;
  private bucket; short-lived presigned URLs; `Content-Disposition:
  attachment`.
- **Abuse limits** on auth, invites, exports, and AI. An audit log records
  security events (sign-ins, password and email changes, member changes,
  deletions).
- **Logging**: never log tokens, passwords, amounts, notes, payees,
  notification or SMS text, or receipt content.
- **Supply chain** (CI):
  - Dependabot or Renovate.
  - Vulnerability scans: `dotnet list package --vulnerable` and OSV-Scanner
    for Dart.
  - Secret scanning and container image scanning.
- **Operations**:
  - MFA on all cloud and store consoles; least-privilege access.
  - Access to production data is audited.
  - Admin endpoints require an admin role and network restriction.

## 14. Privacy & Compliance
**Principles**
- Data minimization, with a documented purpose for each data type.
- The privacy policy lists every processor: hosting, email, analytics, crash
  reporting, FCM [v1.1], AI provider [v1.1], subscription provider [v1.1].
- Prominent in-app disclosure and explicit consent before notification access,
  SMS access, AI, and analytics.
- The Google Play Data safety form and Apple privacy labels must match what
  the app and its SDKs actually do.

**User rights**
- GDPR-level rights for every user: access/export, correction, deletion,
  consent withdrawal.
- Not directed at children; the minimum age is stated in the terms.

**Retention**
- Tombstones: 180 days.
- Deleted accounts: purged within 30 days.
- Logs and backups: 30 days, so deleted data ages out.
- Import files: deleted after processing.
- AI inputs: not stored.
- Analytics events: kept 12 months at most.

**Legal review**
Claude drafts the privacy policy and terms. The owner gets a legal review
before launch, covering current Pakistani law.

## 15. Non-Functional Requirements
**Performance** (reference device: a low-end Android phone with about 3–4 GB of
RAM)
- Cold start to an interactive home screen: ≤ 2.5 s on mid-range, ≤ 4 s on
  low-end.
- Entry screen ≤ 300 ms; local save ≤ 100 ms.
- 60 fps scrolling through 10,000 transactions.
- Reports over 5 years of data in ≤ 500 ms.
- Server sync at p95: a push of 100 changes ≤ 1 s; a pull page ≤ 500 ms.

**Size and data**
- Android download ≤ 30 MB.
- Initial sync of a typical year (about 4,000 transactions) ≤ 2 MB compressed.
- Receipts upload over Wi-Fi only when the user chooses that.

**Reliability**
- Crash-free sessions ≥ 99.5%; no data loss if the app is killed mid-save.
- API availability ≥ 99.5% per month.
- Database point-in-time recovery: RPO ≤ 15 min, RTO ≤ 4 h.

**Scale**
100,000 users and 10 million transactions on one PostgreSQL instance; a
stateless API that scales horizontally.

**Accessibility**
WCAG 2.2 AA-equivalent contrast; 48 dp touch targets; screen readers; text
scale up to 200%.

**Battery**
No continuous background work; periodic sync at most once an hour.

## 16. Environments, DevOps & Operations
**Environments**
Local (docker-compose: API, PostgreSQL, MinIO, Mailpit), staging, and
production. Each has its own bucket, keys, subdomain, and (when Firebase is
used) Firebase project.

**CI/CD (GitHub Actions)**
- On every PR: format, lint, test, license check, vulnerability scan, and an
  OpenAPI breaking-change check.
- Backend images deploy to staging automatically and to production with manual
  approval.
- Signed mobile builds go to Play internal testing and TestFlight on tags
  (§18 D16). iOS builds need macOS runners.

**Migrations**
Expand/contract, compatible with the previous app and API version, run as a
separate step before rollout.

**Data safety**
Managed PostgreSQL with automated backups and point-in-time recovery; object
storage versioning; a tested restore drill before launch and every quarter.

**Monitoring**
- Dashboards: success metrics (§2.6), latency, errors, sync conflicts and
  rejections, job failures, AI cost.
- Alerts by email or phone, uptime checks, and budget alerts on cloud and AI
  spend.
- The Hangfire dashboard is secured.

**Remote config** (anonymous endpoint)
Minimum supported app version (drives the forced-update screen), feature flags
and kill switches, parser versions, maintenance notices.

**Admin & support**
A minimal admin API or CLI: find a user by email, resend verification, disable
an account, view sync state, trigger an export or deletion. Every action is
audited.

**Website**
Privacy policy, terms, support/contact, invite landing page, email
verification and password-reset pages, plus `assetlinks.json` and
`apple-app-site-association` for app links.

**Email deliverability**
SPF, DKIM, and DMARC on the domain; a transactional provider (§18 D13).

## 17. Store & Release Readiness
**Google Play**
- New personal developer accounts (created after 13 Nov 2023) must run a
  closed test with at least 12 testers opted in continuously for 14 days
  before they can apply for production. Recruit testers early.
- Closed testing needs a complete store listing (icon, screenshots), privacy
  policy, and App content declarations, so prepare them first.
- Target the API level Google currently requires.
- Support 16 KB page sizes (required for apps targeting Android 15+).
- Complete the Data safety form, every App content declaration, and any
  permission declarations (F25).
- Use staged rollouts and monitor Android vitals.

**Apple App Store**
- In-app account deletion (guideline 5.1.1(v)) with Sign in with Apple token
  revocation.
- Privacy labels, privacy manifest, and export-compliance answers.
- TestFlight, plus review notes with a demo account.

**Store listings**
English and Urdu: screenshots, descriptions, privacy policy URL, support email.

**Launch checklist**
Everything in §13–§16 verified, restore drill done, monitoring and alerts live,
support inbox ready.

## 18. Decisions for Phase 0
Phase 0 confirms or changes each decision, with reasons, and records the result
in `docs/PLAN.md`.

| # | Decision | Recommended default |
|---|---|---|
| D1 | Local DB encryption | SQLCipher via Drift if its native libraries are maintained, include FTS5, and support 16 KB pages; otherwise OS-level encryption plus app lock. Either way, handle key loss (§11). |
| D2 | PDF export [v1.1] | On the device (Dart `pdf` package) if Urdu text shapes correctly; otherwise server-side generation with a properly licensed library. Prototype Urdu before building it. |
| D3 | Exchange rates [v1.1] | Frankfurter v2: free, open source, self-hostable, with PKR from State Bank of Pakistan data. A second provider configurable as a fallback. |
| D4 | Shared-book realtime [v1.1] | FCM silent tickles plus pull; no websockets. |
| D5 | Recurrence format | A small custom rule model with shared test vectors (not full RRULE). |
| D6 | Dart API client | DTOs generated from OpenAPI; a hand-written sync client. |
| D7 | Crash reporting | Sentry or Crashlytics, with PII scrubbing. |
| D8 | Product analytics | Opt-in (§2.6), privacy-friendly analytics that can measure retention with a random install ID, e.g. PostHog (EU-hosted or self-hosted). Not Google Analytics for Firebase, and never ad SDKs. Confirm the Flutter SDK and data terms. |
| D9 | Subscriptions [v1.1] | RevenueCat, or direct Play Billing/StoreKit with our own validation. |
| D10 | AI provider [v1.1] | e.g. Claude API (a Haiku model for parsing, a Sonnet model for chat), or an equivalent with no-training terms. |
| D11 | Receipt OCR [v1.1] | On-device ML Kit text recognition first, AI as fallback. |
| D12 | Hosting | Managed containers plus managed PostgreSQL in a region near Pakistan (e.g. UAE or India). Confirm any data-residency needs. |
| D13 | Email provider | Any reputable transactional provider with good delivery to Gmail and Outlook in Pakistan. |
| D14 | Certificate pinning | Not in v1 (outage risk); revisit during hardening. |
| D15 | Minimum OS versions | The lowest that Flutter stable and every chosen plugin support. Check device share in Pakistan. |
| D16 | Build and release tooling | GitHub Actions + Fastlane, or Codemagic for iOS builds without a Mac. |
| D17 | Generated code | Commit build_runner outputs (reproducible builds) or regenerate in CI; pick one. |
| D18 | Apple sign-in on Android | Skip in v1 (iOS only). |
| D19 | Sharing granularity [v1.1] | Whole books, not individual accounts. |
| D20 | Owner decisions | App name, IDs, domain, brand inputs (§2.7), monetization, ads, and whether to pursue the SMS exception (F25). |

## 19. External Accounts & Setup Checklist (start early)
- Domain and DNS.
- A private GitHub repository with Actions enabled. Claude Code pushes phase
  branches there so CI runs.
- Google Play Console (one-time fee and identity verification; organization
  accounts need a D-U-N-S number).
- Apple Developer Program (annual fee; enrollment can take days to weeks).
- Firebase projects for dev, staging, and prod: in v1 only if Crashlytics is
  chosen; required for push (FCM, with an APNs key) in v1.1.
- Google OAuth clients (Android SHA fingerprints per flavor, iOS, web); a Sign
  in with Apple service ID and key.
- Apple's private email relay: register the sending email domain, so
  verification and reset emails reach "Hide My Email" users.
- Hosting, managed PostgreSQL, object storage.
- Email provider, with SPF, DKIM, and DMARC set up.
- [v1.1] AI provider key; RevenueCat (if chosen); the Play SMS permission
  declaration (if pursuing F25).
- A crash-reporting account (if Sentry) and an analytics account (if a hosted
  tool is chosen, §18 D8).
- Test devices: at least one low-end Android phone and one iPhone; a Mac or
  cloud macOS for iOS builds.
- People: 12+ Play closed-test testers, a native Urdu reviewer, and a lawyer
  for the privacy policy and terms.

## 20. Glossary
- **Book**: a ledger with its own accounts, categories, budgets, and members.
- **Account**: where money sits (cash, bank, card, wallet, loan,
  receivable/payable).
- **Transaction**: one money record (expense, income, transfer, or adjustment).
- **Recurring rule / occurrence**: a schedule, and one generated instance of it.
- **Minor units**: the smallest currency unit (paisa for PKR). All amounts are
  integers in minor units.
- **Change sequence**: the per-book counter that orders synced changes.
- **Tombstone**: a soft-deleted row kept so other devices learn about the
  delete.
- **Sync issues inbox**: where a device keeps local edits that lost a conflict.
- **Entitlement**: a feature or quota granted by the user's plan.
- **Guest mode**: using the app without an account; data stays on the device.
