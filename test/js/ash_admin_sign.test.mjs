// Admin catalog 3.76: what is drawn of the sign of a value, and of the sign that a mark's words say. How it looks is in
// storybook/stories/surfaces/signs.stories.js.

import test from "node:test";
import assert from "node:assert/strict";

import {markEntry, signEntry, signSaidByMark} from "../../priv/js/ash_admin_marks.js";

const UNKNOWN = {sign: "unknown", label: "Not known", own: false};

test("a yes and a no are drawn with their words, and nothing is where there is no value", () => {
  assert.deepEqual(signEntry({sign: "yes", label: "Oui", own: true}), {sign: "yes", label: "Oui", own: true});
  assert.deepEqual(signEntry({sign: "no", label: ""}), {sign: "no", label: "No", own: false});
  assert.equal(signEntry({sign: "none", label: "", own: true}), null);
});

test("anything else is not known, and never a no", () => {
  for (const sent of [undefined, null, false, "no", 0, [], {}, {sign: false, label: "No"}, {sign: "nope", label: "No"}, {sign: "toString", own: true}])
    assert.deepEqual(signEntry(sent), UNKNOWN);
  assert.equal(signEntry({sign: "unknown", label: "Inconnu"}).label, "Inconnu");
});

test("a mark keeps the sign that its words say, and a mark that cannot be read has none", () => {
  assert.deepEqual(markEntry({mark: "admitted", label: "Rejected", sign: "no"}), {mark: "admitted", label: "Rejected", sign: "no"});
  for (const sent of [{mark: "verified", label: "Confirmed", sign: "yes"}, {mark: "admitted", evidence: "stale", label: "Confirmed", sign: "yes"}])
    assert.deepEqual(markEntry(sent), {mark: "unknown", label: "Unknown"});
  // Without its words there is nothing that the sign is of.
  assert.deepEqual(markEntry({mark: "admitted", label: "", sign: "yes"}), {mark: "admitted", label: "Admitted"});
  assert.deepEqual(markEntry({mark: "admitted", label: "Confirmed", sign: "maybe"}), {mark: "admitted", label: "Confirmed"});
});

test("a mark that says the value is not known says it for its sign too, so one question mark is drawn", () => {
  const unknownMark = markEntry({mark: "unknown", label: "Unknown"});
  assert.equal(signSaidByMark(unknownMark, signEntry({sign: "unknown", label: "Not known"})), true);
  // A yes or a no is drawn beside an unknown mark: the sign tells what the mark does not.
  assert.equal(signSaidByMark(unknownMark, signEntry({sign: "yes", label: "Yes"})), false);
  assert.equal(signSaidByMark(unknownMark, signEntry({sign: "no", label: "No"})), false);
  // Beside any other mark a sign that is not known is drawn, since the mark says how the value is known, not that it is not.
  assert.equal(signSaidByMark(markEntry({mark: "admitted", label: "Admitted"}), signEntry({sign: "unknown"})), false);
  // The words of a mark that say the yes or the no say the sign, as before.
  assert.equal(signSaidByMark(markEntry({mark: "admitted", label: "Confirmed", sign: "yes"}), signEntry({sign: "yes"})), true);
  assert.equal(signSaidByMark(null, signEntry({sign: "unknown"})), false);
});
