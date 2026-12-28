// Bestimmt aus den Commits seit dem letzten Tag die nächste Version und den
// deutschen Versionsverlauf.
//   node scripts/release-notes.mjs version           nächste Version, leer wenn nichts ansteht
//   node scripts/release-notes.mjs notes <Version>   Eintrag für diese Version
//   node scripts/release-notes.mjs write <Version>   Eintrag oben in CHANGELOG.md einfügen
import { execFileSync } from "node:child_process";
import { readFileSync, writeFileSync } from "node:fs";
import { pathToFileURL } from "node:url";

const titles = [
  ["breaking", "Wichtige Änderung"],
  ["feat", "Neu"],
  ["fix", "Behoben"],
  ["perf", "Verbessert"],
];

export function parseCommit(message) {
  const [subject, ...body] = message.trim().split("\n");
  const match = /^(\w+)(?:\([^)]*\))?(!)?: (.+)$/.exec(subject);
  if (!match) return null;
  const [, type, bang, description] = match;
  const breaking = Boolean(bang) || body.some((line) => /^BREAKING[ -]CHANGE: /.test(line));
  const text = description.replace(/ \(#\d+\)$/, "");
  return { type: breaking ? "breaking" : type, text };
}

export function releaseNotes(version, date, messages) {
  const commits = messages.map(parseCommit).filter(Boolean);
  const parts = [`## ${version} (${date})`];
  for (const [type, title] of titles) {
    const entries = commits.filter((commit) => commit.type === type);
    if (entries.length === 0) continue;
    parts.push(`### ${title}`, entries.map((commit) => `- ${commit.text}`).join("\n"));
  }
  return parts.join("\n\n") + "\n";
}

/// Unter 1.0.0 erhöht auch eine wichtige Änderung nur die Nebenversion.
export function nextVersion(current, messages) {
  const types = new Set(messages.map(parseCommit).filter(Boolean).map((commit) => commit.type));
  const [major, minor, patch] = current.split(".").map(Number);
  if (types.has("breaking") && major > 0) return `${major + 1}.0.0`;
  if (types.has("breaking") || types.has("feat")) return `${major}.${minor + 1}.0`;
  if (types.has("fix") || types.has("perf")) return `${major}.${minor}.${patch + 1}`;
  return "";
}

export function insertNotes(changelog, notes) {
  const title = "# Versionsverlauf\n";
  if (!changelog.startsWith(title)) throw new Error("CHANGELOG.md beginnt nicht mit der Überschrift");
  const rest = changelog.slice(title.length).trim();
  return `${title}\n${notes.trim()}\n${rest ? `\n${rest}\n` : ""}`;
}

function git(...args) {
  return execFileSync("git", args, { encoding: "utf8" });
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  const [command, version] = process.argv.slice(2);
  const tag = git("describe", "--tags", "--abbrev=0", "--match", "v*").trim();
  const messages = git("log", "--format=%B%x00", `${tag}..HEAD`).split("\0").filter((entry) => entry.trim());
  const date = new Date().toLocaleDateString("de-DE", {
    day: "2-digit", month: "2-digit", year: "numeric", timeZone: "Europe/Berlin",
  });
  if (command === "version") {
    console.log(nextVersion(tag.slice(1), messages));
  } else if (command === "notes" && version) {
    process.stdout.write(releaseNotes(version, date, messages));
  } else if (command === "write" && version) {
    const changelog = readFileSync("CHANGELOG.md", "utf8");
    writeFileSync("CHANGELOG.md", insertNotes(changelog, releaseNotes(version, date, messages)));
  } else {
    console.error("Aufruf: release-notes.mjs version | notes <Version> | write <Version>");
    process.exit(2);
  }
}
