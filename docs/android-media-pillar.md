# Android pillar 3 — camera and media
Candidate builds on the tested push branch. Existing website forms remain the authoritative submit/validation flow; the Android wrapper opens a narrow native media picker for profile photos/video, date cover/post-date photo and safety check-in photo. User chooses camera or gallery, previews, and confirms. Attachment stays in app cache until the web form submits/navigates; no direct Firebase database or Storage writes from Flutter. Existing browser-side compression, 15-second/5 MB profile video constraints, server image re-encoding and permissions remain unchanged.

The photo verification companion change is a Hosting-only change in the Dateline web repository. The existing dialog still handles selecting a saved photo and consent. Android passes only a saved-photo UUID/request UUID to an origin/path/session-checked native route. The app obtains its own short-lived camera grant through existing authenticated startPhotoVerification and uses the official AWS Amplify Android Face Liveness detector (custom temporary credentials provider). The server alone decides the result through finishPhotoVerification. No permanent AWS keys, new roles, endpoints, deployment or provider configuration. No browser camera permission broadening; non-native website and earlier shells retain existing verification flow. Liveness requires the companion Hosting change; do not replace the AWS challenge with an ordinary selfie.

## Device acceptance checklist
1. Confirm sign-in and notifications still work from the preceding pillar.
2. Create/edit own test profile: choose gallery and camera photos, cancel selection, review before saving, then verify after reload. Confirm three slots and main photo behavior. Record/select profile video; check playback, trim and upload with original limits.
3. Create/edit a controlled test date: date cover and optional post-date photo, cancel/replace.
4. Safety check-in photo chooser: verify preview and original backend submission. Actual GPS remains pillar 4; do not bypass existing check-in location rules.
5. After Hosting companion is authorized/deployed, choose an owned saved photo; reject permission then retry, cancel, then complete real face liveness and check badge after reload. Confirm unauthorized/mismatched photo rejected by existing server and no bypass.
6. Navigate away/sign out during picker, reject previous account results; check screen rotation, backgrounding, failure states and real file access. No real user data or production notification sends for automated tests.

The cloud CI builds APK; real Android camera, picker upload and AWS live result require a consenting test user/device. Use sanitized diagnostics only. Never store or log camera credentials.
