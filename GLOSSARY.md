# DreamBucket Glossary

**Item**: One entry on a user's bucket list.

**Account user**: A user signed in with a real (non-anonymous) account.

**Anonymous user**: A user who hasn't signed in. Their items are never backed up or shared.

**Backup**: The one-way copy of an account user's items from the device to their account. It's used to restore items on an empty device. It doesn't merge items across devices.

**Restore**: Pulling the Backup down onto a device. It happens automatically at sign-in when the device holds none of that account's backed-up items (Device-only items don't count). The user can also choose "Restore from backup" at any time, which adds only the items missing from the device and never overwrites items already on it.

**Pending item**: A backed-up item with changes the cloud doesn't have yet.

**Device-only item**: An item that exists only on this device and is excluded from the Backup. It belongs to the device, not to any account, and gets an owner only when it's backed up. Items created while anonymous start as Device-only. An account user can choose at any time to back up any of them, or move a backed-up item back to Device-only, which removes it from the Backup and stops sharing it. New items an account user creates are backed up unless they mark them Device-only. On sign-out, backed-up items are removed from the device, and Device-only items stay. Pending items with unsaved changes become new Device-only copies, and their last backed-up version stays in the Backup. An item's image follows the item: it stays on the device while the item is Device-only and goes into the Backup with it.

**Shared item**: An item its owner lets Viewers see. Sharing is chosen per item. Only backed-up items can be shared, so sharing a Device-only item backs it up first.

**Viewer**: Someone who scanned an owner's QR code. Only a Viewer can see an owner's Shared items: knowing the QR code is what gives access. A Viewer sees the owner's Shared items as they are right now: newly shared items appear, and unshared ones disappear immediately.

**Account deletion**: Erases an account user's Backup, Shared items and images from the cloud. By default, the items on the device stay as Device-only items. If the user also chooses to delete them from the device, their photos on the device are deleted too.

**Deleted item**: An item the user removed. It's kept as a hidden marker for 30 days so a Restore doesn't bring it back, then purged.
