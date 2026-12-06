# Shared test vectors

Rules that must behave identically on the server (C#) and in the app (Dart) are pinned by these
files. Both stacks read them from this folder at test time. The full catalog with planned suites is
PLAN §17.2. The decision on which stack runs which suite is ADR-0022.

## Format

One JSON file per suite: `<area>/<name>.json`, suite name `<area>.<name>`, validated by
[`schema.json`](schema.json).

```json
{ "suite": "money.rounding", "version": 1, "description": "The rule, in one paragraph.",
  "cases": [ { "name": "0.5 rounds away from zero", "input": { "value": "0.5" }, "expected": { "value": 1 } } ] }
```

- **`description`** states the rule precisely enough to implement it.
- **`expected`** is either the result fields, or `{ "error": "<code>" }`.
- **Case names** are unique within a suite.
- **Invisible characters** are written as `\uXXXX` escapes, for example no-break spaces, joiners and
  combining marks.
- **Every suite** is listed in [`catalog.json`](catalog.json) with the stacks that must run it.

## Changing a suite

1. Change the rule in PLAN or an ADR first, with the owner's approval if it's a domain rule.
2. Edit the cases.
3. Bump `version` when existing expectations change.
4. Run both stacks' tests.

`norm-v1` (`text.normalize`) and the deterministic IDs (`ids.*`) are frozen. Their expectations never
change. A new behavior needs a new suite, a new version name and an ADR.

## Error codes

| Code | Meaning |
|---|---|
| `money_out_of_range` | An amount or result outside ±(2^53 − 1) minor units |
| `unknown_currency` | Not an uppercase code in `contracts/reference/currencies.json` |
| `currency_mismatch` | Adding or subtracting different currencies |
| `invalid_rate` | Not a positive decimal string with at most 10 decimal places |
| `invalid_weights` | Allocation weights empty, negative, above 32 bits, or summing to 0 |
| `invalid_date` | Not a real `YYYY-MM-DD` date with year ≥ 1 |
| `invalid_offset` | A UTC offset outside −720 to +840 minutes |
| `invalid_start_day` | A month start day outside 1–31, or a week start day outside 1–7 |
| `empty_name` | A tag or keyword that normalizes to an empty string |
| `password_too_short` | Fewer than 10 code points after NFKC (`auth.password_policy`) |
| `password_too_long` | More than 128 code points after NFKC, or more than 512 UTF-16 units before it |
| `password_common` | On the bundled common-password list, compared after NFKC and lower-casing |
| `password_invalid` | Not valid Unicode (a lone surrogate); C# unit test only, since JSON can't carry it |
