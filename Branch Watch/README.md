# Branch Watch

A macOS 14+ menu bar app and small and wide desktop widgets for GitHub’s public status. The app checks on launch, after wake, and every three minutes while the Mac is awake. Settings controls watched services, notifications, and launch at login.

## Run locally

Open `Branch Watch.xcodeproj`, choose the **Branch Watch** scheme, and run it on your Mac. Click the branch icon in the menu bar to open the panel. To add the widget, Control-click your desktop, choose **Edit Widgets**, then search for **Branch Watch** and choose a size. The wide widget shows the incident summary and up to four watched services, preferring disrupted services when space is limited.

The project includes the widget extension and uses local ad hoc signing by default. The extension fetches the same public feed on its WidgetKit timeline and uses the four default watched services when shared settings are unavailable. The app requests a timeline reload on meaningful changes, and macOS chooses when the widget redraws.

Run tests with **Product → Test** in Xcode or `xcodebuild -scheme 'Branch Watch' -destination 'platform=macOS' test`. XcodeGen can regenerate the checked-in project from `project.yml`.

## Share results in a signed build

For app and widget builds signed by the same Apple team, set `BRANCH_WATCH_APP_GROUP` on both targets to your macOS app group, for example `TEAMID.com.chrisjdavis.branchwatch`. Set `BRANCH_WATCH_ENTITLEMENTS` to `Config/Shared.entitlements` and use that team’s signing identity for both targets. The widget then reads recent results and your watched-service settings from the shared container and fetches directly when it needs a newer result.

A public download outside the Mac App Store needs Developer ID signing and notarization.
