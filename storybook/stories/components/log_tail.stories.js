import {expect, userEvent, waitFor} from "storybook/test";

import {at, componentMeta, deepElements, drawn, find, textOf} from "../../support/surface.js";

export default {title: "Catalog/logTail", ...componentMeta("logTail")};

const LEVELS = {debug: "Debug", info: "Info", warning: "Warning", error: "Error"};
const line = (index, level, text, source = "worker 2") => ({
  at: new Date(Date.UTC(2026, 9, 17, 14, 3, index)).toISOString(),
  level,
  levelText: LEVELS[level] ?? "",
  source,
  text,
});

const RUN = [
  line(1, "info", "Run 1042 started"),
  line(2, "debug", "Opened 3 documents"),
  line(4, "warning", "The payer answered slowly, retrying in 5 s", "payer"),
  line(9, "info", "The payer answered", "payer"),
  line(12, "error", "Document 2 has no signature page\n  expected: page 4\n  found: 3 pages"),
  line(13, "info", "Run 1042 waits for a person"),
];
const many = (from, to) =>
  Array.from({length: to - from + 1}, (_, index) => line(from + index, "info", `Read document ${from + index} of 400`));

const log = (more = {}) => ({
  status: "ok",
  live: true,
  readout: "Live: new lines appear here",
  notices: [],
  lines: RUN,
  ...more,
});

const story = (state, {args = {}, play, ...parameters} = {}) => ({
  args: {label: "Output of run 1042", log: at("/log_tail/output"), limit: 500, follow: true, ...args},
  parameters: {data: {log_tail: {output: state}}, ...parameters},
  ...(play ? {play} : {}),
});

const write = (canvasElement, value) => {
  const host = deepElements(canvasElement).find((element) => element.story);
  host.story.feed([{version: "1.0", updateDataModel: {surfaceId: "story", path: "/log_tail/output", value}}]);
};
const box = (canvasElement) => find(canvasElement, "[role=log]");
const rows = (root) => deepElements(root).filter((element) => element.matches("li.line"));
const fromEnd = (element) => element.scrollHeight - element.scrollTop - element.clientHeight;
const button = (canvasElement) => deepElements(canvasElement).find((element) => element.matches(".foot button"));
// The text of the first line in view.
const firstInView = (element) =>
  [...element.querySelectorAll("li.line")]
    .find((row) => row.getBoundingClientRect().bottom > element.getBoundingClientRect().top + 2)
    .querySelector(".text").textContent;

/** Times are the reader's own. A line keeps its breaks. */
export const Default = {
  ...story(log()),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await expect(rows(surface)).toHaveLength(6);
    await expect(textOf(surface)).toContain("Warning");
  },
};

/** The end stays in view while lines come. */
export const Following = {
  ...story(log({lines: many(1, 60), notices: [{text: "Only the newest 60 lines are kept here."}]}), {args: {limit: 60}}),
  play: async ({canvasElement}) => {
    await drawn(canvasElement);
    const element = await box(canvasElement);
    await waitFor(() => expect(fromEnd(element)).toBeLessThan(2));
    write(canvasElement, log({lines: many(11, 70)}));
    await waitFor(() => expect(textOf(element)).toContain("document 70 of"));
    await waitFor(() => expect(fromEnd(element)).toBeLessThan(2));
    await expect(button(canvasElement)).toBeUndefined();
  },
};

/** A reader who scrolled up keeps their place, also when older lines go from the top, and finds the way back. */
export const ScrolledUp = {
  ...story(log({lines: many(1, 60)}), {args: {limit: 60}}),
  play: async ({canvasElement}) => {
    await drawn(canvasElement);
    const element = await box(canvasElement);
    await waitFor(() => expect(fromEnd(element)).toBeLessThan(2));

    // The lines come in the same moment, before the browser tells of the scroll.
    element.scrollTop = 400;
    const place = firstInView(element);
    write(canvasElement, log({lines: many(6, 65)}));
    await waitFor(() => expect(textOf(element)).toContain("document 65 of"));
    await expect(firstInView(element)).toBe(place);
    await expect(fromEnd(element)).toBeGreaterThan(100);

    write(canvasElement, log({lines: many(11, 70)}));
    await waitFor(() => expect(textOf(element)).toContain("document 70 of"));
    await expect(firstInView(element)).toBe(place);
    await waitFor(() => expect(textOf(canvasElement)).toContain("New lines: 10"));

    const back = await find(canvasElement, ".foot button");
    await userEvent.click(back);
    await waitFor(() => expect(fromEnd(element)).toBeLessThan(2));
    await waitFor(() => expect(button(canvasElement)).toBeUndefined());
    await expect(element.getRootNode().activeElement).toBe(element);

    // And stays away once more, for the picture.
    element.scrollTop = 200;
    await waitFor(() => expect(button(canvasElement)).toBeTruthy());
    write(canvasElement, log({lines: many(14, 73)}));
    await waitFor(() => expect(textOf(canvasElement)).toContain("New lines: 3"));
  },
};

/** `follow false`: the log opens at its first line and stays there. */
export const FromTheStart = {
  ...story(log({live: false, readout: "Not live: open the page again for newer lines", lines: many(1, 60)}), {
    args: {follow: false},
  }),
  play: async ({canvasElement}) => {
    await drawn(canvasElement);
    const element = await box(canvasElement);
    await expect(element.scrollTop).toBe(0);
    write(canvasElement, log({lines: many(1, 61)}));
    await waitFor(() => expect(textOf(element)).toContain("document 61 of"));
    await expect(element.scrollTop).toBe(0);
  },
};

/** Read, with nothing in it. */
export const Empty = {
  ...story(log({status: "empty", lines: [], notices: [{text: "This log has no lines yet."}]})),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await expect(textOf(surface)).toContain("no lines yet");
    await expect(deepElements(surface).some((element) => element.matches("[role=log]"))).toBe(false);
  },
};

/** Nothing is selected whose log this would be. */
export const NothingSelected = story(
  log({status: "none", live: false, readout: "", lines: [], notices: [{text: "Nothing is selected to show the log of."}]}),
);

/** It could not be read: that is not a log with no lines. */
export const Failed = {
  ...story(log({status: "failed", lines: [], notices: [{text: "This log could not be read."}]})),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await expect(textOf(surface)).toContain("could not be read");
    await expect(textOf(surface)).not.toContain("no lines");
  },
};

/** What is new could not be read. What was there stays, and the words are over it. */
export const Interrupted = {
  ...story(log()),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const notices = [{text: "New lines could not be read. Some may be missing here."}];
    write(canvasElement, log({status: "failed", notices}));
    await waitFor(() => expect(textOf(surface)).toContain("Some may be missing"));
    await expect(rows(surface)).toHaveLength(6);
  },
};

/** No state at all, as with a wrong binding. */
export const Unreadable = {
  ...story(null),
  play: async ({canvasElement}) => {
    await expect(textOf(await drawn(canvasElement))).toContain("This log could not be read.");
  },
};

/** Nothing in a line is markup, and a line the reader may not see says so. */
export const TextIsText = {
  ...story(
    log({
      lines: [
        line(1, "info", "<img src=x onerror=alert(1)> <b>bold</b> **stars** `ticks`", "<i>web</i>"),
        line(2, "info", "left to right ‮ then turned around"),
        line(3, "", "a level of the host's own"),
        {...line(4, "info", "Hidden"), source: "Hidden"},
      ].map((entry, index) => (index === 2 ? {...entry, levelText: "AUDIT"} : entry)),
    }),
  ),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await expect(textOf(surface)).toContain("<b>bold</b>");
    await expect(deepElements(surface).some((element) => element.matches("img, b, i"))).toBe(false);
  },
};

const LONG =
  "Donaudampfschifffahrtsgesellschaftskapitänsmütze_was_renamed_in_every_contract_that_had_ever_mentioned_it_at_the_request_of_the_archive";
const long = log({
  notices: [{text: "Only the newest 3 lines are kept here."}, {text: "1 line could not be read and is left out."}],
  lines: [line(1, "error", LONG, LONG), line(2, "warning", `${LONG} ${LONG}`), line(3, "info", "Short", "web")],
});

export const LongText = story(long, {args: {label: LONG}});

export const Narrow = story(log(), {width: 360});

export const NarrowLongText = story(long, {width: 360});
