# Store-Ready Release 1.0.1+10 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ship a functional, Play-deployable Android release (`1.0.1+10`) that clears the Play policy blockers and the data-loss/crash bugs, without the Phase B backup rewrite.

**Architecture:** A subset of the hardening plan, cut to what a release needs. Keep the current Provider → ViewModel → SyncService → (LocalStorageService, FirebaseServiceImpl) layering and the current "shareable controls upload" sync behaviour. Phase B (one-way backup, `localOnly`) stays the next release. The live Firestore rules (get-by-ID sharing via `shares/{uid}`, already deployed) don't change in this release.

**Tech Stack:** Flutter 3.50.1 / Dart ^3.7, provider, cloud_firestore 5, firebase_auth 5, google_mobile_ads ^9.2.0 (includes UMP), image_picker. New: `url_launcher` (Task 7), dev-only `fake_cloud_firestore` (Task 6).

**Spec:** `docs/superpowers/specs/2026-11-28-dreambucket-hardening-design.md` ("Store-compliance must-haves (Android)", decisions 6 and 9). Parent plan: `docs/superpowers/plans/2026-11-28-dreambucket-hardening.md` (task numbers `H-N` below refer to it). Owner decisions 2026-12-01: scope = store-ready; production track = `1.0.0+7`; no privacy-policy URL yet.

## Global Constraints

- Follow `AGENTS.md` in full: never discard local user data on a failed network/Firebase/App Check call; never log tokens, full uids, emails, item text or image paths.
- Android only. Don't touch iOS config.
- Don't change Firestore collection names, document fields or `firestore.rules` in this release.
- Version `1.0.1+10` (above every uploaded build; `+9` may sit on a testing track).
- New dependencies: `url_launcher` and dev-only `fake_cloud_firestore`. Remove `device_info_plus`. Nothing else.
- Every task ends with `dart format --output=none --set-exit-if-changed lib test` clean, `flutter analyze --no-fatal-infos` with 0 errors/warnings, `flutter test` green.
- Branch `release/1.0.1-10`, one commit per task, conventional-commit messages; merge to `main` via PR (CI must pass).
- Owner-supplied values (never invent): privacy-policy URL, account-deletion web URL, AdMob GDPR message.

## Review Focus

1. **A user deletes their account while items have cloud photos (`firestore-image:` markers).** Expect every photo to stay visible on the device afterwards. → Task 6 test `deletion keeps cloud photos as local files`.
2. **After account deletion, the new anonymous session holds items with the old uid.** Expect them unshared, not marked synced, and never re-uploaded under the dead uid. → Task 6 test `detachAllItems rewrites owner and unshares`.
3. **A viewer opens the list of an owner still on 1.0.0+7 (no `shares/{uid}` doc), or Firestore denies the read.** Expect a clear message ("nothing shared yet; the owner may need to update the app" / permission message), never an endless spinner, and no raw uid on screen. → Task 2 widget test `shared empty state explains outdated owner app`.
4. **The user declines ad consent, or the consent form fails offline.** Expect the app to start and work with no ads and no crash, and ads to appear later once consent allows. → Task 5 test `ads stay disabled when consent cannot request ads`.
5. **A user adds an item while the list is still loading on startup.** Expect the item saved, not silently dropped. → Task 4 tests `concurrent add and update both reach sync service` and `concurrent saves are not lost`.

---

### Task 1: Remove photo/storage permissions (H-0.5, Play blocker)

Follow `docs/superpowers/plans/2026-12-01-remove-read-media-images.md` Steps 1–3 exactly (it has the verified line numbers). Skip its Step 4 version bump and build; Task 8 does both.

**Files:**
- Modify: `android/app/src/main/AndroidManifest.xml:2-4`, `lib/utils/image_picker_helper.dart` (drop `_requestPhotoPermission` and the `device_info_plus` import), `pubspec.yaml` (drop `device_info_plus`)

- [ ] **Step 1:** Remove `READ_EXTERNAL_STORAGE` and `READ_MEDIA_IMAGES`; add `xmlns:tools` and `<uses-permission android:name="android.permission.READ_MEDIA_IMAGES" tools:node="remove" />`. Keep `CAMERA`.
- [ ] **Step 2:** Gallery picks call `ImagePicker().pickImage(source: ImageSource.gallery, ...)` with no permission request; camera keeps `_requestCameraPermission`.
- [ ] **Step 3:** `grep -rn "device_info_plus\|Permission.photos\|Permission.storage" lib test` → no matches; remove `device_info_plus` from `pubspec.yaml`; `flutter pub get`.
- [ ] **Step 4:** Format/analyze/test green.
- [ ] **Step 5:** Commit `fix(privacy): remove media permissions and use Android Photo Picker`.

### Task 2: Shared view: no ads, honest empty and error states (H-1)

**Files:**
- Modify: `lib/screens/shared_bucket_list_screen.dart` (`:249-280` ad interleaving, `:449` `MediumRectangleAdWidget`, `:216-241` states)
- Create: `lib/widgets/shared_empty_state.dart`
- Test: `test/widgets/shared_empty_state_test.dart`

**Interfaces:**
- Produces: `class SharedEmptyState extends StatelessWidget { const SharedEmptyState({super.key, required this.isOwnList}); }`

- [ ] **Step 1: Write failing widget tests:** `shared empty state explains outdated owner app`, with `isOwnList: false`, finds text `Nothing shared yet. If your friend shared dreams, they may need to update DreamBucket.`; `own empty state explains how to share`, with `isOwnList: true`, finds `You haven't shared any dreams yet. Turn on Share on a dream to show it here.`. Neither shows any uid.
- [ ] **Step 2:** Run `flutter test test/widgets/shared_empty_state_test.dart` → FAIL (file missing).
- [ ] **Step 3:** Implement the widget (theme colours, centred, scrollable for large text scale). In the screen: delete the ad interleaving and both ad widgets, so `ListView.builder` iterates `items` directly; remove the `AdService`/ad-widget imports. Replace the `'No shared items found for user ID: …'` text with `SharedEmptyState`. On `snapshot.hasError` show `Couldn't load shared dreams. Check your connection and try again.` with a retry button (`permission-denied` gets the same text, never the raw error).
- [ ] **Step 4:** Run tests → PASS; `grep -n "AdWidget\|AdService" lib/screens/shared_bucket_list_screen.dart` → no matches.
- [ ] **Step 5:** Commit `fix(sharing): remove ads from shared view and explain empty lists`.

### Task 3: Stop logging private data (H-2, trimmed)

**Files:**
- Modify: every `print(`/`debugPrint(` in `lib/` that includes a uid, email, item text, image path, token or raw Firebase error object

- [ ] **Step 1:** List candidates, i.e. every log line that interpolates a value: `grep -rnE "print\(.*\\$" lib`.
- [ ] **Step 2:** For each, either delete the log or replace it with `debugPrint` of a fixed message plus the error *type* (`e.runtimeType`) or Firebase code (`e.code`). `print` → `debugPrint` for every line touched. Project-wide `avoid_print` stays deferred to H-2.
- [ ] **Step 3:** Re-run the Step 1 grep → no matches; format/analyze/test green.
- [ ] **Step 4:** Commit `fix: stop logging uids, emails, item content and raw errors`.

### Task 4: Never drop a user write (H-3)

As specified in H-3 (Steps 1–5, including Step 3b's write queue). Tests: `test/viewmodels/bucket_list_view_model_test.dart` (`concurrent add and update both reach sync service`), `test/local_storage_service_test.dart` (`concurrent saves are not lost`, 20 unawaited saves → 20 stored).

**Interfaces:**
- Produces: every write in `LocalStorageService` runs through a private `Future<void> _enqueue(Future<void> Function() op)` chain (errors are rethrown to that caller and don't break the chain). Task 6 relies on it.

- [ ] **Step 1–5:** H-3 Steps 1–5. Commit `fix: never drop user writes while a fetch is running`.

### Task 5: UMP consent before ads (H-14)

**Files:**
- Modify: `lib/services/ad_service.dart`, `lib/main.dart:104-105` (stop awaiting `AdService.getInstance()`), `lib/mainScreen.dart:150`, `lib/widgets/list_tile_ad_widget.dart`, `lib/widgets/medium_rectangle_ad_widget.dart`, `lib/widgets/native_ad_widget.dart`, `lib/widgets/native_ad_item_widget.dart`, `lib/screens/privacy_security_screen.dart`
- Test: `test/services/ad_service_test.dart`

**Interfaces:**
- Produces in `ad_service.dart`:
  ```dart
  abstract class ConsentGateway {
    Future<void> gatherConsent();          // requestConsentInfoUpdate + loadAndShowConsentFormIfRequired; completes (never throws) on error
    Future<bool> canRequestAds();
    Future<bool> privacyOptionsRequired();
    Future<void> showPrivacyOptions();
  }
  class AdService {
    AdService({ConsentGateway? consent, Future<void> Function()? initializeAds}); // defaults: UMP gateway, MobileAds.instance.initialize
    ValueListenable<bool> get adsEnabled;  // false until consent allows and MobileAds initialised
    Future<void> initialize();             // idempotent; never throws
    Future<bool> privacyOptionsRequired();
    Future<void> showPrivacyOptions();
  }
  ```
  Replace the `getInstance()` singleton: `main.dart` creates one `AdService()`, provides it with `Provider.value`, and calls `initialize()` from `WidgetsBinding.instance.addPostFrameCallback` (not awaited before `runApp`). Ad widgets wrap their content in `ValueListenableBuilder(valueListenable: adService.adsEnabled, ...)` and render `SizedBox.shrink()` while false. `mainScreen.dart` interleaves ads only while `adsEnabled.value` is true.

- [ ] **Step 1: Write failing tests** (fake gateway): `ads stay disabled when consent cannot request ads` (`canRequestAds → false` ⇒ `adsEnabled.value == false`, `initializeAds` never called); `ads enable after consent` (`true` ⇒ `adsEnabled.value == true`, `initializeAds` called once even if `initialize()` runs twice); `consent failure does not throw` (`gatherConsent` throws ⇒ `initialize()` completes, ads stay disabled).
- [ ] **Step 2:** Run `flutter test test/services/ad_service_test.dart` → FAIL.
- [ ] **Step 3:** Implement. Privacy screen: an "Ad privacy choices" tile, shown only when `privacyOptionsRequired()` is true, calls `showPrivacyOptions()`.
- [ ] **Step 4:** Run → PASS; format/analyze/test green.
- [ ] **Step 5 (owner):** Publish a GDPR message in AdMob → Privacy & messaging for app `com.hcmmedia.bucketlist`.
- [ ] **Step 6:** Manual: debug build with `ConsentDebugSettings(debugGeography: DebugGeography.debugGeographyEea, testIdentifiers: [<device hash from logcat>])` (debug only, behind `kDebugMode`): form shows; "Do not consent" → app works, no ads; privacy tile reopens the form.
- [ ] **Step 7:** Commit `feat(ads): gather UMP consent before loading ads`.

### Task 6: In-app account deletion (H-16, adapted for pre-Phase-B data)

**Files:**
- Modify: `lib/services/interfaces/auth_service_interface.dart`, `lib/services/auth_service_impl.dart`, `lib/services/interfaces/local_storage_service_interface.dart`, `lib/services/local_storage_service.dart`, `lib/providers/auth_provider.dart`, `lib/screens/profile_screen.dart`, `pubspec.yaml` (dev: `fake_cloud_firestore`)
- Create: `lib/services/account_deletion.dart`
- Delete: `lib/services/auth_service.dart` (dead duplicate; 0 imports)
- Test: `test/services/account_deletion_test.dart`, `test/local_storage_service_test.dart` (extend)

**Interfaces:**
- Consumes: `LocalStorageService` write queue (Task 4); `CloudImageService.isCloudImage`, `CloudImageService().saveLocally(marker)`.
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
- `AuthProvider.deleteAccount({required String password})` runs, in order:
  1. Reauthenticate with `EmailAuthProvider.credential`.
  2. Replace every local item's `firestore-image:` marker with `await CloudImageService().saveLocally(marker)`. If one fails, abort and leave everything unchanged.
  3. `deleteCloudData` (while still signed in as the owner, since the rules check `auth.uid`).
  4. `currentUser.delete()`.
  5. `signInAnonymously()`.
  6. `detachAllItems(newUserId: <new anonymous uid>)`.
  7. Clear `UserProvider`.

  A failure in steps 1–3 leaves the account and the data intact and surfaces the typed error.

- [ ] **Step 1: Write failing tests:** `deleteCloudData removes only the user's docs across multiple batches` (fake Firestore with 450 own items + 2 foreign items + images + shares + users ⇒ only foreign docs remain); `detachAllItems rewrites owner and unshares` (3 items, one shareable+synced ⇒ all `userId == 'anon2'`, `shareable == false`, `isSyncedWithFirebase == false`, ids/text/images unchanged); `deletion keeps cloud photos as local files` (`localizeCloudImages` with a fake `saveLocally` returning `/local/<id>.jpg`: marker images are replaced, `http(s)` and local paths are untouched; a throwing `saveLocally` makes it throw).
- [ ] **Step 2:** Run → FAIL.
- [ ] **Step 3:** Implement. Profile screen: "Delete account" tile (theme `colorScheme.error`) visible only for non-anonymous users → dialog with password field and the text `This permanently deletes your account, your shared dreams and their photos from our servers. Your dreams stay on this phone.`; maps `AccountDeletionException.code` to messages (`Wrong password.`, `Please sign in again, then retry.`, `No connection. Nothing was deleted.`); shows progress while running.
- [ ] **Step 4:** Run → PASS; format/analyze/test green.
- [ ] **Step 5 (owner):** Publish an account-deletion web page (how to request deletion without the app) next to the privacy policy; enter its URL in Play Console → Data safety.
- [ ] **Step 6:** Commit `feat(account): in-app account deletion`.

### Task 7: Privacy policy link and truthful privacy screen (H-17, trimmed)

**Files:**
- Create: `lib/constants/app_links.dart`
- Modify: `pubspec.yaml` (add `url_launcher`), `lib/screens/privacy_security_screen.dart`, `lib/screens/signup_screen.dart`

**Interfaces:**
- Produces: `const String privacyPolicyUrl = 'TODO_OWNER_PRIVACY_URL';` and `bool get hasPrivacyPolicyUrl => privacyPolicyUrl.startsWith('https://');`

- [ ] **Step 1:** Privacy screen: remove the Analytics and Third-Party Sharing switches (never read). Replace the copy with: `Your dreams are stored on this phone. Dreams you share are copied to Google Firebase so people with your share code can see them, including their photos. Ads are provided by Google AdMob based on your consent choice.` Add a "Privacy policy" tile that opens `privacyPolicyUrl` with `launchUrl(..., mode: LaunchMode.externalApplication)`, shows a snackbar if it can't be opened, and is hidden while `!hasPrivacyPolicyUrl`.
- [ ] **Step 2:** Signup screen: the line `By creating an account you agree to the Privacy Policy`, with the link opening the same URL.
- [ ] **Step 3:** Format/analyze/test green.
- [ ] **Step 4:** Commit `fix(privacy): truthful privacy screen and policy link`.

### Task 8: Release gate

**Files:**
- Modify: `pubspec.yaml` (`version: 1.0.1+10`), `lib/constants/app_links.dart` (owner URL), `README.md` (permissions: camera only; account deletion), `RELEASE_NOTES_v1.0.1+10.md`

- [ ] **Step 1:** Owner supplies the privacy-policy URL; set it in `app_links.dart`. Gate: `grep -n TODO_OWNER lib` → no matches.
- [ ] **Step 2:** Bump the version; write release notes (user-facing: photo picker without permission, account deletion, ad consent, shared-list fixes).
- [ ] **Step 3:** `flutter build appbundle --release` → `√ Built build/app/outputs/bundle/release/app-release.aab`.
- [ ] **Step 4:** Merged manifest: `grep -E "READ_MEDIA|READ_EXTERNAL_STORAGE" build/app/intermediates/merged_manifest/release/*/AndroidManifest.xml` → no matches; `CAMERA` and `com.google.android.gms.permission.AD_ID` are present.
- [ ] **Step 5:** `keytool -printcert -jarfile build/app/outputs/bundle/release/app-release.aab` shows the upload certificate (valid from 2026-11-24).
- [ ] **Step 6:** Check 16 KB alignment: for each `lib/arm64-v8a/*.so` and `lib/x86_64/*.so` extracted from the AAB, `llvm-objdump -p <so> | grep LOAD` → every `align 2**14` or higher.
- [ ] **Step 7:** Upgrade test on the emulator: install `1.0.0+7` from Play (or an old build), create an anonymous item, an account item and a shared item with a photo, then install `+10` over it ⇒ every item and photo is still there, nothing is duplicated, and `shares/{uid}` exists after the first sync. Also check camera capture, gallery pick, sign-out/in, and account deletion on a throwaway account (Review Focus 1–2).
- [ ] **Step 8 (owner):** Firebase console → Project settings → Android app has the **Play app signing** SHA-256 (App Check / Play Integrity).
- [ ] **Step 9 (owner):** Upload to **Internal testing** first; install from Play and confirm App Check passes (sign-in works, items sync). Then Play Console: privacy policy URL on the store listing; Data safety (photos stored in Firebase, user ID, advertising ID, account deletion URL); Advertising ID declaration = yes; App content → Photo and video permissions cleared (no build ≤ 9 active on any track).
- [ ] **Step 10:** PR `release/1.0.1-10` → `main`, CI green, merge, `git tag -a v1.0.1+10`, push the tag.
- [ ] **Step 11 (owner):** Promote to production.
