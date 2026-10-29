# Distribution Drafts & Release Assets

> **STATUS: DRAFT / REFERENCE TEMPLATES**
>
> The assets in this directory and `Casks/virtualtabletpad.rb` are draft distribution templates retained for reference and future release automation.

---

## 1. Sparkle Appcast (`appcast.xml`)

- **Current Integration Status**: Sparkle is **not integrated** into `MacHost`. There are no Sparkle dependencies in `project.yml`, `MacHost/Info.plist` does not contain `SUFeedURL` or `SUPublicEDKey`, and no updater code is wired into the host application.
- **Draft Nature**: `appcast.xml` is a draft XML template containing placeholder signatures (`sparkle:edSignature="TODO_HUMAN_SIGN_WITH_SPARKLE_BIN"`) and placeholder payload sizes. Automated feed generation and Ed25519 signing are not currently configured in CI workflows.
- **Future Activation**: When an automatic updater is integrated, `project.yml` must add the Sparkle SwiftPM dependency, configure the release signing pipeline to generate delta updates and sign the appcast via `generate_appcast`, and host the resulting XML feed on GitHub Pages or Releases.

---

## 2. Homebrew Cask (`Casks/virtualtabletpad.rb`)

- **Current Repository Location**: `Casks/virtualtabletpad.rb` is retained in this repository as an authored cask formula draft.
- **Homebrew Tap Convention**: Per Homebrew third-party repository conventions, formulas and casks intended for user installation via `brew install --cask` must reside in a dedicated tap repository named `homebrew-<tapname>`.
- **Recommendation**: To enable standard installation (`brew tap Lambda-404/tap && brew install --cask virtualtabletpad`), publish `virtualtabletpad.rb` into a standalone GitHub repository at `Lambda-404/homebrew-tap` under its own `Casks/` directory. Note also that `auto_updates true` in the cask formula should be revised if the application does not bundle an in-app updater like Sparkle.

---

## 3. TestFlight Notes (`testflight.md`)

- Contains beta testing guidelines and App Store review notes for external distribution of `iPadClient`.
