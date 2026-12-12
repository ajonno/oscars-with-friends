# Code review: Awards With Friends iOS app

First reviewed at `develop` (`3bb24e2`, version 1.4.0 build 18) plus the force-update branch.
**Refreshed on 9 Dec 2026** at `feature/notification-prompt` (based on `ac7bfa5`, the tip of
`feature/force-update-and-code-review`, plus the notification prompt described below). Every Swift
source file, the Xcode project, schemes, plists, entitlements and docs were re-read, each earlier
finding was re-checked against the current code and its status is shown in brackets, and line
numbers were updated. Where a finding depends on the backend, the current `firestore.rules` and
Cloud Functions in `ajonno/awardswithfriends-react` (`develop`) were checked too; what is
*deployed* to prod was not verified beyond that repo's `SESSION-HANDOFF.md`.

*Second refresh, 9 Dec 2026 (afternoon):* after merging `fix/push-notifications` (215c8ae) into
this line as `1aa168c`, plus a follow-up token-sync fix. Every file the merge touched was re-read
(AppDelegate, AuthService, CloudFunctionsService, NotificationService, ContentView, HomeView,
CeremoniesListView, ProfileView) and the findings that depend on them were re-checked; the rest of
the app is unchanged since the morning pass. See "Push notification fix" below.

*Third refresh, 9 Dec 2026 (evening):* `fix/signout-progress`, branched from `develop` (`bd1bc51`)
after the first real-iPhone test of the Dev build. The files it touches (AuthService, ProfileView,
ContentView, the new SignOutCoordinator and its tests) were re-read and L13, M12 and the next steps
updated. See "Sign-out progress" and "Device test" below. (L15 was added and then withdrawn: it
rested on an incomplete log query.)

*Fourth refresh, 10 Dec 2026:* `fix/signup-token`, branched from `fix/signout-progress` (`a0fec77`).
The race found on Android on 9 Dec, where a new account's first profile write wipes the push token
the backend has just stored, was checked for iOS, reproduced on dev and fixed. Re-read for it:
AuthService, the new UserProfileSetup and its tests, everything that uploads the token
(NotificationService, AppDelegate, `ContentView.MainTabView`) and the backend code it races with
(`onUserCreated`, `updateFcmToken` and the `users` rule, web repo `develop` at `126e141`). H8 and
M13 were added and M6, M10, L3 and L6 updated. The rest of the app is unchanged since the evening
pass. See "Sign-up token race" below.

*Fifth refresh, 10 Dec 2026 (pre-release, version 1.5.0 build 19):* the full pre-release review of
`feature/release-1.5.0` (`ea117df` = `develop` `83f0e38` plus the version bump). Three reviewers
(Opus) re-read every Swift file, the tests, the Xcode project, both schemes, the plists and
entitlements, split into sign-in and push, screens, and data layer plus build config. The backend was
read at web `develop` `54ccd9b`, **which is now what prod runs** (rules, indexes, 56 functions and
the admin site were deployed on 10 Dec 2026), so the "not deployed to prod" notes below are updated.
Every earlier finding was re-checked and its line numbers updated. *Same-day update:* at the user's
request the M6 fix went into the release, so the store build is 1.5.0 (20); build 19 was uploaded
first and then replaced. M14–M16 and L16–L28 are new. No
finding blocks the release: nothing crashes on a common path, sign-in, sign-up and Delete Account
work (checked on a real iPhone, see "Release 1.5.0 pre-release pass"), and the Release build points
at prod Firebase. See "Release 1.5.0 pre-release pass" and "Ceremonies grouped by year" below.

*Sixth refresh, 11 Dec 2026 (nominee poster grid):* `feature/nominee-poster-grid` at `cb6f194`
(`66d92d2` plus `develop` `a3686fe` merged in). The grid's files, the category sheet, `Category`,
the vote stream and callable, and the backend's vote code and rules at web `develop` `7213804` were
re-read; every finding that cites the sheet was re-checked and its line numbers updated; the Android
grid branch (`ajonno/awards-with-friends-android` `feature/nominee-poster-grid`, `506da11`) was read
for parity. M1, M8, M10, L1, L2, L6 and L7 updated; L29–L32 are new. See "Nominee poster grid" below.

Status tags: **[Open]** still present, **[Fixed]** resolved (where), **[Partly fixed]**,
**[New]** found in this refresh.

## Overall assessment

The app is small (about 6k lines), idiomatic SwiftUI with `@Observable` services, and its write path
is sound: every mutation (votes, joining, leaving, inactivating, account deletion) goes through Cloud
Functions, so the client cannot forge votes. The main weaknesses are on the read side and in
lifecycle handling: several Firestore listeners are started in unstructured `Task {}` blocks or
appended to a never-pruned array and therefore live for the whole app session, one leaderboard
stream downloads every participant's picks while voting is still open, and `error` state is captured
in five views but rendered in none, so failures surface as spinners or misleading empty states. The
security posture depends heavily on Firestore rules that, as last seen, let any signed-in user read
all invite codes and update their own `score`. There are few tests (only the
version-gate, notification-prompt policy, notification-row, sign-out, foreground-presentation and
profile-setup suites), several dead subsystems (StoreKit paywall, the
iTunes update banner now superseded by the Firestore gate, XcodeGen `project.yml`), and documentation that describes features that do not
exist. None of this is hard to fix; the list below is ordered so the top items close the real holes.

*Refresh, 9 Dec 2026:* the score-editing hole (C1) and the pre-login config read (H1) are fixed in the
rules repo, and the forced-update screen now covers open sheets (M3). The rest of the list stands.
The new pre-permission notification prompt is sound and tested at the policy level, but it removes
the only path back to notifications for someone who taps "Not now" (M11, since fixed with a Profile
row), and the refresh found that
FCM tokens are never removed on sign-out, so a shared device keeps receiving the previous account's
pushes (M12).

*Refresh, 10 Dec 2026:* a brand-new account could lose its push token, or the name typed at sign-up,
to a race between the app's first profile write and the backend (H8). It was reproduced on dev and
is fixed on `fix/signup-token`.

*Pre-release refresh, 10 Dec 2026 (1.5.0 build 19):* the backend fixes are now live in prod: the
score hole (C1), the pre-login config read (H1), `removeFcmToken` and dead-token pruning (M12) and
the faster `deleteAccount` (M13). Invite-code enumeration (C2) and friends' picks being readable
before a category locks (H2) are still open in prod, but this release doesn't change them, and they
were the same with 1.2.0 and 1.4.0. The new work in 1.5.0 (force-update gate, notification prompt and Profile
row, push token fixes, sign-out overlay, sign-up token fix, ceremonies grouped by year) is sound. Its
gaps are in the new push-tap routing, which often lands on the right tab without opening the new
award show (M14), and in the year grouping, which will close a July–December ceremony's year early
for users east of the US (M15). Neither can lose data or crash. A rules gap that lets a competition's
owner rewrite its document directly (M16) is backend only.

*Refresh, 11 Dec 2026 (nominee poster grid):* the grid is sound. Pick, winner and accessibility
state are pure, tested values; the tap rule keeps the app inside the backend's limit that a
submitted pick can be replaced but not deleted; each tile is a real button for VoiceOver. Its gaps
are small: the grid is built whole inside the sheet's `List` (L29), a locked category shows no pick
where Android shows the submitted one (L30), taps are not ignored while a vote is in flight (L31),
and posters are not downsampled to the tile (L7). L30 and L31 were fixed on 12 Dec 2026.

## Changes reviewed in this refresh

**Nominee poster grid (`feature/nominee-poster-grid`, 11 Dec 2026, at `cb6f194`).** The branch
(`75e0489..66d92d2`, then `develop` `a3686fe` merged in as `cb6f194`) replaces the category sheet's
nominee rows with a poster grid.
- *What it does:* `NomineePosterGrid` (`Views/Categories/NomineePosterGrid.swift`) is an adaptive
  `LazyVGrid` (135–240 pt columns, 12 pt apart, 20 pt between rows: two columns on an iPhone) of 5:7
  posters with the title and subtitle under each, loaded with Kingfisher. A pick has a 4 pt green
  border and a 28 pt green tick badge (`#1F9D45` in light mode, 3.2:1 on the grouped background;
  system green `#30D158` in dark mode, 10:1 on black; `NomineePosterColors.selected`,
  `NomineePosterGrid.swift:38-45`). A winner has a 2 pt gold border (`#D4A017`) and a trophy badge
  and takes precedence over the pick. A trailer gets a play button in the poster's corner, or a
  larger one in the centre for a ceremony's top film award (`BestPictureCategory` matches "Best
  Picture", "Best Motion Picture – Drama", "Best Motion Picture – Musical or Comedy" and "Best Film",
  whatever the dash or case); once voting is closed, tapping a card that has a trailer plays it. TMDB
  image sizes below `w500` are raised to `w500` (`NomineeImageURL`). The "join a competition" block
  became a one-line strip (`JoinCompetitionStrip`). `NomineeVoteRow` and the dead `NomineeViewRow`
  are deleted. The sizes and colours are in `NomineePosterMetrics` and `NomineePosterColors`, which
  Android copies.
- *Tap rule* (`NomineePick.selection`, `NomineePosterCellState.swift:162-172`, applied at
  `CeremonyDetailView.swift:388-397`): tapping another nominee picks it; tapping the picked nominee
  again removes an unsubmitted pick, or goes back to the submitted pick when there is one; tapping
  the submitted pick itself did nothing, because no function deleted a vote and `ceremonyVotes` and
  the legacy `votes` are `allow write: if false` (`firestore.rules:137-142, 162-165`). Since 12 Dec
  2026 that tap asks to remove the pick through the new `removeCeremonyVote`; see "Vote removal"
  below. Android has the same colours, sizes and tap rules (its
  column width and spacing follow Material defaults). It differed on the two points noted as L30 and
  L31, both fixed on 12 Dec 2026.
- *Accessibility:* a tile that can be picked is one `Button`, labelled from the title, subtitle and
  winner state, with the `isSelected` trait and the hint "Removes your pick" when a tap would remove
  the pick (`NomineePosterGrid.swift:76-83`, `NomineePosterCellState.swift:95-158`); the badges are
  hidden from VoiceOver; the trailer button is its own labelled button and is hidden when the card
  itself plays the trailer (`:62-70, 218-247`). Titles wrap to 4 lines at accessibility sizes and 2
  below (L32). The pick border is drawn inside the poster, over the artwork, so its contrast against
  the image varies; the badge and the 4 pt width carry the state where the border does not.
- *Checks:* every file the branch touches was re-read at `cb6f194`, plus the sheet, `Category`,
  `FirestoreService.myCategoryVoteStream`, `CloudFunctionsService.castCeremonyVote`, and the
  backend's `voting.ts`, `ceremonyVotes.ts` and rules at web `develop` `7213804`. The Dev scheme
  builds, and all 173 unit tests pass on an iPhone 17 Pro simulator; the build's 9 warnings are the
  pre-existing ones in `FirestoreService` and `NotificationService`, none in the new files. The merge
  of `develop` conflicted only in `project.pbxproj` (both sides add test files; both kept).
  Screenshots of the grid in light and dark mode are in `docs/screenshots/nominee-poster-grid/`.
- *Results:* M8 partly fixed (the nominee rows); L1 and L2 partly fixed (the dead rows and the
  "voting on the Oscars" text are gone); L7 re-scoped to the grid; M10 updated. New: L29–L32, all low.

**Vote removal (built 12 Dec 2026, branch `feature/remove-ceremony-vote`).** Tapping your
submitted pick while voting is open now asks "Remove your pick?". On "Remove" the sheet calls the
new callable `removeCeremonyVote` (web branch `feature/remove-ceremony-vote`, deployed to DEV only),
waits for `myCategoryVoteStream` to report the vote gone (or 5 seconds), clears the pick and
closes, as it does after a submit.
- *Backend:* takes `ceremonyYear` and `categoryId`. It runs the same checks as `castCeremonyVote`:
  signed in, the category exists and belongs to the year, no announced result, not locked, and at
  least one open competition. It deletes `ceremonyVotes/{uid}_{categoryId}` and any legacy
  `competitions/*/votes` copy for that user and category in one batch, so the admin backfill can't
  restore it. Removing a pick that is already gone returns `removed: false`, not an error.
  `lastVotedAt` and the rules are unchanged. 30 emulator checks in
  `rules-tests/remove-ceremony-vote.test.cjs`.
- *iOS:* `NomineePick.tapRemovesSubmittedPick` decides when the tap asks. `CeremonyDetailView`
  holds `pendingRemoval`, so a listener update that still carries the old vote can't bring the pick
  back as an unsaved change. `onVoteRemoved` clears the row in the ceremony list. The VoiceOver hint
  on the submitted pick is "Asks before removing your submitted pick". 183 tests pass.
- *Android:* the same flow (`PickTapEffect.REMOVE_SUBMITTED`, `RemoveSubmittedPickDialog`,
  `CeremonyDetailViewModel.removeCeremonyVote`), with the same dialog wording.
- *Before release:* deploy `removeCeremonyVote` to PROD before either app update ships. Apps on
  1.5.0 are unaffected.

**Release 1.5.0 pre-release pass (`feature/release-1.5.0`, 10 Dec 2026).**
- *Scope:* every Swift file at `ea117df`, the 98 unit tests in 7 files, the project, schemes, plists,
  entitlements, and the backend at `54ccd9b` (now prod). Since 1.4.0 (`3bb24e2`) 31 files changed;
  `Models/*` (except the new `CeremonyYearGrouping`), `FirestoreService`, `StoreService`,
  `ConfigService`, `AppUpdateService`, both Info plists, the entitlements, `products.storekit` and both
  GoogleService plists are unchanged.
- *The store is on 1.2.0, not 1.4.0:* App Store Connect shows 1.2.0 (16) as the live version
  (approved 28 Feb 2026); 1.4.0 (18) only went to TestFlight. So 1.5.0 is also the first store build
  with 1.4.0's changes (`785d44b..3bb24e2`): picks stored once per ceremony in `ceremonyVotes`, the
  fix for a friend's picks not loading on the leaderboard, and better trailer playback on a Mac.
  Checked on prod on 10 Dec 2026: all 2,800 legacy `competitions/*/votes` documents have a matching
  `ceremonyVotes/{uid}_{categoryId}` (2,433 documents; the 19 Mar 2026 backfill ran), so 1.2.0 users
  keep their picks when they update. No votes have been cast since March. Statements below about
  "since 1.4.0" describe the code; the store users come from 1.2.0.
- *Release build:* Release has no `FIREBASE_DEV`, so it loads `GoogleService-Info.plist` (project
  `awardswithfriends-25718`, bundle ID `com.aamsco.awardswithfriends`, matching the target). The
  test target is not archived (`buildForArchiving="NO"`), the StoreKit configuration is only in the
  Run action, `DEBUG` is only in the Debug configurations, and every callable name, payload and the
  region (`asia-south1`) match `54ccd9b`. The "awards-with-friends Dev" scheme archives Release-Dev
  (`.dev` bundle ID, dev Firebase), so it must not be the one used for the store.
- *Prod indexes, checked 10 Dec 2026 through the Firestore admin API:* `votes.odUserId` (collection
  group), `ceremonyVotes.odUserId` and `participants.odUserId` (collection group) are READY, as are
  the composite indexes `deleteAccount`'s pre-check and Leave Competition's `votes` query need. They
  match dev and `firestore.indexes.json` at `54ccd9b`, so Delete Account won't refuse with "can't be
  deleted right now".
- *Dependencies:* this worktree resolves firebase-ios-sdk 12.19.3, GoogleSignIn 9.2.0 and Kingfisher
  8.17.1, the versions 1.5.0 was tested with. The main checkout resolves 12.7.0, 9.0.0 and 8.6.2
  (M9), so the store archive is built from this worktree.
- *Release notes checked against the code:* the push-tap line was reworded, because a tap opens the
  competition or award show it's about only when that item is already in the loaded list (M14, L16);
  the Profile-row line was reworded, because only the automatic screen after sign-in explains before
  iOS asks, while the row's "Turn on notifications" shows the iOS alert straight away.
- *Real-iPhone sign-up check (Dev build 1.5.0 (19), iPhone 16 Pro):* see "Device sign-up check"
  below.

**Ceremonies grouped by year (`83f0e38`).**
- `Models/CeremonyYearGrouping.swift` (new, pure) splits the visible ceremonies into "This season"
  and one collapsed row per earlier year ("2026 · 7 ceremonies"). The season year switches on
  1 July in the device's time zone (Gregorian calendar whatever the device calendar); a ceremony's
  year is the UTC year of its `date`, because dates are stored at UTC midnight of the US date. A
  year stays in "This season" while any of its ceremonies is upcoming (UTC day ≥ today's local day).
  `CeremoniesListView` keeps each year's expanded state in `@State`.
- Checked and fine: input order is kept (newest first), hidden ceremonies are filtered before
  grouping, "Previous seasons" is omitted when empty and the empty "This season" row has wording for
  each filter, `ForEach` IDs are unique, and there is no crash path.
- Tests: `Tests/CeremonyYearGroupingTests.swift`, 21 tests, including Buddhist and Japanese device
  calendars. Gaps: no test for a device ahead of UTC (M15); six tests cover the `year` fallback,
  which a ceremony reaches only with an explicit `date: null`, because `ceremoniesStream` orders by
  `date` and Firestore leaves out documents without it; and
  `testCeremonyDayIsReadInUTCWhateverTheDeviceTimeZone` sets `NSTimeZone.default`, which the code
  never reads, so it only repeats Case 6.
- Issues: M15, L17, and L18 (dates shown a day early west of UTC, now also out of step with the
  grouping).

**Device sign-up check (10 Dec 2026, Dev build 1.5.0 (19) at `ea117df`, iPhone 16 Pro).** The
open gate from the fourth refresh. The user tapped; dev Auth, `users/{uid}` and the Cloud Functions
logs were read after each step (times UTC). The orange DEV FIREBASE banner was on screen throughout.
- **Email sign-up: passed.** `ykrGp5URjL…` (a `+` alias of the user's address) was created at
  07:17:12. The profile was merged at 07:17:14–:21 with the typed name, email, `photoUrl: null`,
  `createdAt` and `updatedAt`; `updateFcmToken` ran three times (07:17:17–:21) and the account held
  exactly 1 token. Profile showed the typed name. Signing out of the user's own account before the
  sign-up removed its token (the M12 fix on a real device). Delete Account at 07:26:03 took 8.5 s,
  cold start included, and left neither the profile nor the Auth user.
- **Sign in with Apple: passed after a dev configuration fix.** The first try failed with "The
  identity provider configuration is not found": the dev Firebase project had no Apple provider
  (prod has had it all along; 59 prod accounts use Apple, the latest signed in on 10 Dec). Apple was
  enabled on dev only, with the user's OK. The retry sent the Apple ID's real address, because Apple
  had already recorded "Share My Email" for Awards Dev during the failed try, so Firebase linked
  Apple to the user's existing Google account with the same verified address instead of creating
  one (Firebase's one-account-per-email linking; the app has no linking code). That link was
  removed through the Auth admin API, the user stopped Awards Dev using the Apple ID in Settings,
  and a true Hide My Email sign-up created `v1VbmPXJMh…` at 07:40:10 with Apple's full name as
  `displayName` (not the email prefix: the H8 fix) and the token uploaded at 07:40:16–:19. A normal
  sign-out at 07:42:53 removed the token. Signed in again and deleted at 07:56:34 (9.0 s); profile
  and Auth user gone.
- **Google sign-in: passed (returning account).** Google can't be given a `+` alias, so the only
  Google account available was the user's own dev account, which was signed in to, not deleted:
  07:58:21 sign-in, token uploaded at 07:58:26 and :27, exactly 1 token, listed on no other account.
  A new-account Google sign-up was not run; it uses the same `setUpProfile` path as Apple via
  `isNewUser`.
- **Seen on the device, both pre-existing (M6, fixed afterwards in build 20):** an old "The supplied auth credential is malformed
  or has expired" stayed on the login screen across later sign-ins and sign-outs, and closing the
  Apple sheet without signing in showed "The operation couldn't be completed.
  (com.apple.AuthenticationServices.AuthorizationError error 1001.)".
- Not covered: notification taps on this build, and pushes to prod (prod's APNs key was not
  checked).

**Forced-update window (`f24c2d0`).** Closes M3; see that entry.

**Notification pre-permission prompt (`feature/notification-prompt`).** Replaces the bare system
alert that fired 1 s after sign-in.
- `Services/NotificationPromptPolicy.swift`: a pure, `nonisolated` decision function plus a
  `UserDefaults` store. Show only while the status is `.notDetermined`; "Not now" snoozes for
  7 days; after 3 dismissals it never shows again; a dismissal date in the future (clock change)
  counts as expired. Keys: `notificationPrompt.lastDismissedAt`, `notificationPrompt.dismissCount`.
- `Services/NotificationPromptCoordinator.swift`: `@MainActor @Observable`. `evaluate()` reads the
  authorisation status; if already authorised it calls `registerForRemoteNotifications()` (replacing
  the old `requestPermissionIfNeeded()`), if `.notDetermined` it asks the policy, and if denied it
  stays silent. `turnOn()` calls `NotificationService.requestPermission()` (the real system alert) and
  resets the snooze; `notNow()` records a dismissal. Both ignore taps while a request is in flight.
- `Views/NotificationPromptView.swift`: SF Symbols illustration, "Never miss a moment", three benefit
  rows that map one-to-one to the pushes the backend actually sends (`player_joined`,
  `new_ceremony`, `voting_locked`; same copy as Android), a primary and a secondary button, and
  under "Not now" the footnote "You can change this anytime in Profile." (also Android's wording).
  Light and dark, Dynamic Type up to AX5 (rows switch to a vertical layout; the pinned buttons and
  footnote are capped at AX2 so they cannot cover the content).
  *Copy change, 9 Dec 2026:* the footnote was at first left out on iOS because nothing in the app led
  back to notifications; it was added once the Profile Notifications row (M11) made it true.
- `ContentView.MainTabView` presents it as a sheet, so it never appears over the login screen, and
  only once `AppVersionGate.hasResolved` is true and `!isPromptingForUpdate`, so it does not
  compete with the forced-update screen or the optional-update alert (one cached-snapshot gap: L8).
  Not exercised in the simulator, because the dev `config/appVersions` belonged to another session.
- Tests: `Tests/NotificationPromptPolicyTests.swift` (20 tests: policy and store).
- Verified in the simulator: no prompt over login; prompt after sign-in; "Not now" closes it and is
  not shown again within 7 days; shown again after 8 days; "Turn on" shows the system alert with a
  spinner and disabled buttons; Allow and Don't Allow both close it and it is not shown again on
  relaunch, even with the snooze cleared.
- Fixed while reviewing it: the first draft of the copy promised winner and reminder pushes that the
  backend never sends; "Not now" had a tap area under 44 pt.
- Remaining issues: L8, L9, and the coverage gap in M10. M11 (no way back after "Not now") was
  found in this review and fixed on the same branch with a Profile row.

**Push notification fix (`fix/push-notifications`, merged as `1aa168c`).**
- The FCM token is uploaded after every sign-in (`NotificationService.syncTokenWithServer`, called
  from `MainTabView.task` after the prompt's `evaluate()`), and the Messaging delegate no longer
  uploads (or prints) while signed out.
- Sign-out awaits `unregisterDeviceBeforeSignOut()`: it calls the new `removeFcmToken` callable
  (5 s timeout) and, only if that fails, deletes the token so sends to it start failing.
  `AuthService.signOut()` is now `async`.
- Tapping a push opens the competition (`competitionId`, `player_joined`) or ceremony
  (`ceremonyId`, `new_ceremony` / `voting_locked`): `AppDelegate` stores a `PushRoute` in
  `NotificationRouter`, `MainTabView` switches tab, and `HomeView` / `CeremoniesListView` open it
  once their list has loaded (a route to something missing or hidden is dropped).
- Merge resolution: only `ContentView.swift` conflicted. It keeps develop's version gate, prompt
  coordinator and prompt sheet in full and adds the branch's token sync and tap routing.
- **Defect found and fixed after the merge.** On a launch that starts signed out, nothing registers
  with APNs until after sign-in, so `syncTokenWithServer()` ran before the APNs token arrived and
  `Messaging.token()` refused (firebase-ios-sdk `FIRMessagingTokenManager.m:193-203`). When the
  APNs token then arrived with an FCM token already cached, the SDK neither re-fetched nor called the
  delegate (`FIRMessagingTokenManager.m:767-777`), so the new account never got the token on that
  launch. This happens in production after a successful `removeFcmToken` (the token stays cached).
  On dev it is masked: `removeFcmToken` is not deployed, so sign-out falls back to `deleteToken()`
  and the next fetch fires the delegate. Fix: `syncTokenWithServer()` falls back to the cached
  `Messaging.messaging().fcmToken`, and `AppDelegate.didRegisterForRemoteNotificationsWithDeviceToken`
  calls it once the APNs token is set (which also covers turning notifications on later from the
  prompt or the Profile row while a token is cached). Found by reading the SDK source and not
  reproduced live, because dev cannot show it: without `removeFcmToken` every sign-out there deletes
  the token, so the next sign-in fetches a new one and the delegate uploads it.

**Sign-out progress (`fix/signout-progress`).** Fixes L13, which the user hit on a real iPhone:
after confirming Sign Out the dialog closed and nothing happened for about 5 s, because sign-out
waits for `removeFcmToken` and that function is nearly always cold on dev (`POST 200 4.28s` for that
sign-out).
- `Services/SignOutCoordinator.swift` (new): `@Observable`, MainActor by default. `signOut()` sets
  `isSigningOut` before its first `await`, runs the device step (`unregisterDeviceBeforeSignOut()`),
  then the local sign-out (Firebase Auth and Google), and clears `isSigningOut` however it ends
  (`defer`). A call while one is running returns `false` and does nothing. A throwing local
  sign-out sets `errorMessage`, which the next attempt clears. The steps are injected, so the logic
  is tested without Firebase.
- The token removal still runs before `Auth.signOut()` (the callable needs the user's auth) and
  keeps its 5 s callable timeout. The coordinator adds a 6 s backstop (`wait(atMost:for:)`) for
  anything before the request is sent, such as an ID-token refresh, that the callable timeout does
  not cover. If the backstop fires, the local sign-out goes ahead and the device step is left to
  finish on its own, so a slow removal can still complete. It is not cancelled.
- `AuthService` owns the coordinator (`signOutCoordinator`, `isSigningOut`); `signOut()` delegates
  to it. It no longer writes sign-out failures to `errorMessage`, which only the login screens show.
- UI: from the moment the user confirms, `MainTabView` shows `SigningOutOverlay` (dimmed screen,
  spinner and "Signing out…" on a material card) over the tabs and tab bar, swallowing every touch
  and exposed to VoiceOver as a modal "Signing out". In Profile the Sign Out row turns into a
  spinner with "Signing Out…" and is disabled, as is Delete Account. On success the login screen
  replaces everything; if the local sign-out fails, a "Couldn't Sign Out" alert shows the error and
  the user stays signed in.
- Tests: `Tests/SignOutCoordinatorTests.swift` (9 tests): success and step order, state held while
  the device step runs, local sign-out error, error cleared on retry, timeout backstop, `wait`
  returning early, a second tap ignored, sign out → sign in → sign out, and signing out again after a
  timed-out sign-out.
- Not done, for a decision: shortening the wait itself. See L13.

**Device test, 9 Dec 2026 (evening).** Dev build 1.4.0 (18) at `bd1bc51`, installed on an iPhone 16
Pro and launched at 06:33:58 UTC, signed in as the test account `JVeu2R1CCfe5Ku73Ox3nsy0rlIk1`. Times
below are from dev's Cloud Functions logs.
- **Token upload: passed.** The launch uploaded the token ("FCM token updated", 06:34:03, :06 and
  :10). A restart uploaded it again (06:36:38, :40 and :42). Afterwards the account held exactly one
  token, and no other account listed it. This confirms the cached-token fix (`bbdc12e`) on a real
  device. The repeated calls are L14.
- **Sign-out:** `removeFcmToken` removed the token at 06:38:05. The roughly 5 s with nothing on
  screen is L13, fixed on this branch.
- **Sign-in as another account:** a Google sign-in uploaded the same device token for that account
  at 06:41:32 and :34.
- **Pushes: blocked by the environment, not the app.** FCM rejects every send to this iPhone with
  `messaging/third-party-auth-error` ("Invalid APNs credential"). The dev Firebase project's APNs key
  for `com.aamsco.awardswithfriends.dev` is missing or invalid, and the user is fixing it in the
  Firebase console. Tap routing has so far only been tested with simulated pushes in the simulator.
  *Update, later that evening:* once the credential was fixed, real pushes arrived. With the app in
  the background, tapping one opened the ceremony. With the app open, the banner showed once Do Not
  Disturb was off.
- **Foreground pushes weren't kept in Notification Center: fixed on this branch.**
  `AppDelegate.userNotificationCenter(_:willPresent:)` returned `[.banner, .sound, .badge]` without
  `.list`, so a push that arrived while the app was open vanished once its banner did. It now returns
  `AppDelegate.foregroundPresentationOptions`, which is `[.banner, .list, .sound, .badge]`
  (`Tests/ForegroundPresentationTests.swift`, 2 tests).

**Sign-up token race (`fix/signup-token`).** Fixes H8, which was first found in the Android app on
9 Dec 2026.
- *The old code.* After every sign-in, `AuthService.createUserDocumentIfNeeded` (`a0fec77`,
  `AuthService.swift:163-195`) read `users/{uid}` and, if it was missing, wrote the whole profile
  with a non-merge `setData` that included `fcmTokens: []`. The backend can create that document
  between the read and the write: the `onUserCreated` Auth trigger does, and so does
  `updateFcmToken`, which `MainTabView.task` calls about a second after sign-in. The app's write
  then replaced the document and wiped the token, and the new user got no pushes until a later
  launch uploaded it again. If the server won before the read instead, the app wrote nothing, and
  the profile kept the server's email-prefix name rather than the name typed at sign-up or Apple's
  full name. The rules allow the wipe on purpose (`firestore.rules:50-58`), because the store
  builds of both apps make that write.
- *How likely on iOS.* A fresh install has nothing to wipe: the FCM token only exists once the
  user allows notifications, and the app asks after sign-in. The exposure is a sign-up on an install
  that already has a token cached, such as a second account after signing out of the first, or a
  reinstall that kept the keychain. Then `MainTabView` uploads it about a second after the auth
  change, and the token is wiped only if `updateFcmToken` stores it between the app's read and its
  write. Measured on dev with the old code (simulator, 9 Dec, UTC): the app called
  `updateFcmToken` at 23:50:24.61, its read finished at 23:50:24.88, and its write takes about
  0.57 s, so the write commits about 0.85 s after the call. In this refresh's runs the token was
  stored 1.3–4.9 s after the app's call (1.8–4.9 s for the first upload after a sign-up). So on
  dev's timings the wipe is uncommon: it needs a slow read and write (a slow network, say) or a
  quicker function, and it was reproduced only with a forced pause. The name loss is a closer
  call. In the old-code run the app's read beat `onUserCreated`'s write by 90 ms (23:50:24.97), so
  the name survived; in the natural-timing run below, `onUserCreated`'s write landed 0.02 s before
  the app's merge. With timings that close either can come first, and when the server's write came
  before the read, the old code wrote nothing and the profile kept the email-prefix name instead
  of the typed or Apple name. How often that happened was not measured.
- *Reproduced on dev.* A scratch Dev build of `a0fec77` (never committed) paused 25 s between the
  read and the write and stood in a placeholder token, because the simulator gets no APNs token.
  For `hLN9MAbZ…`, `onUserCreated` created the document at 23:50:24.97 (tokens 0) and
  `updateFcmToken` stored the token at 23:50:29.48 (tokens 1). The app's write at 23:50:51.0
  left tokens 0 with displayName "Race Old Tester".
- *The fix.* `Services/UserProfileSetup.swift` (new) holds the logic with its Firestore and token
  steps injected; `AuthService.setUpProfile(for:appleFullName:isNewAccount:)` wires it up.
  - The profile is merged (`setData(_:merge: true)`) and never contains `fcmTokens`, so it can't
    remove a token however the document was created.
  - A new account (`isNewUser` for Apple and Google, always for email sign-up) writes its profile
    even when the document exists, so the typed name or Apple's full name replaces the server's
    email-prefix name. A returning account writes only if the document is missing, and writes
    nothing if the read fails.
  - After any write or attempted write, the token is uploaded again
    (`NotificationService.syncTokenWithServer()`), so the last write to the document always adds
    the token.
  - Display-name rules are unchanged: Auth name, then Apple's given and family name, then the
    email prefix, then "User". `photoUrl` is written as an explicit `NSNull` when missing.
- *Tests:* `Tests/UserProfileSetupTests.swift`, 22 tests: the flows for new and returning accounts,
  read and write failures, the upload waiting for a slow write, the exact field set (no
  `fcmTokens`) and the display-name rules. The full suite passed, 77 tests on the iPhone 16e
  simulator, and the Dev build for a real iPhone succeeded.
- *Verified on dev with the fix,* in a scratch build of `cd4d491` with the same pause, now before
  the merge. Two throwaway accounts, both deleted afterwards with the app's Delete Account:
  - `PXn1FidaE7…`: `onUserCreated` created the document at 23:56:00 (tokens 0), `updateFcmToken`
    stored the token at 23:56:02.29 (tokens 1), the merge ran at 23:56:24.25–24.78 and the token
    was uploaded again at 23:56:26.34. Final state: tokens 1, displayName "Race New Tester". The
    2 s poll missed the state between the merge and the re-upload, so:
  - `2aDrCQEtU0…`, watched with a live snapshot listener: tokens 1 at 23:58:43.19 (server), then
    the merge's own commit at 23:59:05.34 showed tokens 1 and displayName "Race Watch Tester",
    before the re-upload at 23:59:06.78. So the merge alone keeps the token, and the re-upload is a
    second safeguard.
  - `2sYg0BQ2gm…`, natural timing (no pause, placeholder token only, 10 Dec, live listener): the
    listener saw `onUserCreated`'s write (email-prefix name, tokens 0) at read time 00:03:03.929
    and the app's merge 0.02 s later, so the server got there first without any forced delay. The
    merge's name replaced the email prefix, and the two token uploads (stored at 00:03:05.19 and
    00:03:06.81) left tokens 1 and displayName "Natural Tester". Deleted afterwards.
- *Real iPhone:* the fixed Dev build (`cd4d491`) was installed on the iPhone 16 Pro over the
  existing app, which kept the user's sign-in, and launched remotely at 00:01:36 UTC on 10 Dec. That
  signed-in launch uploaded the token (00:01:43–:46), and the account held exactly 1 token that no
  other account listed. The sign-up check on the phone itself, with a real FCM token, still needs a
  person to tap through it and was not run. The simulator can't get an APNs token, which is why the
  runs above used a placeholder.
- Not covered: Apple and Google sign-up were not run (they use the same code through
  `isNewUser`), and a returning account with a missing document is covered only by the unit tests.

## Findings

### Critical

**C1. Any signed-in user can edit their own leaderboard score (rules).** **[Fixed; live in prod since 10 Dec 2026]**
*Fixed on `develop` of the web repo (`ad2561f`) and deployed to prod with `54ccd9b`
(`firestore.rules:119-132`): `score` can no longer be written by a client. The owner can still update
`lastVotedAt`, `displayName` and `photoUrl` on their own participant document, which neither app
does (see L23).*
`awardswithfriends-react/firestore.rules:97-100` (participants subcollection) grants
`allow update: if isOwner(userId)` with no field restriction, and `Participant.swift:9` shows
`score` lives on that same document. A user can run one Firestore write from a jailbroken device
or a script using their own ID token and set `score` to any value; both leaderboards
(`LeaderboardView.swift:281-285`, `LeaderboardDisplayView.swift`) display it. Fix: remove client
update rights on participants entirely (the app never writes them; `lastVotedAt` is set by the
`castCeremonyVote` function) or restrict with
`request.resource.data.diff(resource.data).affectedKeys().hasOnly(['lastVotedAt'])`.
The `ceremonyVotes` rule (`firestore.rules:140-143`) has no client writes, but its
`allow read: if isAuthenticated()` lets any signed-in user read every pick (see H2).

**C2. Invite codes are enumerable by any signed-in user (rules).** **[Open; live in prod]**
*Unchanged at `54ccd9b`, now prod: `firestore.rules:103-106` (any signed-in user reads every
competition), `:150-156` (reads `inviteCodes`) and `:119-121` (reads participants). Not made worse by
1.5.0, and fixable in the rules alone: the iOS app reads competitions only by ID for its own
memberships and never reads `inviteCodes`. Keep `|| isAdmin()`, because the web admin's
`Competitions.tsx:176` reads the collection directly.*
`firestore.rules:118-123` lets any authenticated user read `inviteCodes/{code}` and
`firestore.rules:81-84` lets them read every competition document, including `inviteCode`
(`Competition.swift:18`). A client-side `getDocuments()` on either collection lists every code, so
a stranger can join any competition and see its members. The app only ever needs the code
server-side (`CloudFunctionsService.swift:46-48`). Fix: `allow read: if false` on `inviteCodes`,
restrict competition reads to participants (`isParticipant(competitionId)`) and have
`joinCompetition` look the code up with the Admin SDK (it already does).

### High

**H1. Config document is not readable before login, so the forced-update screen cannot cover the login screen yet.** **[Fixed; live in prod since 10 Dec 2026]**
*`config/appVersions` is `allow read: if true` (`firestore.rules:191-196` at `54ccd9b`, now prod). The
forced screen was confirmed over the login screen on dev.*
`AppVersionGate.swift:98-121` listens to `config/appVersions` at app start, but
`firestore.rules:149-151` requires `isAuthenticated()` for `config/*`. Signed-out users get a
permission-denied error, which the gate deliberately treats as "keep last state", so a forced
update is only enforced for signed-in users. Fix in the web repo: add
`match /config/appVersions { allow read: if true; }` ahead of the general `config` rule (the
document contains nothing sensitive) and deploy it before relying on the gate.

**H2. Leaderboard downloads every participant's picks while voting is still open.** **[Open; live in prod]**
*10 Dec 2026: unchanged (`LeaderboardView.swift:7, 166-168, 315-326`; prod rules
`firestore.rules:162-165` for `ceremonyVotes`, `:137-143` for the legacy `votes`). It can't be closed
in the rules alone without breaking shipped builds: `ParticipantPicksView`
(`LeaderboardView.swift:511-545`, via `votesForUser`, `FirestoreService.swift:298-319`) reads other
users' picks, and a rule can't gate a query on each category's lock state. It needs an app change
first (for example a callable that returns picks for locked categories).*
*Worse than first written: the current `ceremonyVotes` rule (`firestore.rules:140-143`) lets any
signed-in user read all picks, not just those of their competitions.*
`LeaderboardView.swift:166-168` always runs `loadCompetitionVotes()`, which subscribes to
`FirestoreService.competitionVotesStream` (`FirestoreService.swift:321-399`): one `participants`
listener plus one `ceremonyVotes` listener per 30 participants, returning every vote of every
participant. The result is only used by replay mode, which is disabled
(`LeaderboardView.swift:7`). Consequences: anyone in a competition can read friends' picks before
the ceremony by opening the leaderboard with a proxy, and each leaderboard visit costs
N participants x categories document reads and re-reads them on every participant change
(`FirestoreService.swift:348-350` tears down and rebuilds all listeners). Fix: subscribe only when
`isReplayFeatureEnabled && replayState.isEnabled`, and in rules deny reading other users'
`ceremonyVotes` until the related categories are locked, or serve the aggregated picks via a
callable function once voting closes.

**H3. Ceremony detail screen leaks three Firestore listeners every time it is opened.** **[Open]**
*10 Dec 2026: unchanged; the `Task {}` blocks are at `CeremonyDetailView.swift:134, 149, 160`.*
`CeremonyDetailView.swift:132-184` starts three unstructured `Task {}` blocks inside `.task`.
Cancelling the `.task` when the view disappears does not cancel them, and each `for try await`
loop never ends, so the categories, votes and competitions listeners (the last one fans out to a
listener per competition) stay alive for the life of the process and keep writing to the dead
view's `@State`. Every open of a ceremony adds another set. Fix: use three sibling `.task {}`
modifiers (as `LeaderboardView` does) or `async let` / `withTaskGroup` inside the single `.task`
so cancellation propagates and `onTermination` removes the listeners.

**H4. Force-unwrapped document IDs can crash.** **[Open]**
*10 Dec 2026: unchanged. Competitions decoded from Firestore always have an ID, so a crash is
unlikely in practice.*
`CompetitionDetailView.swift:210` and `:226` use `competition.id!`. `id` is `@DocumentID` and
optional by construction; a competition decoded from a preview or a future code path with a nil
ID crashes on "Leave" or "Set Inactive". Fix: `guard let competitionId = competition.id else {
error = ...; return }` and show the error (see H6).

**H5. Competitions the user left can reappear, and the list is not refreshed when they leave.** **[Open]**
*10 Dec 2026: likelier than first written. `leaveCompetition` updates the competition document
(`participantCount`, `updatedAt`) in the same batch (`competitions.ts:350-371`), so the stale
per-competition listener fires because of the leave itself. Code at `FirestoreService.swift:160-187,
192-194`.*
`FirestoreService.swift:160-165` removes a left competition from the `competitions` dictionary
but does not `yield` (unless it was the last one, when `:152` yields an empty list), so the UI keeps showing it until an unrelated event fires. Worse, the
per-competition listener created at `:169-186` is never removed for removed IDs (only appended to
`competitionListeners`), so the next update to that competition document re-inserts it into the
dictionary and yields it back into the user's list. Fix: keep listeners in a `[String:
ListenerRegistration]`, remove and delete the entry for `removedIds`, and `yield` the sorted list
after removal. Apply the same pattern to the vote streams.

**H6. Errors are captured but never shown; failures look like empty states.** **[Open]**
*10 Dec 2026: unchanged (`HomeView.swift:20/305`, `CeremoniesListView.swift:7/215`,
`CeremonyDetailView.swift:20/143`, `LeaderboardView.swift:21/299`).*
*Correction: the leaderboard spinner does not hang on a stream error (the `catch` clears
`isLoading`); it hangs only when `competition.id` is nil (`LeaderboardView.swift:288` returns before
loading starts). Also: Leave and Set Inactive (`CompetitionDetailView.swift:212-215, 231-233`)
fail with only a `print`, so the button just stops spinning.*
`HomeView.swift:20`, `CeremoniesListView.swift:7`, `CeremonyDetailView.swift:20`,
`LeaderboardView.swift:21` and `CategoryViewSheet` (`CeremonyDetailView.swift:283`, this one is
shown) each store `error`. In the first four it is written on failure and read nowhere, so a
permission error or index-missing error renders "No Competitions" / "No Ceremonies" or a
misleading empty state (`CeremonyDetailView.swift:143-144` clears loading but shows "No Categories").
Fix: a shared `ErrorStateView` with a Retry action, used wherever `error != nil`.

**H7. Listener bookkeeping in `FirestoreService` grows without bound and has a start/stop race.** **[Open]**
*10 Dec 2026: `myVotesStream` is now dead code, but the race in `competitionVotesStream`
(`:331-391`) runs on every leaderboard visit: leaving the leaderboard before `competitionContext`
returns leaks one participants listener plus one vote listener per 30 participants for the life of
the process.*
Every stream appends to `self.listeners` (`FirestoreService.swift:90,197,237,284,385,387,432,
468,514`) but `onTermination` never removes the entry, and `removeAllListeners()` is only called
from `deinit` of a singleton that never deinitialises. Each registration is small, but it means the
array is a dead structure: `removeAllListeners()` cannot be used to clean up on sign-out.
In `myVotesStream` (`:256-294`) and `competitionVotesStream` (`:323-397`) the listener is
assigned after an `await`; if the consumer cancels first, `onTermination` runs with
`listener == nil`, then the Task continues and attaches a listener nobody will ever remove.
`:387` appends `voteListeners` while it is still empty. Fix: drop the array (the streams already own
their registrations), and after each `await` check `Task.isCancelled` before attaching.

**H8. A new account could lose its push token, or its name, when its profile was first written.** **[Fixed, `cd4d491`]**
*10 Dec 2026: confirmed on a real iPhone (see "Device sign-up check"): the email and Apple sign-ups
each kept exactly 1 token and the typed or Apple name. Prod's `onUserCreated` now only fills missing
fields in a transaction (`users.ts:62-112`), and `updateFcmToken` creates the document if it is
missing (`:157-195`). The rule comment "iOS sends []" (`firestore.rules:50-55`) is still stale; the
rule itself has to stay until 1.2.0, the store version, which sends `fcmTokens: []`, is gone.*
*Found on Android on 9 Dec 2026, then checked, reproduced on dev and fixed for iOS. See "Sign-up
token race" above.*
`AuthService.createUserDocumentIfNeeded` (`a0fec77`, `AuthService.swift:163-195`) read
`users/{uid}` and, if it was missing, replaced it with a non-merge `setData` holding
`fcmTokens: []`. `onUserCreated` or `updateFcmToken` can create the document between that read and
write, so the write wiped a token the server had just stored, and the user got no pushes until a
later launch. When the server won before the read, the app skipped its write and the profile kept
the email-prefix name instead of the typed or Apple name. On dev's timings the token wipe is
uncommon: the token has to be stored within about 0.85 s of the upload call, and the runs here took
1.3–4.9 s. The name loss needs only `onUserCreated` to beat the app's read, and the two came within
0.1 s of each other, in either order, in the runs measured. Fixed by `UserProfileSetup`: merge
without `fcmTokens`, always write a new account's profile, and upload the token after the write.
Backend follow-up, once no installed build of either app sends `fcmTokens: []`: tighten the
`users` update rule (`firestore.rules:50-58`) so a client can no longer clear the list. Its comment
("iOS sends []") is out of date with this fix.

### Medium

**M1. Winner display ignores the new multi-winner model.** **[Open]**
*11 Dec 2026: unchanged by the grid. The sheet's winner card still uses `category.winner`
(`CeremonyDetailView.swift:330`); the tiles use `isCorrectNominee` (`:387`) and mark every winner in
a tie.*
*10 Dec 2026: the backend's `setCategoryWinner` writes `winnerId` (the first winner) and
`correctNomineeIds` (`admin.ts:131-138`), so in practice a tie shows only the first winner in the row
and sheet. The nominee badges use `isCorrectNominee` and are right.*
`Category.swift:56-58` now defines `hasWinner` from `correctNomineeIds`, but `winner`
(`Category.swift:60-63`) still resolves only `winnerId`. `CeremonyDetailView.swift:224` and
`:334` use `category.winner`, so a category whose winners are stored only in `correctNomineeIds`
shows a trophy icon with no name, and ties show only the first winner. Fix: derive the row and
sheet from `resolvedCorrectNomineeIds` (as `ReplayScoring.winnerNames` already does) and move
that helper onto `Category`.

**M2. FCM token is only uploaded when it rotates, and is logged.** **[Fixed, `1aa168c` + follow-up]**
*10 Dec 2026: confirmed on a real iPhone for email, Apple and Google sign-in. `getCurrentToken()` is
now used (`NotificationService.swift:58`).*
*The token is now uploaded after every sign-in and whenever the APNs token arrives while signed in,
with the cached token as fallback; the log line is gone. See "Push notification fix".*
*The notification prompt now calls `registerForRemoteNotifications()` on signed-in launches when
already authorised, but that does not resend the token to `updateFcmToken`.*
`AppDelegate.swift:78-90` sends the token to `updateFcmToken` whenever the Messaging delegate
fires, which is typically at launch, before sign-in; the callable then fails (`print` only) and the
token is not resent after the user signs in, so push notifications silently never arrive for a user
who signed in during that launch. The token is also printed at `:80`. Fix: on auth state change to
signed-in, call `Messaging.messaging().token()` and upload; drop the log. `NotificationService
.getCurrentToken()` (`NotificationService.swift:41`) already exists for this and is unused.

**M3. Forced-update overlay does not cover modals that are already presented.** **[Fixed, `f24c2d0`]**
*10 Dec 2026 edge case: the window attaches to one scene, so on an iPad with a second app window,
sheets in that other window are not covered.*
`AppVersionGateView.swift:50-61` (new code) uses a root `ZStack` as specified. SwiftUI sheets
and full-screen covers (vote sheet, trailer player, invite sheets, paywall) are presented in a
separate presentation layer above the root view, so if Force update flips on while one is open
the modal stays interactive even though the content underneath is disabled. Fix: present the
`ForcedUpdateScreen` in its own `UIWindow` at `.alert + 1` level, or have the gate dismiss
presentations via an environment flag before showing the overlay.
*Confirmed live on 9 Dec 2026 (dev simulator, 1.4.0): with the Sign Up sheet open and the keyboard
up, ticking Force update left the sheet on top; its fields and Cancel were dead (disabled state
propagated) and only an undiscoverable swipe-down revealed the update screen. Fixed on this branch:
`ForcedUpdateWindow` (in `AppVersionGateView.swift`) hosts the screen in a `UIWindow` at
`.alert + 1`, resigns the first responder, and is torn down on unblock. Re-tested: covers sheet and
keyboard, swipe-down reveals nothing, text updates live, Update now opens `storeUrl`, and the sheet
is interactive again after the minimum is lowered.*

**M4. Home list re-subscribes and flashes a spinner after every sheet.** **[Open]**
*10 Dec 2026: now `HomeView.swift:22, 157-166, 180-182`.*
`HomeView.swift:156-165` and `:179` regenerate `refreshTrigger` when the Create or Join sheet
closes, cancelling and recreating the live `myCompetitionsStream` (and all nested listeners) even
though the stream already delivers the new competition. It also sets `isLoading = true`, so the
list disappears behind a spinner for a moment. Fix: remove `refreshTrigger`; the stream is live.

**M5. `isAuthenticated`-only reads expose more than the UI shows.** **[Open]**
Hidden ceremonies/categories (`CeremoniesListView.swift:17`, `FirestoreService.swift:80`),
blocked participants (`FirestoreService.swift:232,344`) and inactive competitions
(`HomeView.swift:63`) are all filtered on the client after download. Anything "hidden" or
"blocked" is still readable by any signed-in user with the same rules. Fix: filter server-side in
queries (`whereField("hidden", isEqualTo: false)` needs the field to be present, so backfill it) and
mirror the restriction in rules.

**M6. `AuthService.errorMessage` is never cleared and drives control flow.** **[Fixed in 1.5.0 build 20]**
*Fixed 10 Dec 2026 on `feature/release-1.5.0` before the store upload, at the user's request.*
- *How:* a new `AuthAttempt.run` (`Services/AuthAttempt.swift`) runs each sign-in and sign-up. It
  clears `errorMessage` first, then shows only that attempt's failure. When the user closes the Apple
  or Google sheet (`ASAuthorizationError.canceled`, `GIDSignInError.canceled`) it shows nothing.
- *Apple* clears when the button is tapped (`handleSignInWithAppleRequest`), and its completion goes
  through `AuthAttempt.run`. So do Google, email sign-in and email sign-up.
- *Sign-out and Delete Account* clear the message, so the login screen opens clean.
- *Sign-up sheet:* `signUp` now returns whether the account was created, and `SignUpView` dismisses
  on that rather than on whether some earlier error is still set. The login screen also clears the
  message when it opens the sign-up sheet and when the sheet closes, so the two screens no longer
  show each other's errors.
- *Tests:* 11 in `Tests/AuthAttemptTests.swift`; the suite is 109 tests in 8 files, all passing.
- *Not checked on a device after the fix.*

*History:*
*10 Dec 2026, Dev build 1.5.0 (19) on an iPhone 16 Pro: an old "The supplied auth credential is
malformed or has expired" stayed on the login screen through later sign-ins and sign-outs. Also,
closing the Apple sheet without signing in sets `errorMessage` to the raw cancel error, "The
operation couldn't be completed. (com.apple.AuthenticationServices.AuthorizationError error 1001.)"
(`AuthService.swift:82-83`); a cancelled Google sign-in does the same (`:115`). Both unchanged since
1.4.0. Fix as below, and ignore `ASAuthorizationError.canceled` and `GIDSignInError.canceled`.*
`AuthService.swift:61,79,83,92,99,115,125,140` set the message but nothing resets it. The same
message is rendered on both `LoginView.swift:139` and `SignUpView.swift:106`, so an Apple sign-in
failure is still shown on the sign-up sheet, and `SignUpView.swift:84` decides whether to dismiss
based on whether any earlier error is still set. Fix: clear `errorMessage` at the start of each
auth method, or return `Result`/throw and let each view own its error.

**M7. Retroactive `Identifiable` conformance on `String`.** **[Open]**
`CeremonyDetailView.swift:4-6` declares `extension String: @retroactive Identifiable`, a global
conformance that will clash at link time if any dependency adds the same one (YouTubePlayerKit,
Kingfisher and Firebase are all plausible). Fix: wrap the trailer ID in a small `struct
TrailerID: Identifiable` or use `.sheet(isPresented:)`.

**M8. Accessibility: tappable rows and dismissals that VoiceOver cannot operate.** **[Partly fixed]**
*11 Dec 2026: the nominee rows are fixed by the poster grid. Each tile that can be picked is a
`Button` with the `isSelected` trait, a label built from the title, subtitle and winner state, and
the hint "Removes your pick" when a tap removes the pick (`NomineePosterGrid.swift:76-83`,
`NomineePosterCellState.swift:95-158`); a tile that can't be picked is one element labelled the same
way, or a "Play trailer for …" button when it has a trailer; the corner play button is a labelled
button of its own and is hidden from VoiceOver when the card itself plays the trailer. The rest of
the list stands (the old `CeremonyDetailView.swift:669` cite is gone). New gaps in the grid: L30,
L32.*
*10 Dec 2026: card tap now at `HomeView.swift:283-288`. Add `TrailerPlayerView.swift:100-105`: the
close "X" has no label. The new year rows (`CeremonyYearRow`, `CurrentSeasonEmptyRow`) are fine.*
`HomeView.swift:265-270` makes the whole card tappable with `onTapGesture` (no button trait, two
nested real buttons inside), `CeremonyDetailView.swift:669` selects nominees with `onTapGesture`
and no `isSelected` trait, `LeaderboardDisplayView.swift:115` dismisses only by tapping
anywhere, and icon-only buttons (`HomeView.swift:113`, `CeremoniesListView.swift:35`,
`CeremonyDetailView.swift:65`, `CompetitionDetailView.swift:167`, `LeaderboardView.swift:121`,
`AppUpdateBanner.swift:35`) have no `accessibilityLabel`. (The new notification prompt combines each
benefit row into one VoiceOver element and its buttons are labelled text buttons.) Fix: use `Button` with `.buttonStyle(.plain)`, add
`.accessibilityAddTraits(.isSelected)` for the chosen nominee, give the display view an explicit
Close button, and label icon buttons.

**M9. No reproducible dependency resolution.** **[Open; mattered for this release]**
*10 Dec 2026: the release worktree resolves firebase-ios-sdk 12.19.3, GoogleSignIn 9.2.0 and
Kingfisher 8.17.1, the versions 1.5.0 was tested with, while the main checkout resolves 12.7.0,
9.0.0 and 8.6.2. What ships depends on which checkout archives. 1.5.0 was archived from the release
worktree. Package references are at `project.pbxproj:1043-1074`.*
`.gitignore:18` ignores `Package.resolved`, and all four packages use `upToNextMajorVersion`
(`project.pbxproj` package references), so two developers or CI can build different Firebase /
Kingfisher versions. Fix: commit `Package.resolved`.

**M10. Test coverage.** **[Partly fixed]**
*11 Dec 2026: 173 tests in 11 files on this branch: `AuthAttemptTests` (11, from 1.5.0 build 20)
and the grid's `NomineePosterCellStateTests` (46), `NomineeImageURLTests` (11) and
`BestPictureCategoryTests` (7). The pick rules, the tile's display and accessibility state, the TMDB
size upgrade and the Best Picture match are covered. Not covered: the grid view itself, the sheet's
selection and vote listener (`CeremonyDetailView.swift:480-500`) and image loading; there is no
snapshot or UI test target.*
*10 Dec 2026: 98 tests in 7 files, adding `CeremonyYearGroupingTests` (21). Still not covered:
`NotificationPromptCoordinator`, `PushRoute` and the tap routing (M14, L16), `AppVersionGate`'s
`hasResolved` and `isPromptingForUpdate`, a device ahead of UTC in the year grouping (M15), plus the
items below.*
Before these branches the project had no test target. `Tests/AppVersionGateTests.swift` covers the
version gate and `Tests/NotificationPromptPolicyTests.swift` the prompt policy and store. Since
then: `NotificationRowStateTests`, `SignOutCoordinatorTests`, `ForegroundPresentationTests` and
`UserProfileSetupTests` (the profile write after sign-in, 22 tests); 77 tests in all. Not
covered: `NotificationPromptCoordinator` and the new `AppVersionGate.hasResolved` /
`isPromptingForUpdate` (the coordinator talks to `NotificationService`, a `final` singleton with a
private `init`, so there is no seam; a small `NotificationAuthorizing` protocol would make it
testable); nothing covers `FirestoreService` stream merging (H5), `ReplayScoring`,
`Category.resolvedCorrectNomineeIds`, or `CompetitionStatus`/sorting logic in `HomeView`. Fix:
extract the pure pieces (sorting, filtering, scoring) into testable types and add tests; consider a
Firestore emulator target for the stream logic.

**M11. No way back to notifications after "Not now".** **[Fixed, `b632ccc`]**
*Fixed: `ProfileView` now has a Notifications row in the App section, driven by
`NotificationRowState` (`Services/NotificationRowState.swift`, 8 tests in
`Tests/NotificationRowStateTests.swift`). Not asked: "Turn on notifications", which runs the system
request directly, ignoring the prompt's snooze and 3-dismissal limit. Denied: "Off" with the hint
"Turned off in Settings. Tap to change."; tapping opens
`UIApplication.openNotificationSettingsURLString` (always available at the 18.6 deployment target,
so no `openSettingsURLString` fallback is needed). Authorised, provisional or ephemeral: "On";
tapping opens the same page. The row refreshes when Profile appears and whenever the app returns to
the foreground. Same states and copy as Android. Verified in the simulator: all three states, and
the request from the row after three dismissals. The simulator's cut-down Settings app has no
per-app pages, so where the Settings link lands and the refresh after changing the switch there
still need a device check.*
iOS only shows a Notifications switch for an app in Settings after the app has requested permission.
A user who taps "Not now" on the new prompt has not been asked yet, so Settings has nothing to turn
on, and the app offers no other entry point; they must wait for the 7-day snooze (and after three
dismissals, never). Before this branch the system alert appeared at once, so this is a regression
in reachability. Fix: a Notifications row in `ProfileView` that requests permission when
`.notDetermined`, opens `UIApplication.openNotificationSettingsURLString` when denied, and shows
"On" when authorised.

**M12. FCM tokens are never removed on sign-out.** **[Fixed; app `1aa168c`, backend live in prod since 10 Dec 2026]**
*10 Dec 2026: `removeFcmToken` is on prod (`users.ts:216-247`, exported at `index.ts:10`), the
backend prunes tokens that fail to send (`notifications.ts:14-18, 110, 198-235`), and
`updateFcmToken` takes the token off any other account that lists it (`users.ts:120-131, 199-206`).
Seen working on a real iPhone (07:39:39 and 07:42:53 UTC). What remains is an offline sign-out
(L19).*
*iOS sign-out now calls `removeFcmToken` (`arrayRemove`) before signing out, deleting the token if
that fails. The callable is now on dev: a real-iPhone sign-out on 9 Dec 2026 logged "FCM token
removed". It is not yet on prod. Until it is, every iOS sign-out against prod waits for the call to
fail (up to 5 s, now shown as "Signing out…", L13) and falls back to deleting the token. Android is being handled separately. Pruning tokens that return
`registration-token-not-registered` when sending is still worth doing on the backend.*
`updateFcmToken` stores tokens with `arrayUnion` (`functions/src/users.ts:91`) and nothing removes
them (no `arrayRemove` and no pruning of dead tokens anywhere in `functions/src`):
`AuthService.signOut()` does not call the backend or `Messaging.messaging().deleteToken()`, and
Android's `AuthRepository.signOut()` does the same.
After user A signs out and user B signs in on the same device, the device token sits in both users'
`fcmTokens`, so B receives A's "New Player Joined" and "Voting Has Closed" pushes. Fix: on sign-out,
call a `removeFcmToken` callable (`arrayRemove`) before `Auth.signOut()`, or delete the token so FCM
issues a new one; prune tokens that return `registration-token-not-registered` when sending.

**M13. Delete Account can run out of time on the server (backend).** **[Fixed in the backend; live in prod since 10 Dec 2026]**
*`deleteAccount` (`users.ts:369-477` at `54ccd9b`) now has `timeoutSeconds: 120` (`:372`), looks up
only the user's own records (owned competitions by `createdBy`, memberships and votes by
`odUserId`), and checks the three lookups' indexes first (`:386-398`). The indexes are READY on prod
(checked 10 Dec). On the device, empty accounts were deleted in 8.5 s and 9.0 s. Left over: the app's
callable keeps the 70 s default (`CloudFunctionsService.swift:183-191`), so a run longer than that
shows an error while the server finishes; trying again completes it.*
`deleteAccount` (`functions/src/users.ts:230-`, web repo) sets no `timeoutSeconds`, so it gets the
60 s default for 2nd-gen functions; there is no `setGlobalOptions`. After deleting the competitions
the user owns, it reads every document in `competitions` and checks each one in turn with
sequential `await`s, so its run time grows with the whole collection, not with the user's own data.
The profile and the Auth account are deleted last. On dev, four brand-new accounts with no
competitions took 48.1 s, 19.3 s, 44.5 s and 18.5 s (9 Dec, 23:48–23:59 UTC), and the Android
session measured up to 51 s, so even an empty account is already close to the limit. Past 60 s the
function is stopped part-way: the owned competitions and some memberships are gone, but the
profile and the sign-in remain, and the app (which waits 70 s, the callable default,
`CloudFunctionsService.swift:183-`) shows an error after "Deleting Account…". Trying again
continues from where it stopped. Fix on the backend: query only the competitions the user owns or
takes part in (`participants` collection group, or a per-user index), delete in batches, and set an
explicit `timeoutSeconds`.

**M14. Tapping a "New Award Show Added!" push often opens nothing.** **[New]**
`CeremoniesListView.openRoutedCeremony()` (`CeremoniesListView.swift:122-128`, called from
`:107-112`) runs as soon as the route is set or the list stops loading, clears the route first, and
then looks only in the list the screen already has. That list is often out of date for exactly the
ceremony a `new_ceremony` push is about (`notifyAllUsersAboutCeremony`, `admin.ts:3298-3365`):
- *App suspended in the background:* a ceremony added after suspension isn't in the in-memory list
  at tap time.
- *Cold start with a cache:* `addSnapshotListener` raises the cached snapshot first
  (firebase-ios-sdk `FIRQuery.mm:187-193`, `query_listener.cc:133-165`), which lacks the new
  ceremony; `isLoading` turns false on it and the route is dropped before the server's list arrives.
- *Hidden when cached:* a ceremony cached while still hidden is also dropped.

The user lands on the Ceremonies tab with nothing opened, and the ceremony appears in the list a
moment later. "Voting Has Closed!" pushes, about ceremonies the device already has, are not
affected. New in 1.5.0 (tap routing is new), so a gap rather than a regression, and the release
notes were worded around it. Found by reading the code and the SDK; not reproduced. Fix: on a
ceremony route, fetch `ceremonies/{id}` with `getDocument()` (server first) and open it if it isn't
hidden, or keep the route until a snapshot with `!metadata.isFromCache` has been checked, with a
timeout.

**M15. Ceremonies dated July–December leave "This season" before they air for users east of the US.** **[New]**
`CeremonyYearGrouping.sections` (`Models/CeremonyYearGrouping.swift:57-63, 78`) keeps an earlier
year open only while one of its ceremonies is upcoming, comparing the ceremony's UTC day (dates
are stored at UTC midnight of the US date; web admin `Ceremonies.tsx:172`) with today's date in the
device's time zone, and it ignores `status == .live`. After 1 July the season year is the next year,
so a July–December ceremony's year closes at local midnight of the day after its US date. Example:
Emmys on Sunday 12 Sep 2027, stored as `2027-09-12T00:00Z`: Sydney collapses the whole 2027 year
into "Previous seasons" about 10 hours before the 10:00 AEST broadcast, when people make their last
picks; London about 1 hour before the 01:00 BST start; Los Angeles keeps it open all day. Confirmed
by running a copy of the function (Sydney or London during the broadcast: season 2028, "This season"
empty, 2027 collapsed). Test Case 6's "dayAfter" assertion encodes this behaviour. It can't happen
until a July–December ceremony exists (most likely the 2027 Emmys); the current data is all
January–March. Fix: keep a year open while any of its ceremonies is `.upcoming` or `.live` (pass a
status closure), and/or allow a day of grace; add an east-of-UTC "day after" test.

**M16. A competition's owner can rewrite or delete it directly (rules).** **[New; backend]**
`firestore.rules:108-114` (prod, `54ccd9b`) lets any signed-in user create a competition document
and its owner update any field or delete it. An owner can set `status` back to `"open"` after the
admin's `closeCompetition` (`admin.ts:915`) or a lock (`admin.ts:1015-1022`); change `hidden`,
`createdBy`, `ceremonyYear` or `event`; write a `status` outside the enum, which makes the
competition silently vanish for every member (decoding fails at `FirestoreService.swift:175`); or
delete it, orphaning its invite code and participants. Separately, `setCompetitionInactive` sets
`"open"` unconditionally when reactivating (`competitions.ts:422`), so inactivating and reactivating
also undoes an admin close or lock. No client writes competitions (iOS, Android's
`FirestoreDataSource.kt` and the web admin were checked). Fix: `allow create, update, delete: if
false;`, and have `setCompetitionInactive` refuse closed or locked competitions or restore their
earlier status. Doesn't block the app release.

### Low

**L1. Dead and duplicated code.** **[Open]**
*11 Dec 2026: `NomineeViewRow` and `NomineeVoteRow` are deleted by the poster grid.
`CloudFunctionsService.castVote`, `AppUser`, `AppUpdateService`, the paywall and `project.yml` still
stand.*
*10 Dec 2026: `NotificationService.getCurrentToken` is now used and comes off the list. Add:
`NomineeViewRow` (`CeremonyDetailView.swift:677-723`), `CloudFunctionsService.castVote` (`:110`) and
`AppUser` (`User.swift:4`) are unused. `AppUpdateService` is started from `HomeView.swift:184` and
`CeremoniesListView.swift:105`; 1.5.0 users can see both its banner and the new gate's alert.*
`StoreService`, `PaywallView`, `products.storekit` and `ConfigService.requiresPaymentForCompetitions`
are inert because `StoreService.swift:15-18` hard-codes access to `true`. `AppUpdateService` /
`AppUpdateBanner` (iTunes lookup) now overlaps with the Firestore gate and is kicked off from two
places (`HomeView.swift:183`, `CeremoniesListView.swift:78`), which can run two lookups
concurrently on first launch. Unused: `FirestoreService.competition(id:)` (`:206`),
`myVotesStream` (`:247`), `currentCeremony()` (`:478`), `NotificationService.getCurrentToken`,
`HomeView.isCompetitionTappable` (`:77`, called but always returns true), `Vote.isCorrect`, `project.yml` (stale
XcodeGen manifest with a different bundle ID and Firebase 11). Fix: delete, or keep one update
mechanism.

**L2. Share and copy text inconsistencies.** **[Partly fixed]**
*11 Dec 2026: the sheet's "voting on the Oscars" text is gone; the strip says "Join a competition
to vote" (`JoinCompetitionStrip.swift:16`). The ceremony screen's banner
(`CeremonyDetailView.swift:103`) and the three invite messages stand.*
*10 Dec 2026: current lines `HomeView.swift:317`, `CompetitionDetailView.swift:91`,
`CreateCompetitionView.swift:118`, `CeremonyDetailView.swift:382`.*
*The login screen now says "Awards With Friends" (`ac7bfa5`); the rest stands.*
Three different invite messages: `HomeView.swift:299` (with App Store link),
`CompetitionDetailView.swift:91` and `CreateCompetitionView.swift:118` (no link, "Oscar
predictions"). `LoginView.swift:22-26` still says "Oscars With Friends" and
`CeremonyDetailView.swift:382` says "voting on the Oscars" although the app covers multiple award
shows. Fix: one `InviteMessage.make(for:)` helper and event-neutral copy.

**L3. Documentation drift.** **[Open for `CLAUDE.md`]**
*10 Dec 2026: also, `CLAUDE.md` gives the bundle ID as `com.awardswithfriends.app` (the real one is
`com.aamsco.awardswithfriends`), says iOS 18+ against an 18.6 deployment target, and its Firestore
rules section bears no relation to the deployed rules.*
`CLAUDE.md` describes `EmailSignInView`, `CategoryDetailView`, `CeremoniesView`,
profile editing, pull-to-refresh, an `awardswithfriends://` URL scheme and notification deep
links, none of which exist (notification taps now open the competition or ceremony, but there is
still no URL scheme). Field names differ too
(`photoURL`/`fcmToken` in docs vs `photoUrl`/`fcmTokens` in `UserProfileSetup.swift:134-144` and
the backend). Fix:
trim the docs to what ships or track the gaps as backlog items.

**L4. Logging of user data.** **[Partly fixed]**
*The FCM token print is gone (`1aa168c`).* `LeaderboardView.swift:554` still prints participant
display names and competition IDs. Fix: use `os.Logger` with `.private` interpolation
or remove.

**L5. Build settings.** **[Open]**
Project-level `IPHONEOS_DEPLOYMENT_TARGET = 26.2` (`project.pbxproj:588,646,709,767`) vs target
`18.6`; harmless but confusing. `SWIFT_VERSION = 5.0` with `SWIFT_DEFAULT_ACTOR_ISOLATION =
MainActor`: consider moving to Swift 6 language mode so the Firestore callback isolation
assumptions in `ConfigService`, `EventTypeCache` and `AppVersionGate` are compiler-checked.

**L6. Minor correctness nits.** **[Open]**
*10 Dec 2026: rows inside a collapsed year aren't built, so the per-row categories listener now
applies to fewer rows (`CeremoniesListView.swift:268-282`). Also: if `commitChanges()` throws during
email sign-up (`AuthService.swift:131-141`), the profile write is skipped and the name stays the
email prefix.*
`AuthService.swift:90` uses `connectedScenes.first` for the Google Sign-In presenter, which can
pick the wrong scene with multiple iPad windows (it and `:91` also draw "no 'async' operations
occur within 'await'" warnings); `CategoryViewSheet` (`CeremonyDetailView.swift:
542-550` at `cb6f194`) starts an unstructured timeout task that may call `dismiss()` after the sheet is gone;
`AuthService.swift:202` `fatalError` on `SecRandomCopyBytes` failure is the Apple sample pattern
but could return a failure instead; `CeremonyRow` (`CeremoniesListView.swift:176-190`) opens a
categories listener per row when `categoryCount` is missing.
*10 Dec 2026: the nit about storing an `Optional` as `Any` in the profile write is gone;
`UserProfileSetup.profileFields` writes `NSNull()` explicitly.*

**L7. Image loading.** **[Partly fixed; re-scoped to the poster grid]**
*11 Dec 2026: the 50×70 thumbnails are gone with the rows. The grid loads each poster with `KFImage`
(`NomineePosterGrid.swift:158-162`) after `NomineeImageURL.displayURL` has raised TMDB sizes below
`w500` to `w500` (`NomineeImageURL.swift:9-36`), and the sheet's winner card uses the same URL
(`CeremonyDetailView.swift:349`), so the two share one cache entry. A `w500` poster (500×750) is
about right for a tile: 135–200 pt wide on an iPhone at 3x, at most 240 pt on an iPad at 2x. What
remains: nothing downsamples, so Kingfisher keeps each decoded poster at full size in its memory
cache (about 1.5 MB each, 10–15 MB for a Best Picture category), and a non-TMDB URL (an uploaded
image of any size) is decoded at whatever size it comes in. Kingfisher's defaults apply, nothing is
configured: memory cache capped at a quarter of RAM with a 5-minute expiry, disk cache 7 days with no
size cap. Fine for today's categories; add a `DownsamplingImageProcessor` sized to the tile, with
`.cacheOriginalImage()`, before posters get bigger or categories longer.*
`KFImage` thumbnails (`CeremonyDetailView.swift:610`; `:684` is in the unused `NomineeViewRow`) load TMDB `w500` images into 50x70
frames without downsampling. Fix: `.setProcessor(DownsamplingImageProcessor(size:))` with
`.cacheOriginalImage()`, or request a smaller TMDB size.

**L8. The notification prompt can block an optional-update alert.** **[Open]**
`AppVersionGate.hasResolved` turns true on the first listener callback, which can be a cached
snapshot. If the cache says "up to date" and the server then reports an optional update, the prompt
sheet may already be up and the "Update available" alert waits behind it until the sheet closes.
Forced updates are not affected (they use their own window). Fix: ignore
`snapshot.metadata.isFromCache` when setting `hasResolved`, or present the alert after the sheet
closes.

**L9. The notification prompt can be skipped for a launch.** **[Open]**
`presentIfEligible()` sets `isPresented` when the gate allows it; if another sheet or alert is
already presented from `MainTabView` at that moment, SwiftUI drops the presentation and resets the
binding, and nothing retries until the next launch. Low impact (it simply shows next time). Fix:
retry on `scenePhase == .active`, or present from the root once other modals close.

**L10. The version-gate listener stops for good after any error.** **[Open; less likely now]**
*10 Dec 2026: with H1 live in prod, signed-out users no longer get permission-denied, so the main
trigger is gone. The wrong comment is at `AppVersionGate.swift:109-110`.*
Firestore removes a snapshot listener after it reports an error, but `AppVersionGate.start()`
(`AppVersionGate.swift:98-121`) keeps the dead registration in `listener`, so `start()` never
re-attaches, and the comment "Firestore keeps retrying on its own" is wrong for errors (it retries
only while offline). A transient permission or network error at launch therefore leaves the gate
blind until the next cold start. Fix: on error, set `listener = nil` and re-attach after a backoff.

**L11. Hidden ceremonies leak into pickers.** **[Open; worse than written]**
*10 Dec 2026: `CreateCompetitionView` defaults to `ceremonies.first` (`:32`), the newest-dated
ceremony, so a hidden future ceremony that is still being prepared becomes the default pick, and the
backend's `createCompetition` doesn't check `hidden` either. Chips: `CeremoniesListView.swift:33-36`
vs `:39`.*
`CeremoniesListView.swift:17` filters hidden ceremonies from the list, but the event chips
(`eventNames`, `:11-14`) are built from the unfiltered array, and `CreateCompetitionView` loads
`FirestoreService.ceremoniesList()` (`FirestoreService.swift:487-493`) with no `hidden` filter, so a
hidden ceremony can be picked for a new competition. Fix: filter `hidden != true` in both.

**L12. Wrong empty state under the All filter.** **[Open]**
*10 Dec 2026: now `HomeView.swift:141-147, 245-266`.*
`HomeView.swift:140-143` shows `filteredEmptyState` when every competition is filtered out
(hidden, or inactive and not yours) even with the All filter, and that view
(`:227-247`) only knows "Mine" and "Joined" wording, so it says "No Competitions Joined" and offers
Join. Fix: treat `.all` like the unfiltered empty state.

**L13. Sign-out gives no feedback while it waits.** **[Fixed, `9fb4cf4`]**
*10 Dec 2026: prod now prunes dead tokens (M12), so option (b) below, capping `removeFcmToken` at
about 2 s with the `deleteToken()` fallback, is now safe if shorter sign-outs are wanted.*
*Seen on a real iPhone on 9 Dec 2026: about 5 s with nothing on screen, with `removeFcmToken`
deployed on dev but cold. Fixed with `SignOutCoordinator`, a blocking "Signing out…" overlay and a
disabled Sign Out row; see "Sign-out progress" above.*
`ProfileView.swift:163-166` started `authService.signOut()` in a `Task` after the confirmation
dialog closed, and sign-out waits for `removeFcmToken` (up to 5 s,
`CloudFunctionsService.swift:174-179`). Nothing on screen changed meanwhile, so the button looked
dead and could be tapped again, starting a second sign-out, and the rest of the signed-in app stayed
usable.
*Still open: the wait itself.* It is mostly the function's cold start. Ways to shorten it, not
done: (a) keep one warm instance of `removeFcmToken` (`minInstances: 1`). This is safe, because the
app does not change and the removal still completes, but it costs a little per month and is a
backend change. (b) Cap the callable at about 2 s and fall back to `Messaging.deleteToken()`, as a
failure already does. The server copy is then not removed; it only stops working, and is cleaned
up only if the backend prunes tokens that fail to send, which it does not do yet (M12). So (b) is
safe only once that pruning exists. Running `deleteToken()` alongside the callable is not safe: it
does not shorten the wait unless the callable is dropped, and if the callable is dropped the
server copy stays.

**L14. The token can be uploaded two or three times per launch.** **[Open; seen on a real iPhone]**
*10 Dec 2026: a new account now adds one more upload after its profile write (three on each device
sign-up). Still harmless.*
On a signed-in launch with permission granted, the Messaging delegate, `MainTabView.task` and the
APNs callback (`AppDelegate.swift:21-28`) can each call `updateFcmToken` with the same token. It is
idempotent (`arrayUnion`), so this only costs a few callable invocations per launch. Fix if it
matters: remember the last token uploaded for the current uid and skip repeats.
*Seen on 9 Dec 2026 with the Dev build on an iPhone 16 Pro: three calls on a signed-in launch
(06:34:03, :06 and :10 UTC), three more after a restart (06:36:38, :40 and :42), and two after a
Google sign-in (06:41:32 and :34). The account still held exactly one copy of the token. This is
harmless.*

**L15. ~~A signed-in launch on a real iPhone uploaded no token.~~** **[Withdrawn: wrong]**
This entry said that the 06:33:58 UTC launch on the iPhone sent no `updateFcmToken` request. That
was wrong. The `firebase functions:log` query it relied on returned incomplete windows: repeated
calls gave different time ranges, and none of them reached 06:34. Dev's logs, as read in the
coordinating session, show the launch uploaded the token; see "Device test" above. There is no
upload defect. The only real issue is the repeated calls in L14.

**L16. A competition push can be dropped on a cold start, or open a hidden competition.** **[New]**
`HomeView.swift:189-204`. `myCompetitionsStream` yields once per competition document
(`FirestoreService.swift:168-186`), so on a cold start the first list can hold 1 of N competitions;
`isLoading` turns false on it and `openRoutedCompetition()` clears the route if the tapped one isn't
there yet. Timing-dependent, not reproduced. Also, the lookup at `:201` searches `competitions`,
not the filtered `sortedCompetitions`, so a hidden competition, or an inactive one the user doesn't
own, can be opened (the ceremony route does filter hidden ones). Fix: look up in
`sortedCompetitions`, and fetch `competitions/{id}` instead of relying on the first yield (or only
clear `isLoading` once every competition has reported).

**L17. "This season · YYYY" can sit over the previous year's ceremonies.** **[New]**
`CeremoniesListView.swift:158-166` with the grouping's `:78`. From 1 July until a previous-year
ceremony passes, the whole previous year sits under "This season · next year" (1 Aug 2026 in
Sydney: "This season · 2027" lists Emmys 2026 and Golden Globes 2026). The event filter also runs
before the upcoming check, so choosing a chip can move a ceremony from "This season" into a
collapsed year. Fix: label the section by the years it shows, or add a "Still open from 2026"
section.

**L18. Ceremony dates show one day early west of UTC.** **[New; unchanged since 1.4.0]**
`CeremoniesListView.swift:244-248` formats the date with `Text(date, style: .date)` in the device
time zone, but dates are stored at UTC midnight, so the Oscars on 2027-03-14 show as 13 March in
New York or Los Angeles. It now also disagrees with the grouping, which reads the date in UTC
(Case 8: a 1 Jan ceremony shows "31 Dec 2026" under 2027). Fix: format in GMT.

**L19. Signing out while offline leaves the device receiving that account's pushes.** **[New]**
`NotificationService.swift:77-87`. Offline, `removeFcmToken` fails and the fallback
`Messaging.deleteToken()` clears only the device's copy (`FIRMessagingTokenManager.m:442-444`); the
deletion at FCM needs the network. The token stays live and listed on the old account until it is
uploaded under another account (`users.ts:199-206`) or FCM retires it. Fix: remember the token and
retry the removal later, or accept it.

**L20. After "Couldn't Sign Out", the account has no push token until the next launch.** **[New]**
`SignOutCoordinator.swift:47-53`: the token is already removed from the account when the local
sign-out fails, and nothing uploads it again (the `MainTabView` task doesn't re-run). Rare. Fix:
call `syncTokenWithServer()` when the local sign-out fails.

**L21. Sign Out stays tappable while Delete Account is running.** **[New; unchanged since 1.4.0]**
`ProfileView.swift:135`; only Delete Account checks `isDeletingAccount` (`:153`). Starting Delete
Account and then confirming Sign Out signs the user out while the deletion runs; if it then fails,
its error alert never shows because `ProfileView` is gone. Fix:
`.disabled(authService.isSigningOut || isDeletingAccount)`.

**L22. A second ceremony tap while a tapped ceremony is open can show the first one's categories.** **[New]**
`CeremoniesListView.swift:95-99` with `CeremonyDetailView.swift:71`, whose `.task` has no `id`:
when `routedCeremony` changes while the destination is open, SwiftUI keeps the same view, so the
title changes but the categories and votes stay those of the first ceremony. Reasoned from the code,
not run. Fix: `.task(id: ceremony.id)` or `.id(ceremony.id)` on the destination.

**L23. Participant display fields are client-writable with no checks (rules).** **[New; backend]**
`firestore.rules:126-128` (prod) lets a user write their own participant's `displayName` and
`photoUrl` freely; neither app does. A non-string `displayName` makes their row silently disappear
from every iOS leaderboard (`Participant.swift:7`, decoded with `try?` at
`FirestoreService.swift:230-232`), and `photoUrl` can be any URL every member's device then fetches.
Fix: `allow update: if false;` (the functions write these fields with the Admin SDK).

**L24. Store build packaging.** **[New; unchanged since 1.4.0]**
- No `ITSAppUsesNonExemptEncryption`, so App Store Connect asks the export-compliance question for
  every build. The app only uses HTTPS: `INFOPLIST_KEY_ITSAppUsesNonExemptEncryption = NO`.
- No `PrivacyInfo.xcprivacy`, although the app's own code uses `UserDefaults` (`AppUpdateService`,
  `NotificationPromptPolicy`, `LeaderboardView.swift:635`); uploads can draw ITMS-91053. Add one
  declaring `NSPrivacyAccessedAPICategoryUserDefaults`, reason `CA92.1`.
- Copy Bundle Resources (`project.pbxproj:445-448`) puts `products.storekit` and
  `GoogleService-Info-Dev.plist` in every configuration, so the store app carries the dev Firebase
  project's config. `Info.plist`'s `CFBundleDisplayName` "AWF" is dead (overridden by
  `INFOPLIST_KEY_CFBundleDisplayName = Awards`).

**L25. The App Store update banner shows only on the launch that ran the check.** **[New; unchanged since 1.4.0]**
`AppUpdateService.swift:18-25`: within 24 hours `checkIfNeeded` returns early and `updateAvailable`
isn't saved. See L1 for retiring it in favour of the gate.

**L26. Unit tests from the prod scheme run the host app against prod Firebase.** **[New]**
The prod scheme's Test action uses Debug, which has no `FIREBASE_DEV`; the host app runs
`App.init`, so the gate listens to prod `config/appVersions`, and a signed-in simulator calls prod
functions. Fix: run tests from the Dev scheme, or skip Firebase setup when XCTest is loaded.

**L27. Completed ceremonies still invite the user to vote.** **[New; unchanged since 1.4.0]**
`CeremonyDetailView.swift:93-113` shows "Join a competition to vote on awards!" whatever the
ceremony's status; past ceremonies are now easier to reach through "Previous seasons".

**L28. Delete Account doesn't revoke the Sign in with Apple token.** **[New; unchanged since 1.4.0]**
Apple asks apps that offer Sign in with Apple to revoke the user's token when they delete their
account (App Review guideline 5.1.1(v), REST `auth/revoke`). `deleteAccount` deletes the Firebase
user only. 1.2.0 passed review this way. Fix: have the app pass a fresh Apple authorization code to
`deleteAccount` and revoke it server-side (Firebase's `revokeToken(withAuthorizationCode:)` on the
client is the simpler route).

**L29. The poster grid is not lazy inside the sheet's `List`.** **[New]**
`NomineePosterGrid` is a `LazyVGrid` (`NomineePosterGrid.swift:271-279`) placed as one row of the
sheet's `List` (`CeremonyDetailView.swift:382-406`). A `List` row is laid out whole, so every tile
and its `KFImage` request is created when the sheet opens, on screen or not, and the "Lazy" buys
nothing. With today's categories (at most 10 nominees) that is ten poster requests at once and no
visible cost; a category with 20 or more nominees would build them all and fetch every poster on
open. Fix if categories grow: move the grid out of the `List` into a `ScrollView`, with the status,
winner and join sections as plain views above it.

**L30. A locked category hides the user's own pick.** **[Fixed 12 Dec 2026]**
*12 Dec 2026: fixed. The sheet now passes the pick to draw from `NomineePick.displayed(selected:saved:hasWinner:canVote:)`:
nothing once a winner is announced, only the submitted pick while voting is closed, otherwise the
current pick. This matches Android's `displayedPickId`. `showsSelection` is now just `isSelected`, so a
locked category shows the submitted pick with the green border, and VoiceOver reads "Selected". Taps
on it still do nothing, or play the trailer, and it gets no removal hint. As on Android, a user with
no open competition now sees their submitted pick too. Tests: `testDisplayed*` (3),
`testLockedSubmittedPick*` (2) and `testBorderSelectedWhenLocked`; 179/179 pass. The finding as
written:*
`NomineePosterCellState.showsSelection` is `isSelected && !isLocked`
(`NomineePosterCellState.swift:69-71`) and the sheet passes `isLocked: !canVote`
(`CeremonyDetailView.swift:386`), so between the lock and the winner announcement nothing in the
grid marks the pick the user submitted, and VoiceOver reads no "Selected". The old rows did the same
(the checkmark column was hidden when locked). Android's grid (`NomineePick.displayedPickId`) keeps
showing the submitted pick while locked and hides it only once a winner is announced, so the two
apps differ for those hours. Fix: show `savedNomineeId` with the green border while locked and no
winner; keep hiding it once a winner is shown.

**L31. Tiles stay tappable while a vote is being submitted.** **[Fixed 12 Dec 2026]**
*12 Dec 2026: fixed. `onSelect` now guards with `NomineePick.tapsEnabled(canVote:isVoting:)`
(`canVote && !isVoting`), as Android does. Test: `testTapsEnabledOnlyWhenVotingOpenAndNotSaving`.
The finding as written:*
`onSelect` checks `canVote` but not `isVoting` (`CeremonyDetailView.swift:388-397`). Submit is
disabled meanwhile (`:448`) and `castVote` keeps the nominee it sent in `pendingNomineeId`, so the
stored vote is right, but a tap during the 1–5 s wait moves the green border to another nominee, or
removes it, while the spinner runs, and the sheet then dismisses on the confirmed vote. Android
ignores taps while `isVoting`. Fix: `guard canVote, !isVoting`.

**L32. Pick hint wording and title truncation.** **[New; nits]**
- The hint "Removes your pick" (`NomineePosterCellState.swift:151-158`) is also read for a new pick
  made over a submitted one, where the tap goes back to the submitted pick rather than removing it.
  A second string ("Goes back to your submitted pick") would be exact; Android distinguishes the two.
- Titles and subtitles are cut at two lines below the accessibility sizes
  (`NomineePosterGrid.swift:105-121`), so a long film title in a 135 pt column loses its end with no
  way to read it; the old rows wrapped fully, and Android wraps fully above 1.3x. Fix: lift the limit
  (rows are top-aligned, so uneven tile heights are fine), or at least from `.xLarge` up.

## Recommended next steps

*Refreshed for the 1.5.0 release, 10 Dec 2026. Nothing here blocks 1.5.0.*
*11 Dec 2026: the poster grid adds L29–L32, none blocking. Open decision: whether to build vote
removal on the backend (see "Vote removal" above); until then a submitted pick can be replaced but
not removed.*

1. Close C2 in the rules (no client reads of `inviteCodes`; competitions readable by participants
   and admins only) and M16 (no client writes to competitions; `setCompetitionInactive` keeps an
   admin close or lock). Both are backend-only and can ship any time. L23 with them.
2. Fix push-tap routing so a tap always opens its item: fetch the ceremony or competition by ID
   instead of searching the loaded list (M14, L16), and key the detail view by ID (L22). Add tests for
   `PushRoute` and the routing.
3. Fix the year grouping before a July–December ceremony is added (M15, likely the 2027 Emmys), with
   an east-of-UTC test; relabel "This season" (L17) and format dates in GMT (L18).
4. Done in 1.5.0 build 20: `errorMessage` is cleared for every sign-in, sign-up and sign-out, and
   user cancels show nothing (M6).
5. Stop loading all participants' votes on the leaderboard while voting is open (H2): an app change
   first (picks for locked categories only, via a callable), then tighten `ceremonyVotes` reads.
6. Fix listener lifecycles (H3, H5, H7, L10): structured tasks in `CeremonyDetailView`, keyed listener
   removal in `myCompetitionsStream`, drop the dead `listeners` array, cancellation checks after
   `await`.
7. Add a shared error view and wire the unused `error` states plus Leave / Set Inactive (H6); remove
   the two force unwraps (H4).
8. Packaging for the next upload (L24): `ITSAppUsesNonExemptEncryption = NO`, a privacy manifest, and
   drop `products.storekit` and the dev plist from the Release bundle. Consider Apple token revocation
   on Delete Account (L28) and a 120 s callable timeout to match the server (M13).
9. Resolve winners from `correctNomineeIds` everywhere (M1); filter hidden ceremonies everywhere,
   including Create's default pick (L11); disable Sign Out during Delete Account (L21).
10. Commit `Package.resolved` (M9) and grow the tests around the pure logic and the prompt
    coordinator (M10); retire `AppUpdateService` in favour of the gate (L1, L25); refresh `CLAUDE.md`
    (L3).
11. After both 1.5.0 store builds are out and 1.2.0 (the iOS store version before 1.5.0) has faded, tighten the `users` rule so a client
    can't clear `fcmTokens` (H8 follow-up) and fix its stale comment.
12. Poster grid follow-ups: downsample posters to the tile (L7), and lift the title line limit
    and split the removal hint (L32). L30 and L31 were fixed on 12 Dec 2026. Take the grid out of the `List` only if categories grow
    past ten nominees (L29).
