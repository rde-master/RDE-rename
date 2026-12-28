import Testing

@testable import Changelog

@Suite struct ChangelogTests {
    @Test func liestVersionenAbschnitteUndEintraege() {
        let changelog = Changelog(markdown: """
            # Versionsverlauf

            ## 0.2.0 (29.12.2026)

            ### Neu

            - Fenster für den Verlauf
            - Zweiter Eintrag

            ### Behoben

            - Absturz beim Start

            ## 0.1.0 (28.12.2026)

            ### Neu

            - Erste Version
            """)
        #expect(changelog.releases.map(\.version) == ["0.2.0", "0.1.0"])
        #expect(changelog.releases[0].date == "29.12.2026")
        #expect(changelog.releases[0].sections.map(\.title) == ["Neu", "Behoben"])
        #expect(changelog.releases[0].sections[0].entries == ["Fenster für den Verlauf", "Zweiter Eintrag"])
        #expect(changelog.releases[1].sections[0].entries == ["Erste Version"])
    }

    @Test func leererVerlauf() {
        #expect(Changelog(markdown: "# Versionsverlauf\n").releases.isEmpty)
    }

    @Test func versionOhneDatum() {
        let release = Changelog(markdown: "## 1.0.0\n### Neu\n- A").releases.first
        #expect(release?.version == "1.0.0")
        #expect(release?.date == nil)
    }

    @Test func hinweisNurNachUpdate() {
        #expect(!UpdateNotice.shouldShow(current: "0.1.0", lastSeen: nil))
        #expect(!UpdateNotice.shouldShow(current: "0.1.0", lastSeen: "0.1.0"))
        #expect(UpdateNotice.shouldShow(current: "0.2.0", lastSeen: "0.1.0"))
    }

    @Test(arguments: [
        ("/Applications/RDE-rename.app", true),
        ("/Users/test/Applications/RDE-rename.app", true),
        ("/Volumes/RDE-rename/RDE-rename.app", false),
        ("/Users/test/Downloads/RDE-rename.app", false),
        ("/private/var/folders/x/AppTranslocation/y/d/RDE-rename.app", false),
    ])
    func erkenntProgrammeOrdner(path: String, expected: Bool) {
        #expect(InstallLocation.isApplicationsFolder(bundlePath: path, home: "/Users/test") == expected)
    }
}
