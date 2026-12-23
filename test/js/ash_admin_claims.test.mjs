// Admin catalog 3.71: what is drawn of what each source says. How it looks is in
// storybook/stories/surfaces/claims.stories.js.

import test from "node:test";
import assert from "node:assert/strict";
import {readFileSync} from "node:fs";

import {claimsEntry} from "../../priv/js/ash_admin_claims.js";

const ITEM = {value: "1200", text: "1200", source: "Rent roll", at: "2026-01-15", when: "2026-01-15"};
const KNOWN = {status: "known", items: [ITEM], notices: [], summary: "1 claim", label: "", name: "What the sources say"};
const UNKNOWN = {items: [], notices: ["What the sources say is not known."], summary: "Claims: not known", name: "What the sources say"};

test("nothing is drawn before there is a record, and while the sources are not in conflict", () => {
  for (const none of [undefined, null, {status: "none"}, {...KNOWN, status: "none"}]) assert.equal(claimsEntry(none), null);
});

test("each claim is drawn, with what there is to say of them all", () => {
  const notices = ["1 claim is withheld. You do not have access to it."];
  const entry = claimsEntry({...KNOWN, items: [ITEM, {...ITEM, value: null, text: "No value", at: null}], notices, summary: "3 claims, 1 withheld"});
  assert.deepEqual(entry.items.map(({value, at}) => [value, at]), [["1200", "2026-01-15"], [null, ""]]);
  assert.deepEqual([entry.notices, entry.summary], [notices, "3 claims, 1 withheld"]);
});

test("the words of what is not known are the ones that came for it", () => {
  const said = {status: "unknown", items: [], notices: ["Inconnu."], summary: "Déclarations : inconnues", name: "Sources"};
  assert.deepEqual(claimsEntry(said), {items: [], notices: ["Inconnu."], summary: "Déclarations : inconnues", name: "Sources"});
  assert.deepEqual(claimsEntry({status: "unknown"}), UNKNOWN);
});

test("claims that cannot be read in full are not known, and never fewer than were sent", () => {
  for (const sent of [
    "x",
    7,
    [],
    {},
    {...KNOWN, status: "fine"},
    {...KNOWN, items: undefined},
    {...KNOWN, items: [ITEM, null]},
    {...KNOWN, items: [ITEM, {...ITEM, source: ""}]},
    {...KNOWN, items: [ITEM, {...ITEM, when: undefined}]},
    {...KNOWN, items: [{...ITEM, text: 1200}]},
    {...KNOWN, items: []},
    {...KNOWN, summary: ""},
  ])
    assert.deepEqual(claimsEntry(sent), UNKNOWN, JSON.stringify(sent));
});

test("the words are the server's", () => {
  const server = readFileSync(new URL("../../lib/ash_a2ui/claims.ex", import.meta.url), "utf8");
  for (const words of [...UNKNOWN.notices, UNKNOWN.summary, UNKNOWN.name]) assert.ok(server.includes(`"${words}"`), words);
});
