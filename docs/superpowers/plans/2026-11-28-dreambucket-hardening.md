# DreamBucket Hardening Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make sync a safe, recoverable backup for account users, enforce privacy on the server, move images into Firestore, and clear the Android store-policy blockers found in the 2026-11-28 audit.

**Architecture:** Keep the existing Provider → ViewModel → SyncService → (LocalStorageService, FirebaseServiceImpl) layering. Local storage stays the source of truth; Firestore is a **one-way, per-item backup** (ADR 0001, `GLOSSARY.md`) planned by one pure function (`reconcile`), plus a separate Restore at sign-in. Device-only items carry a persisted, user-switchable `localOnly` flag, have no owner (`userId: 'local'`), and only an explicit `removeFromBackup` flag deletes a cloud copy (spec decisions 10–13). Firestore rules become the security boundary and are tested on the emulator in CI.

**Execution order:** Milestone 1 (release 1.0.1+10) first, then Phases B–F for the following release. Tasks that Milestone 1 covers are marked in place.

**Tech Stack:** Flutter (Dart ^3.7), provider, shared_preferences, cloud_firestore 5, firebase_auth 5, google_mobile_ads 9 (includes UMP), image_picker, in_app_purchase (new, Task 18 only), Node 20 + `@firebase/rules-unit-testing` + `vitest` for rules tests.

**Spec:** `docs/superpowers/specs/2026-11-28-dreambucket-hardening-design.md` (decisions), plus the audit table in the 2026-11-28 session (finding numbers `#N` below refer to it).

## Global Constraints

- Follow `AGENTS.md` in full. In particular: never discard local user data on a failed network/Firebase/App Check call; no logging of tokens, full uids, private item content or image paths.
- Android is the only shipping target. Do not touch iOS config except where a task says so.
- Firestore collection names stay `bucket_list_items` and `users`. Existing document fields keep their names and types (`userId`, `item`, `price`, `details`, `complete`, `shareable`, `image`, `isDeleted`, `lastModified`, `timestamp`, `tags`). New collection: `item_images`.
- Local storage key stays `bucket_list_items`; the new schema-version key is `storage_schema_version` (int, current = 2).
- New dependencies allowed: `in_app_purchase` (Task 18), `url_launcher` (Task 17), `uuid` and `http` declared explicitly if still imported (Task 20); dev-only `fake_cloud_firestore`, `firebase_auth_mocks` (Task 6+). Nothing else.
- Every task ends with: `dart format --set-exit-if-changed lib test` clean, `flutter analyze` with zero issues, `flutter test` green. *(Status 2026-12-01: Flutter 3.50.1 is installed locally and `.github/workflows/ci.yml` runs these checks on PRs with `--no-fatal-infos` until legacy lint infos are cleaned up.)*
- One branch per phase (A–F), small commits per task, conventional-commit messages.
- Owner-supplied values (do not invent): privacy-policy URL, Play Billing product IDs' prices, AdMob privacy message configured in AdMob console.

## Review Focus

1. **Upgrade from v1.0.0+7 with real data.** A signed-in user whose local JSON has no `localOnly` key and who already has shareable items in Firestore must end up with no duplicates, no lost items, and private items uploaded only after the notice. → test in Task 5 (`migration keeps account items and marks foreign-uid items local-only`) and Task 7 (`first reconcile after migration does not duplicate already-remote items`).
2. **Two devices on one account.** Backup is one-way: each device pushes only its own changes and never pulls or purges another device's items after the first Restore. A delete on one phone is never undone by the other. → test in Task 6 (`remote-only item is ignored outside restore`, `synced local item missing remotely is not re-pushed`, `remote tombstone purges local copy`).
3. **Sign-out while offline with Pending items.** Sign-out goes ahead with no dialog. Pending items become Device-only and stay on the device. Only already-backed-up items are removed. → test in Task 8 (`signOut turns pending items into device-only`).
4. **A picked image above the size cap (e.g. a large PNG screenshot).** Expect the item to save with a local image and a "too large to back up" message, never a failed save. → test in Task 12 (`oversize image is rejected without throwing`).
5. **A viewer opens a shared list after the owner made items private or the rules deny.** Expect an empty/"nothing shared" or permission message, never an endless spinner. → test in Task 6 (`firebase stream errors propagate`) and Task 10 rules test (`non-owner cannot read private item`).

---

## Milestone 1 — Store-ready release 1.0.1+10 (execute first; branch `release/1.0.1-10`)

Merged 2026-12-01 from `2026-12-01-store-ready-release.md` and `2026-12-01-remove-read-media-images.md` (both deleted). Owner decisions 2026-12-01: scope = store-ready only; production track = `1.0.0+7`; public pages on **Firebase Hosting** (`https://bucketlist-dreams.web.app`); publisher **hcmmedia** (Bucharest, Romania) with a dedicated support email the owner will create.

**Goal:** a functional, Play-deployable Android release that clears the Play policy blockers and the crash/data-loss bugs, **without** Phase B. It keeps the current "shareable controls upload" sync and doesn't change `firestore.rules`. The live rules (get-by-ID sharing via `shares/{uid}`) are already deployed, so 1.0.0+7 clients see empty shared lists until this ships.

**Milestone constraints** (in addition to the Global Constraints above; where they conflict, these win for R-tasks):
- Version `1.0.1+10` (above every uploaded build; `+9` may sit on a testing track).
- Dependencies: add `url_launcher` and dev-only `fake_cloud_firestore`; remove `device_info_plus`. Nothing else.
- Each R-task ends with `dart format --output=none --set-exit-if-changed lib test` clean, `flutter analyze --no-fatal-infos` with 0 errors/warnings, `flutter test` green.
- One commit per R-task; merge to `main` by PR with CI green.
- Owner-supplied values, never invented: support email (`TODO_OWNER_SUPPORT_EMAIL`), AdMob GDPR message. The release gate (R9) fails while any `TODO_OWNER` remains.

**Milestone Review Focus:**
1. **Account deletion with cloud photos (`firestore-image:` markers).** Every photo stays visible on the device afterwards. → R6 `deletion keeps cloud photos as local files`.
2. **After account deletion, the new anonymous session holds items with the old uid.** They're unshared, not marked synced, and never re-uploaded under the dead uid. → R6 `detachAllItems rewrites owner and unshares`.
3. **A viewer opens the list of an owner still on 1.0.0+7 (no `shares/{uid}`), or Firestore denies the read.** A clear message, never an endless spinner or a raw uid. → R2 `shared empty state explains outdated owner app`.
4. **Ad consent declined, or the form fails offline.** The app starts and works with no ads; ads appear later once consent allows. → R5 `ads stay disabled when consent cannot request ads`.
5. **An item added while the list is still loading.** It's saved, never silently dropped. → R4 `concurrent add and update both reach sync service`, `concurrent saves are not lost`.

### Task R1: Remove photo/storage permissions (was Task 0.5, Play blocker #19)

Play's Photo and Video Permissions policy forbids `READ_MEDIA_IMAGES` for occasional photo picks, and the Play Console declaration still cites Imgur. Removing the manifest entries **without** removing the runtime `Permission.photos`/`Permission.storage` check breaks gallery picks (the request always returns denied), so both change together. Verified 2026-12-01: both permissions come only from `android/app/src/main/AndroidManifest.xml:2-4` (no plugin injects them); `lib/utils/image_picker_helper.dart` is the only file requesting them and the only importer of `device_info_plus`; `image_picker_android 0.8.12+23` uses the Android Photo Picker and needs no storage permission.

**Files:**
- Modify: `android/app/src/main/AndroidManifest.xml:2-4`, `lib/utils/image_picker_helper.dart` (line 5 import, `_requestPhotoPermission` at 10-66, `pickImage` at 171-191), `pubspec.yaml`

- [x] **Step 1:** Delete the `READ_EXTERNAL_STORAGE` (`maxSdkVersion="32"`) and `READ_MEDIA_IMAGES` lines. Add `xmlns:tools="http://schemas.android.com/tools"` to `<manifest>` and `<uses-permission android:name="android.permission.READ_MEDIA_IMAGES" tools:node="remove" />`. Keep `CAMERA` (QR scanner and camera capture).
- [x] **Step 2:** Delete `_requestPhotoPermission` and the `device_info_plus` import. In `pickImage`, `ImageSource.gallery` calls `ImagePicker().pickImage(source: ImageSource.gallery, ...)` with no permission request; `ImageSource.camera` keeps `_requestCameraPermission` and its denied snackbar/settings dialog.
- [x] **Step 3:** `grep -rn "device_info_plus\|Permission.photos\|Permission.storage" lib test` → no matches; remove `device_info_plus` from `pubspec.yaml`; `flutter pub get`.
- [x] **Step 4:** Format/analyze/test green.
- [x] **Step 5:** Commit `fix(privacy): remove media permissions and use Android Photo Picker`.

### Task R2: Shared view: no ads, honest empty and error states (was Task 1)

**Files:**
- Modify: `lib/screens/shared_bucket_list_screen.dart` (`:249-280` ad interleaving, `:449` `MediumRectangleAdWidget`, `:216-241` states)
- Create: `lib/widgets/shared_empty_state.dart`
- Test: `test/widgets/shared_empty_state_test.dart`

**Interfaces:**
- Produces: `class SharedEmptyState extends StatelessWidget { const SharedEmptyState({super.key, required this.isOwnList}); }`

- [x] **Step 1: Write failing widget tests:** `shared empty state explains outdated owner app`, with `isOwnList: false`, finds `Nothing shared yet. If your friend shared dreams, they may need to update DreamBucket.`; `own empty state explains how to share`, with `isOwnList: true`, finds `You haven't shared any dreams yet. Turn on Share on a dream to show it here.`. Neither shows a uid.
- [x] **Step 2:** Run `flutter test test/widgets/shared_empty_state_test.dart` → FAIL (file missing).
- [x] **Step 3:** Implement the widget (theme colours, centred, scrollable at large text scale). In the screen: delete the ad interleaving and both ad widgets, so `ListView.builder` iterates `items` directly; remove the `AdService`/ad-widget imports; replace `'No shared items found for user ID: …'` with `SharedEmptyState`. On `snapshot.hasError` show `Couldn't load shared dreams. Check your connection and try again.` with a Retry button; `permission-denied` gets the same text, never the raw error.
- [x] **Step 4:** Run → PASS; `grep -n "AdWidget\|AdService" lib/screens/shared_bucket_list_screen.dart` → no matches.
- [x] **Step 5:** Commit `fix(sharing): remove ads from shared view and explain empty lists`.

### Task R3: Stop logging private data (Task 2, trimmed)

- [x] **Step 1:** List every log line that interpolates a value: `grep -rnE "print\(.*\\$" lib`.
- [x] **Step 2:** For each line containing a uid, email, item text, image path, token or raw error object: delete it, or log a fixed message plus `e.runtimeType` / Firebase `e.code`. Convert every touched `print` to `debugPrint`. (`avoid_print` enforcement stays in Task 2.)
- [x] **Step 3:** Re-check the Step 1 output: no remaining line leaks those values. Format/analyze/test green.
- [x] **Step 4:** Commit `fix: stop logging uids, emails, item content and raw errors`.

### Task R4: Never drop a user write (= Task 3)

Do Task 3 below in full, Steps 1–5 including Step 3b. Tests: `test/viewmodels/bucket_list_view_model_test.dart` → `concurrent add and update both reach sync service`; `test/local_storage_service_test.dart` → `concurrent saves are not lost` (20 unawaited saves → 20 stored).

**Interfaces:**
- Produces: every write in `LocalStorageService` runs through a private `Future<void> _enqueue(Future<void> Function() op)` chain. Errors are rethrown to that caller and don't break the chain. R6 relies on it.

### Task R5: UMP consent before ads (= Task 14, adapted to google_mobile_ads 9)

**Files:**
- Modify: `lib/services/ad_service.dart`, `lib/main.dart:104-105` (stop awaiting `AdService.getInstance()`), `lib/mainScreen.dart:150`, `lib/widgets/list_tile_ad_widget.dart`, `medium_rectangle_ad_widget.dart`, `native_ad_widget.dart`, `native_ad_item_widget.dart`, `lib/screens/privacy_security_screen.dart`
- Test: `test/services/ad_service_test.dart`

**Interfaces:**
- Produces in `ad_service.dart`:
  ```dart
  abstract class ConsentGateway {
    Future<void> gatherConsent();          // requestConsentInfoUpdate + loadAndShowConsentFormIfRequired
    Future<bool> canRequestAds();
    Future<bool> privacyOptionsRequired();
    Future<void> showPrivacyOptions();
  }
  class AdService {
    AdService({ConsentGateway? consent, Future<void> Function()? initializeAds}); // defaults: UMP gateway, MobileAds.instance.initialize
    ValueListenable<bool> get adsEnabled;  // false until consent allows and MobileAds is initialised
    Future<void> initialize();             // idempotent; never throws
    Future<bool> privacyOptionsRequired();
    Future<void> showPrivacyOptions();
  }
  ```
  Replace the `getInstance()` singleton. `main.dart` creates one `AdService()`, provides it with `Provider.value`, and calls `initialize()` from `WidgetsBinding.instance.addPostFrameCallback`, not awaited before `runApp`. Ad widgets wrap their content in `ValueListenableBuilder(valueListenable: adService.adsEnabled, ...)` and render `SizedBox.shrink()` while false. `mainScreen.dart` interleaves ads only while `adsEnabled.value` is true.

- [x] **Step 1: Write failing tests** (fake gateway): `ads stay disabled when consent cannot request ads` (`canRequestAds → false` ⇒ `adsEnabled.value == false`, `initializeAds` never called); `ads enable after consent` (`true` ⇒ enabled, `initializeAds` called once even when `initialize()` runs twice); `consent failure does not throw` (`gatherConsent` throws ⇒ `initialize()` completes, ads stay disabled).
- [x] **Step 2:** Run `flutter test test/services/ad_service_test.dart` → FAIL.
- [x] **Step 3:** Implement. Privacy screen: an "Ad privacy choices" tile, shown only when `privacyOptionsRequired()` is true, calls `showPrivacyOptions()`. In `kDebugMode` only, pass `ConsentDebugSettings(debugGeography: DebugGeography.debugGeographyEea)` so the form can be tested.
- [x] **Step 4:** Run → PASS; format/analyze/test green.
- [x] **Step 5:** Commit `feat(ads): gather UMP consent before loading ads`.

### Task R6: In-app account deletion (= Task 16, adapted to pre-Phase-B data)

**Files:**
- Modify: `lib/services/interfaces/auth_service_interface.dart`, `lib/services/auth_service_impl.dart`, `lib/services/interfaces/local_storage_service_interface.dart`, `lib/services/local_storage_service.dart`, `lib/providers/auth_provider.dart`, `lib/screens/profile_screen.dart`, `pubspec.yaml` (dev: `fake_cloud_firestore`)
- Create: `lib/services/account_deletion.dart`
- Delete: `lib/services/auth_service.dart` (dead duplicate, 0 imports)
- Test: `test/services/account_deletion_test.dart`, `test/local_storage_service_test.dart` (extend)

**Interfaces:**
- Consumes: R4's write queue; `CloudImageService.isCloudImage`, `CloudImageService().saveLocally(marker)`.
- Produces:
  ```dart
  // account_deletion.dart
  Future<List<BucketListItem>> localizeCloudImages(List<BucketListItem> items, Future<String> Function(String marker) saveLocally); // replaces firestore-image: markers with local paths; throws if any save fails
  Future<void> deleteCloudData(FirebaseFirestore db, String uid); // bucket_list_items + item_images where userId == uid, shares/{uid}, users/{uid}; WriteBatch chunks of <= 400 ops
  // LocalStorageServiceInterface
  Future<void> detachAllItems({required String newUserId});      // every item: userId = newUserId, shareable = false, isSyncedWithFirebase = false
  // AuthServiceInterface
  Future<void> deleteAccount({required String password});
  class AccountDeletionException implements Exception { final String code; } // 'wrong-password', 'requires-recent-login', 'network', 'unknown'
  ```
- `AuthProvider.deleteAccount({required String password})` runs in this order:
  1. Reauthenticate with `EmailAuthProvider.credential`.
  2. Run `localizeCloudImages` over all local items and save the result through the queue.
  3. `deleteCloudData`, while still signed in as the owner (the rules check `auth.uid`).
  4. `currentUser.delete()`.
  5. `signInAnonymously()`.
  6. `detachAllItems(newUserId: <new anonymous uid>)`.
  7. Clear `UserProvider`.

  A failure in steps 1–3 leaves the account and the data intact and surfaces the typed error.

- [x] **Step 1: Write failing tests:**
  - `deleteCloudData removes only the user's docs across multiple batches`: a fake Firestore holds 450 own items, 2 foreign items, plus images, a shares doc and a users doc. Only the foreign docs remain afterwards.
  - `detachAllItems rewrites owner and unshares`: 3 items, one of them shareable and synced. Afterwards every item has `userId == 'anon2'`, `shareable == false` and `isSyncedWithFirebase == false`, with ids, text and images unchanged.
  - `deletion keeps cloud photos as local files`: `localizeCloudImages` with a fake `saveLocally` returning `/local/<id>.jpg`. Markers are replaced; `http(s)` and local paths are untouched. A throwing `saveLocally` makes it throw.
- [x] **Step 2:** Run → FAIL.
- [x] **Step 3:** Implement. Profile screen: a "Delete account" tile in `colorScheme.error`, shown to non-anonymous users only, opens a dialog with a password field and the text `This permanently deletes your account, your shared dreams and their photos from our servers. Your dreams stay on this phone.` Map `AccountDeletionException.code` to messages: `Wrong password.`, `Please sign in again, then retry.`, `No connection. Nothing was deleted.` Show progress while it runs.
- [x] **Step 4:** Run → PASS; format/analyze/test green.
- [x] **Step 5:** Commit `feat(account): in-app account deletion`.

### Task R7: Public privacy-policy and account-deletion pages (Firebase Hosting)

**Files:**
- Create: `hosting/public/privacy.html`, `hosting/public/delete-account.html`, `hosting/public/index.html` (links to both)
- Modify: `firebase.json` (add `"hosting": {"public": "hosting/public", "cleanUrls": true}`)

- [x] **Step 1:** Write the pages as static HTML with inline CSS, readable on a phone, light and dark.
  - **`privacy.html`:**
    - Publisher `hcmmedia, Bucharest, Romania`; contact `TODO_OWNER_SUPPORT_EMAIL`; effective date.
    - What is collected: bucket-list items and photos stored on the phone; a Firebase user ID (anonymous or email account); the email for email accounts; items the user shares and their photos, stored in Google Firebase (Firestore); the advertising ID and ad interaction data via Google AdMob, according to the user's consent choice.
    - What it's used for: running the app, sharing, ads.
    - Who processes it: Google Firebase and Google AdMob, each with a link to Google's privacy policy.
    - Retention: until the user deletes it.
    - Rights: GDPR access, correction and deletion (the user is in the EU), and the right to complain to Romania's data protection authority (ANSPDCP).
    - No sale of data; no children-directed content.
  - **`delete-account.html`:**
    - The app name `DreamBucket` and the publisher.
    - In-app steps: Profile → Delete account.
    - Without the app: email `TODO_OWNER_SUPPORT_EMAIL` from the account's address with the subject `Delete my DreamBucket account`.
    - What gets deleted: the account, shared dreams and their photos, the share list and the profile.
    - What is kept: nothing on the servers; dreams stored on the phone stay until the app is uninstalled.
    - Timeframe: within 30 days.
- [x] **Step 2:** Verify locally with `npx firebase-tools emulators:start --only hosting --project bucketlist-dreams`: `http://localhost:5000/privacy` and `/delete-account` render.
- [x] **Step 3:** Commit `docs(hosting): privacy policy and account deletion pages`. **Do not deploy.** The owner deploys in R9 once the support email is filled in.

### Task R8: Privacy policy link and truthful privacy screen (Task 17 Steps 1 and 3)

**Files:**
- Create: `lib/constants/app_links.dart`
- Modify: `pubspec.yaml` (add `url_launcher`), `lib/screens/privacy_security_screen.dart`, `lib/screens/signup_screen.dart`

**Interfaces:**
- Produces: `const String privacyPolicyUrl = 'https://bucketlist-dreams.web.app/privacy';`

- [x] **Step 1:** Privacy screen: remove the Analytics and Third-Party Sharing switches (never read). Replace the copy with `Your dreams are stored on this phone. Dreams you share are copied to Google Firebase so people with your share code can see them, including their photos. Ads are provided by Google AdMob based on your consent choice.` Add a "Privacy policy" tile that opens `privacyPolicyUrl` with `launchUrl(..., mode: LaunchMode.externalApplication)` and shows a snackbar if it can't open.
- [x] **Step 2:** Signup screen: `By creating an account you agree to the Privacy Policy`, with the link opening the same URL.
- [x] **Step 3:** Format/analyze/test green.
- [x] **Step 4:** Commit `fix(privacy): truthful privacy screen and policy link`.

### Task R9: Release gate

**Files:**
- Modify: `pubspec.yaml` (`version: 1.0.1+10`), `hosting/public/*.html` (support email), `README.md` (permissions: camera only; account deletion; hosting pages), `RELEASE_NOTES_v1.0.1+10.md`

- [x] **Step 1 (owner):** Create the support mailbox and give the address. Replace `TODO_OWNER_SUPPORT_EMAIL`; gate: `grep -rn TODO_OWNER lib hosting` → no matches.
- [x] **Step 2 (owner, after review):** `npx firebase-tools deploy --only hosting --project bucketlist-dreams`. Both URLs load on a phone.
- [x] **Step 3:** Bump the version; write user-facing release notes (photo picker without permission, account deletion, ad consent, shared-list fixes).
- [x] **Step 4:** `flutter build appbundle --release` → `√ Built build/app/outputs/bundle/release/app-release.aab`.
- [x] **Step 5:** `grep -E "READ_MEDIA|READ_EXTERNAL_STORAGE" build/app/intermediates/merged_manifest/release/*/AndroidManifest.xml` → no matches. `CAMERA` and `com.google.android.gms.permission.AD_ID` are present.
- [x] **Step 6:** `keytool -printcert -jarfile build/app/outputs/bundle/release/app-release.aab` shows the upload certificate (valid from 2026-11-24).
- [x] **Step 7:** For every `lib/arm64-v8a/*.so` and `lib/x86_64/*.so` in the AAB, `llvm-objdump -p <so> | grep LOAD` → `align 2**14` or higher.
- [x] **Step 8:** Upgrade test on the emulator:
  - Install `1.0.0+7`.
  - Create an anonymous item, an account item, and a shared item with a photo.
  - Install `+10` over it. Every item and photo is still there, nothing is duplicated, and `shares/{uid}` exists after the first sync.
  - Also check camera capture, gallery pick, the consent form (EEA debug), sign-out/in, and account deletion on a throwaway account (Milestone Review Focus 1–2).
- [x] **Step 9 (owner):** AdMob → Privacy & messaging → GDPR message published for this app.
- [x] **Step 10 (owner):** Copy the **app signing key** SHA-256 from Play Console → App integrity into Firebase → Project settings → the Android app.
- [x] **Step 11 (owner):** Upload to **Internal testing**, install from Play, and confirm sign-in and sync work (App Check). Then complete the Play Console forms: privacy policy URL; Data safety; Advertising ID = yes; account deletion URL `https://bucketlist-dreams.web.app/delete-account`; Photo and video permissions cleared, with no build ≤ 9 active on any track.
- [x] **Step 12:** PR `release/1.0.1-10` → `main`, CI green, merge, `git tag -a v1.0.1+10`, push the tag.
- [x] **Step 13 (owner):** Promote to production.

---

## Prerequisite — Task 0: Land the dacik2k work (owner) — **DONE (`c5ea816`, `9cbae6c`)**

Production already runs rules for an `item_images` collection written by a `CloudImageService` that exists only as **uncommitted code on the other PC (dacik2k)**. Before any task below:

- [x] On dacik2k: `git checkout -b feat/cloud-images && git add -A && git commit -m "feat(images): cloud image service (from dacik2k)" && git push -u origin feat/cloud-images` (check `git status` first so no `.env`, `google-services.json` or keystore is added). *(Landed via PR #2 `c5ea816`.)*
- [x] Here: `git fetch && git switch main && git merge --no-ff origin/feat/cloud-images` (or open a PR), resolve conflicts, push. *(Merged to `main` via PR #2 `83e6938`, PR #4 `b0bf6f4`, and PR #5 `9f329ed`.)*
- [x] Re-check this plan against that code: Task 12 must **reuse `CloudImageService` and the existing `item_images` document fields** (backward compatible with any docs already written) instead of creating `ImageStoreService`; keep the size cap, the `shareable` mirror field (add it to existing docs lazily on next write) and the owner-or-shareable read rule from Task 10. Update audit findings that the merged code already fixes. *(Audited 2026-12-01; status notes added to Tasks 2, 10, 11, 12, 13, and 20 below.)*

## Phase A — Hotfixes (branch `fix/critical-hotfixes`)

### Task 0.5: Remove `READ_MEDIA_IMAGES` & `READ_EXTERNAL_STORAGE` → **moved to Milestone 1, Task R1**

### Task 1: Remove ads from the shared view → **moved to Milestone 1, Task R2**

### Task 2: Stop logging tokens, uids and raw errors (#22) — **DONE (merged 6790c03)**

> **Progress (2026-12-01):** App Check token previews and full UID logs were removed in `c5ea816` (`Token preview` / `substring(0, 20)` now have 0 matches in `lib/`). Remaining: enable `avoid_print`, replace the ~50 remaining `print(` calls in `lib/` with safe `debugPrint` logs, and scrub raw error payloads.

**Files:**
- Modify: `lib/main.dart:59-90`, `lib/services/app_check_service_impl.dart:80-110`, every `print(` in `lib/` (`grep -rn "print(" lib`)
- Modify: `analysis_options.yaml` — enable `avoid_print: true` under `linter.rules`

- [x] **Step 1:** Enable `avoid_print`; run `flutter analyze` and confirm it lists the existing `print` calls (expected FAIL).
- [x] **Step 2:** Delete the App Check token preview and uid prints in `main.dart` and the `debugPrint('Token preview: ...')` in `app_check_service_impl.dart:88` outright. Replace other `print` with `debugPrint` and strip uids, emails, item text and file paths from the messages (log the error type/code only).
- [x] **Step 3:** `flutter analyze` → zero issues; verify `grep -rn "Token preview\|substring(0, 20)" lib` returns no matches.
- [x] **Step 4:** Commit `fix: stop logging tokens, uids and private data`.

### Task 3: ViewModel never drops a user write (#2) — **executed as Milestone 1, Task R4**

**Files:**
- Modify: `lib/viewmodels/bucket_list_view_model.dart:294-400`
- Test: `test/viewmodels/bucket_list_view_model_test.dart`

**Interfaces:**
- Consumes: `SyncService` (concrete class; tests use `class FakeSyncService implements SyncService` with `noSuchMethod` fallback and recorded calls).

- [x] **Step 1: Write the failing test** `concurrent add and update both reach sync service`: start `fetchBucketList()` against a fake whose `getBucketListStream()` never emits, then call `addBucketListItem(a)` and `updateBucketListItem(b)`; `expect(fake.added, [a]); expect(fake.updated, [b]);`
- [x] **Step 2:** Run `flutter test test/viewmodels/bucket_list_view_model_test.dart` → FAIL (calls dropped).
- [x] **Step 3:** Remove the `if (_isFetchingData) return;` guard and the `_isFetchingData` set/reset from `addBucketListItem`, `updateBucketListItem`, `deleteBucketListItem` (keep it only in `fetchBucketList`). Delete `toggleItemShareable` (no callers; it deletes items, #audit-22).
- [x] **Step 3b:** In `LocalStorageService`, run every read-modify-write (save/update/delete/bulk) through one private `Future` chain (`_queue = _queue.then((_) => op())`, with errors caught so one failure doesn't break the chain). Test: `concurrent saves are not lost` (fire 20 `saveBucketListItem` calls without awaiting, then all 20 are stored).
- [x] **Step 4:** Run the tests → PASS.
- [x] **Step 5:** Commit `fix: never drop user writes while a fetch is running`.

---

## Phase B — Sync becomes a backup (branch `feat/backup-sync`)

### Task 4: Model — `localOnly`, clearable fields, no random owner (#31)

**Files:**
- Modify: `lib/models/bucket_list_item.dart`
- Test: `test/models/bucket_list_item_test.dart`

**Interfaces:**
- Produces: `final bool localOnly` (default `false`, JSON key `localOnly`, **local JSON only — never written to Firestore**); `final bool hasRemoteCopy` (default `false`, local only); `final bool removeFromBackup` (default `false`, local only); `isSyncedWithFirebase` keeps its name and now means "no unsaved changes"; Device-only items use `userId: 'local'`; `copyWith({..., bool? localOnly, bool clearImage = false, bool clearPrice = false, bool clearDetails = false})`; `fromJson` with an empty/missing `userId` sets `userId: 'legacy-local'` and `localOnly: true` (no `FirebaseAuth`/`Uuid` calls in the model — remove both imports).

- [x] **Step 1: Write failing tests:** `copyWith clearImage removes image` (`expect(item.copyWith(clearImage: true).image, isNull)`); `fromJson without userId becomes legacy-local and localOnly`; `toJson/fromJson round-trips localOnly`; `fromJson without localOnly key defaults to false`; `toJson/fromJson round-trips hasRemoteCopy and removeFromBackup`; `missing new keys default to false`.
- [x] **Step 2:** Run → FAIL.
- [x] **Step 3:** Implement as specified in Interfaces.
- [x] **Step 4:** Run → PASS. Update `viewItem.dart`/`addBucket.dart` call sites that intend to remove an image or price to pass `clearImage`/`clearPrice`.
- [x] **Step 5:** Commit `feat(model): add localOnly flag and clearable optional fields`.

### Task 5: Local storage — one-time migration, tombstone retention and replaying stream (#32)

**Files:**
- Modify: `lib/services/local_storage_service.dart`, `lib/services/interfaces/local_storage_service_interface.dart`
- Test: `test/local_storage_service_test.dart` (extend)

**Interfaces:**
- Produces: `Future<void> migrateIfNeeded({required String? currentUid, required bool currentIsAnonymous})` on the interface. Rule when `storage_schema_version` < 2: if `currentIsAnonymous` or `currentUid == null` → every item `localOnly = true`; else items with `userId == currentUid` → `localOnly = false` and `hasRemoteCopy = isSyncedWithFirebase`, all others → `true`. Every `localOnly` item gets `userId: 'local'`. Then write `storage_schema_version = 2`. Idempotent.
- Produces: **tombstone-safe persistence** — stop filtering `isDeleted` inside `getBucketListItems()` (or keep `getAllItemsIncludingDeleted()` for internal writes & `SyncService` so `add`/`update`/`delete` never erase unsynced local tombstones); filter `!item.isDeleted` only when emitting to UI consumers (or in `SyncService.getBucketListStream()`).
- Produces: `getBucketListStream()` emits the current cached list to **every** new listener (not only the first), then subsequent changes.
- Produces: `Future<void> removeAccountItems()` — deletes every item with `localOnly == false`.

- [x] **Step 1: Write failing tests:** `migration marks all items local-only for anonymous user`; `migration keeps account items and marks foreign-uid items local-only`; `migration runs once` (second call with a different uid changes nothing); `add and update preserve existing local tombstones`; `second listener receives current items`; `removeAccountItems keeps local-only items`.
- [x] **Step 2:** Run → FAIL.
- [x] **Step 3:** Implement. For the replaying stream, return `Stream.multi((c) { if (_cachedItems != null) c.add(_cachedItems!); final s = _itemsController.stream.listen(c.add, onError: c.addError); c.onCancel = s.cancel; })`.
- [x] **Step 4:** Run → PASS.
- [x] **Step 5:** Commit `feat(storage): schema v2 migration, tombstone retention and replaying stream`.

### Task 6: Pure reconcile function + honest Firebase service (#1, #6, #9)

**Files:**
- Create: `lib/services/sync/reconcile.dart`
- Modify: `lib/services/firebase_service_impl.dart`, `lib/services/interfaces/firebase_service_interface.dart`
- Test: `test/services/reconcile_test.dart`, `test/services/firebase_service_impl_test.dart` (uses `fake_cloud_firestore` + `firebase_auth_mocks` as **dev_dependencies** only)

**Interfaces:**
- Produces in `reconcile.dart`:
  ```dart
  class SyncPlan {
    final List<BucketListItem> push;          // backed-up items with unsaved changes (!isSyncedWithFirebase) only
    final List<String> tombstoneRemote;       // local tombstones → remote doc set isDeleted: true
    final List<String> deleteRemote;          // items switched to Device-only, and remote tombstones older than 30 days
    final List<String> purgeLocally;          // local tombstones confirmed remotely
  }
  SyncPlan reconcile({required List<BucketListItem> local, required List<BucketListItem> remote, required String accountUid, required DateTime now});
  List<BucketListItem> restorePlan({required List<BucketListItem> local, required List<BucketListItem> remote, required String accountUid, bool manual = false}); // automatic: all non-deleted remote items if local has no non-localOnly item of accountUid, else []. manual: non-deleted remote items whose id is not on the device; never overwrites
  ```
  Rules (one-way, the device is the source of truth): ignore local items with `userId != accountUid`. Local item with `removeFromBackup` → `deleteRemote` (then clear the flag and `hasRemoteCopy`). A `localOnly` item without `removeFromBackup` never touches the cloud. Remote tombstone for a local synced item → `purgeLocally` (deleted on the other phone). Local tombstone → `tombstoneRemote` (writes `isDeleted: true, shareable: false`, and deletes `item_images/{id}`), then `purgeLocally` once remote shows `isDeleted`. Local unsynced → `push`. Local synced but missing remotely → nothing (the other phone deleted it, or it was purged; never resurrect). Remote-only items are **never** pulled here (only `restorePlan` pulls). Remote tombstones with `lastModified` older than `now - 30 days` → `deleteRemote`.
- Produces on `FirebaseServiceInterface`: `Future<void> upsertBucketListItem(BucketListItem item)` (replaces add/update; `set(..., SetOptions(merge: true))`, writes `'isDeleted': item.isDeleted` and `'shareable': item.isDeleted ? false : item.shareable`, writes `lastModified` as `Timestamp.fromDate(item.lastModified!)` and `timestamp` as `FieldValue.serverTimestamp()`); `Future<List<BucketListItem>> fetchAccountItems()` (one-shot `get()` querying `.where('userId', isEqualTo: uid)` **without** filtering `isDeleted == false` and **without** `orderBy`, so `reconcile` sees remote tombstones without requiring a new index); `deleteBucketListItem(id)` without the pre-`get()`. No `runTransaction`. Streams propagate errors (`handleError` removed) so callers show an error state.

- [x] **Step 1: Write failing tests** in `reconcile_test.dart`: `remote-only item is ignored outside restore`; `synced local item missing remotely is not re-pushed`; `remote tombstone purges local copy`; `localOnly item without removeFromBackup leaves remote untouched`; `unsynced local item is pushed`; `manual restorePlan adds only missing ids`; `local tombstone is tombstoned remotely then purged locally`; `remote tombstone older than 30 days is deleted`; `item switched to localOnly is deleted remotely`; `foreign-uid items are ignored`; `restorePlan pulls only when device has no backed-up items of the account`; `restorePlan ignores localOnly items when deciding`; `restorePlan skips remote tombstones`.
- [x] **Step 2:** Run → FAIL.
- [x] **Step 3:** Implement `reconcile`.
- [x] **Step 4:** Run → PASS.
- [x] **Step 5: Write failing test** `firebase stream errors propagate` (fake Firestore throwing → stream emits error, not hang) and `upsert writes client lastModified`.
- [x] **Step 6:** Implement the Firebase service changes; update callers (`SyncService`, `shared_bucket_list_screen.dart` shows an error/empty state on stream error instead of spinning).
- [x] **Step 7:** Run all tests → PASS.
- [x] **Step 8:** Commit `feat(sync): pure reconcile plan and error-propagating firebase service`.

### Task 7: SyncService — local-first writes, offline-safe push

**Files:**
- Modify: `lib/services/sync_service.dart` (rewrite internals; keep the public method names used by the ViewModel/repository), `lib/viewmodels/bucket_list_view_model.dart` (remove `forceSyncItem` fallback in `updateBucketListItem`)
- Test: `test/services/sync_service_test.dart` (fake `FirebaseServiceInterface` + real `LocalStorageService` on mock prefs)

**Interfaces:**
- Consumes: `reconcile` (Task 6), `migrateIfNeeded`, `removeAccountItems` (Task 5), `localOnly` (Task 4).
- Produces: `bool canBackup` = signed in, not anonymous, and backup notice not pending for this uid (`prefs['backup_notice_shown_<uid>'] == true` or no pre-migration unshared local items for `<uid>`); `Future<void> syncNow()` (runs reconcile and applies the plan; never throws; failures leave items `isSyncedWithFirebase: false`); `Future<int> unsyncedAccountItemCount()`; `Future<void> clearAccountData()` (calls `removeAccountItems`).
- Behaviour: `add/update` set `lastModified: DateTime.now().toUtc()`, `isSyncedWithFirebase: false`, `localOnly: currentUser == null || currentUser.isAnonymous || userChoseDeviceOnly` (default backed up for account users). `setDeviceOnly(item, bool)`: false→true sets `localOnly: true, shareable: false, userId: 'local'` and, if `hasRemoteCopy`, `removeFromBackup: true` (reconcile deletes the remote doc and image in one batch, then clears `removeFromBackup` and `hasRemoteCopy`); true→false clears `removeFromBackup` (if it's still pending, nothing remote is deleted), rewrites `userId: currentUser.uid`, sets `localOnly: false, isSyncedWithFirebase: false`, saves locally, and pushes (account users only). After local save, if `canBackup && !item.localOnly`, push **without awaiting in the caller's path** (`unawaited(_push(item))`, which marks synced on success and logs on failure). `delete`: if `hasRemoteCopy` → keep a local tombstone (`isDeleted: true, shareable: false, isSyncedWithFirebase: false`) and push the **tombstone** (not a hard delete) plus delete its image doc; else remove locally. The UI stream filters `isDeleted`. Run `syncNow()` on: start-up after migration, auth change to an account user, connectivity regained (**wire a new `connectivity_plus` listener** — not yet imported in `SyncService`), and pull-to-refresh. Add `Future<int> restoreFromBackup()` (manual restorePlan; returns the number of items added) and a "Restore from backup" action on the profile screen. Remove the in-memory `_deletedItemIds` and `forceSyncItem`.

- [x] **Step 1: Write failing tests:** `add while offline saves locally immediately` (fake upsert never completes; `await add` returns and item is in local storage); `anonymous user's item is localOnly and never pushed`; `item created anonymously stays local-only after account link or sign-in until the user backs it up, and setDeviceOnly(false) rewrites userId and pushes` (both same-uid link and different-uid sign-in); `switching to device-only deletes remote doc and image`; `offline switch to device-only followed by local delete still removes the remote copy on reconnect`; `offline edit of backed-up item then delete still tombstones remote` (hasRemoteCopy, not isSyncedWithFirebase, decides); `restore runs at sign-in on a device with only device-only items`; `delete of synced item leaves tombstone with shareable=false until remote tombstone succeeds`; `first reconcile after migration does not duplicate already-remote items`; `nothing is pushed before backup notice is acknowledged`.
- [x] **Step 2:** Run → FAIL.
- [x] **Step 3:** Implement.
- [x] **Step 4:** Run → PASS.
- [x] **Step 5:** Commit `feat(sync): local-first backup sync for account users`.

### Task 8: Auth flows — keep local-only data, safe sign-out, no consent overwrite (#10, #11, #12, #23)

**Files:**
- Modify: `lib/services/auth_service_impl.dart:225-275, 308-319`, `lib/providers/auth_provider.dart:60-75, 185-195`, `lib/providers/user_provider.dart:34-55`, `lib/main.dart:123-135, 190-199`, `lib/screens/profile_screen.dart:85-100`, `lib/screens/signup_screen.dart:48-53`
- Test: `test/providers/auth_provider_test.dart`

**Interfaces:**
- Consumes: `SyncService.syncNow`, `unsyncedAccountItemCount`, `clearAccountData` (Task 7). Wire `SyncService` into `AuthProvider` in `main.dart`.
- Produces: `AuthProvider.signOut()` — tries `syncNow()` (never blocks on failure), turns every still-unsynced account item into a **new Device-only copy** (new UUID, `userId: 'local'`, `localOnly: true, shareable: false, hasRemoteCopy: false, removeFromBackup: false`) so the cloud keeps its last backed-up version and nothing remote is ever deleted by sign-out, signs out (without blocking on offline anonymous re-auth retries in `AuthServiceImpl.signOut()`), clears `UserProvider`, then calls `clearAccountData()` (Device-only items stay). No confirmation dialog.

- [x] **Step 1: Write failing tests:** `signOut turns pending items into device-only and unshared`; `signOut clears backed-up items but keeps device-only items`; `profile fallback uses merge and does not reset consent` (fake Firestore `get` throws → `set` called with `SetOptions(merge: true)` and no `privacyConsent` key, tested for both `AuthProvider` and `UserProvider`).
- [x] **Step 2:** Run → FAIL.
- [x] **Step 3:** Implement. In `signUpWithEmailPassword`, on `email-already-in-use` from `linkWithCredential` **do not sign out**; rethrow so `SignupScreen` shows "This email already has an account. Sign in instead — items on this device stay here." (not raw `e.toString()`). Sign-in to an existing account from anonymous is the normal `signInWithEmailPassword` (local items are already `localOnly`). In both `auth_provider.dart` and `user_provider.dart` fallback writes, use `SetOptions(merge: true)` and only write identity fields (never overwrite `privacyConsent`). In `main.dart` `AuthWrapper`, reload `UserProvider` whenever `userModel?.uid != authProvider.userId`. In `AuthServiceImpl.signOut()`, fire-and-forget `_ensureAuthenticated()` (or don't retry offline) so offline sign-out completes immediately. After sign-out, if any items were turned Device-only, show a snackbar: "N dreams weren't backed up and stay on this phone only."
- [x] **Step 4:** Run → PASS.
- [x] **Step 5:** Commit `fix(auth): keep device-only data and guard sign-out against data loss`.

### Task 9: UI — local-only badge, sharing rules, one-time backup notice

**Files:**
- Modify: `lib/mainScreen.dart` (list tile), `lib/viewItem.dart` (detail + share switch + input length limits), `lib/addBucket.dart` (share switch + input length limits), `lib/viewmodels/bucket_list_view_model.dart:193-230` (include `localOnly` & `isSyncedWithFirebase` in list equality checks), `lib/screens/qr_code_screen.dart` (block anonymous users), `lib/screens/shared_bucket_list_screen.dart` (block anonymous "My Shared" tab), `lib/screens/profile_screen.dart:340-345` (update sync copy to one-way backup), `lib/main.dart` or the home screen's first build (notice)
- Create: `lib/widgets/local_only_badge.dart`
- Test: `test/widgets/local_only_badge_test.dart`

**Interfaces:**
- Consumes: `BucketListItem.localOnly`, `SyncService.canBackup`.
- Produces: `LocalOnlyBadge` (chip with `Icons.phone_android` + text "On this device only", theme colours, `Semantics(label: 'Stored on this device only, not backed up')`).

- [x] **Step 1: Write failing widget test:** badge renders text and semantics label; renders nothing when `localOnly == false` (`LocalOnlyBadge(visible: false)` → `SizedBox.shrink`).
- [x] **Step 2:** Run → FAIL. **Step 3:** Implement the badge and place it on list tiles and the detail screen. Update `_areListsEqualSync` and `_areListsEqual` in `BucketListViewModel` to compare `localOnly` and `isSyncedWithFirebase` so toggling Device-only updates the UI immediately.
- [x] **Step 4:** Share switch: disabled with helper text "Sign in with an account to share" when the user is anonymous. Gate `QRCodeScreen` and the "My Shared" tab of `SharedBucketListScreen` on `!isAnonymous` (show sign-in prompt instead of generating a QR code for an anonymous UID). For an account user on a `localOnly` item, turning sharing on calls `setDeviceOnly(false)` first and shows "This dream is now backed up so others can see it." Add/edit screens get an account-user-only "Keep on this device only" switch (default off), turning it on for a shared item also turns sharing off, and enforce input limits matching Task 10 rules (`maxLength: 200` for title, `2000` for details, `20` tags). Main screen: a "Back up" action on Device-only items, plus a multi-select "Back up selected". Rewrite the share dialog copy: "Anyone with your share code can see this dream, including its photo." Update `profile_screen.dart:340-345` copy to describe one-way backup rather than cross-device synchronization.
- [x] **Step 5:** Backup notice: on first launch where the user is a signed-in non-anonymous account, `backup_notice_shown_<uid> != true`, **and** the device holds pre-migration unshared local items for that uid (new accounts with no existing items skip the notice and set `backup_notice_shown_<uid> = true`), show a non-dismissible dialog. Title: "Back up your dreams?" Body: "Backed-up dreams can be restored on a new phone. Dreams kept on this device only are lost if you lose the phone." Buttons: "Back up all" (primary) and "Keep private ones on this device" (the second marks every unshared account item `localOnly: true`). Either button sets `backup_notice_shown_<uid> = true` and calls `syncNow()`. Test: `notice keep-private option marks unshared items device-only`.
- [ ] **Step 6:** Run tests → PASS. Manual check on device: anonymous → create item → sign up → item shows badge, is not in Firestore.
- [x] **Step 7:** Commit `feat(ui): device-only badge, share rules and backup notice`.

---

## Phase C — Server enforcement & CI (branch `feat/rules-ci`)

### Task 10: Firestore rules, indexes, emulator tests (#7, #8, #9) — **DONE (merged 6790c03)**

> **Progress (2026-12-01):** Decision 11 is implemented — `firestore.rules` blocks non-owner `list` on `bucket_list_items`, checks `isSharedItem(itemId)` via `get()` on `item_images`, and adds `shares/{ownerUid}` (`itemIds <= 500`); the Flutter app and `test/shared_items_test.dart` now load shared dreams by ID from `shares/{ownerUid}`. Remaining: add non-anonymous write checks, `isDeleted == false` on shared `get`, `validItem()` field/length validation, and the 700 KB image size cap in `firestore.rules`; delete stale `firebase-rules.json`; add the `firebase-tests/` emulator test suite.

**Files:**
- Create: `firebase.json` (restore from `git show 4d9bea5^:firebase.json` and add `"emulators": {"firestore": {"port": 8080}}`), `firebase-tests/package.json`, `firebase-tests/rules.test.ts`
- Modify: `firestore.rules`, `firestore.indexes.json`
- Delete: `firebase-rules.json` (stale duplicate — confirm it is not deployed anywhere first)

**Interfaces:**
- Produces rules for `bucket_list_items/{id}`:
  - list: owner only (`resource.data.userId == request.auth.uid`). Nobody else can query.
  - get: `request.auth != null` and (owner **or** `resource.data.shareable == true && resource.data.isDeleted == false`).
- Rules for `shares/{ownerUid}` (`itemIds`: list ≤ 500 strings, `lastModified`): get by any signed-in user, no list, write only by `ownerUid`, non-anonymous. `SyncService` rewrites it whenever an item's `shareable` or deletion changes. The viewer screen reads it, then `get`s each item. Remove `getAllSharedBucketListItems` and the shared-items queries from the repository, service and interfaces.
  - create: `request.auth.uid == request.resource.data.userId` and the user is not anonymous (`request.auth.token.firebase.sign_in_provider != 'anonymous'`) and `validItem(request.resource.data)`.
  - update: owner of existing doc, non-anonymous, `request.resource.data.userId == resource.data.userId`, `validItem(...)`.
  - delete: owner, non-anonymous.
  - `validItem(d)`: `d.keys().hasOnly(...)` ⊆ the 11 existing fields and `d.keys().hasAll(['userId', 'item', 'complete', 'shareable', 'isDeleted'])`; `item` string 1..200; `details` string|null ≤ 2000; `price` number|null ≥ 0; `tags` list ≤ 20; `complete/shareable/isDeleted` bool; `image` string|null ≤ 500; `lastModified`/`timestamp` timestamp (if present).
- Rules for `item_images/{itemId}` (used by Task 12; reconcile field names with Task 0's `CloudImageService` first):
  - get: `request.auth != null` and (owner `resource.data.userId == request.auth.uid` **or** (`exists(/databases/$(database)/documents/bucket_list_items/$(itemId))` && `get(...).data.shareable == true && get(...).data.isDeleted == false`)). list: owner only. Drop the mirrored `shareable` field from new writes.
  - create: `request.auth.uid == request.resource.data.userId`, non-anonymous, `request.resource.data.data.size() <= 716800`, keys ⊆ `[userId, shareable, data, contentType, sizeBytes, lastModified]`.
  - update: owner (`resource.data.userId == request.auth.uid`), non-anonymous, `request.resource.data.userId == resource.data.userId`, same size & key checks.
  - delete: owner (`resource.data.userId == request.auth.uid`), non-anonymous.
- `users/{uid}`: unchanged owner-only.
- Indexes: already deployed (4 composites on `bucket_list_items`); keep them, add none unless a new query needs one.

- [x] **Step 0: Sync repo with production.** Live project (checked 2026-11-28): Spark plan, no Storage bucket. Deployed rules differ from the repo: they already use `shareable` and add an `item_images` collection (readable by **any** signed-in user — a private-photo leak to close here). Deployed indexes already cover every current query. Run `npx firebase-tools firestore:indexes --project bucketlist-dreams > firestore.indexes.json` and copy the deployed rules into `firestore.rules`, commit `chore(firestore): sync rules and indexes with production`, then make the changes below against that baseline.
- [x] **Step 1: Write failing rules tests** (vitest + `@firebase/rules-unit-testing`): `owner can create and read own item`; `anonymous user cannot create item`; `non-owner cannot read private item`; `non-owner cannot read deleted shareable item`; `signed-in non-owner can read shareable item`; `owner cannot change userId on update`; `rejects unknown field`; `rejects missing required fields`; `rejects item longer than 200 chars`; `image doc over 700 KB rejected`; `owner can delete own image doc`; `unauthenticated user cannot read shareable image`; `non-owner can read image of shareable item only`; `non-owner cannot list shareable items`; `non-owner can get shared item by id`; `signed-in user can get shares doc but not list shares`; `image readable only while its item is shared`.
- [x] **Step 2:** `cd firebase-tests && npx firebase-tools emulators:exec --only firestore "npx vitest run"` → FAIL on current rules.
- [x] **Step 3:** Write the rules and index.
- [x] **Step 4:** Re-run → PASS.
- [x] **Step 5:** Commit `feat(firestore): enforce ownership, sharing and field validation in rules`. **Do not deploy** — the owner deploys after review (`npx firebase-tools deploy --only firestore`), and must deploy rules only together with the app release of Phase B (old clients write `lastModified` via server time, which still passes).

### Task 11: GitHub Actions CI — **PARTIAL (`5c34adc`, PR #3)**

> **Progress (2026-12-01):** `.github/workflows/ci.yml` is live and runs the **flutter** job (`pub get`, `dart format --output=none --set-exit-if-changed lib test`, `flutter analyze --no-fatal-infos`, `flutter test`). Remaining: add the **rules** emulator job once Task 10's `firebase-tests/` suite lands, and drop `--no-fatal-infos` after legacy analyzer infos are cleaned up.

**Files:**
- Create: `.github/workflows/ci.yml`

- [x] **Step 1:** Two jobs on `push` and `pull_request`: **flutter** (`subosito/flutter-action@v2` pinned to the stable version used locally; `flutter pub get`; create an empty `.env` because `pubspec.yaml` lists it as an asset; `dart format --set-exit-if-changed lib test`; `flutter analyze`; `flutter test`) and **rules** (Node 20, Java 21 for the emulator, `npm ci` in `firebase-tests`, the emulator command from Task 10).
- [ ] **Step 2:** Push the branch; both jobs green.
- [x] **Step 3:** Commit `ci: flutter checks and firestore rules tests on emulator`.

---

## Phase D — Images in Firestore (branch `feat/firestore-images`)

### Task 12: Firestore image store — **DONE (merged 6790c03)**

> **Progress (2026-12-01):** Implemented as `CloudImageService` (`lib/services/cloud_image_service.dart`, marker `firestore-image:<itemId>/<version>`, wired into `SyncService` and `UniversalImage`, with `test/cloud_image_service_test.dart`). Remaining vs. spec: lower `maxBytes` from `900 KB` to `700 KB` (`716800`) to align with Task 10 rules, remove the legacy `PreferencesService.getPhotoConsent()` gate (if replacing it with the Phase B backup consent), delete item + image in a single `WriteBatch`, show the oversize-photo snackbar in UI, and add `fake_cloud_firestore` upload/download tests.

**Files:**
- Create: `lib/services/image_store_service.dart`
- Modify: `lib/utils/image_picker_helper.dart:238-241` (`maxWidth: 1024, maxHeight: 1024, imageQuality: 70`), `lib/widgets/universal_image.dart`, `lib/services/sync_service.dart` (push/pull image alongside item)
- Test: `test/services/image_store_service_test.dart` (fake_cloud_firestore)

**Interfaces:**
- Produces:
  ```dart
  class ImageStoreService {
    static const int maxBytes = 716800; // 700 KB
    static String refFor(String itemId, {String? version}) =>
        version == null ? 'fsimg://$itemId' : 'fsimg://$itemId?v=$version';
    static bool isRef(String? image) => image?.startsWith('fsimg://') ?? false;
    Future<ImageUploadResult> upload({required String itemId, required String userId, required bool shareable, required File file});
    Future<File?> downloadToCache(String ref); // parses itemId & version, writes <appDocs>/images/<itemId>_<version>.jpg (or invalidates on version change), memoizes in-flight/completed Futures in memory, returns null on error/permission-denied
    Future<void> delete(String itemId);
  }
  enum ImageUploadResult { uploaded, tooLarge, failed }
  ```
  Doc `item_images/{itemId}`: `userId`, `shareable`, `data` (`Blob`), `contentType` `'image/jpeg'`, `sizeBytes`, `lastModified`.
- Sync integration: locally `item.image` stays a **local file path** on the owner's device; track the last-uploaded local path/hash per item so pushing an item only uploads the image when it changed or has not yet been uploaded (never re-upload 200–700 KB on title/checkbox edits), writing `image: refFor(id, version: hash)` to the Firestore doc; when pulling a remote item whose `image` is a ref, `downloadToCache` and store the local path. Image read access follows the item doc via rules, so changing `shareable` touches nothing on the image doc. Deleting an item, or switching it to Device-only, deletes the item doc and image doc in **one `WriteBatch`**. Device-only items keep the image as a local file only. Convert `UniversalImage` to a `StatefulWidget` (or rely on `ImageStoreService`'s in-memory Future cache) so resolving `fsimg://` never re-triggers Firestore reads on widget rebuilds, while keeping `http(s)` URLs and local paths working as today.

- [x] **Step 1: Write failing tests:** `upload stores blob with owner and shareable`; `oversize image is rejected without throwing` (→ `ImageUploadResult.tooLarge`, nothing written); `downloadToCache returns null on missing doc`; `refFor/isRef round-trip with version`; `unchanged local image is not re-uploaded on item edit`.
- [x] **Step 2:** Run → FAIL. **Step 3:** Implement. **Step 4:** Run → PASS.
- [x] **Step 5:** Wire into sync and `UniversalImage`; on `tooLarge`, the item still syncs without an image ref and the UI shows a snackbar "Photo is too large to back up; it stays on this device."
- [x] **Step 6:** Commit `feat(images): store compressed item photos in Firestore`.

### Task 13: Remove Imgur (#14, #25) — **DONE (code, `c5ea816`)**

**Files:**
- Delete: `lib/utils/image_upload.dart`
- Modify: `lib/services/local_image_service.dart:70-154`, `lib/utils/image_picker_helper.dart:170-280`, `lib/screens/shared_bucket_list_screen.dart:213-233` (remove `_prepareItemForSharing` / `convertLocalToNetworkImage`), `lib/addBucket.dart:244-265`, `lib/viewItem.dart:225-240`, `lib/screens/profile_screen.dart:185-220` (photo-storage consent section), `lib/models/user_model.dart` (leave the consent field readable for backward compatibility; stop writing/using it)

- [x] **Step 1:** Remove every `ImageUploader` call and the Imgur consent gate; photos attach locally for every user, and upload happens only through Task 12's sync path. *(`lib/utils/image_upload.dart` deleted in `c5ea816`; note `PreferencesService.getPhotoConsent()` still gates Firestore cloud photos if you want to keep or drop it during Task 12/Phase B.)*
- [x] **Step 2:** `grep -rn "imgur\|ImageUploader" lib` → no matches; `flutter test` green. *(Verified 2026-12-01: 0 matches, 14/14 tests passing.)*
- [x] **Step 3:** Commit `refactor(images): remove Imgur upload and its consent gate`. *(Landed in `c5ea816`.)*
- [ ] **Step 4 (owner):** Revoke the Imgur client in the Imgur dashboard — the secret remains in git history.

---

## Phase E — Android store compliance (branch `feat/store-compliance`)

### Task 14: UMP consent before ads (#4) → **superseded by Milestone 1, Task R5** (google_mobile_ads 9 interface)

**Files:**
- Modify: `lib/services/ad_service.dart`, `lib/main.dart:107-111` (stop awaiting `AdService.getInstance()` before `runApp`; trigger `initialize()` after first frame), `lib/screens/privacy_security_screen.dart`
- Test: `test/services/ad_service_test.dart`

**Interfaces:**
- Produces: `Future<void> AdService.initialize()` — `ConsentInformation.instance.requestConsentInfoUpdate(ConsentRequestParameters(), ...)` → `ConsentForm.loadAndShowConsentFormIfRequired` → only if `await ConsentInformation.instance.canRequestAds()` call `MobileAds.instance.initialize()`; `ValueListenable<bool> get adsEnabledListenable` (plus `bool get adsEnabled`). All ad widgets listen to `adsEnabledListenable` and render `SizedBox.shrink()` when `!adsEnabled`, rebuilding automatically once consent succeeds. Never awaited before `runApp`. `Future<void> showPrivacyOptions()` wraps `ConsentForm.showPrivacyOptionsForm`, shown as a "Ad privacy choices" tile in the privacy screen when `getPrivacyOptionsRequirementStatus() == required`.

- [x] **Step 1: Write failing test** `ads stay disabled when consent cannot request ads` (inject a consent gateway fake: `abstract class ConsentGateway { Future<bool> gatherConsent(); Future<bool> canRequestAds(); }`).
- [x] **Step 2:** Run → FAIL. **Step 3:** Implement with the gateway seam. **Step 4:** Run → PASS.
- [x] **Step 5 (owner):** Create the GDPR message in AdMob → Privacy & messaging.
- [x] **Step 6:** Commit `feat(ads): gather UMP consent before loading ads`.

### Task 15: Ad labels and dark mode (#15, #36)

**Files:**
- Modify: `lib/widgets/native_ad_item_widget.dart`, `lib/widgets/list_tile_ad_widget.dart`, `lib/widgets/medium_rectangle_ad_widget.dart:188`, `android/app/src/main/res/layout/list_tile_native_ad.xml`, `medium_rectangle_native_ad.xml`, `android/app/src/main/kotlin/com/hcmmedia/bucketlist/NativeAdFactoryImpl.kt`

- [x] **Step 1:** Add a visible "Ad" badge (TextView `@+id/ad_attribution`, 12sp bold, high-contrast background) at the top-left of both native layouts; make the in-list ad card visually distinct from item cards (outlined, no item shadow). Pass background/text colours from the Flutter theme via `customOptions` (`isDark`) and apply them in `NativeAdFactoryImpl.kt` instead of hard-coded `#FFFFFF`/`#000000`.
- [ ] **Step 2:** Manual check with test ads in light and dark theme; screenshot both.
- [x] **Step 3:** Commit `fix(ads): label native ads and follow app theme`.

### Task 16: In-app account deletion (#16) → **pre-Phase-B version in Milestone 1, Task R6**; after Phase B, rework the local part to mark items `localOnly` as specified here

**Files:**
- Modify: `lib/services/interfaces/auth_service_interface.dart`, `lib/services/auth_service_impl.dart`, `lib/providers/user_provider.dart`, `lib/screens/profile_screen.dart`
- Delete: `lib/services/auth_service.dart` (dead duplicate)
- Test: `test/services/account_deletion_test.dart`

**Interfaces:**
- Produces: `Future<void> deleteAccount({required String password})` — reauthenticate with `EmailAuthProvider.credential`; chunk-delete all `bucket_list_items` and `item_images` where `userId == uid` and `users/{uid}` in Firestore `WriteBatch` chunks of ≤ 400 ops (to stay under Firestore's 500-op batch limit); `currentUser.delete()`; clear `UserProvider`; then mark every local item `localOnly: true, shareable: false, isSyncedWithFirebase: false` (they become unshared Device-only items of the new anonymous session), or delete them all locally **plus every local photo file under `<appDocs>/images/`** if the user ticked "Also delete from this device" (default off). Also delete `shares/{uid}`. On `requires-recent-login`/wrong password → typed error shown in the dialog.

- [x] **Step 1: Write failing test** `deleteAccount removes all user docs across multiple batches and keeps local items as unshared device-only`; `deleteAccount with delete-local option clears device` (fake Firestore + firebase_auth_mocks).
- [x] **Step 2:** Run → FAIL. **Step 3:** Implement + profile screen "Delete account" (destructive colour from theme) → confirm dialog with password field and the text "This permanently deletes your account and all backed-up dreams. Your dreams stay on this phone unless you tick the box below." plus a checkbox "Also delete from this device" (unchecked). **Step 4:** Run → PASS.
- [ ] **Step 5 (owner):** Add the account-deletion URL/instructions in Play Console → Data safety.
- [x] **Step 6:** Commit `feat(account): in-app account deletion`.

### Task 17: Privacy policy, honest privacy screen, permissions (#17, #18, #19, #26) → **Steps 1–3 done in Milestone 1 (R1, R7, R8)**; only the empty-file deletions remain

**Files:**
- Modify: `lib/screens/privacy_security_screen.dart`, `lib/screens/signup_screen.dart`, `android/app/src/main/AndroidManifest.xml:2-5`, `lib/utils/image_picker_helper.dart:14-70`, `lib/providers/auth_provider.dart:248-254`
- Create: `lib/constants/app_links.dart` (`const privacyPolicyUrl = '<OWNER SUPPLIES>';`)
- Delete: empty files `lib/screens/privacy_policy_screen.dart`, `initial_consent_screen.dart`, `privacy_consent_screen.dart`, `settings_screen.dart`, `lib/models/privacy_settings.dart`, `lib/services/privacy_settings_service.dart`, `lib/services/data_sharing_service.dart` (verify each is empty and unreferenced first)

- [x] **Step 1:** Remove the Analytics and Third-Party Sharing switches and `canShareWithThirdParties`/`canCollectAnalytics` (never read). Replace copy with facts: data stored on device in app storage (not encrypted); account items backed up to Google Firebase; shared items visible to anyone with your share code; ads by Google AdMob with your consent choice. Add tiles "Privacy policy" (opens `privacyPolicyUrl` via `url_launcher`, external browser mode) and "Ad privacy choices" (Task 14).
- [x] **Step 2:** *(Done in Milestone 1, Task R1.)* Remove both `READ_MEDIA_IMAGES` and `READ_EXTERNAL_STORAGE` from the manifest and remove both `Permission.photos` and `Permission.storage` requests for gallery picks (`image_picker` uses the Android Photo Picker / `ACTION_GET_CONTENT` without storage permissions). Keep the camera permission flow.
- [x] **Step 3:** Link the privacy policy from `lib/screens/signup_screen.dart` ("By creating an account you agree to the Privacy Policy").
- [ ] **Step 4:** `flutter analyze` and `flutter test` green; manual gallery pick on Android 13+ works without a permission prompt.
- [x] **Step 5:** Commit `fix(privacy): truthful privacy screen, policy link, drop media permission`.

### Task 18: Support (donate) via Google Play Billing — **DEFERRED**

**Files:**
- Modify: `pubspec.yaml` (add `in_app_purchase`), `lib/main.dart` (provide `SupportService` at app startup), `lib/screens/profile_screen.dart` (entry tile)
- Create: `lib/services/support_service.dart`, `lib/screens/support_screen.dart`
- Test: `test/services/support_service_test.dart`

**Interfaces:**
- Produces: `class SupportService { static const productIds = {'support_small', 'support_medium', 'support_large'}; Future<List<ProductDetails>> loadProducts(); Future<void> buy(ProductDetails p); Stream<SupportPurchaseState> get states; }` with `enum SupportPurchaseState { idle, pending, thanked, failed, unavailable }`. Products are **consumables** (`buyConsumable(autoConsume: true)`); every purchase is completed (`completePurchase`). Provide `SupportService` in `MultiProvider` in `main.dart` so its `purchaseStream` subscription stays active across app restarts and completes pending/interrupted purchases (avoiding 3-day auto-refunds). Gives no features — it is a tip. Store-unavailable → `unavailable` and the screen says "Support isn't available on this device."
- Wrap `InAppPurchase` behind `abstract class BillingGateway` for the test.

- [ ] **Step 1: Write failing tests:** `unavailable store yields unavailable state`; `purchased update is completed and yields thanked`; `error update yields failed`.
- [ ] **Step 2:** Run → FAIL. **Step 3:** Implement service + screen (price labels from `ProductDetails.price`, never hard-coded). **Step 4:** Run → PASS.
- [ ] **Step 5 (owner):** Create the three in-app products in Play Console and test with a license-tester account on the internal track.
- [ ] **Step 6:** Commit `feat(support): tip the developer via Google Play Billing`.

---

## Phase F — Sharing safety & cleanup (branch `chore/cleanup`)

### Task 19: QR validation and scanner lifecycle (#27, #29, #30)

**Files:**
- Create: `lib/utils/share_code.dart`
- Modify: `lib/screens/qr_scanner_screen.dart:36-42, 95-105`, `lib/screens/shared_bucket_list_screen.dart:60-70, 125-170`, `lib/utils/qr_scanner_util.dart`
- Test: `test/utils/share_code_test.dart`

**Interfaces:**
- Produces: `bool isValidShareCode(String? raw)` — trimmed, matches `^[A-Za-z0-9_-]{20,128}$`.

- [x] **Step 1: Write failing tests:** accepts a 28-char Firebase uid; rejects `https://evil.example`, empty, 2 KB of text, whitespace-only.
- [x] **Step 2:** Run → FAIL. **Step 3:** Implement; scanner and manual entry call it and show "That isn't a DreamBucket share code" on failure; never echo the raw value. **Step 4:** Run → PASS.
- [x] **Step 5:** Scanner: on resume call `controller.start()` on the existing controller instead of creating a new one. `qr_scanner_util.dart`: make the ML Kit scanner an instance owned by the screen (created in `initState`, closed in `dispose`), not a closed `static final`.
- [x] **Step 6:** Commit `fix(qr): validate share codes and fix scanner lifecycle`.

### Task 20: Remove dead weight and secrets from the build (#13, #33, #34, #35, #37, #38) — **DONE (merged 6790c03)**

> **Progress (2026-12-01):** Release signing moved out of Gradle into gitignored `android/key.properties` and documented in `README.md` (`c5ea816`); Android Gradle toolchain upgraded for Flutter 3.50.1 (`f8654a0`) and 16 KB page-size support verified (`mobile_scanner ^7.5.0`, `1.0.1+9`). Remaining: drop `play-services-ads:20.4.0`, the 5 `text-recognition*` lines, and `google_mlkit_text_recognition`; delete dead files (`NativeAdFactoryImplementation.java`, `selected`, `loader_demo_screen.dart`, `loader_demo.dart`); simplify App Check startup loop; fix email validator + add `email_validation_test.dart`; add `RELEASE_NOTES` for the release.

**Files:**
- Modify: `android/app/build.gradle.kts` (drop `play-services-ads:20.4.0` and the 5 `text-recognition*` lines; signing reads `android/key.properties`), `pubspec.yaml` (drop `google_mlkit_text_recognition`; declare `uuid` and `http` if still imported), `.gitignore` (`android/key.properties`), `lib/services/app_check_service_impl.dart:80-103` + `lib/main.dart` (activate App Check once, no forced refresh loop before `runApp`), `lib/services/auth_service_impl.dart:128-145` (email check: `^[^@\s]+@[^@\s]+\.[^@\s]+$`, Firebase is the real validator)
- Delete: `android/app/src/main/java/com/example/bucketlist/NativeAdFactoryImplementation.java`, `selected`, `lib/screens/loader_demo_screen.dart`, `lib/widgets/loader_demo.dart` (confirm no references)
- Modify: `README.md` (setup: `.env`, `key.properties`, emulator tests, permissions, Android-only), `RELEASE_NOTES` for the new version
- Test: `test/services/email_validation_test.dart` — accepts `a+b@x.de`, `me@sub.example.co.uk`; rejects `no-at`, `a@b`.

- [x] **Step 1:** Write the email test → FAIL. **Step 2:** Fix validator → PASS.
- [x] **Step 3:** Apply the removals; `flutter build apk --release` succeeds with `key.properties` present; compare APK size before/after.
- [ ] **Step 4 (owner):** Treat the old keystore password as compromised: if the upload key uses Play App Signing, request an upload-key reset in Play Console.
- [x] **Step 5:** Commit `chore: remove unused ML Kit, dead code and hard-coded signing passwords`.

---

## Release checklist (owner)

- [x] Before deploying the rules: account deletion must delete in batches of 20 (photoInUse lookup limit) — fixed in `cf73e6c`.

1. Bump `version:` in `pubspec.yaml`. *(Done for `1.0.1+9` interim release; bump again for Phase B/E.)*
2. Deploy rules + index (`npx firebase-tools deploy --only firestore`) on the same day the Phase B build reaches users. Blocking `list` on shared items breaks the shared-list screen in old app versions, so roll out the new rules only after most users have updated (check Play Console version stats), and let the new app write `shares/{uid}` first.
3. AdMob GDPR message published; Play Console Data safety updated (cloud backup, photos, account deletion, ads); privacy policy page live.
4. Internal-track test: upgrade from v1.0.0+7 with existing anonymous and account data (Review Focus 1), offline edit on two devices (2), sign-out offline (3).

---

## Phase G — Horizon UI Redesign (branch `feat/horizon-redesign`, after Phase B–F ships)

Detailed plan in [`2026-12-06-horizon-ui-redesign.md`](2026-12-06-horizon-ui-redesign.md) (based on the 10-screen Penpot `Screens` design). Preserve all Phase A–F hardening invariants and ship the Phase B–F release first.

- [ ] **Task G1:** Add optional `completedAt` (`Timestamp?`) and `currency` (`String?`) fields to `BucketListItem`, `FirebaseServiceImpl`, `firestore.rules` (`validItem`), and `lib/constants/currencies.dart` (rules deploy gate before/with Phase G release).
- [ ] **Task G2:** Bundle offline `Bricolage Grotesque` fonts, implement Horizon `AppTheme` + `DreamPalette`, and consolidate `ThemeProvider` to default to `ThemeMode.system`.
- [ ] **Task G3:** Build `DreamHorizon` (`CustomPainter`), `DreamStatusIndicator`, `CurrencyPickerSheet` (rollable wheel picker), and `ProfileAvatarButton` seam; update `LocalOnlyBadge`.
- [ ] **Task G4:** Refactor `Mainscreen` to single-root Home (`01`–`03`) with FAB `+`, direct Share button, expandable search, `10 Backup choice` bottom sheet, and Horizon-styled native ads; remove `salomon_bottom_bar`.
- [ ] **Task G5:** Restyle `04 Dream detail` and unified `05 Add dream` (rollable currency unit picker, `completedAt` toggle, `MediumRectangleAdWidget` kept below actions).
- [ ] **Task G6:** Restyle `06 My share code` and `07 Friend’s dreams` (read-only Horizon viewer, zero ads), preserving QR gallery import and manual entry.
- [ ] **Task G7:** Persist local `last_backup_at_<uid>` in `SyncService`; restyle `08 Profile and backup`, `09 Sign in`, `SignupScreen`, `ResetPasswordScreen`, and `PrivacySecurityScreen` (hosting `PhotoBackupTile`).
