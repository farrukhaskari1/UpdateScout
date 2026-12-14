# Update Scout roadmap

Update Scout's durable position is a local-first, transparent update inbox for
the whole Mac: native applications and developer tools in one place, without
silently executing privileged changes.

## Delivered in this hardening release

- Swift 6 language mode and concurrency-safe shared caches.
- Real subprocess cancellation and bounded parallel provider scans.
- Honest incomplete-scan states and explicit parser/command failures.
- Fixture-backed tests for the highest-risk built-in parsers.
- User-declared providers through `sources.json`, making new ecosystems possible
  without recompiling the app.
- Keyboard and VoiceOver-friendly row and toolbar actions.
- A quieter single-list interface: all sources remain visible, scope tabs are
  gone, and occasional search expands from the header action row.
- Explicit per-item Update and Update All actions, with confirmation, in-app
  execution state, macOS authorization, and a copy fallback.
- CI plus Developer ID signing and notarization scaffolding.
- Fresh Homebrew metadata plus official-API validation for newly published
  formulae, and explicit rows for manually installed apps whose updater cannot
  yet be verified.
- A full installed-app window with local versions, coverage labels, search, and
  official-source web or ChatGPT discovery fallbacks.
- Collapsible update and attention sections.
- Exact official release adapters for Chrome, 1Password, Slack,
  Karabiner-Elements, and SSH Pilot, selected by bundle identifier rather than
  fuzzy app-name matching.
- Parallel Homebrew and independent scans, conditional formula catalog requests,
  saved launch results, per-provider timings and per-app browser searches.
- Failure details and last-success times in Scan Times, a Privacy page listing
  every command and host a scan may use, stricter checks on elevated commands,
  and a tag-driven signing and notarization workflow.

- Configurable scan intervals, catalog discovery, local history, the shared
  ScoutCore library, CLI reports and opt-in advisory checks.
- Sparkle integration, signed release draft automation and cask generation.

## Next: trust and observability

- Capture anonymized diagnostics only as an explicit opt-in; local operation stays
  the default.

## Later: useful intelligence

- Extend advisory matching to packages outside the pending update list.
- Release-note summaries generated locally or through a user-selected service.
- Maintenance windows and command export profiles, while preserving explicit
  confirmation and visible in-app state for every update run.
- A documented provider schema and community-maintained source catalog built on
  the existing `sources.json` format.
- Compatibility-aware providers for IDE plugins and vendor launchers, with
  exact ownership matching before an update command is offered.

## Later: interaction polish

- Add a Command-F shortcut and recent-query suggestions if real usage shows that
  search warrants faster keyboard access.
- Let people pin the few sources they care about most without hiding the rest.
- Offer an optional compact density and a richer details popover while preserving
  the fast, glanceable default list.

## Longer-term product paths

- A polished free/open-source power-user edition.
- A signed team edition that exports fleet status without sending installed-app
  inventories to a central service by default.
- Optional policy reporting for managed Macs: required versions, ignored updates,
  and compliance exports. This should remain reporting-first rather than becoming
  another opaque remote installer.

## Constraints requiring external decisions

- Public distribution needs an Apple Developer ID certificate and notarization
  credentials; `release.sh` is ready to use once those exist.
- Sparkle self-updates require the publisher key pair and a published GitHub release.
- Team features need an explicit privacy model before any
  network or account infrastructure is introduced.
