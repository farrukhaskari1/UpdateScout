# Update Scout

A local-first macOS menu bar app that finds and launches updates for native apps
and developer tools in one place. Every command-based update is confirmed first
and then runs inside the app.

> **Project status:** Source release. Build locally on macOS 13 or later. Signed
> public binaries are planned but are not available yet.

## Why Update Scout

- One always-visible list for applications and command-line tools.
- Built-in checks for Homebrew, the Mac App Store, macOS, Sparkle, language
  package managers, runtime managers, and more.
- Extensible JSON-defined sources without recompiling the app.
- Local-first operation with no account, analytics, or central inventory server.
- Explicit by design: updates run only after confirmation, with visible progress
  and results. If permission is declined, the command remains available to copy.

## Interface

```
Update Scout                        ⌕  ⟳  ⚙
┌───────────────────────────────────────────┐
│ ↓  14 updates available                  │
│    5 apps · 9 tools · checked 2m ago     │
└───────────────────────────────────────────┘
─────────────────────────────────────────────
 MACOS SYSTEM                            1
 ● macOS Sequoia          15.5 → 15.6
 HOMEBREW CASKS                          3
 ● raycast                1.82 → 1.85    Update
 ● zed                    0.147 → 0.150  Update
 APPS (SPARKLE)                          2
 ● Bartender              5.0.49 → 5.2   Open
 HOMEBREW FORMULAE                       4
 ● ripgrep                14.1.0 → 14.1.1 Update
 MISE                                    1
 ● node                   20.11.0 → 22.5.1 Update
─────────────────────────────────────────────
 Update All   ⧉                         Quit
```

Click **Update** on a row to review and run its command inside Update Scout, or use
**Update All** to run every available command in sequence. Apps without a safe
command show **Open** instead, taking you to their normal download page. Copying
commands and opening release notes remain available as secondary actions. Update
confirmation appears inline in the menu so it remains visible and actionable.
The panel stays in front while a confirmation or update is active, then returns
to normal menu-bar behavior when the action finishes.
Protected runtime notices are actionable: Update Scout can install a managed
Ruby, or switch an externally managed Python check to pipx/uv after confirmation.
Apps and command-line tools stay together in one always-expanded list. Search is
kept in the top action row; click the magnifying glass only when you need it.

## Build from source

Requires macOS 13 or later and a Swift 6.2-or-newer Xcode toolchain.

```bash
cd UpdateScout
chmod +x build.sh
./build.sh --install
```

That compiles a release binary, wraps it in `Update Scout.app`, ad-hoc signs it, copies it to `/Applications`, and launches it. Look for the target icon in your menu bar — there is no Dock icon or window.

Without `--install` it just builds into `./dist/Update Scout.app`.

**To work on it in Xcode:** `xed .` — Xcode opens Swift packages natively. Note that running from Xcode's play button launches the bare binary rather than the bundle, so login-item registration won't work; use `./build.sh --install` for real use.

The first build downloads the checksum-pinned Sparkle 2.11.0 binary from GitHub. If SwiftPM cannot download it, run `./scripts/fetch-sparkle.sh` and retry. This verifies the same checksum before extracting the framework under `.build`. Delete that local fallback when changing the Sparkle version.

## Command line and library

```sh
swift build -c release --product updatescout-cli
.build/release/updatescout-cli sources
.build/release/updatescout-cli scan --json
.build/release/updatescout-cli scan --force --source macOSSystem --source homebrewCask
```

The CLI uses independent defaults. It skips pip and custom sources unless selected explicitly. Selecting custom runs configured discovery commands. Scans never install upgrades. JSON reports include updates, timings, failures and sources skipped in whole or in part. Exit status 1 indicates a scan failure, 2 invalid arguments and 3 no available provider among the requested sources. Each invocation starts a new macOS scheduling session.

The Swift package exports `ScoutCore`. Call `try await ScoutEngine.scan(sources: ["npm"])` or use `ScoutEngine.sources` to list the identifiers. Only the app target depends on Sparkle.

## What it checks

| Source | How it's checked | Needs |
|---|---|---|
| Homebrew formulae | refreshed `brew outdated --json=v2`, plus a cached official-API check for explicitly installed formulae | `brew` |
| Homebrew casks | same, with `--greedy` | `brew` |
| MacPorts | `port outdated` | `port` |
| Mac App Store | `mas outdated` | `brew install mas` |
| macOS updates | `softwareupdate --list`, plus `--list-full-installers` for major upgrades | built in |
| Apps with Sparkle feeds | reads each `.app`'s `SUFeedURL`, fetches the appcast | built in |
| Apps pinned to GitHub | GitHub releases API | config file, see below |
| mise | `mise outdated --json` | `mise` |
| rustup | `rustup check` | `rustup` |
| npm globals | `npm outdated -g --json` | `npm` |
| pipx | `pipx list --json` + PyPI | `pipx` |
| uv tools | `uv tool list` + PyPI | `uv` |
| pip | `pip list --outdated` | `pip3` — **off by default** |
| RubyGems | `gem outdated` | `gem` |
| cargo | `cargo install --list` + crates.io | `cargo` |
| Go binaries | `go version -m` + proxy.golang.org | `go` |
| Composer globals | `composer global outdated` | `composer` |
| **Anything else you declare** | your command + a regex | see below |

Sources whose tool isn't installed are skipped silently and shown greyed out in Settings.

## Teaching it about a new tool

You don't have to wait for a provider to be written. Settings → **Edit sources.json** creates `~/.config/updatescout/sources.json`, seeded with working examples for Deno, Bun, pkgx, Nix, the GitHub CLI, krew, and Helm. It's re-read on every scan, so no rebuild is needed.

Two shapes, matching the two ways CLI tools report versions.

**Table mode** — the tool can list what's outdated itself. Give a command and a regex with named groups `name`, `current`, `latest`:

```json
{
  "id": "mytool",
  "title": "My Tool",
  "requires": "mytool",
  "command": ["mytool", "outdated"],
  "rowPattern": "^(?<name>\\S+)\\s+(?<current>\\S+)\\s+->\\s+(?<latest>\\S+)$",
  "upgrade": "mytool upgrade {name}"
}
```

**Single-binary mode** — the tool only knows its own version. Give a regex with a `current` group and say where the newest version lives:

```json
{
  "id": "deno",
  "title": "Deno",
  "requires": "deno",
  "command": ["deno", "--version"],
  "currentPattern": "deno (?<current>[0-9][0-9A-Za-z.+-]*)",
  "latestFrom": { "github": "denoland/deno" },
  "upgrade": "deno upgrade"
}
```

`latestFrom` accepts `github` (`owner/repo`), `pypi`, `crates`, or `goModule`. `{name}` in `upgrade` and `infoURL` is replaced with the package name. `requires` gates the whole entry — if that executable isn't on your PATH, the source is skipped without complaint.

Patterns use ICU syntax (`(?<name>…)`), not Python's `(?P<name>…)`. Each entry becomes its own section, keyed on `id`, so two entries can't collide even when they share a title.

### Why pip is off by default

A system or Homebrew Python's `site-packages` is managed by the thing that installed it. Running `pip install --upgrade` against it tends to break the install. Turn it on only if you know your default Python is one you own.

## Sparkle app detection

Most Mac apps distributed outside the App Store use [Sparkle](https://sparkle-project.org), which means their `Info.plist` carries a `SUFeedURL` pointing at an update feed. Update Scout recursively reads application folders and shallow app results in your home folder, fetches those feeds, and compares versions. Build products, nested helper apps, hidden folders, and Library caches are excluded.

It skips:

- Apple's own apps (`com.apple.*`)
- anything Homebrew already manages as a cask, so you don't see it twice
- appcast entries on a beta or nightly channel
- entries whose `sparkle:minimumSystemVersion` is newer than your macOS

Apps that don't use Sparkle — Electron apps with bespoke updaters, game launchers, and anything with a custom mechanism — remain visible under **Not checked** with their installed version. This is a coverage warning, not a claim that they are outdated. Add a GitHub pin when the app publishes trustworthy public releases.

For otherwise uncovered apps, Update Scout downloads the public Homebrew cask catalog. It matches an exact bundle ID from the cask’s quit instruction and the app filename locally. Ambiguous versions, duplicate matches and unsupported formats remain unverified. Catalog suggestions link to the vendor homepage and never generate shell commands. In Settings, opt into GitHub release checks for matched repository homepages. This discloses the repository names to GitHub. Manual refresh bypasses the catalog cache.

For exact bundle IDs with stable vendor-owned endpoints, Update Scout also checks those official sources directly. Current adapters cover Chrome's VersionHistory API, the stable release pages for 1Password and Slack, and official GitHub releases for Karabiner-Elements and SSH Pilot. Recommendation roundups may help discover an app, but are never treated as version authorities.

Use the **Installed Apps** button in the menu header to open the full macOS window. It lists every discovered app and its locally installed version and update coverage. **Check Unverified Apps** performs one opt-in bulk lookup of remaining unsupported apps, then displays the latest version, confidence state, summary, and source beside each app. ChatGPT uses the OpenAI Responses API with web search in batches. Claude uses the Anthropic Messages API with server-side web search. Google mode supports existing Programmable Search customers. **Custom AI** supports OpenAI-compatible chat-completions endpoints, including local services; current results depend on whether that service supplies its own web search.

For a single app, click **Search Web** in Installed Apps or right-click an update and choose **Search Web for Release Notes**. This opens DuckDuckGo in your browser with the name and a fixed release-notes query. No API key is needed. The query excludes the local version, path and bundle ID. Search results never become automatic updates.

Bulk lookup is disabled until the user chooses and configures a service in Settings. Hosted-service keys are stored in the macOS data-protection Keychain, never preferences or project files; local Custom AI endpoints can run without a key. Custom endpoints must use HTTPS unless they resolve to this Mac. The editable prompt, model names, and endpoint URL are stored locally. Before each run, Update Scout confirms that app names and installed versions will be sent to the selected service. Google stopped accepting new Custom Search JSON API customers and has announced its discontinuation for January 2027, so Google mode is intended only for existing credentials.

The Interface section in Settings can hide the menu-bar count, status summary, search control, Installed Apps control, and Copy Commands control. The count is hidden by default. The menu-bar symbol is selected at launch from the actual Mac family: MacBook, iMac, Mac mini, Mac Studio, or Mac Pro.

Update and attention section headers are collapsible, so a long inventory stays manageable without hiding its counts.

## Pinning an app to GitHub releases

For an app with no Sparkle feed but a public GitHub repo, create `~/.config/updatescout/github-apps.json`:

```json
{
  "com.example.MyApp": "owner/repo",
  "md.obsidian": "obsidianmd/obsidian-releases"
}
```

Keys are bundle identifiers (`osascript -e 'id of app "Whatever"'` prints one). The Settings pane has a button that creates this file and reveals it in Finder.

Anonymous GitHub API access is limited to 60 requests an hour. If you pin many apps, export a `GITHUB_TOKEN` in your login environment.

## Privacy and security

Update Scout inventories software locally and contacts the public services needed
to compare versions, including vendor appcasts and package registries. It does
not include analytics, telemetry, advertising, or an Update Scout-operated
server. Scan results and ignored items remain on your Mac.

An optional `GITHUB_TOKEN` is read from the process environment only to increase
GitHub API limits. It is never written to the repository or application
preferences. Keep tokens out of config files, screenshots, logs, issues, and
pull requests.

The app executes an upgrade command only after you click **Update** or
**Update All** and confirm the prompt. Progress and results remain visible in
the app. Commands that require administrator rights use the standard macOS
authorization prompt; if permission is declined, Update Scout shows a **Copy
Command** fallback. Elevation is limited to Update Scout's built-in macOS and
MacPorts commands; privileged custom-source commands are never elevated and are
offered for copying instead. Custom-source upgrade templates are user-controlled
shell commands and should be reviewed before use.

**History** stores up to 100 local scan summaries and update outcomes in Application Support/UpdateScout/activity.json. It includes package names and versions for attempted updates and excludes shell commands, console output and API keys. Disable future records or clear history in the History tab.

**Security** offers an opt-in check against [OSV](https://google.github.io/osv.dev/post-v1-querybatch/). It previews the names, ecosystems and installed versions that will be submitted. Only pending npm, PyPI, RubyGems, crates.io and Packagist updates are eligible. It does not audit every installed package or the operating system. A failed or paginated response is shown as incomplete.

To report a vulnerability, follow [SECURITY.md](SECURITY.md). Please do not put
sensitive security details in a public issue.

## Behaviour

- **Refreshes** when you open the menu (if the last scan is over 15 minutes old) and on a background timer, hourly by default. Change the interval in Settings.
- **Streams results** — Up to four providers run together. Sparkle waits for the Homebrew cask inventory to avoid duplicates. Other independent checks can start immediately.
- **Saved results** appear on launch and remain visible until each source reports. Only scans without provider failures replace the snapshot. Restored rows contain no commands or links. Cancellation restores the previous list.
- **macOS scheduling** checks patches and major upgrades concurrently when both are due. Automatic scans reuse successful patch checks for two hours and full installer checks for twelve hours within the current session. Each check runs on the next scan after expiry. Starting a macOS update clears both. Refresh or **Check Now** always requests both directly. Failed checks retry on the next scan.
- **Look**: the menu panel and dashboard use a frosted Glass style over a soft blue-violet backdrop that follows light and dark mode. The window icon in the menu header opens the dashboard.
- **Dashboard** opens on **Home**: a summary of pending updates, OSV advisories from your last Security check, and how many sources were checked, followed by the full update list with the same Update and Update All confirmation as the menu. A sidebar reaches Installed Apps, Security, History, Scan Times, Privacy and Settings.
- **Scan Times** in the dashboard lists the latest scan’s per-source durations and overall elapsed time. The macOS row shows the original check time for each reused result. Run `scripts/benchmark.sh` for three automatic and three forced release-mode checks of Homebrew, macOS and Sparkle in a temporary build. This contacts registries and feeds and may refresh Homebrew metadata. It installs no updates.
- **Failures** in Scan Times show the source's error and when it last succeeded. Failure counts and timestamps are kept in `~/Library/Caches/UpdateScout/`.
- **Privacy** in the dashboard lists the commands and services used for the sources you have switched on, including your `sources.json` entries.
- **Dot colour** marks the size of the jump: orange for a major version, blue for minor, grey for a patch.
- **Right-click any app row** to stop reporting it — useful for one that misreports its version or that you keep deliberately pinned. Ignored bundle IDs are stored in `UserDefaults`.
- **The refresh button becomes a stop button** mid-scan. Cancelling terminates active provider subprocesses and stops their network tasks.
- **Confirms before updating.** Commands never run from a scan or background timer. They run only after an Update confirmation. Tools such as `sudo softwareupdate` may trigger the standard macOS administrator prompt; declining it leaves a Copy Command fallback.

## Things worth knowing

**First launch is the slow one.** The app recovers your login shell's `PATH` with a `zsh -lc` subprocess so it can find `brew`, `mise`, `npm` and the rest — a GUI app launched from Finder otherwise inherits a bare `PATH` and would find none of them. That result is cached for the process lifetime.

**Version comparison is heuristic.** Package ecosystems disagree about what a version string looks like. The comparator handles the common shapes (`1.2.3`, `2024.06.1`, `1.2.3_1`, `3.1.0-beta.2`) and treats prerelease tags as older than the bare release. Occasionally a project with an unusual scheme will produce a false positive; the fix is to ignore that row rather than to trust it blindly.

**`brew outdated --greedy` includes self-updating casks.** Apps that update themselves get listed here too. They're filtered when Homebrew records their version as `latest`, but some will still show up and then quietly update themselves before you get to them.

**Homebrew metadata can lag a just-published release.** Update Scout runs Homebrew's lightweight metadata refresh, then independently checks explicitly installed core formulae against the official Homebrew API. Automatic scans reuse the compact version index for up to an hour. Click refresh to revalidate immediately. The index and last successful snapshot are stored in `~/Library/Caches/UpdateScout/`. Quit the app and remove that folder to clear both. Homebrew still performs the actual upgrade.

**Launch at login** uses `SMAppService`, which needs the app to live in `/Applications` and carry a signature. The ad-hoc signature from `build.sh` is enough. If you move the bundle after enabling it, toggle it off and on again.

## Layout

- `Sources/ScoutCore` contains the engine, scheduler, models, subprocess handling, registries, advisory client and providers.
- `Sources/ScoutCLI` formats standalone scan reports.
- `Sources/UpdateScout/Core` handles preferences, updates, history, notifications and credentials.
- `Sources/UpdateScout/UI` contains the menu and dashboard.
- `Tests/UpdateScoutTests` covers providers, scheduling, execution, caching, UI layout and discovery.

### Adding a source

Conform to `UpdateProvider`, then add an instance to `ScoutEngine.providers` in `Sources/ScoutCore/Engine.swift`:

```swift
struct MyProvider: UpdateProvider {
    let kind: SourceKind = .myThing
    var isAvailable: Bool { Shell.has("mytool") }

    func scan() async -> ScanResult {
        guard let result = await Shell.runAsync("mytool", ["outdated", "--json"]) else {
            return issue("Could not run `mytool outdated`.")
        }
        // ... parse, build UpdateItems, compare with Version.isNewer
        return ScanResult(items: items, issues: [])
    }
}
```

Add a case to `SourceKind` with a title, SF Symbol, and display rank, and it appears in Settings automatically.

## Tests and releases

`swift test` runs the Swift 6 test suite using captured
provider-output fixtures. `./build.sh` creates a locally ad-hoc-signed app;
`release.sh` creates a universal Developer ID-signed and notarized build when the
required Apple credentials and Sparkle key are supplied through the documented environment
variables. CI repeats tests, a release build, bundle assembly, signature
verification, and plist validation.

See [ROADMAP.md](ROADMAP.md) for the future product paths and the privacy or
credential decisions each one requires.

## Contributing

Contributions are welcome. Start with [CONTRIBUTING.md](CONTRIBUTING.md), and
please keep fixtures synthetic and free of machine-specific paths, usernames,
private registry addresses, and credentials.

Maintainers preparing the first public repository or release should follow
[PUBLISHING.md](PUBLISHING.md).

## License

Update Scout is available under the [MIT License](LICENSE).
