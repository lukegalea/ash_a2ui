// What a chart reads out of its rows (priv/js/ash_a2ui_chart_data.js): which are on the plot, and where.

import test from "node:test";
import assert from "node:assert/strict";

import {buckets, dotsOf, eventsOf, fraction, instant, number, packLabels, rulesOf, xScale} from "../../priv/js/ash_a2ui_chart_data.js";

test("a number is a number or the text of one; nothing else is 0", () => {
  assert.deepEqual([3, 0, -1.5, "0.72", "12", "1e3", ".5"].map(number), [3, 0, -1.5, 0.72, 12, 1000, 0.5]);
  for (const value of [null, undefined, "", " ", "n/a", "Hidden", "12 days", "0x10", true, false, [], [4], {}, NaN, Infinity]) {
    assert.equal(number(value), null, String(value));
  }
});

test("a date is an ISO date; a word or a number is not", () => {
  for (const value of ["2026-03-02", "2026-03", "2026-03-02T10:00:00Z"]) assert.ok(instant(value) instanceof Date, value);
  for (const value of ["Week 1", "5", 5, "2026-13-40", "March", null, undefined, ""]) assert.equal(instant(value), null, String(value));
});

test("the x axis is time, numbers or words, and a row without an x has no say", () => {
  const rows = (...values) => values.map((x) => ({x}));
  assert.equal(xScale(rows("2026-03-01", null, "2026-03-08"), "x").kind, "time");
  assert.equal(xScale(rows(1, "2.5", undefined), "x", {numeric: true}).kind, "linear");
  assert.equal(xScale(rows(1, 2), "x").kind, "category", "a line keeps its numbers as categories");
  const words = xScale(rows("Week 10", "Week 9", "Week 10", null), "x");
  assert.deepEqual([words.kind, words.domain], ["category", ["Week 10", "Week 9"]]);
  assert.equal(words.of(null), null);
  assert.deepEqual(xScale(null, "x").domain, []);
});

test("a place on the x axis, or none", () => {
  const time = xScale([{x: "2026-03-01"}, {x: "2026-03-11"}], "x");
  assert.equal(fraction(time, "2026-03-06"), 0.5);
  for (const value of ["2026-02-28", "2026-03-12", "soon", null]) assert.equal(fraction(time, value), null);
  const words = xScale([{x: "a"}, {x: "b"}, {x: "c"}], "x");
  assert.deepEqual([fraction(words, "c"), fraction(words, "d")], [1, null]);
  assert.equal(fraction(xScale([{x: "a"}], "x"), "a"), 0.5);
});

test("a bucket is drawn only with a count above 0 and two probabilities", () => {
  const keys = {x: "p", y: "o", count: "n"};
  assert.deepEqual(
    buckets(
      [
        {p: 0.1, o: "0.2", n: "8"},
        {p: 0.3, o: 0.3, n: 0},
        {p: 0.4, o: null, n: 0},
        {p: 0.5, o: 0.5, n: null},
        {p: 0.6, o: 0.6},
        {p: 0.7, o: null, n: 3},
        {p: 0.8, o: 1.2, n: 3},
        {p: null, o: 0.5, n: 3},
        {p: 0.9, o: 0.9, n: -2},
      ],
      keys,
    ),
    {drawn: [{x: 0.1, y: 0.2, count: 8}], noData: [0.3, 0.4], unreadable: 6},
  );
  assert.deepEqual(buckets(null, keys), {drawn: [], noData: [], unreadable: 0});
});

test("dots, rules and events leave out what cannot be read", () => {
  const rows = [
    {x: 1, a: 2, b: null, rule: 0.5, events: [{at: 1, label: "One", tone: "info"}]},
    {x: 2, a: "x", b: 4, rule: "0.50", events: [{at: 1, label: "One"}, {label: {}}, "no"]},
    null,
  ];
  const scale = xScale(rows, "x", {numeric: true});
  assert.deepEqual(dotsOf(rows, "x", [{key: "a"}, {key: "b"}], scale), {
    drawn: [
      {x: 1, y: 2, series: 0},
      {x: 2, y: 4, series: 1},
    ],
    unreadable: 2,
  });
  assert.deepEqual(rulesOf(rows, [{key: "rule", label: "Rule"}, {key: "none"}]), [
    {key: "rule", label: "Rule", values: [0.5]},
    {key: "none", label: "none", values: []},
  ]);
  assert.equal(eventsOf(rows, "events").length, 1);
  assert.deepEqual(eventsOf(rows, undefined), []);
});

test("labels above the plot never cover one another, and no upright line crosses one", () => {
  const items = [0.5, 0.52, 0.54, 0.98].map((at, index) => ({fraction: at, label: `Event number ${index}`}));
  const placed = packLabels(items, {width: 500});
  // The first reaches over the lines of the next two, so it is above them.
  assert.deepEqual(placed.map(({line}) => line), [2, 1, 0, 0]);
  assert.equal(placed[3].end, true, "the last one ends at its place");
  assert.deepEqual(packLabels(items, {width: 500, lines: 2}).map(({line}) => line), [null, 1, 0, 0]);
  // Two at the right end: the one that ends there reaches back over the other's line.
  const right = [0.9, 0.95].map((at, index) => ({fraction: at, label: `Event number ${index}`}));
  assert.deepEqual(packLabels(right, {width: 500}).map(({line, end}) => [line, end]), [[0, true], [1, true]]);
  // Each reaches over the other's line: the first has room to end at its place, and the second is above it.
  const both = [{fraction: 0.55, label: "Review from 0.55"}, {fraction: 0.72, label: "Accept from 0.72"}];
  assert.deepEqual(packLabels(both, {width: 246}).map(({line, end}) => [line, end]), [[0, true], [1, true]]);
  assert.deepEqual(packLabels([], {width: 500}), []);
  assert.ok(packLabels([{fraction: 0, label: "x".repeat(80)}], {width: 500})[0].label.length <= 26);
});
