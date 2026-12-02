# Diecast Inventory (Android)

Flutter app for Mehmet's diecast collection, replacing the claude.ai web app.
Backend: Firebase (Firestore with offline copy, Storage for photos, Google sign-in).

- Data lives under `users/{uid}/` (items, wish, meta/kur, meta/settings, meta/cats),
  with the same Turkish field names as the web app and the Excel workbook.
- `firestore.rules` and `storage.rules` are pasted into the Firebase console.
- Every push to `main` builds a signed APK and publishes it as a GitHub release
  (`.github/workflows/build-apk.yml`). The signing key comes from the
  `SIGNING_BUNDLE` secret (base64 tar.gz of `key.properties` + `release.jks`).
- First run: sign in, then More → Import data with the export .zip from the web app
  (`data.json` + `images/<assetId>.jpg`).

Phases: 1 read-only app (this) · 2 editing and switch-over · 3 scan (ML Kit + Gemini) ·
4 Excel export, backup, update check · 5 iPhone.
