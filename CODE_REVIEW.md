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

## Changes reviewed in this refresh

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

**C1. Any signed-in user can edit their own leaderboard score (rules).** **[Fixed in the rules repo]**
*Fixed on `develop` of the web repo (`ad2561f`): participants are no longer client-updatable. Live on
dev; per `SESSION-HANDOFF.md` nothing has been deployed to prod yet, so the hole is still open in
production until it is.*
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

**C2. Invite codes are enumerable by any signed-in user (rules).** **[Open]**
`firestore.rules:118-123` lets any authenticated user read `inviteCodes/{code}` and
`firestore.rules:81-84` lets them read every competition document, including `inviteCode`
(`Competition.swift:18`). A client-side `getDocuments()` on either collection lists every code, so
a stranger can join any competition and see its members. The app only ever needs the code
server-side (`CloudFunctionsService.swift:46-48`). Fix: `allow read: if false` on `inviteCodes`,
restrict competition reads to participants (`isParticipant(competitionId)`) and have
`joinCompetition` look the code up with the Admin SDK (it already does).

### High

**H1. Config document is not readable before login, so the forced-update screen cannot cover the login screen yet.** **[Fixed in the rules repo]**
*`config/appVersions` is now `allow read: if true` (`firestore.rules:171-174`, `1bd5869`). The forced
screen was confirmed over the login screen on dev; prod deployment not verified.*
`AppVersionGate.swift:98-121` listens to `config/appVersions` at app start, but
`firestore.rules:149-151` requires `isAuthenticated()` for `config/*`. Signed-out users get a
permission-denied error, which the gate deliberately treats as "keep last state", so a forced
update is only enforced for signed-in users. Fix in the web repo: add
`match /config/appVersions { allow read: if true; }` ahead of the general `config` rule (the
document contains nothing sensitive) and deploy it before relying on the gate.

**H2. Leaderboard downloads every participant's picks while voting is still open.** **[Open]**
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
`CeremonyDetailView.swift:132-184` starts three unstructured `Task {}` blocks inside `.task`.
Cancelling the `.task` when the view disappears does not cancel them, and each `for try await`
loop never ends, so the categories, votes and competitions listeners (the last one fans out to a
listener per competition) stay alive for the life of the process and keep writing to the dead
view's `@State`. Every open of a ceremony adds another set. Fix: use three sibling `.task {}`
modifiers (as `LeaderboardView` does) or `async let` / `withTaskGroup` inside the single `.task`
so cancellation propagates and `onTermination` removes the listeners.

**H4. Force-unwrapped document IDs can crash.** **[Open]**
`CompetitionDetailView.swift:210` and `:226` use `competition.id!`. `id` is `@DocumentID` and
optional by construction; a competition decoded from a preview or a future code path with a nil
ID crashes on "Leave" or "Set Inactive". Fix: `guard let competitionId = competition.id else {
error = ...; return }` and show the error (see H6).

**H5. Competitions the user left can reappear, and the list is not refreshed when they leave.** **[Open]**
`FirestoreService.swift:160-165` removes a left competition from the `competitions` dictionary
but does not `yield` (unless it was the last one, when `:152` yields an empty list), so the UI keeps showing it until an unrelated event fires. Worse, the
per-competition listener created at `:169-186` is never removed for removed IDs (only appended to
`competitionListeners`), so the next update to that competition document re-inserts it into the
dictionary and yields it back into the user's list. Fix: keep listeners in a `[String:
ListenerRegistration]`, remove and delete the entry for `removedIds`, and `yield` the sorted list
after removal. Apply the same pattern to the vote streams.

**H6. Errors are captured but never shown; failures look like empty states.** **[Open]**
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
Every stream appends to `self.listeners` (`FirestoreService.swift:90,197,237,284,385,387,432,
468,514`) but `onTermination` never removes the entry, and `removeAllListeners()` is only called
from `deinit` of a singleton that never deinitialises. Each registration is small, but it means the
array is a dead structure: `removeAllListeners()` cannot be used to clean up on sign-out.
In `myVotesStream` (`:256-294`) and `competitionVotesStream` (`:323-397`) the listener is
assigned after an `await`; if the consumer cancels first, `onTermination` runs with
`listener == nil`, then the Task continues and attaches a listener nobody will ever remove.
`:387` appends `voteListeners` while it is still empty. Fix: drop the array (the streams already own
their registrations), and after each `await` check `Task.isCancelled` before attaching.

**H8. A new account could lose its push token, or its name, when its profile was first written.** **[New; fixed on `fix/signup-token`]**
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
`Category.swift:56-58` now defines `hasWinner` from `correctNomineeIds`, but `winner`
(`Category.swift:60-63`) still resolves only `winnerId`. `CeremonyDetailView.swift:224` and
`:334` use `category.winner`, so a category whose winners are stored only in `correctNomineeIds`
shows a trophy icon with no name, and ties show only the first winner. Fix: derive the row and
sheet from `resolvedCorrectNomineeIds` (as `ReplayScoring.winnerNames` already does) and move
that helper onto `Category`.

**M2. FCM token is only uploaded when it rotates, and is logged.** **[Fixed, `1aa168c` + follow-up]**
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

**M6. `AuthService.errorMessage` is never cleared and drives control flow.** **[Open]**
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

**M8. Accessibility: tappable rows and dismissals that VoiceOver cannot operate.** **[Open]**
`HomeView.swift:265-270` makes the whole card tappable with `onTapGesture` (no button trait, two
nested real buttons inside), `CeremonyDetailView.swift:669` selects nominees with `onTapGesture`
and no `isSelected` trait, `LeaderboardDisplayView.swift:115` dismisses only by tapping
anywhere, and icon-only buttons (`HomeView.swift:113`, `CeremoniesListView.swift:35`,
`CeremonyDetailView.swift:65`, `CompetitionDetailView.swift:167`, `LeaderboardView.swift:121`,
`AppUpdateBanner.swift:35`) have no `accessibilityLabel`. (The new notification prompt combines each
benefit row into one VoiceOver element and its buttons are labelled text buttons.) Fix: use `Button` with `.buttonStyle(.plain)`, add
`.accessibilityAddTraits(.isSelected)` for the chosen nominee, give the display view an explicit
Close button, and label icon buttons.

**M9. No reproducible dependency resolution.** **[Open]**
`.gitignore:18` ignores `Package.resolved`, and all four packages use `upToNextMajorVersion`
(`project.pbxproj` package references), so two developers or CI can build different Firebase /
Kingfisher versions. Fix: commit `Package.resolved`.

**M10. Test coverage.** **[Partly fixed]**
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

**M11. No way back to notifications after "Not now".** **[New; fixed on this branch]**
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

**M12. FCM tokens are never removed on sign-out.** **[New; fixed in the app, `1aa168c`]**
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

**M13. Delete Account can run out of time on the server (backend).** **[New]**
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

### Low

**L1. Dead and duplicated code.** **[Open]**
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
*The login screen now says "Awards With Friends" (`ac7bfa5`); the rest stands.*
Three different invite messages: `HomeView.swift:299` (with App Store link),
`CompetitionDetailView.swift:91` and `CreateCompetitionView.swift:118` (no link, "Oscar
predictions"). `LoginView.swift:22-26` still says "Oscars With Friends" and
`CeremonyDetailView.swift:382` says "voting on the Oscars" although the app covers multiple award
shows. Fix: one `InviteMessage.make(for:)` helper and event-neutral copy.

**L3. Documentation drift.** **[Open for `CLAUDE.md`]**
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
Project-level `IPHONEOS_DEPLOYMENT_TARGET = 26.2` (`project.pbxproj:552,610,673,731`) vs target
`18.6`; harmless but confusing. `SWIFT_VERSION = 5.0` with `SWIFT_DEFAULT_ACTOR_ISOLATION =
MainActor`: consider moving to Swift 6 language mode so the Firestore callback isolation
assumptions in `ConfigService`, `EventTypeCache` and `AppVersionGate` are compiler-checked.

**L6. Minor correctness nits.** **[Open]**
`AuthService.swift:90` uses `connectedScenes.first` for the Google Sign-In presenter, which can
pick the wrong scene with multiple iPad windows (it and `:91` also draw "no 'async' operations
occur within 'await'" warnings); `CategoryViewSheet` (`CeremonyDetailView.swift:
574-582`) starts an unstructured timeout task that may call `dismiss()` after the sheet is gone;
`AuthService.swift:202` `fatalError` on `SecRandomCopyBytes` failure is the Apple sample pattern
but could return a failure instead; `CeremonyRow` (`CeremoniesListView.swift:176-190`) opens a
categories listener per row when `categoryCount` is missing.
*10 Dec 2026: the nit about storing an `Optional` as `Any` in the profile write is gone;
`UserProfileSetup.profileFields` writes `NSNull()` explicitly.*

**L7. Image loading.** **[Open]**
`KFImage` thumbnails (`CeremonyDetailView.swift:610,684`) load TMDB `w500` images into 50x70
frames without downsampling. Fix: `.setProcessor(DownsamplingImageProcessor(size:))` with
`.cacheOriginalImage()`, or request a smaller TMDB size.

**L8. The notification prompt can block an optional-update alert.** **[New]**
`AppVersionGate.hasResolved` turns true on the first listener callback, which can be a cached
snapshot. If the cache says "up to date" and the server then reports an optional update, the prompt
sheet may already be up and the "Update available" alert waits behind it until the sheet closes.
Forced updates are not affected (they use their own window). Fix: ignore
`snapshot.metadata.isFromCache` when setting `hasResolved`, or present the alert after the sheet
closes.

**L9. The notification prompt can be skipped for a launch.** **[New]**
`presentIfEligible()` sets `isPresented` when the gate allows it; if another sheet or alert is
already presented from `MainTabView` at that moment, SwiftUI drops the presentation and resets the
binding, and nothing retries until the next launch. Low impact (it simply shows next time). Fix:
retry on `scenePhase == .active`, or present from the root once other modals close.

**L10. The version-gate listener stops for good after any error.** **[New]**
Firestore removes a snapshot listener after it reports an error, but `AppVersionGate.start()`
(`AppVersionGate.swift:98-121`) keeps the dead registration in `listener`, so `start()` never
re-attaches, and the comment "Firestore keeps retrying on its own" is wrong for errors (it retries
only while offline). A transient permission or network error at launch therefore leaves the gate
blind until the next cold start. Fix: on error, set `listener = nil` and re-attach after a backoff.

**L11. Hidden ceremonies leak into pickers.** **[New]**
`CeremoniesListView.swift:17` filters hidden ceremonies from the list, but the event chips
(`eventNames`, `:11-14`) are built from the unfiltered array, and `CreateCompetitionView` loads
`FirestoreService.ceremoniesList()` (`FirestoreService.swift:487-493`) with no `hidden` filter, so a
hidden ceremony can be picked for a new competition. Fix: filter `hidden != true` in both.

**L12. Wrong empty state under the All filter.** **[New]**
`HomeView.swift:140-143` shows `filteredEmptyState` when every competition is filtered out
(hidden, or inactive and not yours) even with the All filter, and that view
(`:227-247`) only knows "Mine" and "Joined" wording, so it says "No Competitions Joined" and offers
Join. Fix: treat `.all` like the unfiltered empty state.

**L13. Sign-out gives no feedback while it waits.** **[Fixed on `fix/signout-progress`]**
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

## Recommended next steps

1. Deploy the rules fixes already on the web repo's `develop` (C1, H1) to prod before the next app
   release, then fix C2: hide `inviteCodes` and competition reads from non-participants.
2. Stop loading all participants' votes on the leaderboard while voting is open (H2), and restrict
   `ceremonyVotes` reads in rules to the user's own picks until categories lock.
3. Deploy the backend `removeFcmToken` callable to prod before releasing this build, so sign-out
   removes the token instead of waiting and falling back (M12). It is on dev. Decide whether to keep
   it warm so sign-out takes well under a second (L13). Fix the dev project's APNs credential so
   real pushes reach the Dev build, then repeat the push-tap test on the device. (M2, M11, L13's
   feedback, the app side of M12 and the device token-upload check are done.)
4. Fix listener lifecycles (H3, H5, H7, L10): structured tasks in `CeremonyDetailView`, keyed listener
   removal in `myCompetitionsStream`, drop the dead `listeners` array, cancellation checks after
   `await`.
5. Add a shared error view and wire the five unused `error` states plus Leave / Set Inactive (H6);
   remove the two force unwraps (H4).
6. Resolve winners from `correctNomineeIds` everywhere (M1). (Uploading the token after sign-in,
   M2, is done.)
7. Decide the fate of the dead subsystems (L1) and unify invite/share copy (L2); refresh the docs
   (L3); filter hidden ceremonies everywhere (L11).
8. Commit `Package.resolved` (M9) and grow the test target around the pure logic and the prompt
   coordinator (M10).
9. Merge `fix/signup-token` (H8) with the sign-out work and release it with the next build. The
   Android app needs the same change (being handled separately). After both store builds have
   shipped, tighten the `users` rule so a client cannot clear `fcmTokens`. Speed up the backend
   `deleteAccount` (M13) before more competitions accumulate.
10. ~~Consider a `UIWindow`-based presenter for the forced-update screen so it also covers open
   sheets (M3).~~ Done on this branch (`ForcedUpdateWindow`).
