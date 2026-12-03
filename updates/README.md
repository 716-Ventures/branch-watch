# Publishing Branch Watch updates

Branch Watch checks [appcast.xml](appcast.xml) on `main`. An eligible newer build prompts the user to open GitHub Releases and install the DMG manually.

1. Increment `CURRENT_PROJECT_VERSION`, archive the app, and sign and notarize the distributable build for Developer ID distribution. Preview builds use `BRANCH_WATCH_UPDATE_CHANNEL=preview`. Set it to an empty string for stable builds.
2. Publish the DMG on [GitHub Releases](https://github.com/716-Ventures/branch-watch/releases). Confirm the download works without signing in.
3. Add an entry like this to `appcast.xml` inside `<channel>`. Use the published version, build number, and minimum macOS version. Omit `<sparkle:channel>` for a stable release. Preview builds see both preview and stable entries. Stable builds see stable entries.

   ```xml
   <item>
       <title>Branch Watch 1.0 Preview 8</title>
       <link>https://github.com/716-Ventures/branch-watch/releases</link>
       <sparkle:version>8</sparkle:version>
       <sparkle:shortVersionString>1.0</sparkle:shortVersionString>
       <sparkle:minimumSystemVersion>14.0</sparkle:minimumSystemVersion>
       <sparkle:channel>preview</sparkle:channel>
   </item>
   ```

   Keep entries informational by omitting the `<enclosure>` element. This also makes the feed download-free for the earlier Sparkle-enabled build 7.

4. Run `xmllint --noout updates/appcast.xml` and publish the feed to `main` after the DMG is available. Verify that the compressed response from GitHub matches the committed appcast before testing the updater. GitHub can cache compressed and uncompressed responses separately.

   ```sh
   curl --fail --silent --show-error --compressed \
     https://raw.githubusercontent.com/716-Ventures/branch-watch/main/updates/appcast.xml \
     | cmp updates/appcast.xml -
   ```

5. Test **Check for Updates…** from an older updater-enabled build on the appropriate channel. Sparkle compares the app’s `CFBundleVersion` with the feed’s `<sparkle:version>` even when the display version is unchanged. Verify that **Open GitHub Releases** opens the releases page in the default browser.

Preview build 6 and earlier need a manual download to start receiving update prompts.
