# DreamBucket hardening — design decisions

Date: 2026-11-28. Source: project audit (39 findings) + owner decisions.

## Decisions

1. **Sync is a one-way, per-item backup** (see `docs/adr/0001-one-way-per-item-backup.md` and `GLOSSARY.md`). Account users' items are backed up by default. Any item can be switched to Device-only and back at any time. A Restore runs at sign-in only when the device holds none of the account's backed-up items. Items are never merged across devices. Sign-out removes backed-up items, keeps Device-only items, and turns Pending items into new Device-only copies without asking (the cloud keeps the last backed-up version). Only an explicit "remove from backup" deletes a cloud copy. Device-only items have no owner until they're backed up. Devices upload only items that have changes and respect cloud deletion markers, which are kept for 30 days. A manual "Restore from backup" adds missing items and never overwrites.
2. **Anonymous users never sync and cannot share.** Items created while anonymous start as Device-only, with an "On this device only" badge. After sign-in, the user can back up any number of them at any time.
3. **`shareable` means only "others may see this item"** (a Shared item), chosen per item. It no longer controls upload. Sharing a Device-only item backs it up first.
4. **Backup rollout notice.** The first time an account user with existing unshared local items runs the new version, a one-time notice offers "Back up all (recommended)" or "Keep private items on this device only" (which turns unshared items into Device-only items). Nothing private is uploaded before they choose. Existing anonymous users' items silently become Device-only.
5. **Images** move off Imgur into Firestore: compressed (~100–200 KB, hard cap 700 KB) bytes in a separate collection, so the project can stay on the Spark plan. Existing `http(s)` image URLs keep rendering.
6. **Ads** carry a visible "Ad" label and are removed from the shared view. A **donate** option is added; Google Play's Payments policy exempts only tax-exempt donations, so developer tips must use **Google Play Billing**.
7. **Android only.** iOS will not ship soon; iOS-specific ad/ATT work is out of scope.
8. **CI** runs `dart format`, `flutter analyze`, `flutter test`, and Firestore rules tests on the Firebase emulator.
9. **Account deletion** erases the Backup, Shared items and images. Items on the device stay as Device-only (unshared) unless the user also chooses "Also delete from this device" (default: No).

## Store-compliance must-haves (Android)

UMP consent before ads, in-app account deletion, privacy policy link, no `READ_MEDIA_IMAGES`, privacy toggles/copy that match behaviour.

## Out of scope

iOS ads/ATT, Firebase Storage, revocable share tokens (sharing stays uid-based, per chosen item), moving items to per-user paths (a later data migration), moving local storage to Drift/SQLite (later), creating the anonymous Firebase account lazily, analytics.

## Decisions added 2026-11-29 (after an external review)

10. **Item flags:** `localOnly` (a Device-only item), `hasRemoteCopy` (has ever been uploaded), `isSyncedWithFirebase` (keeps its stored name, meaning "no unsaved changes"), and `removeFromBackup` (an explicit request to delete the cloud copy). Only `removeFromBackup` deletes a cloud copy.
11. **Shared items can't be listed.** A non-owner can only fetch a Shared item by its ID. The owner publishes `shares/{ownerUid}` with `itemIds` of their Shared items, and a Viewer reads that document, then fetches each item. A photo's read rule checks its item's `shareable` setting directly with `get()`, so it can't drift. An item and its photo are deleted in one batch.
12. **Local writes run one at a time:** every write in `LocalStorageService` goes through a single queue.
13. **Account deletion with "Also delete from this device"** also deletes local photo files.
