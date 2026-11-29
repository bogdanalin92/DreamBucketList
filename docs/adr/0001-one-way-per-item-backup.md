# One-way, per-item backup instead of two-way sync

Status: accepted (2026-11-29)

## Context
DreamBucket keeps items on the device so the app works offline. Firestore was used for "sync", but whether an item was uploaded depended on whether it was shareable, so private items were never protected against device loss.

## Decision
- The cloud is a **Backup**: a one-way copy from the device to the account. A **Restore** runs only at sign-in, on a device that holds none of the account's backed-up items. Items are never merged across devices.
- Backup is chosen **per item**. An item is either backed up (the default for account users) or **Device-only**. Either state can change at any time. Moving an item back to Device-only deletes its cloud copy and its image, and stops sharing it.
- Items created anonymously start as Device-only. Anonymous users never back up or share items.
- Sharing requires the item to be backed up. Sharing a Device-only item backs it up first.
- On sign-out, backed-up items are removed from the device. Pending items become Device-only, so sign-out never loses data.
- Deleted items stay as hidden markers for 30 days so a Restore doesn't bring them back.

## Alternatives rejected
- **Two-way sync** (merging across devices, last write wins): needs conflict handling and puts data at risk across devices, for a feature nobody asked for.
- **Upload everything on sign-in**: ignores users who want some items kept only on the device.

## Consequences
- A user with two devices doesn't see edits from one on the other until they reinstall and restore.
- The item model needs a per-item device-only flag, migrated so that existing items keep their behaviour.
- Firestore rules must enforce that only Shared items are readable by Viewers.

## Migration
- **Existing account users**: a one-time notice offers "Back up all (recommended)" or "Keep private items on this device only". With the second option, unshared items become Device-only.
- **Existing anonymous users**: their items silently become Device-only.
