# FinBud Release Checklist (Uptodown / Samsung Galaxy Store)

## 1) Final app identity (before first upload)
- [ ] Application ID is final: `com.finbud.myapp` (`android/app/build.gradle.kts`).
- [ ] App name/version are correct (`pubspec.yaml`, `android/app/src/main/AndroidManifest.xml` label).
- [ ] Update `version:` in `pubspec.yaml` for each release (e.g. `1.0.0+2`).

## 2) Supabase (no secrets in source/git)
- [ ] Use only the Supabase **anon/publishable** key in the app. Never use `service_role`/secret key.
- [ ] Create local `env.json` from `env.json.example` (do not commit `env.json`).
- [ ] Build with injected config (no hardcoded secrets):
  ```powershell
  flutter build apk --release --dart-define-from-file=env.json
  ```
  Or:
  ```powershell
  flutter build apk --release `
    --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co `
    --dart-define=SUPABASE_ANON_KEY=YOUR_PUBLISHABLE_KEY
  ```
- [ ] Confirm `main.dart` stores env config when both values are present (auto-connect after install).
- [ ] Supabase Authentication → Settings: public signup enabled (for reviewers/new users).
- [ ] Run SQL migrations in Supabase SQL Editor (idempotent where written):
  - `supabase/household_budgets.sql`
  - `supabase/household_recurring_rules.sql`
  - `supabase/entries_receipt_storage.sql`
  - `supabase/household_currency.sql`
  - `supabase/household_member_profiles.sql`
  - `supabase/profiles_storage.sql`
- [ ] Create private Storage buckets: `receipts`, `profiles`.
- [ ] Confirm RLS is enabled on all household tables and storage objects/policies are in place.
- [ ] Verify data isolation with two accounts/households (no cross-household reads/writes).

## 3) Release signing (required for real store release)
- [ ] Create release keystore (`.jks`) in `android/` (do not commit).
- [ ] Copy `android/key.properties.example` to `android/key.properties` and fill values (do not commit).
- [ ] Confirm release build uses release signing (not debug fallback).
- [ ] Build signed artifact:
  ```powershell
  flutter build apk --release --dart-define-from-file=env.json
  # or AAB if needed:
  flutter build appbundle --release --dart-define-from-file=env.json
  ```

## 4) Privacy / compliance
- [ ] Publish `PRIVACY_POLICY.md` content at a public HTTPS URL.
- [ ] Pass privacy URL at build time if desired:
  ```powershell
  flutter build apk --release --dart-define-from-file=env.json --dart-define=PRIVACY_POLICY_URL=https://your-domain/privacy
  ```
- [ ] Confirm in-app Settings > About > Privacy Policy opens and shows policy/link.
- [ ] Complete store Data Safety / privacy forms (account data, user content, photos if used, app activity/diagnostics as applicable).

## 5) Store assets / listing
- [ ] 512x512 PNG app icon (store listing).
- [ ] 4-8 clean screenshots with dummy data (no personal/financial real data).
- [ ] Public-facing store copy (couples/families/roommates; not "private app for two earners").
- [ ] Short description / full description / category / contact email.
- [ ] Feature graphic if store requires it.

## 6) QA smoke test (real device)
- [ ] Fresh install opens to Login/Sign up when Supabase env is configured.
- [ ] Sign up, sign in, forgot-password deep link (`finbud://reset-password`).
- [ ] Add/edit/delete entry, member, budget, recurring rule, savings goal.
- [ ] Offline add/delete then online sync.
- [ ] Receipt attach + cross-device sync (if using cloud).
- [ ] Profile photo/name/phone save + sync (check errors shown on failure).
- [ ] App lock enable/unlock/resume (biometric/device credential).
- [ ] Notification permission, reminder deep-link, budget alert, weekly digest.
- [ ] Android home widget shows balance and Quick Add opens app.
- [ ] Export/import CSV and JSON backup/restore.
- [ ] Account switch does not leak previous local household data.

## 7) Samsung / Uptodown submission
- [ ] Samsung Seller Portal account/compliance/export declarations completed.
- [ ] Pricing/distribution countries set.
- [ ] Upload signed APK/AAB, screenshots, icon, privacy policy URL.
- [ ] Test the downloaded store build on a clean device.
