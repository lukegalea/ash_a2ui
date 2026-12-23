// Admin catalog 3.67: what a meter makes of what a record carries. How it looks is in
// storybook/stories/surfaces/meters.stories.js.

import test from "node:test";
import assert from "node:assert/strict";
import {readFileSync} from "node:fs";

import {filled, meterEntry} from "../../priv/js/ash_admin_meter.js";

const UNKNOWN = {state: "unknown", tone: "neutral", words: "Share of the limit: not known"};
const number = (value) => new Intl.NumberFormat(undefined, {maximumFractionDigits: 4}).format(value);

test("the words have the numbers as the reader writes them", () => {
  const within = meterEntry({state: "within", value: 4200.5, maximum: 5000, tone: "info", words: "sur {maximum}", text: "{value} sur {maximum}"});
  assert.deepEqual(within, {state: "within", value: 4200.5, maximum: 5000, tone: "info", words: `sur ${number(5000)}`, text: `${number(4200.5)} sur ${number(5000)}`});
  const over = meterEntry({state: "over", value: 6250, maximum: 5000, over: 1250, tone: "danger"});
  assert.deepEqual([over.words, over.text], [`over ${number(5000)} by ${number(1250)}`, `${number(6250)}, over ${number(5000)} by ${number(1250)}`]);
  assert.equal(meterEntry({state: "unlimited", value: 3}).words, "no limit");
});

test("what is not known is not known, in the words that came for that", () => {
  assert.deepEqual(meterEntry({state: "unknown", tone: "danger", words: "Part : inconnue"}), {...UNKNOWN, words: "Part : inconnue"});
  for (const sent of [undefined, null, "x", 0, [], {}, {state: "within"}]) assert.deepEqual(meterEntry(sent), UNKNOWN);
});

test("numbers that do not come to their state are not known, whatever its words", () => {
  const words = "of {maximum}";
  for (const sent of [
    {state: "within", value: null, maximum: 5},
    {state: "within", value: 0, maximum: null},
    {state: "within", value: "4", maximum: 5},
    {state: "within", value: 4, maximum: -5},
    {state: "within", value: NaN, maximum: 5},
    {state: "within", value: 4, maximum: Infinity},
    {state: "within", value: 6, maximum: 5},
    {state: "over", value: 4, maximum: 5},
    {state: "over", value: 4, maximum: -5},
    {state: "unlimited", value: 4, maximum: 5},
    {state: "unlimited", value: null},
    {state: "full", value: 4, maximum: 5},
    {value: 4, maximum: 5},
  ])
    assert.deepEqual(meterEntry({...sent, words}), UNKNOWN, JSON.stringify(sent));
});

test("a tone that is none is neutral", () => {
  assert.equal(meterEntry({state: "within", value: 1, maximum: 5, tone: "url(x)"}).tone, "neutral");
});

test("only 0 is drawn empty, and only the limit full", () => {
  const share = (value, maximum = 1000) => filled({value, maximum});
  assert.deepEqual([share(0), share(-5), share(0, 0)], [null, null, null]);
  assert.equal(share(1000), "100%");
  assert.equal(share(500), "clamp(3px, 50%, calc(100% - 3px))");
});

test("no rule has a list inside :is(), which the light DOM makes stronger than the one for forced colours", () => {
  const source = readFileSync(new URL("../../priv/js/ash_admin_meter.js", import.meta.url), "utf8");
  assert.doesNotMatch(source, /:is\([^)]*,/);
});
