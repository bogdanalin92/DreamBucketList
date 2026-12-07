# DreamBucket — Horizon UI Redesign Implementation Plan (Phase G)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace DreamBucket's Material/teal UI with the 10-screen Penpot **"Horizon"** design (`Screens` page) while preserving 100% of the Phase A–F hardening invariants (one-way per-item backup, offline-first local source of truth, privacy boundaries, UMP ad consent, in-app account deletion, and Play Store compliance).

**Architecture:** Presentation and navigation overhaul only. Keep the existing `Provider → ViewModel → SyncService → (LocalStorageService, FirebaseServiceImpl)` layering intact, extending `BucketListItem` and `firestore.rules` with two optional, backward-compatible fields (`completedAt` and `currency`).

**Execution order:** Ship the hardened Phase B–F release (`fix/shared-dreams-spinner` → `main`) **first**, then execute Phase G on its own branch (`feat/horizon-redesign`).

**Penpot source:** Connected Penpot file, page `Screens` (`01 Home` .. `10 Backup choice`).

**Specs & constraints:** `AGENTS.md`, `GLOSSARY.md`, `docs/superpowers/specs/2026-11-28-dreambucket-hardening-design.md`, and `docs/superpowers/plans/2026-11-28-dreambucket-hardening.md`.

---

## Owner Decisions (2026-12-06)

1. **Sequencing:** Ship the hardened Phase B–F build first; implement Phase G on a separate branch (`feat/horizon-redesign`) afterwards.
2. **Completion date (`completedAt`):** Add an optional `DateTime? completedAt` field to `BucketListItem`, `FirebaseServiceImpl`, and `firestore.rules` (`validItem`) so reached dreams display `"reached in May"` (or `"reached in May 2025"` for prior years; legacy completed items with `completedAt == null` display `"reached"`).
3. **Budget currency (`currency` + rollable picker):** Add an optional `String? currency` field to `BucketListItem`, `FirebaseServiceImpl`, and `firestore.rules`, plus a compact currency unit pill next to `"Budget (optional)"` that opens a rollable wheel picker (`ListWheelScrollView`) supporting common currency units (`EUR`, `USD`, `RON`, `GBP`, `CHF`, `CAD`, `AUD`, `PLN`, `JPY`, etc.). Remember the last-used unit in `SharedPreferences` (`default_currency`) as the default for new dreams.
4. **Ads below the fold:** Keep `MediumRectangleAdWidget` below the main action buttons on `04 Dream detail` and `05 Add dream`, and keep `NativeAdItemWidget` in `01/02 Home`, restyled to the Horizon ad card palette. Keep **zero ads** on `07 Friend’s dreams`.
5. **Direct sharing button on Home:** Keep a direct Share/Friends icon button in Home's top header beside Search and Avatar, in addition to `"My share code"` inside `08 Profile and backup`.
6. **Profile features:** Move `PhotoBackupTile` into `Privacy and data` (`PrivacySecurityScreen`). Keep tapping the avatar in Profile opening `AvatarCustomizationScreen`, isolated behind a small `ProfileAvatarButton` widget seam (avatar customization will be modified in the future).

---

## Global Constraints & Deployment Gate

- Follow `AGENTS.md` in full (Android-only shipping target, offline-first, no logging of tokens/full UIDs/private content/image paths, theme-aware light & dark support, `SafeArea`, accessible touch targets, and semantic labels).
- **No new network-dependent font packages:** Bundle **Bricolage Grotesque** (`Regular`, `Medium`, `SemiBold`, `Bold`, `ExtraBold` `.ttf` + `OFL.txt`) locally under `assets/fonts/` so typography works 100% offline.
- **Deployment Gate (Firestore Rules):** `firestore.rules` (`validItem`) currently allows only `['userId', 'item', 'price', 'details', 'complete', 'shareable', 'image', 'isDeleted', 'lastModified', 'timestamp', 'tags', 'removing']`. Deploy the updated `firestore.rules` (Task G1) allowing optional `completedAt` and `currency` **before or together with** the Phase G app release so live rules never reject Phase G writes. Existing Phase B–F clients do not write `completedAt` or `currency` and remain 100% compatible.
- Every task ends with: `dart format --output=none --set-exit-if-changed lib test` clean, `flutter analyze --no-fatal-infos` with zero errors/warnings, and `flutter test` green.

---

## Design Tokens (Penpot `Screens`)

| Token | Light (`01 Home`) | Dark (`02 Home, dark`) | Role |
| :--- | :--- | :--- | :--- |
| Canvas / Background | `#E9EEF6` (*Sky paper*) | `#151933` (*Night*) | Scaffold & page background |
| Elevated Card / Sheet | `#FFFFFF` | `#1E2345` | Backup summary card, input fill, QR card, bottom sheet |
| Ad Card Surface | `#DCE3EE` | `#1E2345` | Separated sponsored card |
| Primary Ink | `#1F2350` (*Ink indigo*) | `#E6EAF5` | Titles, body copy, active chip fill (light), primary outlines |
| Muted Ink | `#5A6085` | `#9AA3C4` | Subtitles, labels, `"On this device only"`, `"Ad"` pill |
| Primary Accent | `#2F7D86` (*Lake*) | `#6FC3CC` (text/icons) / `#2F7D86` (filled CTAs) | Primary CTAs, FAB, `"Shared"`, `"Backed up"`, links |
| Reached Accent | `#F2A65A` (*Dawn*) | `#F2A65A` (*Dawn*) | Reached dots above horizon, reached row circle, horizon sky glow |
| Border / Divider | `#B9C3D6` (*Mist*) | `#3A4170` / `#2A3060` | Dividers, input borders, pill outlines, hollow unreached rings |
| Destructive / Error | `#B4443A` | `#E07066` | `"Delete"`, `"Delete account"`, validation errors |

- **Font family:** `BricolageGrotesque` (`w400`–`w800`).
- **Radii:** Inputs & thumbnails `14`, primary/secondary buttons & sheets `16`, elevated cards & FAB `20`, detail content sheet & QR card `28`.

---

## Screen Mapping & Navigation Flow

| Penpot Screen | Current File(s) | Hardening Alignment | Key Changes |
| :--- | :--- | :--- | :--- |
| **01 Home** / **02 Home, dark** | `lib/mainScreen.dart`, `lib/widgets/local_only_badge.dart`, `lib/widgets/native_ad_item_widget.dart` | `Shared`, `Backed up`, `On this device only` indicators; separated `Ad` card | Drop `SalomonBottomBar`; add `DreamHorizon` header, expandable search, direct Share/Friends button, `ProfileAvatarButton`, FAB `+`, divider rows with `...` overflow menu |
| **03 Home, empty** | `lib/mainScreen.dart` | Empty state handling | Empty Horizon + `"Nothing on your horizon yet"` + `"Add your first dream"` CTA |
| **04 Dream detail** | `lib/viewItem.dart` | `Shared` / `Backed up` / `On this device only` badges & actions | Full-bleed top photo hero + translucent back button, rounded-28 sheet, `"Mark as reached"` CTA, `"Edit"` / `"Delete"` row, `MediumRectangleAdWidget` below |
| **05 Add dream** | `lib/addBucket.dart` | `"Keep on this device only"` + `"Share with friends"` switches, `InputLimits`, anonymous gate | Labeled inputs, `"Budget (optional)"` + rollable currency pill, tag pills, `"Add a photo"` card, `"Save dream"` CTA, `MediumRectangleAdWidget` below |
| **06 My share code** | `lib/screens/qr_code_screen.dart` | No raw UID shown; honest copy; `SignInToSharePrompt` for anonymous | White rounded-28 `Ink indigo` QR card, live shared count + title preview, `"Scan a friend’s code"` CTA |
| **07 Friend’s dreams** | `lib/screens/shared_bucket_list_screen.dart` | Read-only viewer, **no ads**, `SharedEmptyState`, error + Retry | Friend's Horizon header, `"Shared with you. You can look, not change."`, read-only rows |
| **08 Profile and backup** | `lib/screens/profile_screen.dart` | Backup counts, `"Restore from backup"`, `"Sign out"`, `DeleteAccountDialog` | Local `last_backup_at_<uid>`, backup summary card + `"Back up the other N"`, `"My share code"`, `"Privacy and data"`, `"Dark theme"` (system default), `ProfileAvatarButton` seam |
| **09 Sign in** | `lib/screens/login_screen.dart` | Anonymous flow preserved (`"Continue without an account"`) | Horizon header, `"Keep your dreams safe"`, clean inputs, primary `"Sign in"`, `"Create an account"`, `"Continue without an account"` |
| **10 Backup choice** | `lib/widgets/backup_notice_dialog.dart` | Verbatim Task 9 Step 5 copy & non-dismissible semantics | Non-dismissible modal bottom sheet (`isDismissible: false`, `enableDrag: false`, `PopScope(canPop: false)`) |

```mermaid
flowchart TD
    Home["01/02/03 Home (Single Root)\nHorizon + Filter Pills + Dream List + Ad Card"]
    Home -->|"FAB (+)"| Add["05 Add / Edit Dream"]
    Home -->|"Tap dream"| Detail["04 Dream Detail"]
    Detail -->|"Edit"| Add
    Home -->|"Top-right Share icon"| Share["06 My Share Code (QR)"]
    Home -->|"Top-right Avatar (DB)"| Profile["08 Profile & Backup"]
    Home -.->|"First sign-in w/ pre-migration items"| Notice["10 Backup Choice (Bottom Sheet)"]
    Profile -->|"Sign in (anonymous)"| SignIn["09 Sign In / Sign Up / Reset"]
    Profile -->|"My share code"| Share
    Profile -->|"Privacy and data"| Privacy["Privacy & Data (+ PhotoBackupTile)"]
    Share -->|"Scan a friend's code"| Scanner["QR Scanner (+ Gallery / Manual Entry)"]
    Scanner -->|"Valid share code"| Friend["07 Friend's Dreams (Read-only, No Ads)"]
```

---

## Tasks

### Task G1: Optional `completedAt` & `currency` fields, helpers, and Firestore rules

**Files:**
- Modify: `lib/models/bucket_list_item.dart`, `lib/services/firebase_service_impl.dart`, `firestore.rules`
- Create: `lib/constants/currencies.dart`
- Test: `test/models/bucket_list_item_test.dart`, `test/constants/currencies_test.dart`, `test/services/firebase_service_impl_test.dart`, `firebase-tests/rules.test.ts`

**Interfaces:**
- `BucketListItem`: add `final DateTime? completedAt` and `final String? currency`, plus `clearCompletedAt = false` and `clearCurrency = false` in `copyWith`. Both serialize in `toJson()` / `fromJson()` and default to `null` when missing.
- `lib/constants/currencies.dart`:
  - `class CurrencyOption { final String code; final String symbol; final String name; }`
  - `const List<CurrencyOption> supportedCurrencies` (e.g. `EUR`, `USD`, `RON`, `GBP`, `CHF`, `CAD`, `AUD`, `PLN`, `JPY`, `SEK`, `NOK`, `DKK`, `HUF`, `CZK`, `BGN`)
  - `String formatBudget(double price, String? currencyCode)`
  - `String formatReachedDate(DateTime? completedAt, {DateTime? now})` (returns `'reached in May'` in the current year, `'reached in May 2025'` in past years, or `'reached'` when `completedAt == null`).
- `firestore.rules` (`validItem`): add `'completedAt'` and `'currency'` to `hasOnly(...)`:
  - `(d.get('completedAt', null) == null || d.completedAt is timestamp)`
  - `(d.get('currency', null) == null || (d.currency is string && d.currency.size() >= 1 && d.currency.size() <= 10))`

- [ ] **Step 1: Write failing tests** for `BucketListItem` (`completedAt`/`currency` round-trip, `clearCompletedAt`/`clearCurrency`, missing keys default to `null`), `currencies.dart` (`formatBudget`, `formatReachedDate`), `FirebaseServiceImpl` (`upsertBucketListItem` & `_itemFromData` preserve `completedAt` and `currency`), and `firebase-tests/rules.test.ts` (accepts valid `completedAt` timestamp & `currency` string ≤ 10 chars; rejects non-timestamp `completedAt`, empty or >10-char `currency`, and still accepts legacy docs without either field).
- [ ] **Step 2:** Run `flutter test` and emulator rules tests → FAIL.
- [ ] **Step 3:** Implement `BucketListItem`, `lib/constants/currencies.dart`, `FirebaseServiceImpl`, and `firestore.rules`.
- [ ] **Step 4:** Re-run `flutter test` and `cd firebase-tests && npx firebase-tools emulators:exec --only firestore "npx vitest run"` → PASS.
- [ ] **Step 5:** Commit `feat(model): add optional completedAt and currency fields with rules support`.

---

### Task G2: Design tokens, offline `Bricolage Grotesque` font, and system-following `ThemeProvider`

**Files:**
- Create: `assets/fonts/BricolageGrotesque-Regular.ttf`, `Medium.ttf`, `SemiBold.ttf`, `Bold.ttf`, `ExtraBold.ttf`, `OFL.txt`
- Modify: `pubspec.yaml`, `lib/utils/theme.dart`, `lib/main.dart`
- Delete: `lib/providers/theme_provider.dart` (unused duplicate; consolidate into one tested `ThemeProvider` imported by `main.dart` and `profile_screen.dart`)
- Test: `test/providers/theme_provider_test.dart`

**Interfaces:**
- `DreamPalette extends ThemeExtension<DreamPalette>` in `lib/utils/theme.dart`: exposes `canvas`, `card`, `adCard`, `ink`, `mutedInk`, `lake`, `dawn`, `mist`, `danger`, `horizonTop`, `horizonBottom`.
- `ThemeProvider`: `ThemeMode get themeMode` (defaults to `ThemeMode.system` when no `themeMode` or legacy `isDarkMode` pref is stored; `setDarkMode(bool)` / `toggleTheme()` persists override; `clearOverride()` resets to system).

- [ ] **Step 1: Write failing tests** in `test/providers/theme_provider_test.dart`: defaults to `ThemeMode.system` on clean prefs; migrates legacy `isDarkMode: true/false`; `toggleTheme()` switches & persists.
- [ ] **Step 2:** Bundle `Bricolage Grotesque` `.ttf` weights + `OFL.txt` in `assets/fonts/` and register `family: BricolageGrotesque` in `pubspec.yaml`.
- [ ] **Step 3:** Implement `DreamPalette` and `AppTheme.lightTheme` / `AppTheme.darkTheme` in `lib/utils/theme.dart` with exact Penpot colors, radii, button styles, and typography. Consolidate `ThemeProvider` and update `MyApp` (`themeMode: themeProvider.themeMode`).
- [ ] **Step 4:** Run `flutter test`, `flutter analyze --no-fatal-infos`, and `dart format --output=none --set-exit-if-changed lib test` → PASS.
- [ ] **Step 5:** Commit `feat(theme): add Horizon palette, Bricolage Grotesque fonts and system theme mode`.

---

### Task G3: Reusable Horizon, status, currency picker, and avatar-seam widgets

**Files:**
- Create: `lib/widgets/dream_horizon.dart`, `lib/widgets/currency_picker_sheet.dart`, `lib/widgets/profile_avatar_button.dart`
- Modify: `lib/widgets/local_only_badge.dart`
- Test: `test/widgets/dream_horizon_test.dart`, `test/widgets/currency_picker_sheet_test.dart`, `test/widgets/local_only_badge_test.dart`

**Interfaces:**
- `DreamHorizon({super.key, required List<BucketListItem> items, double height = 100})` (also supports a lightweight decorative constructor `DreamHorizon.decorative({int reachedCount = 1, int aheadCount = 5})` for `09 Sign in`): deterministic x-positions seeded by `item.id.hashCode`; reached items (`complete`) drawn as filled `Dawn` circles above the horizon line; unreached items drawn as hollow `Mist` rings below; `Semantics` summary `'X of Y dreams reached'`.
- `LocalOnlyBadge`: inline muted `Icons.smartphone_outlined` + `'On this device only'`, keeping `Semantics(label: 'Stored on this device only, not backed up')` and `visible` prop.
- `DreamStatusIndicator`: `'Shared'` (`Icons.people_outline`, Lake) and `'Backed up'` (`Icons.cloud_outlined`, Lake).
- `showCurrencyPickerSheet(BuildContext context, {required String initialCode}) -> Future<String?>`: bottom sheet with `ListWheelScrollView` over `supportedCurrencies` and Confirm button.
- `ProfileAvatarButton`: isolated wrapper around user initials (`DB`) / `UserAvatar` + `onTap` seam so future avatar rework stays confined to this widget.

- [ ] **Step 1: Write failing widget tests** for `DreamHorizon` (renders empty & populated states, semantics label), `CurrencyPickerSheet` (scroll/select returns chosen currency code), and `LocalOnlyBadge` (existing assertions pass).
- [ ] **Step 2:** Run → FAIL.
- [ ] **Step 3:** Implement `dream_horizon.dart`, `currency_picker_sheet.dart`, `profile_avatar_button.dart`, and update `local_only_badge.dart`.
- [ ] **Step 4:** Run → PASS.
- [ ] **Step 5:** Commit `feat(ui): add DreamHorizon, status indicators, currency picker and avatar seam`.

---

### Task G4: Home (`01`/`02`/`03`), single-root navigation, Backup sheet (`10`), and Horizon ads

**Files:**
- Modify: `lib/mainScreen.dart`, `lib/widgets/backup_notice_dialog.dart`, `lib/widgets/native_ad_item_widget.dart`, `lib/widgets/medium_rectangle_ad_widget.dart`, `lib/widgets/native_ad_widget.dart`, `android/app/src/main/res/layout/list_tile_native_ad.xml`, `android/app/src/main/res/layout/medium_rectangle_native_ad.xml`, `android/app/src/main/kotlin/com/hcmmedia/bucketlist/NativeAdFactoryImpl.kt`, `pubspec.yaml` (remove `salomon_bottom_bar`)
- Test: `test/widgets/backup_notice_sheet_test.dart`, `test/widgets/native_ad_options_test.dart`, `test/screens/backup_ui_test.dart`, `test/screens/edge_to_edge_insets_test.dart`

**Behaviour:**
- `Mainscreen`: remove `SalomonBottomBar`; Home is the single root screen with bottom-right FAB `+` → `AddBucketListScreen`.
- Top bar: `"My dreams"` (`34px w800`), expandable Search icon button, **direct Share/Friends icon button** (opens `QRCodeScreen` / sharing flow), and `ProfileAvatarButton` → `ProfileScreen`.
- Body: `DreamHorizon` + `"$reached of $total reached. $ahead still ahead."` summary, horizontal pill bar (`All` + `TagConstants`), divider-separated dream rows (64×64 rounded-14 photo thumbnail or hollow Mist / filled Dawn status circle; title `18px w700`; subtitle `Tag, formatted budget / reached date`; inline `Shared` / `Backed up` / `On this device only`; `...` overflow sheet for Mark reached / Back up / Share / Edit / Delete; keep long-press multi-select `"Back up selected"` bar).
- Empty state (`03 Home, empty`): empty `DreamHorizon` + `"Nothing on your horizon yet"` + `"Add your first dream"` button.
- `backup_notice_dialog.dart`: convert `AlertDialog` into `showModalBottomSheet` (`isDismissible: false`, `enableDrag: false`, `PopScope(canPop: false)`) matching `10 Backup choice` (`"Back up all"`, `"Keep private ones on this device"`), retaining 10s timeout + error handling.
- Native ads: Horizon ad card surface (`#DCE3EE` / `#1E2345`), subtle outlined `Ad` badge, preserving direct `R.*` references in `NativeAdFactoryImpl.kt`.

- [ ] **Step 1: Write/update failing tests** for the non-dismissible `10 Backup choice` bottom sheet (`backup_notice_sheet_test.dart`), updated `native_ad_options_test.dart`, and Home/edge-to-edge UI tests.
- [ ] **Step 2:** Implement `Mainscreen`, `backup_notice_dialog.dart`, and Horizon ad styling; remove `salomon_bottom_bar` from `pubspec.yaml` (`flutter pub get`).
- [ ] **Step 3:** Run `flutter test` + `flutter analyze --no-fatal-infos` → PASS.
- [ ] **Step 4:** Commit `feat(ui): Horizon home screen, backup bottom sheet and ad styling`.

---

### Task G5: Dream Detail (`04`) & Add/Edit Dream (`05`)

**Files:**
- Modify: `lib/viewItem.dart`, `lib/addBucket.dart`, `lib/services/preferences_service.dart` (`default_currency`)
- Test: `test/screens/backup_ui_test.dart`, `test/screens/dream_detail_edit_test.dart`

**Behaviour:**
- `viewItem.dart` (`04 Dream detail`):
  - Full-bleed top hero image (`UniversalImage`) with floating translucent circular back button when `item.image != null`, and rounded-top (`28px`) content sheet overlapping the hero bottom (clean back header when no image).
  - Title (`28px w800`), tag + formatted budget / reached date subtitle, inline `Shared` / `Backed up` / `On this device only` indicators, notes (`16px`).
  - Full-width `"Mark as reached"` (or `"Mark as not reached"`) primary Lake button — toggling sets `completedAt: DateTime.now().toUtc()` or clears it (`clearCompletedAt: true`).
  - Side-by-side `"Edit"` (outlined, opens `AddBucketListScreen(existingItem: item)`) and `"Delete"` (red outlined `#B4443A`) buttons.
  - Keep `MediumRectangleAdWidget` **below** the action buttons.
- `addBucket.dart` (`05 Add dream`):
  - Unified Add/Edit screen (`"New dream"` / `"Edit dream"`).
  - Bordered labeled fields (`"What do you want to do?"`, `"Notes"`, `"Budget (optional)"` paired with a tappable currency unit pill that opens `showCurrencyPickerSheet` and saves `default_currency` in `PreferencesService`).
  - Horizontal pill tag selector, `"Add a photo"` outlined card (with preview & remove option), `"Keep on this device only"` + `"Share with friends"` switches with Penpot copy, full-width `"Save dream"` primary button.
  - Keep `MediumRectangleAdWidget` **below** `"Save dream"`. Preserve `InputLimits` (`200` / `2000` / `20` tags), anonymous share-disabled hint, and `clearImage` / `clearPrice` / `clearCurrency`.

- [ ] **Step 1: Write/update tests** for `completedAt` toggle in Detail, currency picker persistence in Add/Edit, and ads positioned below action buttons; keep all existing `backup_ui_test.dart` tests passing.
- [ ] **Step 2:** Implement `viewItem.dart`, `addBucket.dart`, and `PreferencesService` currency helper.
- [ ] **Step 3:** Run `flutter test` + `flutter analyze --no-fatal-infos` → PASS.
- [ ] **Step 4:** Commit `feat(ui): Horizon dream detail and add/edit screens`.

---

### Task G6: Sharing (`06` My share code, `07` Friend's dreams, and QR Scanner)

**Files:**
- Modify: `lib/screens/qr_code_screen.dart`, `lib/screens/shared_bucket_list_screen.dart`, `lib/screens/qr_scanner_screen.dart`
- Test: `test/shared_items_test.dart`, `test/screens/backup_ui_test.dart`, `test/screens/edge_to_edge_insets_test.dart`

**Behaviour:**
- `qr_code_screen.dart` (`06 My share code`):
  - Header `"My share code"`, subtitle `"Friends who scan this see the dreams you share. Nothing else."`.
  - White rounded-28 card with `Ink indigo` QR modules (`#1F2350`), no raw UID display box.
  - Live shared summary from `BucketListViewModel`: `"$count dreams shared"` + truncated list of shared dream titles.
  - Bottom outlined `"Scan a friend’s code"` button → launches `QRScannerScreen` → on valid share code pushes `SharedBucketListScreen` in viewer mode. Keep `SignInToSharePrompt` for anonymous users.
- `shared_bucket_list_screen.dart` (`07 Friend’s dreams`) & `qr_scanner_screen.dart`:
  - Horizon header (`"<Friend>’s dreams"` or `"Friend’s dreams"`), `"Shared with you. You can look, not change."`, `DreamHorizon` for friend's dreams, read-only rows with `Shared` indicator, **zero ads**, retaining `SharedEmptyState` and error + Retry UI.
  - Preserve `isValidShareCode` validation, gallery QR scan, and manual share-code entry inside `QRScannerScreen`.

- [ ] **Step 1: Write/update tests** verifying `06 My share code` (shared count/titles, anonymous `SignInToSharePrompt`, no raw UID text) and `07 Friend’s dreams` (no ads, empty/error states, read-only rows).
- [ ] **Step 2:** Implement `qr_code_screen.dart`, `shared_bucket_list_screen.dart`, and `qr_scanner_screen.dart`.
- [ ] **Step 3:** Run `flutter test` + `flutter analyze --no-fatal-infos` → PASS.
- [ ] **Step 4:** Commit `feat(ui): Horizon share code and friend dreams screens`.

---

### Task G7: Profile & Backup (`08`), Auth (`09`), and Secondary Screens

**Files:**
- Modify: `lib/services/sync_service.dart`, `lib/screens/profile_screen.dart`, `lib/screens/privacy_security_screen.dart`, `lib/screens/login_screen.dart`, `lib/screens/signup_screen.dart`, `lib/screens/reset_password_screen.dart`
- Test: `test/services/sync_service_test.dart`, `test/screens/profile_backup_summary_test.dart`, `test/screens/privacy_security_screen_test.dart`, `test/screens/signup_screen_test.dart`, `test/screens/delete_account_dialog_test.dart`

**Behaviour:**
- `SyncService`: persist local-only `last_backup_at_<uid>` ISO timestamp in `SharedPreferences` whenever a backup push/reconcile succeeds; expose `DateTime? get lastBackupAt`.
- `profile_screen.dart` (`08 Profile and backup`):
  - Header `"You"`, `ProfileAvatarButton` (tapping opens `AvatarCustomizationScreen`) + display name + `"Signed in with email"` (or `"Not signed in"` for anonymous).
  - Rounded-20 Backup summary card: cloud icon, `"$backedUp dreams backed up"`, `"$localOnly on this phone only. Last backup $relativeTime."`, `"Back up the other $localOnly"` inline Lake button (when `localOnly > 0`). Anonymous users see local-only summary + `"Sign in"` CTA.
  - Clean divider rows: `"Restore from backup"` (`"Adds dreams missing from this phone"`), `"My share code"` (`"$sharedCount dreams shared"`), `"Privacy and data"` (`"What is stored and where"`), `"Dark theme"` switch (`"Follows your phone unless you change it"`).
  - Bottom outlined `"Sign out"` button + text-red `"Delete account"` action preserving `DeleteAccountDialog`.
- `privacy_security_screen.dart`: Horizon styling (`"Privacy and data"`), hosts `PhotoBackupTile` (for non-anonymous users) alongside truthful copy, Privacy Policy link, and UMP `"Ad privacy choices"`.
- `login_screen.dart` (`09 Sign in`), `signup_screen.dart`, `reset_password_screen.dart`: Horizon header, `"Keep your dreams safe"`, `"Dreams already on this phone stay here."`, `"Sign in"`, `"Create an account"`, `"Continue without an account"`; preserve Privacy Policy agreement link on Sign up and `email-already-in-use` handling.

- [ ] **Step 1: Write/update tests** for `SyncService.lastBackupAt`, `profile_backup_summary_test.dart` (backed-up & local-only counts, `"Back up the other N"`, anonymous state), `privacy_security_screen_test.dart` (`PhotoBackupTile` present), `signup_screen_test.dart`, and `delete_account_dialog_test.dart`.
- [ ] **Step 2:** Implement `SyncService`, `profile_screen.dart`, `privacy_security_screen.dart`, `login_screen.dart`, `signup_screen.dart`, and `reset_password_screen.dart`.
- [ ] **Step 3:** Run `flutter test` + `flutter analyze --no-fatal-infos` + `dart format --output=none --set-exit-if-changed lib test` → PASS.
- [ ] **Step 4:** Commit `feat(ui): Horizon profile, backup summary, privacy and auth screens`.

---

## Verification & Release Checklist (Phase G)

- [ ] Deploy updated `firestore.rules` (`npx firebase-tools deploy --only firestore`) **before or together with** the Phase G release so `completedAt` and `currency` writes succeed.
- [ ] Run `cd firebase-tests && npx firebase-tools emulators:exec --only firestore "npx vitest run"` → PASS.
- [ ] Run `dart format --output=none --set-exit-if-changed lib test`, `flutter analyze --no-fatal-infos`, `flutter test` → PASS.
- [ ] Build release APK/AAB (`flutter build appbundle --release`), install on device, and verify in both **light and dark themes** and **large text scale**:
  - Home (`01`–`03`): Horizon dots/counts, tag pills, search, direct Share button, FAB `+`, separated ad card, empty state.
  - Add & Detail (`04`–`05`): rollable currency picker + `default_currency` persistence, `completedAt` `"reached in <Month>"`, ads below actions.
  - Sharing (`06`–`07`): QR code screen, scanner + gallery/manual entry, Friend's dreams with no ads.
  - Profile, Auth & Notice (`08`–`10`): Backup summary + `"Back up the other N"`, `PhotoBackupTile` inside `Privacy and data`, avatar tap → `AvatarCustomizationScreen`, `ThemeMode.system` default + override, non-dismissible `10 Backup choice` bottom sheet, offline bundled `Bricolage Grotesque` font.
