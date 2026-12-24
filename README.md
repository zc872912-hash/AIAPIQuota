# AI API Quota (iOS 16+)

A native SwiftUI app for checking selected AI-provider balances or
validating API keys.

## Features
- DeepSeek: reads /user/balance and displays balance, granted balance,
topped-up balance, and availability.
- OpenRouter: tries the legacy /api/v1/auth/key route first and falls back
to the current /api/v1/key route on HTTP 404/405. Displays key-scoped usage
and limits; this is not the account-wide credit balance.
- SiliconFlow: reads /v1/user/info and recognizes common balance/usage
field names defensively.
- Moonshot / Kimi: reads /v1/users/me/balance and recognizes common
available/cash/voucher balance fields.
- xAI / Grok and OpenAI: calls /v1/models to verify that the key is
accepted. No balance is claimed for these providers.
- API keys are saved in the device Keychain with
kSecAttrAccessibleWhenUnlockedThisDeviceOnly.
- No third-party dependencies, backend, analytics, or key-upload service.

## Build locally

Requirements: macOS with Xcode and XcodeGen installed.

brew install xcodegen
xcodegen generate --spec project.yml
xcodebuild \
-project AIAPIQuota.xcodeproj \
-scheme AIAPIQuota \
-sdk iphoneos \
-configuration Release \
CODE_SIGNING_ALLOWED=NO \
CODE_SIGNING_REQUIRED=NO \
CODE_SIGN_IDENTITY="" \
build

## GitHub Actions
The workflow at .github/workflows/ios-build.yml runs on macos-14, installs
XcodeGen, generates the Xcode project, builds without code signing,
packages Payload/AIAPIQuota.app into AIAPIQuota.ipa, and uploads the IPA as
a 14-day artifact.

## Important notes
- The unsigned IPA is a build artifact for inspection or compatible
sideloading/signing workflows. It is not directly installable on a normal
iPhone and is not suitable for App Store distribution without proper
signing and provisioning.
- A successful /v1/models response verifies only that the key is accepted
by that endpoint. It does not prove that the account has funds, that every
model is enabled, or that billing is available.
- Provider API schemas can change. If SiliconFlow or Moonshot changes its
response fields, the request may succeed while the app reports that it
could not identify a balance field. Compare with the provider's current
console/API documentation.
- Network requests are made directly from the device to each provider over
HTTPS. API keys are not sent to this project's author, Replit, GitHub
Actions, or any intermediary by the app.
