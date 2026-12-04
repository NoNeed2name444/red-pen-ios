# Stethoscore App Store handoff

## First release

- **Name** Stethoscore
- **Subtitle** Medical exam revision
- **Category** Education
- **Description** Build quizzes and flashcards from your study material. Practise fictional patient cases and OSCE steps, review with spaced repetition, and listen to study transcripts. Use the optional AI tools to write sets, ask for explanations and check study content. Saved sets are available offline. Sign in with Apple to sync your library across devices.
- **Keywords** medical school,revision,flashcards,MCQ,OSCE,spaced repetition,clinical cases
- **What to test** Home → Questions → Anatomy warm-up. Cards → New deck → Use sample anatomy notes → Continue → Generate cards. Review the AI sharing prompt, then return to Home with Keep studying and reopen the draft when it is ready.
- **Review notes** The example library and offline study open without an account. To test account creation, use Sign in with Apple from Welcome or Settings → Account and sync. Tap Sync now to sync. Delete account is on the signed-in Account screen. Only fictional medical cases and study documents should be used. Stethoscore is intended for education and supports neither diagnosis nor treatment.
- **Privacy URL** Production service origin followed by `/privacy`.
- **Support URL** Production service origin followed by `/support`.
- **Terms** Apple Standard EULA, linked in Settings → Privacy and AI.

## Production service and signing

1. Deploy the current `Server` on one instance with a persistent volume. Set `STUDY_JOB_DIRECTORY`, `STUDY_ACCOUNT_STORAGE_PATH`, `STUDY_ACCOUNT_STORAGE_KEY`, `ANTHROPIC_API_KEY` and the public `STUDY_SUPPORT_EMAIL`. Use the account and generation storage described in the README. Confirm the support inbox has an owner, the public contact address is monitored, and the operator has approved privacy disclosures and retention.
2. Register the app and widget bundle identifiers with the Apple team that owns the App Store record. Enable Sign in with Apple for the app and add both targets to `group.app.stethoscore.rebuild`. Create the Apple Sign in with Apple key. Configure `APPLE_CLIENT_ID` for the app’s bundle identifier and set `APPLE_TEAM_ID`, `APPLE_KEY_ID`, and `APPLE_PRIVATE_KEY` in the service. Keep the private key in the host's secret store.
3. Run `node ci/check-release-service.mjs https://your-production-origin` against the deployed service. This checks the URLs and service configuration. On a signed TestFlight device, create an Apple account session, sync from a second device, then delete the test account and confirm the other session expires. Also confirm accepting and declining AI sharing, sync recovery, and saving a background draft. Exercise the signed app’s camera, notifications, audio and app lock on a real device.
4. Set `STUDY_API_BASE_URL` for Release and select the Apple signing team for both targets. Set the intended marketing version and increment the build number. Archive in Xcode 27.2, validate the signed archive, and upload to **internal TestFlight**. Regenerate release screenshots using the shipping build and the current sizes required by App Store Connect.
5. Complete App Store Connect contact, age-rating and export-compliance questionnaires. Review the privacy answers against the actual deployment, including user content used for AI and optional sync, Apple account identifiers, support messages with optional diagnostics, and any infrastructure logs. Purchase history should reflect the launch business model. Add any required age or region disclosures and the rights for the shipped content.
6. Confirm launch pricing. Leave `STUDY_SUBSCRIPTION_PRODUCT_IDS` blank for a free launch. The existing StoreKit UI supports management and restoration. A paid launch requires deciding the paid feature, implementing the purchase and entitlement flow, and verifying sandbox billing before enabling products.
7. Fill in App Review contact details, verify all metadata and links in App Store Connect, then submit the validated release when approved by the owner.

[App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) · [Offering account deletion](https://developer.apple.com/support/offering-account-deletion-in-your-app/) · [App privacy details](https://developer.apple.com/app-store/app-privacy-details/)
