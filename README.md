# 🌟 DreamBucket - Your Personal Bucket List App

<div align="center">
  <img src="assets/images/DreamBucket.png" alt="DreamBucket Logo" width="200"/>
  <br>
  <em>Capture, track, and achieve your lifelong dreams</em>
</div>

## ✨ Overview

DreamBucket is a beautifully designed mobile application that helps you track and accomplish all the experiences, goals, and dreams you want to achieve in your lifetime. Keep your bucket list organized, visual, and accessible anywhere with cloud synchronization and sharing capabilities.

## 🚀 Key Features

- **Dream Management**
  - ✅ Add unlimited bucket list items with detailed descriptions
  - ✅ Mark items as complete as you achieve your dreams
  - ✅ Set price goals to help with financial planning
  - ✅ Add beautiful images to visualize your dreams

- **Organization & Discovery**
  - 🔍 Search functionality to quickly find specific dreams
  - 🏷️ Tag-based filtering system to categorize your dreams
  - 🔄 Clear filters with a single tap

- **Synchronization & Sharing**
  - ☁️ Cloud synchronization across all your devices
  - 🔒 Privacy control with option to make items private or shareable
  - 📱 Share your dreams with friends and family
  - 📷 QR code generation for easy sharing

- **User Experience**
  - 🌙 Light and dark theme support
  - 📊 Profile and progress tracking
  - 📲 Responsive design for various device sizes

## 📱 Screenshots

[Screenshots will be added here]

## 🛠️ Technical Highlights

- Built with Flutter for cross-platform compatibility
- Firebase integration for authentication and cloud storage
- Efficient state management using Provider pattern
- Optimized for performance with lazy loading and caching
- QR code generation and scanning capabilities

## ⚙️ Local Setup

Android only (iOS is not configured; web and desktop are unsupported). Secrets are not committed. Create these files locally (all gitignored):

- `.env` in the project root: the Firebase values read by `lib/firebase_options.dart`.
- `android/app/google-services.json`: download it from the Firebase console.
- Photos of shareable items are stored in the Firestore `item_images` collection (free Spark plan, no extra keys); deploy `firestore.rules` so that collection is protected.
- `android/key.properties` for release signing:

  ```properties
  storeFile=keystore/release-keystore.jks
  storePassword=<store password>
  keyAlias=upload
  keyPassword=<key password>
  ```

  `storeFile` is relative to `android/app/`.

## 🔒 Privacy & Security

DreamBucket takes your privacy seriously. Users have complete control over which bucket list items are stored locally vs. synchronized to the cloud. The app includes privacy consent screens and settings to manage your data.

- **Permissions:** camera only (QR scanning and photo capture). Camera permission is requested only when you scan a QR code or take a photo. Gallery photos use the Android photo picker, so no storage or media permission is requested.
- **Account deletion:** Profile → Delete account (email accounts).
- **Photo backup consent is per device:** allowing photo backup on one phone does not upload photos from your other phones.

## Firestore rules and older app versions

Deploy `firestore.rules` only together with the release that contains them, never ahead of it. The rules protect backups from older app versions (1.0.1+13 and earlier) on the same account:

- Old phones can no longer hard-delete private backed-up dreams or their photos, and can no longer bring back a dream deleted on another phone.
- Old phones can upload photos of up to about 900 KB; the rules reject images over 700 KB, so those uploads fail on old phones.
- Dreams shared by an anonymous user of an old version are removed from the cloud after the update (they stay on the phone, as Device-only).

Ask users to update the app on all of their phones.

## Public pages (Firebase Hosting)

`hosting/public` holds the static privacy-policy (`/privacy`) and account-deletion (`/delete-account`) pages, published at https://bucketlist-dreams.web.app/privacy and https://bucketlist-dreams.web.app/delete-account. `firebase.json` is gitignored, so add this block to your local copy:

```json
"hosting": {"public": "hosting/public", "cleanUrls": true}
```

Preview locally: `npx firebase-tools emulators:start --only hosting --project bucketlist-dreams` (http://localhost:5000/privacy).
Deploy: `npx firebase-tools deploy --only hosting --project bucketlist-dreams`. The owner deploys; do not deploy from automation.

## 🔮 Coming Soon

- ✨ Social features to follow friends' bucket lists
- 📊 Progress analytics and goal tracking
- 🌐 Location-based dream suggestions
- 📅 Timeline and scheduling features

## 🤝 Contribute

Have ideas to make DreamBucket even better? Contributions are welcome! Feel free to open issues or submit pull requests.

---

<div align="center">
  <p>Dream it. List it. Do it.</p>
</div>
