# Remove `READ_MEDIA_IMAGES` & `READ_EXTERNAL_STORAGE` (Android Photo Picker Migration)

> **Status:** `URGENT / BREAKING` — Google Play Store Policy Blocker (2026-12-01)
> **Parent Plan:** `docs/superpowers/plans/2026-11-28-dreambucket-hardening.md` (promoted from Task 17 Step 2 → Phase A Task 0.5)
> **Branch:** `fix/remove-read-media-images`

## Problem & Why It's Urgent / Breaking

Google Play Console flags `App content → Photo and video permissions` because the app declares `android.permission.READ_MEDIA_IMAGES` (and `READ_EXTERNAL_STORAGE`).

1. **Google Play policy rejection risk:** Play's Photo and Video Permissions policy prohibits broad media access (`READ_MEDIA_IMAGES` / `READ_MEDIA_VIDEO`) for one-time or infrequent photo selection (such as attaching a photo to a bucket-list item). Apps must use the system **Android Photo Picker** instead.
2. **Stale Play Console declaration:** The existing declaration still references Imgur (*"upload a photo to Imgur (third party cloud storage)"*), which was already removed in `c5ea816`.
3. **Why it's breaking if done halfway:** Removing `READ_MEDIA_IMAGES` from `AndroidManifest.xml` **without** removing the runtime `Permission.photos` / `Permission.storage` check in `ImagePickerHelper` breaks gallery picking on Android (`permission.request()` always returns denied when the permission is not declared in the manifest). Both must change together.

## Audit Findings (Verified 2026-12-01)

- **Manifest merger blame (`manifest-merger-blame-release-report.txt`):** Both `READ_EXTERNAL_STORAGE` and `READ_MEDIA_IMAGES` originate **exclusively** from `android/app/src/main/AndroidManifest.xml:2-4`. No third-party plugin injects `READ_MEDIA_IMAGES` or `READ_MEDIA_VIDEO`.
- **Dart call sites:** `lib/utils/image_picker_helper.dart` is the **only** file requesting `Permission.photos` / `Permission.storage` (lines 10–66, 172–177) and the **only** file importing `device_info_plus` (line 5).
- **`image_picker` behavior:** `image_picker` (`1.1.2`, `image_picker_android 0.8.12+23`) natively invokes the Android Photo Picker (`ACTION_PICK_IMAGES` on Android 13+ / Play Services backport, `ACTION_GET_CONTENT` on older API levels) and requires **zero** storage or media permissions.
- **Camera flow:** `android.permission.CAMERA` and `_requestCameraPermission` stay intact (still required for taking photos and QR scanning).

## Implementation Plan

### Step 1 — Remove media/storage permissions from Android manifest
- **File:** `android/app/src/main/AndroidManifest.xml`
- Delete lines 2–4:
  - `<uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" android:maxSdkVersion="32" />`
  - `<uses-permission android:name="android.permission.READ_MEDIA_IMAGES" />`
- Keep `<uses-permission android:name="android.permission.CAMERA" />`.
- *(Optional defense-in-depth)* Add `xmlns:tools="http://schemas.android.com/tools"` on `<manifest>` and `<uses-permission android:name="android.permission.READ_MEDIA_IMAGES" tools:node="remove" />` so no future transitive dependency can re-introduce it silently.

### Step 2 — Remove gallery runtime permission gate in `ImagePickerHelper`
- **File:** `lib/utils/image_picker_helper.dart`
- Delete `_requestPhotoPermission` (lines 10–66) and the now-unused `package:device_info_plus/device_info_plus.dart` import (line 5).
- In `pickImage` (lines 171–191):
  - When `imageSource == ImageSource.gallery`: skip runtime permission requests completely and open `ImagePicker().pickImage(source: ImageSource.gallery, ...)` directly (Android Photo Picker handles access per selected photo).
  - When `imageSource == ImageSource.camera`: keep `_requestCameraPermission(context)` and the existing denied-permission snackbar + settings dialog.
- Confirm no other Dart file references `Permission.photos` or `Permission.storage`.

### Step 3 — Clean up unused `device_info_plus` dependency (recommended)
- **Files:** `pubspec.yaml`, `android/build.gradle.kts`
- Verify `grep -rn "device_info_plus" lib test` returns zero matches after Step 2.
- Remove `device_info_plus` from `pubspec.yaml` and run `flutter pub get`.
  - **Side benefit:** Also eliminates one of the two remaining Kotlin Gradle Plugin (KGP) deprecation warnings and the `compileSdk 33` plugin override needed for `device_info_plus`.

### Step 4 — Verification & tests
- [ ] `dart format --output=none --set-exit-if-changed lib test` passes.
- [ ] `flutter analyze --no-fatal-infos` passes with 0 errors/warnings.
- [ ] `flutter test` passes (`14/14`+ green).
- [ ] Bump `pubspec.yaml` version (`1.0.1+10`) and build release bundle (`flutter build appbundle --release`).
- [ ] Verify merged release manifest (`build/app/intermediates/merged_manifest/release/.../AndroidManifest.xml`) contains **zero** `READ_MEDIA_IMAGES`, `READ_MEDIA_VIDEO`, or `READ_EXTERNAL_STORAGE` entries (only `CAMERA` remains).
- [ ] Re-verify 16 KB ELF alignment on all 64-bit `.so` files in `app-release.aab` and `jarsigner -verify`.
- [ ] Manual device test (Android 13+ and, if available, Android ≤ 12):
  - Pick from **Gallery** → opens Android Photo Picker with **no** broad media permission prompt, saves & displays photo cleanly.
  - Take photo with **Camera** → prompts for camera permission only on first use; denying keeps the rest of the app usable.

### Step 5 — Google Play Console remediation (owner)
1. Upload the new `app-release.aab` (`1.0.1 (10)`) to **all active tracks** (Internal testing, Closed/Open testing if active, and Production).
   - **Important:** Play Console keeps the `Photo and video permissions` requirement active as long as *any* active track still serves an older bundle declaring `READ_MEDIA_IMAGES`. Supersede or pause/deactivate any old test tracks containing builds `<= 9`.
2. Return to **Policy and programs → App content → Photo and video permissions** and verify the `READ_MEDIA_IMAGES` declaration is no longer required (or select that the app no longer uses `READ_MEDIA_IMAGES` and remove the stale Imgur text).
3. Submit the updated release for review.
