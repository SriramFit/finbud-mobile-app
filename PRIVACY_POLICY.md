# FinBud Privacy Policy

**Last updated:** 2026-05-13

FinBud ("the app") is a household finance tracker for managing shared income, expenses, bills, budgets, and savings goals.

This policy explains what data FinBud handles, where it is stored, and your choices. Replace bracketed fields before publishing.

## Who operates FinBud

- **App name:** FinBud
- **Developer/Publisher:** [Your legal name or company]
- **Contact email:** [support@example.com]
- **Website/Privacy URL:** [https://example.com/privacy]

## Data you provide

Depending on how you use the app, FinBud may handle:

- **Account data (optional):** email address and password when you create a Supabase-backed account.
- **Household finance data:** ledger entries, categories, members, bills/reminders, budgets, recurring rules, savings goals, and notes you enter.
- **Profile data (optional):** display name, phone number, and profile photo.
- **Attachments (optional):** receipt photos you attach to entries.
- **App preferences:** currency, theme, notification, and app-lock preferences.

## How data is stored

### Local on your device

By default, finance data is stored locally on your device using on-device app storage/database.

### Optional cloud sync (Supabase)

If you sign in and connect a shared household, selected data is synced to your configured Supabase project to enable shared-household features. This may include:

- Account/auth data managed by Supabase Auth.
- Household data (members, entries, categories, budgets, recurring rules, reminders metadata, household currency).
- Profile data (name/phone/photo metadata) and uploaded profile/receipt images in Supabase Storage buckets you configure.

Cloud sync is optional. If you do not sign in, data remains on-device.

## Permissions and device features

FinBud may request:

- **Notifications:** to remind you about bills, budgets, or weekly summaries you enable.
- **Biometric/device credential (App Lock):** to unlock the app on your device. Biometric verification is handled by the operating system; FinBud does not receive your fingerprint/face data.
- **Photos/media/camera/file access (when used):** to attach receipt/profile images or import/export files you choose.
- **Internet:** for sign-in, sync, password reset links, and optional update checks.

## How data is used

Data is used to:

- Provide core ledger, budgeting, reminders, and reporting features.
- Sync shared household data when you choose to sign in.
- Show local notifications you enable.
- Export/import backups or reports you request.

FinBud does **not** sell personal data.

## Data sharing

Data is shared only as needed to provide features you use:

- **Supabase** (if you enable cloud sync/sign-in): authentication, database, and storage processing for your configured project.
- **Operating system services:** notifications, biometric prompts, file pickers, and share sheets.

No advertising SDK is required for core functionality.

## Data retention and deletion

- **Local data:** remains on your device until you delete it in the app, clear app data, or uninstall the app.
- **Cloud data (if used):** remains in your Supabase project until you delete it or request deletion.
- **In-app controls:** Settings includes options to erase local data. Account/cloud deletion may require contacting the developer/admin of the configured Supabase project.

To request deletion support, contact: [support@example.com].

## Security

FinBud uses platform storage and Supabase security controls where applicable. If you enable cloud sync, protect your Supabase keys and configure Row Level Security (RLS) so each household/user can access only authorized data.

No method of storage or transmission is 100% secure.

## Children

FinBud is not directed to children under 13 (or the minimum age required in your region). Do not use the app to submit children's personal data without appropriate consent.

## Changes to this policy

This policy may be updated. The "Last updated" date will change when it does.

## Contact

For privacy questions or requests, contact:

[Your legal name or company]  
[support@example.com]
