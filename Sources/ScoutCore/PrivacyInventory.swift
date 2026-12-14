import Foundation

/// What a source may run and contact during a scan. Shown in the Privacy page.
/// Keep this in step with the providers: a new command or endpoint in a
/// provider needs a matching line here.
package struct SourceContacts: Sendable, Equatable {
    /// Commands the scan runs, as the user would type them.
    package let commands: [String]
    /// Hosts Update Scout itself contacts.
    package let hosts: [String]
    /// What the listed tools contact on their own, outside Update Scout's control.
    package let note: String?

    init(commands: [String], hosts: [String] = [], note: String? = nil) {
        self.commands = commands
        self.hosts = hosts
        self.note = note
    }
}

package enum PrivacyInventory {
    /// Runs once per launch, and again after an in-app runtime install.
    package static let loginPath = "/bin/zsh -lc 'printf %s \"$PATH\"' (reads your login shell's PATH)"

    package static func contacts(for kind: SourceKind) -> SourceContacts {
        switch kind {
        case .homebrewFormula, .homebrewCask:
            SourceContacts(
                commands: [
                    "brew update-if-needed",
                    "brew outdated --json=v2 --greedy",
                    "brew info --json=v2 --formula --installed",
                    "brew info --json=v2 --cask --installed"
                ],
                hosts: ["formulae.brew.sh"],
                note: "Homebrew contacts its own API and mirrors while refreshing metadata."
            )
        case .macAppStore:
            SourceContacts(commands: ["mas outdated"],
                           note: "mas contacts the App Store using your signed-in Apple Account.")
        case .macOSSystem:
            SourceContacts(
                commands: ["/usr/sbin/softwareupdate --list", "/usr/sbin/softwareupdate --list-full-installers"],
                note: "softwareupdate contacts Apple's software update servers."
            )
        case .sparkleApp:
            SourceContacts(
                commands: ["mdfind -onlyin ~ (finds app bundles in your home folder)"],
                hosts: [
                    "Each app's own Sparkle appcast (its SUFeedURL)",
                    "versionhistory.googleapis.com (Chrome)",
                    "releases.1password.com (1Password)",
                    "slack.com (Slack)",
                    "api.github.com (vendor releases and optional matched repositories)",
                    "formulae.brew.sh (optional catalog for unsupported apps)"
                ]
            )
        case .githubApp:
            SourceContacts(commands: [], hosts: ["api.github.com (only repositories you configured)"])
        case .mise:
            SourceContacts(commands: ["mise outdated --json"],
                           note: "mise contacts the registries of the tools it manages.")
        case .rustup:
            SourceContacts(commands: ["rustup check"],
                           note: "rustup contacts the Rust release server.")
        case .gem:
            SourceContacts(commands: ["gem outdated"],
                           note: "gem contacts your configured gem sources, usually rubygems.org.")
        case .npm:
            SourceContacts(commands: ["npm outdated -g --json"],
                           note: "npm contacts your configured registry, usually registry.npmjs.org.")
        case .composer:
            SourceContacts(commands: ["composer global outdated --direct --format=json --no-interaction"],
                           note: "Composer contacts your configured repositories, usually Packagist.")
        case .pipx:
            SourceContacts(commands: ["pipx list --json"], hosts: ["pypi.org"])
        case .pip:
            SourceContacts(
                commands: [
                    "pip3 list --outdated --format=json --disable-pip-version-check",
                    "python3 -c … (checks whether the Python install is externally managed)"
                ],
                note: "pip contacts your configured package index, usually pypi.org."
            )
        case .uv:
            SourceContacts(commands: ["uv tool list"], hosts: ["pypi.org"])
        case .cargo:
            SourceContacts(commands: ["cargo install --list"], hosts: ["crates.io"])
        case .golang:
            SourceContacts(commands: ["go env GOBIN", "go env GOPATH", "go version -m <each installed binary>"],
                           hosts: ["proxy.golang.org"])
        case .macports:
            SourceContacts(commands: ["port outdated"],
                           note: "MacPorts uses the port index from its last sync.")
        case .custom:
            SourceContacts(commands: [],
                           note: "Commands and hosts come from ~/.config/updatescout/sources.json.")
        }
    }

    /// The commands and hosts a user-declared source adds. Reads no network.
    package static func contacts(for source: CustomSource) -> SourceContacts {
        var hosts: [String] = []
        if let latest = source.latestFrom {
            if latest.github != nil { hosts.append("api.github.com") }
            if latest.pypi != nil { hosts.append("pypi.org") }
            if latest.crates != nil { hosts.append("crates.io") }
            if latest.goModule != nil { hosts.append("proxy.golang.org") }
        }
        return SourceContacts(commands: [source.command.joined(separator: " ")], hosts: hosts)
    }

    package static func loadCustomSources() -> [CustomSource] {
        guard let data = try? Data(contentsOf: CustomSourceProvider.configURL) else { return [] }
        return (try? JSONDecoder().decode([CustomSource].self, from: data)) ?? []
    }
}
