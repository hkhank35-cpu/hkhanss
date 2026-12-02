# HKHAANNS iOS

SwiftUI version of HKHAANNS (iPhone / iPad, iOS 16+).
GitHub Actions builds it (`.github/workflows/ios.yml`) and publishes an unsigned `HKHAANNS.ipa` as a pre-release.

## Installing on an iPhone (free Apple ID)
1. Install **Sideloadly** on Windows (sideloadly.io) together with iTunes and iCloud (the non-Microsoft Store versions).
2. Download `HKHAANNS.ipa` from the Releases page of this repository.
3. Connect the iPhone with a cable, drag the `.ipa` into Sideloadly, enter your Apple ID and press **Start**.
4. On the iPhone: Settings › General › VPN & Device Management › trust your Apple ID.
5. On iOS 16+, turn on Settings › Privacy & Security › **Developer Mode** (the phone restarts).

With a free Apple ID the app has to be signed again every 7 days. Sideloadly's "Auto refresh" option, or AltStore, does this automatically.
