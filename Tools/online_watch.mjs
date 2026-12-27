#!/usr/bin/env node
// Listens to Google's emulator of Firestore while two phones play with each other (Tools/android_together.py,
// Tools/ios_together.py). When it is stopped, it says
//
//  * which requests firestore.rules have refused: each of them would fail in the same way with the real server;
//  * whether the documents have the fields and types of tests/online/documents.txt. An iPhone and an Android phone may sit at
//    one table, so both are compared with the same file. What was seen is left in <folder>/documents.txt.
//
//     node Tools/online_watch.mjs <folder>        (needs Node 22 or newer; stop it with SIGTERM)
import { existsSync, readFileSync, writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";

const folder = process.argv[2];
const EXPECTED = fileURLToPath(new URL("../tests/online/documents.txt", import.meta.url));
const TYPES = { stringValue: "text", intValue: "number", integerValue: "number", doubleValue: "decimal", boolValue: "yes/no", booleanValue: "yes/no", timestampValue: "time", nullValue: "nothing" };

const refused = [];
const unanswered = new Set(); // "list rooms/ABCDE/actions/*"
const unclear = [];
const written = new Map(); // "rooms/*" -> { documents: 12, fields: Map("config text" -> 12) }

/** Every field of a document with its type, also the fields inside the texts that are JSON (the game, a move, the rules). */
function fields(value, name, add) {
  const [[type, inside]] = Object.entries(value);
  if (type === "mapValue") for (const [key, v] of Object.entries(inside.fields ?? {})) fields(v, name ? `${name}.${key}` : key, add);
  else if (type === "listValue") { add(`${name} list`); for (const v of inside.values ?? []) fields(v, `${name}[]`, add); }
  else add(`${name} ${TYPES[type] ?? type}`);
  if (type === "stringValue" && /^[[{]/.test(inside)) json(JSON.parse(inside), name, add);
}
function json(value, name, add) {
  if (Array.isArray(value)) for (const v of value) json(v, `${name}[]`, add);
  else if (value !== null && typeof value === "object") for (const [key, v] of Object.entries(value)) json(v, `${name}.${key}`, add);
  else add(`${name} ${value === null ? "nothing" : { string: "text", number: "number", boolean: "yes/no" }[typeof value]}`);
}

function heard({ outcome, rulesContext: { method, path, request, resource } = {} }) {
  const writes = ["create", "update", "delete"].includes(method);
  const place = (path ?? "?").replace(/^.*\/documents\//, "");
  // The emulator goes through the rules before it has read the document, for everything that the request could mean. The answer to a
  // write always comes after that. Whoever reads gets an "error" when the rules need another document, and then the answer.
  if (writes && resource && "undefined" in resource) return;
  if (!writes && outcome === "error") return void unanswered.add(`${method} ${place}`);
  unanswered.delete(`${method} ${place}`);
  if (outcome !== "allow") refused.push(`${outcome} ${method} ${place}`);
  if (!writes || method === "delete") return;
  const kind = place.split("/").map((part, i) => (i % 2 ? "*" : part)).join("/");
  const all = written.get(kind) ?? { documents: 0, fields: new Map() };
  const here = new Set();
  fields(request.mapValue.fields.resource.mapValue.fields.data, "", (line) => here.add(line));
  for (const line of here) all.fields.set(line, (all.fields.get(line) ?? 0) + 1);
  all.documents += 1;
  written.set(kind, all);
}

/** "*" = in every document. Only said about the fields themselves, not about what a game happens to have in it. */
const lines = () => [...written].flatMap(([kind, all]) => [...all.fields].map(([line, count]) => {
  const [field, type] = line.split(" ");
  return `${kind} ${field} ${type}${count === all.documents && !/[.[]/.test(field) ? " *" : ""}`;
})).sort();

function finish() {
  for (const request of unanswered) refused.push(`error ${request}`);
  const problems = [...[...new Set(refused)].map((r) => `firestore.rules: ${r}`), ...new Set(unclear)];
  writeFileSync(`${folder}/documents.txt`, lines().join("\n") + "\n");
  if (existsSync(EXPECTED)) {
    const expected = readFileSync(EXPECTED, "utf8").split("\n").filter((l) => l && !l.startsWith("#"));
    const known = new Set(expected.map((l) => l.replace(/ \*$/, "")));
    for (const line of lines()) if (!known.has(line.replace(/ \*$/, ""))) problems.push(`not in tests/online/documents.txt: ${line}`);
    const seen = new Set(lines());
    for (const line of expected) if (line.endsWith(" *") && written.has(line.split(" ")[0]) && !seen.has(line)) problems.push(`missing in some documents: ${line}`);
  } else console.log("tests/online/documents.txt does not exist yet, so the documents are not compared");
  const count = [...written].map(([kind, all]) => `${all.documents} x ${kind}`).join(", ");
  console.log(`The server has seen these documents: ${count || "none"}. Requests that were refused: ${refused.length}.`);
  for (const p of problems) console.log(`  ${p}`);
  process.exit(problems.length || !written.size ? 1 : 0);
}
process.on("SIGTERM", finish);
process.on("SIGINT", finish);

const socket = new WebSocket("ws://127.0.0.1:9150/requests");
socket.onmessage = (message) => {
  for (const one of [].concat(JSON.parse(message.data))) {
    try { heard(one); } catch (error) { unclear.push(`cannot be read: ${error.message} in ${JSON.stringify({ ...one, rules: undefined }).slice(0, 600)}`); }
  }
};
socket.onerror = () => { console.log("the emulator of Firestore cannot be heard"); process.exit(1); };
