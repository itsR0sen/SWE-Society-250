# SUST SWE Society App

A simple, compact, verified Flutter mobile app for the **Department of Software Engineering (SWE), SUST**.

Built for **Tonight Mode** on the **Firebase Spark (free) plan** — no credit card, no Cloud Functions, no Firebase Storage. Runs in **interactive local preview mode** out of the box if Firebase isn't configured yet, and switches to live Firebase automatically once configured.

## Features

- **Auth & Onboarding**: Google Sign-In, 3-step onboarding (Current Student / Alumni), admin verification for alumni.
- **Moderated Feed**: All / Society / Students filters, pinned official posts, Bangla & English input, 3 reactions (Like / Celebrate / Insightful), 1-level nested comments, post/comment reporting, **no direct messaging**. Paid members submit posts to the moderator queue; committee members can post directly as Society.
- **People Hub**:
  - **Committee**: Executive committee grouped by Leadership & Secretaries with responsibilities and reach-out links.
  - **Members**: Grouped by session with LinkedIn-style Connect / Pending / Connected states.
  - **Alumni**: Search by name/company, filter by Batch / Domain / Location / Open to mentoring, sort by batch or name.
  - **Connect everywhere**: After connecting, one-tap links open each person's profile in LinkedIn, GitHub, Facebook, Instagram, Codeforces, or Portfolio.
- **Events & Academic Calendar**: Info-only events with optional external Register link (Google Form) + Add to Google Calendar; read-only SWE Department official academic calendar with source link and category markers.
- **Achievement Wall**: One featured highlight, category filters, member submissions with moderator approval.
- **Anonymous Concerns (Ovijog)**: 4-step flow with two routes (**Society grievance** for GS + Faculty Advisor, or **Faculty Advisor only**), zero identity fields stored, random 12-char tracking code (`SWE-XXXX-XXXX`), status timeline, handler replies, escalation, and automatic 7-day Overdue flag.
- **Member ID Card**: Digital card with tabular Member ID (`SWE-2026-XXXX`) and QR code.
- **Role-Gated Admin Console**: Post approval queue (Approve / Request edit / Reject with reason), Achievement queue, Alumni verification, Members & roles (one-tap **Mark as member** toggle for ৳1,000 paid members), Concerns inbox (Open / Escalated / Closed), Reports queue, and Add Event / Calendar / Committee forms.

---

## Firebase Setup (15 minutes, Spark Free Plan)

1. Go to [Firebase Console](https://console.firebase.google.com/) → **Create project** (Spark free plan).
2. Enable **Authentication → Sign-in method → Google**.
3. Enable **Cloud Firestore → Create database** (Production mode).
4. Add an **Android app** with package name `edu.sust.swe.sust_swe_society`:
   - Get your debug/release SHA-1:
     ```bash
     keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android -keypass android | grep SHA1
     ```
   - Paste SHA-1 into Firebase Android app settings and download `google-services.json` into `android/app/google-services.json`.
5. Deploy `firestore.rules` and `firestore.indexes.json` (paste into Firebase Console → Firestore → Rules / Indexes, or run `firebase deploy --only firestore`).
6. Configure FlutterFire (optional if using `google-services.json` on Android, recommended for iOS):
   ```bash
   dart pub global activate flutterfire_cli
   flutterfire configure
   ```
   Then in `lib/main.dart`, import `firebase_options.dart` and pass `options: DefaultFirebaseOptions.currentPlatform` to `Firebase.initializeApp(...)`.

## Creating the First Admin (GS / Faculty Advisor) & Seeding Data

1. Sign in once in the app with your Google account and finish onboarding.
2. In Firebase Console → Firestore → `users/{your_uid}`, set:
   - `role`: `"gs"` (or `"advisor"`)
   - `isMember`: `true`
   - `approved`: `true`
   - `memberId`: `"SWE-2026-0001"`
3. Reopen the app → **Profile → Admin console → Seed initial data to Firestore** to populate sample committee, events, academic calendar, and achievements.

## Running & Building Release APK

```bash
flutter pub get
flutter test
flutter build apk --release
```

The APK will be at `build/app/outputs/flutter-apk/app-release.apk`. Upload it to Google Drive and share the link with members.
