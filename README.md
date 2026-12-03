<p align="center">
  <img src="docs/branch-watch-mascot.png" width="276" alt="Branch Watch’s green mascot with its branch antenna">
</p>

# Branch Watch

Branch Watch is the spiritual successor to [**GitStatus**](https://github.com/chrisjdavis/GitStatus), the very first Mac app I ever built, **twelve years ago**. I wanted a quick way to tell whether GitHub was down. Branch Watch brings that idea back to the menu bar and adds desktop widgets for checking individual GitHub services at a glance.

<table width="100%">
  <thead>
    <tr>
      <th width="25%">Normal</th>
      <th width="25%">Degraded</th>
      <th width="25%">Major outage</th>
      <th width="25%">Stale</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <td align="center"><img src="docs/status/operational.png" width="100%" alt="Green, smiling mascot"></td>
      <td align="center"><img src="docs/status/degraded.png" width="100%" alt="Amber mascot with a wavy mouth"></td>
      <td align="center"><img src="docs/status/outage.png" width="100%" alt="Pink, startled mascot"></td>
      <td align="center"><img src="docs/status/stale.png" width="100%" alt="Lavender, sleeping mascot"></td>
    </tr>
  </tbody>
</table>

Hey there, I'm Chris, I make rad things for rad people and if you are here reading this, congrats you're rad. If you find this useful, I hear rad people like to show their appreciation, by tipping the human behind the curtain. If you are so inclined, you could [Buy Me a Coffee](https://buymeacoffee.com/chrisjdavis). Supporting independent developers is Punk Rock.

## What it does

- **Menu bar status** — The mascot changes color and expression when GitHub is healthy, degraded, experiencing a major outage, or showing stale data.
- **Incident details** — Open the panel to see what GitHub reports, which watched services are affected, and when the last check succeeded. Active incidents link to their GitHub Status pages.
- **Watched services and alerts** — Choose services like Actions or Pull Requests and opt in to macOS notifications when they degrade or recover.
- **Small and wide desktop widgets** — The small widget shows the overall status and last check. The wide widget adds an incident summary and up to four watched services, giving disrupted services priority when space is limited.
- **Automatic checks** — Branch Watch checks GitHub’s public feed on launch, after wake, and every three minutes while your Mac is awake. You can refresh manually or enable launch at login. No GitHub account or API token is required.
- **App updates** — Branch Watch checks for new builds in the background, usually once a day. When one is available, **Open GitHub Releases** takes you to the [releases page](https://github.com/716-Ventures/branch-watch/releases) to download and install it yourself. Use **Check for Updates…** in the gear menu or change automatic checks in **Settings**.

## Run locally

Branch Watch requires macOS 14 Sonoma or later. Open [the Xcode project](Branch%20Watch/Branch%20Watch.xcodeproj), select the **Branch Watch** scheme, and run it. Click the mascot in the menu bar to open the panel.

To add a widget, Control-click the desktop, choose **Edit Widgets**, search for **Branch Watch**, and pick a size. macOS controls when widgets redraw. Local builds use the four default watched services when the widget cannot access shared settings.

Run tests with **Product → Test** in Xcode or from the repository root:

```sh
xcodebuild -project "Branch Watch/Branch Watch.xcodeproj" -scheme "Branch Watch" -destination "platform=macOS" test
```

XcodeGen can regenerate the checked-in project from [project.yml](Branch%20Watch/project.yml).

## Signing and distribution

For app and widget builds signed by the same Apple team, set `BRANCH_WATCH_APP_GROUP` on both targets to your macOS App Group, such as `TEAMID.com.chrisjdavis.branchwatch`. Set `BRANCH_WATCH_ENTITLEMENTS=Config/Shared.entitlements` and use that team’s signing identity for both targets. The widget can then read recent results and your watched-service settings from the shared container. It checks GitHub directly when it needs a newer result.

Public downloads outside the Mac App Store require Developer ID signing and notarization. See [Publishing updates](updates/README.md) for how to publish a release and announce it in the Sparkle feed.

## License

[Apache License 2.0](LICENSE)
