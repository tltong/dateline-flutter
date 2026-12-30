# Milestone 1: native authentication and web shell

The Android client uses native Firebase Authentication for sign-in, registration, password reset and native Google account selection. The shared backend remains the source of truth. Existing web screens are loaded only after the same UID has been confirmed in a separate Firebase JS Auth session.

## Handoff contract

1. The app loads the fixed HTTPS origin/path `https://dateline-bb0ff.web.app/native/session.html`. The companion hosted bootstrap signs out any previous web session, uses Firebase's session persistence and creates a fresh 32-byte random base64url challenge.
2. The bootstrap sends a strict JSON `session-challenge` event to the narrow DatelineNative channel. The app confirms its current UID and exact bootstrap URL, then calls the existing authenticated `datelineApi` operation `nativeSession.issue` with version 1 and a challenge only.
3. The server verifies the authenticated native account, recent authentication, disabled/deleted/revoked access, and a one-use, bounded challenge ledger. It issues a short-lived (90-second) Firebase custom token for the verified UID. No raw native password, Firebase ID token, URL credential or private key is passed across the bridge.
4. Only the exact top-level bootstrap page receives the token via `window.DatelineNativeSession.accept`. The page signs in through Firebase's supported JS SDK method and reports `session-ready` with UID/challenge. The native client checks both, then replaces bootstrap history with Discovery. The website continues to enforce profile completion, age and all business authorization.
5. App-side sign-out loads the same bootstrap to clear its SDK session, clears WebView local storage/cache/cookies, then signs out native Auth. Web sign-out or account deletion sends the signed-out event or redirects to the existing login route, returning the app to native login. The app isolates web sessions across account switches. No bridge secrets are stored or logged.

A Firebase custom token is a bearer credential during its short validity period, not a claim of irreversible one-time Firebase consumption. The server prevents reusing the challenge to mint another token; the app/browser also consume that challenge only once. Native app restart or stale sign-in may require a fresh native login.

## Shell boundaries

The native container registers a strict allowlist of existing HTTPS paths only. Android WebView debugging, mixed HTTP content, local file/content URI access, JavaScript geolocation, and direct WebView camera/microphone permission requests are disabled. TLS errors cancel the navigation. The browser shell only becomes visible after the matching UID is confirmed and a trusted product page finishes loading. It blocks external domains, arbitrary schemes, non-main-frame navigation, diagnostics, unsafe checkout links and embedded login. The existing web wallet is read-only in Android; no external checkout or Play Billing in this milestone. The web companion hides purchase prompts for the native session. Browser-based safety-recipient links continue to be accessible to recipients; native sharing and app-link activation remain a later milestone.

## Deployment and tests

The direct Android WebView platform adapter is pinned to 4.8.1, which matches the project's existing AGP 8.9.x/Gradle 8.12 build toolchain. Newer adapter releases require a broader Gradle/AGP upgrade; do not introduce that upgrade as part of milestone 1.

- The mobile development branch and the companion website/backend development branch are separate. The native shell cannot complete handoff against the existing production site until the separately reviewed, approved companion release and narrow signer permissions are configured.
- The proposed signer must be a dedicated same-project service account without unrelated roles or a permanent private key. Review the exact scoped runtime permission to sign with it and to verify Firebase Auth user state before any production changes.
- Unit/widget tests use fake services, synthetic UIDs and invalid dummy token-shaped strings; no real accounts or payments. Full native Google account picker, session handoff and sign-out require a real Android device after the companion setup is approved and enabled.
- Preserve the existing read-only diagnostic fixture; it is no longer the app's default screen.
