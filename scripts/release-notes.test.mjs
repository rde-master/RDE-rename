import assert from "node:assert/strict";
import { test } from "node:test";
import { parseCommit, releaseNotes } from "./release-notes.mjs";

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
