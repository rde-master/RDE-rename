// Schreibt den deutschen Versionsverlauf für eine Version aus den Commits.
// Aufruf: node scripts/release-notes.mjs <Version> <letzter Tag oder leer>
import { execFileSync } from "node:child_process";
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

if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  const [version, lastTag] = process.argv.slice(2);
  const range = lastTag ? `${lastTag}..HEAD` : "HEAD";
  const log = execFileSync("git", ["log", "--format=%B%x00", range], { encoding: "utf8" });
  const date = new Date().toLocaleDateString("de-DE", {
    day: "2-digit", month: "2-digit", year: "numeric", timeZone: "Europe/Berlin",
  });
  process.stdout.write(releaseNotes(version, date, log.split("\0").filter((entry) => entry.trim())));
}
