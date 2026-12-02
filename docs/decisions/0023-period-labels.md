# 0023. Naming budget and report periods

Status: Accepted (owner, 2026-12-02, Phase 0 review) · Changes: PLAN §2.4, §6.3, §11.2 (budget wireframe), §17.2 (`time/periods`)

## Context
A book's month can start on any day from 1 to 31 (SPEC F5, §8.2). Many people in Pakistan start their
month on payday, often near the end of the month, so a "month" usually spans two calendar months.

The first draft of PLAN §2.4 and §6.3 named a period after the month in which it starts. Its own
example, "December: 25 Nov – 24 Dec", used the month in which it ends. A period that starts on 25 Nov is
mostly December and pays for December, so people call it December. A period that starts on 5 Nov is
mostly November.

## Decision
- **Month periods.** The name depends on the day of the month on which the period starts:
  - **day 1–15**: the month in which the period starts
  - **day 16–31**: the month after the one in which it starts. A December start rolls over into
    January of the next year.

  Start days 29–31 clamp to the month's last day (28–31), so they stay in the 16–31 group. In every
  month, each label is used exactly once, with no gaps.
- **Year periods.** A year is the 12 month periods labelled January to December. It's named after the
  year of those labels. With a start day of 16–31, the year therefore begins in December of the
  previous calendar year.
- **Week periods** have no name. They show only their date range.
- **The date range is always shown** next to the name. It includes the year when it crosses a year
  boundary. Examples:
  - start day 25: "December 2026 · 25 Nov – 24 Dec"
  - start day 25: "January 2027 · 25 Dec 2026 – 24 Jan 2027"
- Only display names change. Budget amounts, alert-log keys and rollover use the period's start date,
  never the name.

| Start day | Date | Period | Name |
|---|---|---|---|
| 1 | 2026-12-15 | 1 Dec – 31 Dec 2026 | December 2026 |
| 15 | 2026-12-02 | 15 Nov – 14 Dec 2026 | November 2026 |
| 16 | 2026-12-02 | 16 Nov – 15 Dec 2026 | December 2026 |
| 25 | 2026-12-02 | 25 Nov – 24 Dec 2026 | December 2026 |
| 25 | 2026-12-28 | 25 Dec 2026 – 24 Jan 2027 | January 2027 |
| 30 | 2026-02-27 | 30 Jan – 27 Feb 2026 | February 2026 |
| 31 | 2026-03-10 | 28 Feb – 30 Mar 2026 | March 2026 |
| 31 | 2028-02-29 | 29 Feb – 30 Mar 2028 | March 2028 |
| 1 (year) | 2026-06-01 | 1 Jan – 31 Dec 2026 | 2026 |
| 10 (year) | 2026-06-01 | 10 Jan 2026 – 9 Jan 2027 | 2026 |
| 25 (year) | 2026-06-01 | 25 Dec 2025 – 24 Dec 2026 | 2026 |

These cases are the seed of the `time/periods` naming vectors (PLAN §17.2).

## Consequences
- Period names are produced by one function in each stack and covered by the shared vectors. The C#
  runner exists from Phase 1, because the server uses periods in v1.1 and the time suite is shared.
- Urdu uses the Urdu month names with the same rule.
