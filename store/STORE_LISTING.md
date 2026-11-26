# Microsoft Store submission checklist - BLR Airport Ops

## 1. One-time account steps (yours, in Partner Center - https://partner.microsoft.com/dashboard)
1. Register a developer account (individual ~US$19 one-time; verifies your identity).
2. Create a new app and reserve the name **BLR Airport Ops**.
3. Product management > **Product identity**: copy *Package/Identity/Name*, *Package/Identity/Publisher* (CN=...) and
   *Publisher display name*.
4. Build the package with those values:
   `.\tools\build_store.ps1 -IdentityName "<Name>" -Publisher "<CN=...>" -PublisherDisplay "<display name>"`
5. Upload `store\out\BLR-Airport-Ops-1.1.0.0.msix` under Packages. **Do not sign it** - the Store signs it on publish.

## 2. Answers the submission asks for
- **Category:** Games > Simulation (or Strategy).  **Price:** your choice (free works).
- **Age rating (IARC questionnaire):** no violence, no sexual content, no gambling, no user-generated content, no chat,
  no in-app purchases (credits are earned in-game only). Expect a rating suitable for everyone.
- **Restricted capability `runFullTrust`:** justification - "BLR Airport Ops is a Win32 desktop game built with the Godot
  engine; it ships as a single full-trust executable. It reads and writes only its own save folder."
- **Privacy policy URL:** publish `store/PRIVACY.md` on any public page (GitHub Pages, a Notion public page) and paste the URL.
  The game makes one network call (live weather), so a policy is required.
- **Certification notes:** "No login needed. Start the game, type any name, follow the welcome guide."
- **Description (short):** Run the ramp at Bengaluru airport. Clear arrivals, assign stands, push back on time.
- **Screenshots (>=4, 1920x1080):** take them in-game. `store/listing_poster_1920x1080.png` is ready as the poster art.

## 3. Before every update
Raise `config/version` in `project.godot` (and `file_version`/`product_version` in `export_presets.cfg`), rebuild, upload.
The Store needs a strictly higher version each time; keep the last number 0.
