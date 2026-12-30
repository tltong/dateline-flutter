# Dateline / Seven for Two Flutter coding standard

Version 1.0 — Android client. Adapted from the [Dateline web coding standard](https://github.com/tltong/dateline/blob/main/docs/coding-standard.md). Apply to new work and changes; do not refactor unrelated existing code just to meet this standard.

## 1. Architecture and source of truth

- The Flutter application is web-first. Reuse the existing responsive website for ordinary product screens; add Flutter/native functionality where the device or platform genuinely benefits. Do not maintain a second copy of a web screen without an agreed reason.
- The existing Dateline Firebase project and backend business APIs are the shared source of truth for account/profile data, discovery, dates, conversations, safety, verification and token balances. Do not create a parallel production database or duplicate business rules in Dart, Kotlin or JavaScript.
- Synchronize client changes with backend/web contracts, while preserving compatibility with older installed app versions. The server owns authorization, eligibility, date state and token accounting. The client may validate inputs for usability but cannot confer privileges or decide financial outcomes.
- Keep the Android wrapper separate from the web repository and backend deployment. No Firebase rules, production configuration, IAM, provider credentials, public endpoints or live payments may be changed as incidental mobile work.

## 2. Feature placement and boundaries

Use feature-based structure as the app grows. The following is a target convention, not a requirement to create empty directories.

```text
lib/
  main.dart                       # minimal bootstrap
  app/                            # app shell, routes, theme, composition
  features/
    auth/
      auth_module.dart            # feature public entry point
      domain/                     # models, contracts, pure validation
      application/                # workflows and controllers
      infrastructure/            # adapters and data mapping
      presentation/              # screens and feature widgets
    web_shell/
    notifications/
    media/
    location/
    sharing/
  utils/
    firebase/                     # shared authenticated callable gateway
    platform/                     # shared device/plugin adapters
    ui/                           # reusable presentational widgets
  firebase_options.dart           # generated; do not edit manually
assets/
  images/
  icons/
  videos/
test/                             # mirrors relevant lib/ structure
integration_test/                 # end-to-end device flows
android/                          # Android project and narrow native bridges
```

- Each feature owns its business-facing application flow and public Dart entry point, named `<feature>_module.dart`. Code outside a feature imports its public API, not internal implementation files. Prefer simple explicit dependencies; avoid circular imports.
- Domain objects are independent of UI, Firebase, Android and plugin implementations. Application code coordinates features via interfaces. Infrastructure implements interfaces and handles serialization, Firebase functions, platform APIs or SDKs. Presentation renders state and invokes workflows, not raw provider APIs.
- Wire concrete implementations at the composition boundary. Use constructor injection and small interfaces so tests can replace network and device dependencies. Share reusable utility code; keep feature-specific policy out of generic utilities.
- Own native capabilities in dedicated modules, including sign-in/session, notifications, media/camera, location, app links/sharing and the WebView shell. UI modules call these through typed interfaces. Keep Android Kotlin code small and necessary; prefer established maintained Flutter plugins when suitable.

## 3. Dart and Flutter conventions

- Follow Effective Dart and the repository's `analysis_options.yaml`. Use sound null safety, explicit public contracts, typed immutable value models where practical, lowerCamelCase members, UpperCamelCase types and snake_case files.
- Use `dart format`, `flutter analyze` and `flutter test`. Avoid blanket lint suppressions, untyped maps leaking into widgets, unnecessary global mutable state and swallowed exceptions.
- Keep widgets small, declarative, and reusable. Prefer `const` constructors where applicable; keep network calls and side effects out of `build()`. Dispose controllers, subscriptions, timers and platform listeners; cancel stale work and check lifecycle/mounted state before updating UI after asynchronous operations.
- Prefer simple framework state primitives for small local interactions. Keep feature state in testable controllers/view models with explicit loading, success, empty, error and retry states. Adopt a common state-management approach as complexity warrants; do not add a different state library per feature without a clear architectural reason.
- Use one central theme for app-owned native UI, matching the approved web visual identity (garnet and champagne), spacing, typography and accessible contrast. Preserve web navigation and state where possible; support Android back behavior, system insets, keyboard, screen rotation, phone/tablet layouts and meaningful accessibility labels.
- Render expected user errors in friendly language, not raw stack traces. Log only sanitized diagnostic categories; do not expose credentials, identifiers, private messages, precise locations or media URLs.

## 4. Shared backend and data access

- Use the existing shared Firebase Authentication flow and authenticated business APIs; call the configured Functions region (currently asia-southeast1) through a shared Firebase gateway. Map responses to typed models within the owning feature; reject malformed responses safely.
- Preserve existing database ownership: the backend owning feature controls Firestore paths, rules and writes. Never bypass the current database restrictions by adding direct Firestore access from Flutter, embedding service-account keys or using admin SDK credentials on devices.
- Obtain the current user from verified authentication state; do not trust an arbitrary client-provided user ID as proof of ownership. Respect server authorization, participant visibility, blocking and safety rules. Keep private data out of route/query parameters, notification payloads, screenshots and logs.
- Validate API compatibility and error semantics for both web and Android. Changes to shared API contracts must be coordinated with the backend owner, with a nonbreaking transition plan. Handle slow/offline connections, timeouts, expired sessions and retries explicitly.
- Do not retry non-idempotent operations blindly. Token, payment, date lifecycle and media replacement operations require server-side atomicity and safe retry behavior. Never optimistically increase wallet balances or bypass server confirmation.

## 5. Web shell, native bridges and authentication

- Load only approved HTTPS application origins inside the WebView; open unrelated external links in the appropriate external handler. Do not bypass TLS errors, allow arbitrary navigation or enable insecure content/file access. Restrict bridge calls to trusted origins (including frame context where supported); validate message schemas, allowed operations, current session and permissions. Never expose a generic execute-code, filesystem or privileged API bridge.
- Treat native and WebView authentication as separate sessions until safely synchronized. Use supported Google/Firebase sign-in and authorized browser/native flows; do not run Google OAuth in an embedded WebView. Any session handoff must be short-lived, server-validated, scoped, and resistant to replay. Never pass long-lived credentials or tokens through URLs, logs or unrestricted JavaScript bridges.
- Handle sign-out, account switching and deletion consistently across the native client and web session; clear user-scoped cached data and listeners. Protect secrets using platform-supported secure storage where needed, never plaintext preferences or source files. Recheck session validity before sensitive actions.
- Use Android permissions only for the feature actively requested. Explain why before requesting camera, photos, location or notifications; handle denied/revoked permissions gracefully. Do not introduce background location tracking or upload without explicit consent. Keep sharing and deep links permission-checked on the backend.
- Push notifications must be opt-in where required, targeted to authorized recipients, and avoid exposing sensitive date, identity, location or message content on lock screens. Route taps through authenticated, authorized navigation. Remove stale device-token associations on sign-out or account changes.
- Preserve the existing user-initiated safety check-in and verification rules; do not broaden access or retention. Temporary verification captures and safety photos/location records must follow the approved backend retention policy. Never retain private media in public assets or persistent device caches unnecessarily.

## 6. Shared assets and configuration

- Reuse application-owned web assets where practical instead of duplicating them. Place native reusable images/logos in `assets/images/`, icons in `assets/icons/`, and any app-owned video/captions in `assets/videos/`. Use descriptive filenames and declare assets in `pubspec.yaml`. Keep feature-only assets with their feature when appropriate.
- Version app-owned assets in GitHub, optimize file sizes and supported formats, use suitable scalable icons, and defer heavy media loading until needed. Keep user photos, verification captures, conversation media and safety media in their authorized backend storage, never bundled or checked into Git.
- Keep the Android application ID stable once published. Preserve generated Firebase configuration and verify that build variants connect to their intended project. Treat Firebase client configuration as public identifiers, not proof of authorization; never commit private keys, signing keystores/passwords, service-account credentials, payment secrets or test-user passwords.
- Commit `pubspec.lock` for this app. Pin the tested Flutter/Dart SDK, compatible Android Gradle/Kotlin/JDK versions in CI, and review dependency updates, licensing and permissions. Avoid changing build tooling without a reproducible reason.

## 7. Payments and platform policy

- Keep purchase operations behind a separate payment adapter. For the initial Android build, do not expose paid token checkout until explicitly approved. The shared wallet and existing server rules remain authoritative.
- Before enabling Android digital purchases, verify applicable Google Play Billing rules and obtain approval for the design. Do not direct Play users to disallowed external payment routes. Verify purchases on the backend, credit them once, and handle cancellation/refunds according to approved rules. Never introduce real charges while testing.

## 8. Tests and acceptance evidence

- Unit test validation, typed response mapping, feature workflows, permissions/error handling and retry safety. Widget test user-visible states, interactions, responsive layouts, accessibility, and navigation. Mock network/device interfaces for deterministic tests; use dedicated synthetic accounts and controlled environments for integration testing.
- Exercise native device behavior on a real Android phone/tablet: Firebase sign-in and session switching, WebView navigation/back, camera/photo upload, permission denial, GPS check-in, notification taps, app links, poor network and resume. Add feature-specific scenarios as features are built. Verify the relevant backend access-control tests with separate users, including attempts to access another user's private data through APIs, not merely hidden UI.
- Run `dart format --output=none --set-exit-if-changed lib test` (and integration tests when present), `flutter analyze`, `flutter test` and `flutter build apk --debug` on the tested toolchain. Use the existing CI workflow once available on the working branch; ensure reproducible dependency resolution.
- Keep dated results and relevant sanitized screenshots/logs. Report separately what passed in mocked tests, emulators, CI APK compilation and actual signed-in device testing. A successful build does not prove live backend access, and a UI test does not establish server-side authorization.
- Do not use real users' private data, change production balances or make real payments in test runs. Document any untested behavior and blockers honestly.

## 9. Releases and review

- Work on separate branches for application changes. Review exact diffs, obtain passing relevant automated checks, and validate the APK on a real device before claiming the feature is release-ready. Keep the website and Firebase production deployments independent.
- Obtain explicit approval before merging application release changes or publishing to Google Play or altering shared production backend behavior; use the configured GitHub Actions workflow and approved signing/release process. Keep signing credentials outside source control, use least privilege, and preserve rollback/recovery options.
- Keep the implementation aligned with the web coding standard and update this document when an architectural convention changes. Documentation changes do not authorize any deployment.

### Review checklist

- [ ] Shared backend remains authoritative; no duplicated business rules or unauthorized database access.
- [ ] Feature boundary, reusable utilities, UI/state and native bridge conventions followed.
- [ ] Auth, privacy, permissions, retention and sensitive logging checked.
- [ ] Tests and build pass; device/API behavior verified or outstanding gaps documented.
- [ ] Changes confined to authorized project, branch and release scope.
