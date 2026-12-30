# Pillar 5: Android sharing and app links

Development configuration only: app link handling, native share sheet and user-confirmed calendar handoff are not implemented yet.

- Web origin: https://dateline-bb0ff.web.app. Only the existing date preview and date details paths are registered in the Android manifest. Shared safety recipient links under `/share/` remain browser links until a recipient flow can preserve their existing authentication-free access and expiry. Do not log or pass safety link tokens to unrelated apps without the user's explicit sharing action.
- The app_links package owns incoming URL delivery; validate trusted origin and exact route and enforce normal authorization before rendering. No link grants access on its own.
- The web association is prepared separately in the Dateline web repository. Do not deploy its debug association until app routing works and a real-device test is approved. The file must respond at `/.well-known/assetlinks.json` with HTTP 200 and JSON, without a redirect.
- For production, replace the debug certificate fingerprint in the association with the Google Play app-signing certificate's SHA-256. Reverify the intended public domain before rollout.
- Use the Android share sheet for user-initiated sharing and calendar insertion intents for user-confirmed calendar events. Do not request calendar read/write permissions or silently save private information.
- The eventual feature should call shared platform utilities and own Dateline-specific navigation, sharing and date calendar rules. Existing server-side authorization and privacy remain authoritative.
