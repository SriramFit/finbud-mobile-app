# FinBud

A private, on-device household ledger for two earners, rebuilt from the
family spreadsheet as a mobile app. It works fully offline; an optional shared household
syncs the ledger between two phones through a free Supabase project.

## What it does

- **Ledger** — dated entries per person with Date, Particulars, Expense or Income, and the
  account the money moved from (bank or credit card). Every expense needs a category, rows
  are grouped by day with a daily total, and swipe-left asks for confirmation before
  deleting (with undo after).
- **Add entry** — four clear kinds instead of a bank/card toggle: **Expense** and **Income**
  move money through the bank, **Card spend** puts a purchase on the credit card (with the
  full category list, so Groceries, Bills, Entertainment, Vacation, Gift, Fees and friends
  all show up), and **Card bill** pays the card from the bank. Picking **Other** requires a
  short note explaining it; every other category leaves the note optional.
- **Cards** — the "Need to Pay" figure, a panel per person showing card spends, payments made
  this month and the amount still due, plus the month's card activity. **Pay card from bank**
  opens a payment pre-filled with the full amount due, showing the bank balance it comes from;
  save once and both the bank balance and the card due adjust. Payments can be tagged with a
  payment category — Card payment, Interest, Fees or Other — which shows in the ledger and card
  activity without counting as spending.
- **Summary** — income, expenses and net; savings rate; spending by category; split by person;
  and a six-month income/expense trend. Tapping a bar jumps to that month.
- **Settings** — add or edit people, set opening bank and card balances, export a CSV of
  every entry, or erase everything.

People and months are the two axes: the pill selector narrows the app to one person (the
spreadsheet's separate Priya / Sri columns), and the month switcher moves between months.

## Balance model

Everything is derived; only entries and each person's opening balances are stored. Money is
kept as integer cents so there is no floating-point drift.

```
closing bank = opening bank + income − bank expenses − card payments
card due     = opening card + card expenses − card payments
actual       = closing bank − card due
```

A card payment is a **transfer**, not a second expense: it leaves the bank account and
reduces the card balance, so it never appears in the expense total. A card **spend** is a
normal expense that sits on the credit card instead — it raises the card due and counts
towards the month's spending.

Schema version 2 upgrades databases created by the first version: old "Card payment" rows
with no category that name a shop rather than a payment are converted back into card spends,
so their amounts move off the bank balance and onto the card due.

Closing balances carry forward into the next month automatically. If a person has no entries
before their opening month, earlier months show zero.

## Sample month

`lib/data/sample_data.dart` reproduces the November 2026 sheet: two people, opening balances
of $7,442.61 (Priya) and $734.38 (Sri), 16 expenses across bank and card, a $2,915.33 salary
and a $1,000.00 card payment. It reproduces the sheet's totals exactly — expenses
**$2,904.08**, actual balance **$8,188.24** — and `test/month_math_test.dart` asserts those
numbers. The sample is built from the currently selected month, so loading it while viewing
November 2026 matches the spreadsheet.

## Running

```bash
flutter pub get
flutter run -d windows    # or: flutter run  (Android/iOS device)
```

Desktop builds use `sqflite_common_ffi` (with `sqlite3_flutter_libs` for the bundled SQLite);
Android and iOS use the standard `sqflite` plugin. The database is created on first launch
at the platform's application support directory.

## App icon

`assets/icon/app_icon.png` is the source logo — a white ledger card with three coloured lines
and a gold coin on a teal gradient. `assets/icon/app_icon_foreground.png` is the transparent
version used inside Android's adaptive icon. After changing either file, regenerate every
platform icon with:

```bash
dart run flutter_launcher_icons
```

## Shared household (optional)

The ledger syncs automatically between shared devices over Supabase Realtime; there is no
manual "Sync now" step needed. A badge appears on the Settings tab when an invitation
is waiting.

1. Create a project at supabase.com (free tier is enough).
2. In the SQL Editor, run `supabase/schema.sql`.
   If the project was set up before realtime sync was added, run the updated
   `supabase/schema.sql` again to add `entries` and `members` to the realtime
   publication. The script is safe to rerun.
3. In Settings → API, copy the Project URL and the anon / publishable key.
4. In the app: Settings → Shared household → "Sign in" with the shared email and password.
   (In Supabase → Authentication → Providers → Email, disable "Confirm email".)
5. One phone creates the household (its ledger uploads automatically); the other phone
   signs in with the invited email and accepts the invitation that appears.

`supabase/schema.sql` creates the tables, row-level security, and the RPCs the app uses
(`create_household`, `create_invite`, `my_invites`, `accept_invite`, `replace_ledger`, …).

## Configuration (environments)

Cloud sync config is environment-injected (no hardcoded secrets in source):

```bash
flutter run --dart-define=SUPABASE_URL=https://<project>.supabase.co --dart-define=SUPABASE_ANON_KEY=<anon-or-publishable-key>
flutter build apk --release --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...
```

If config was already saved on a device, it is kept. Use separate Supabase projects/keys for dev, staging, and production.

## Quality gates

- CI: `.github/workflows/ci.yml` runs `flutter analyze` and `flutter test` on pushes/PRs.
- Runtime errors are captured by `lib/services/observability_service.dart` (hook point for Sentry/Crashlytics).

## Tests

```bash
flutter analyze
flutter test
```

- `test/money_test.dart` — amount parsing and CAD formatting.
- `test/month_math_test.dart` — spreadsheet totals, per-person balances, carry-forward,
  card-payment neutrality, opening-month behaviour, member filtering, ordering.
- `test/widget_test.dart` — eleven widget flows (ledger totals, all four tabs, adding an
  entry, category enforcement, the Other-needs-a-note rule, card spend with the full
  category list, one-tap card bill payment from the bank, swipe-delete confirmation,
  member filter, empty-month guidance, shared-household setup card) at a 390×844
  viewport.
- `test/migration_test.dart` — opens a version-1 database and checks the upgrade turns old
  uncategorised card purchases into card spends while leaving real payments alone.
- `test/cloud_config_test.dart` — config validation, store round-trip.
- `test/cloud_sync_test.dart` — sign-in, household creation, upload/download, offline
  replay, invites, restore, disconnect.
- `test/cloud_app_state_test.dart` — local writes reach the household and a pull replaces
  local data, deletion propagation, empty-household seeding.

Widget tests use `MemoryLedgerStore` because real SQLite I/O cannot complete inside Flutter's
fake-async test clock; the app itself uses `LedgerRepository` over SQLite.

## Layout

```
lib/
  domain/ledger_math.dart      balance engine and month view builder
  models/                      Member, LedgerEntry, MonthSummary/MonthView
  data/                        SQLite schema, repository, memory store, sample month
  state/                       AppState (CRUD, month/member selection, CSV) + LedgerScope
  screens/                     ledger, cards, summary, settings, editors, shell
  widgets/                     header, balance hero, month switcher, member filter, entry tile
  utils/                       money, dates, categories
```
