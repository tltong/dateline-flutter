# Sign-in web alignment
Native authentication still uses the existing Firebase Auth service. The signed-out Flutter presentation now follows the existing web sign-in page: its exact photo, the same responsive fine-dining banners, the same Dateline logo artwork rasterized from the web SVGs, and the introduction button.
   
Images/captions are app-owned static assets copied from the approved Dateline web source. The portrait or landscape introduction streams only on user tap from the existing Firebase Hosting public video URL; no video is initialized during sign-in or bundled into the APK. The native player has captions, loading/buffering, play/pause, seek, retry and close. The native sign-in form, password reset, Google sign-in and session bridge retain their existing behavior. No new promotion wording, terms, payment logic, website changes or Firebase changes are included.

Tablet acceptance: verify the hero photo, voucher banner, on-demand intro video (portrait/landscape and back/close), readable sign-in form at phone and tablet widths, and existing email/Google sign-in.
