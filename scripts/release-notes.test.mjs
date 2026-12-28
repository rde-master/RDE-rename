import assert from "node:assert/strict";
import { test } from "node:test";
import { insertNotes, nextVersion, parseCommit, releaseNotes } from "./release-notes.mjs";

test("gruppiert Commits unter deutschen Überschriften", () => {
  const notes = releaseNotes("0.2.0", "28.12.2026", [
    "fix: Doppelfolgen werden erkannt (#7)",
    "feat(suche): Manuelle Suche ergänzt",
    "chore: Aufräumen",
    "perf: Schneller",
  ]);
  assert.equal(notes, "## 0.2.0 (28.12.2026)\n\n### Neu\n\n- Manuelle Suche ergänzt\n\n"
    + "### Behoben\n\n- Doppelfolgen werden erkannt\n\n### Verbessert\n\n- Schneller\n");
});

test("erkennt wichtige Änderungen", () => {
  assert.equal(parseCommit("feat!: Neu").type, "breaking");
  assert.equal(parseCommit("fix: X\n\nBREAKING CHANGE: Y").type, "breaking");
  assert.equal(parseCommit("Ohne Typ"), null);
});

test("bestimmt die nächste Version", () => {
  assert.equal(nextVersion("0.0.0", ["feat: A", "fix: B"]), "0.1.0");
  assert.equal(nextVersion("0.1.0", ["fix: B", "docs: C"]), "0.1.1");
  assert.equal(nextVersion("0.1.4", ["perf: B"]), "0.1.5");
  assert.equal(nextVersion("0.9.3", ["feat!: A"]), "0.10.0");
  assert.equal(nextVersion("1.2.3", ["feat!: A"]), "2.0.0");
  assert.equal(nextVersion("1.2.3", ["docs: A", "Ohne Typ"]), "");
});

test("fügt neue Einträge oben ein", () => {
  const first = insertNotes("# Versionsverlauf\n", "## 0.1.0\n");
  assert.equal(first, "# Versionsverlauf\n\n## 0.1.0\n");
  assert.equal(insertNotes(first, "## 0.2.0\n"), "# Versionsverlauf\n\n## 0.2.0\n\n## 0.1.0\n");
  assert.throws(() => insertNotes("Etwas anderes", "x"));
});
