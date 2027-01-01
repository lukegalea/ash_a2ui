import {expect, userEvent, waitFor} from "storybook/test";

import {at, componentMeta, deepElements, drawn, find, textOf} from "../../support/surface.js";

// A drawer is fixed to the window: each story gets a frame of its own on the docs page.
export default {
  title: "Catalog/receiptDrawer",
  ...componentMeta("receiptDrawer", {parameters: {docs: {story: {inline: false, iframeHeight: 640}}}}),
};

const row = (kind, label, text, more = {}) => ({kind, label, text, ...more});
const step = (title, mark, rows, gap = "") => ({
  title,
  mark,
  gap,
  rows: [
    ...rows.filter((entry) => entry.kind !== "fact"),
    row("mark", "Status", {admitted: "Admitted", proposed: "Proposed", unknown: "Unknown", conflicting: "Conflicting"}[mark]),
    ...(gap ? [row("gap", "Why it is unknown", WHY[gap])] : []),
    ...rows.filter((entry) => entry.kind === "fact"),
  ],
});
const WHY = {
  unreadable: "This step cannot be read. It belongs to another team.",
  failed: "Reading this step failed.",
  erased: "This step has been erased. Erased on request in 2026.",
  not_recorded: "This step was not recorded. The import kept no history.",
  archived: "This step has been archived. It is in the 2024 archive.",
};
const value = (text, state = "value") => row("value", "Value", text, {state});
const when = (iso, text) => row("fact", "When", text, {at: iso});

const SCORE = step("Risk score", "admitted", [
  value("72"),
  when("2026-10-17T12:30:00Z", "Oct 17, 2026, 12:30:00 UTC"),
  row("fact", "By", "Ana Silva"),
  row("fact", "Summary", "Accepted after review"),
]);
const RULE = step("Score rule, version 4", "admitted", [
  row("relation", "Relation", "Computed with"),
  value("income weight 0.4, history weight 0.6"),
]);
const INCOME = step("Income estimate", "proposed", [
  row("relation", "Relation", "Derived from"),
  value("48,000"),
  row("fact", "By", "Extraction model"),
  row("fact", "On behalf of", "Ana Silva"),
  row("fact", "Integrity", "Hash matches"),
]);

const receipt = (more = {}) => ({
  status: "complete",
  address: "score/1042",
  subject: "Risk score of case 1042",
  notices: [],
  steps: [SCORE, RULE, INCOME],
  cut: "",
  ...more,
});

const NONE = receipt({
  status: "none",
  address: "",
  subject: "",
  notices: [{text: "Choose a value to see where it came from."}],
  steps: [],
});

const CLOSE = {label: "Close", action: "context_clear", context: {context: "receipt", contexts: at("/context")}};

const story = (state, {args = {}, play, ...parameters} = {}) => ({
  args: {
    label: "Where this came from",
    receipt: at("/receipt/why"),
    presentation: "pane",
    closeAction: CLOSE,
    ...args,
  },
  parameters: {data: {receipt: {why: state}, context: {receipt: {value: state?.address ?? ""}}}, ...parameters},
  ...(play ? {play} : {}),
});

const steps = (canvasElement) => deepElements(canvasElement).filter((element) => element.matches("li.step"));

/** Settled, proposed, and the words for each. */
export const Default = {
  ...story(receipt()),
  play: async ({canvasElement, args}) => {
    const surface = await drawn(canvasElement);
    await expect(steps(surface).map((item) => item.dataset.mark)).toEqual(["admitted", "admitted", "proposed"]);
    await expect(textOf(steps(surface)[2])).toMatch(/Proposed/);
    await userEvent.click(await find(surface, "button"));
    await expect(args.onAction).toHaveBeenCalledWith({
      name: "context_clear",
      context: {context: "receipt", contexts: {receipt: {value: "score/1042"}}},
    });
  },
};

const says = (text, source, when, at = "") => row("claim", source, `${text} (${when})`, {value: text, when, at});
const RENT = step("Yearly rent", "conflicting", [
  row("relation", "Relation", "Derived from"),
  value("3 claims, 1 withheld", "claims"),
  says("14,400", "Rent roll", "2026-11-03 09:00 UTC", "2026-11-03T09:00:00Z"),
  says("15,000", "Signed lease", "Time not given"),
  row("claim", "What the sources say", "1 claim is withheld. You do not have access to it."),
]);

/** A step whose sources disagree: each claim with its source and its time, and how many are withheld. */
export const Conflicting = {
  ...story(receipt({status: "incomplete", notices: [{text: "The sources of 1 of 3 steps disagree."}], steps: [SCORE, RENT, INCOME]})),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await expect(steps(surface).map((item) => item.dataset.mark)).toEqual(["admitted", "conflicting", "proposed"]);
    const said = deepElements(steps(surface)[1]).filter((element) => element.matches(".am-claim"));
    await expect(said.map((item) => textOf(item.querySelector(".am-claim-value")))).toEqual(["14,400", "15,000"]);
    await expect(textOf(steps(surface)[1])).toContain("1 claim is withheld");
    // Two lines down its side, where a settled step has one.
    const line = getComputedStyle(steps(surface)[1], "::before");
    await expect([line.borderInlineStartStyle, line.backgroundImage]).toEqual(["double", "none"]);
  },
};

const LINKED = step("Risk score", "admitted", [
  value("72"),
  when("2026-10-17T12:30:00Z", "Oct 17, 2026, 12:30:00 UTC"),
  row("fact", "By", "Ana Silva"),
  row("fact", "Activity", "Review approved", {href: "/audit?ctx%5Bentry%5D=e-77"}),
  row("fact", "Correlation", "6a1f0c2e-4b7d-4e1a-9c55-0f3e2d1b8a90", {href: "/runs?ctx%5Brun%5D=6a1f0c2e"}),
]);

/** A fact its source links (3.108): the words are a live link to that page; a moment never is. */
export const FactThatLinks = {
  name: "A fact that links",
  ...story(receipt({steps: [LINKED, RULE]})),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const links = deepElements(steps(surface)[0]).filter((element) => element.matches("dd a"));
    await expect(links.map((link) => [textOf(link), link.getAttribute("href"), link.dataset.a2uiLive])).toEqual([
      ["Review approved", "/audit?ctx%5Bentry%5D=e-77", "navigate"],
      ["6a1f0c2e-4b7d-4e1a-9c55-0f3e2d1b8a90", "/runs?ctx%5Brun%5D=6a1f0c2e", "navigate"],
    ]);
    await expect(deepElements(steps(surface)[0]).some((element) => element.matches("dd time"))).toBe(true);
  },
};

/** Over the page, where the layout has no place for it. */
export const Drawer = {
  ...story(receipt(), {args: {presentation: "drawer"}}),
  play: async ({canvasElement, args}) => {
    const dialog = await find(canvasElement, "dialog");
    await waitFor(() => expect(dialog.open).toBe(true));
    await expect(dialog.matches(":modal")).toBe(true);
    await expect(textOf(dialog)).toContain("Risk score of case 1042");
    dialog.dispatchEvent(new Event("cancel", {cancelable: true}));
    await waitFor(() => expect(deepElements(canvasElement).some((element) => element.matches("dialog"))).toBe(false));
    await expect(args.onAction).toHaveBeenCalledWith(expect.objectContaining({name: "context_clear"}));
  },
};

/** The same drawer, left open. */
export const DrawerOpen = story(
  receipt({
    status: "incomplete",
    notices: [{text: "1 of 3 steps is unknown."}],
    steps: [SCORE, RULE, step("Income estimate", "unknown", [], "unreadable")],
  }),
  {args: {presentation: "drawer"}},
);

/** A pane with nothing chosen says what it is for. */
export const Empty = {
  ...story(NONE),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await expect(textOf(surface)).toContain("Choose a value");
    await expect(deepElements(surface).some((element) => element.matches("button"))).toBe(false);
  },
};

/** Each way of not knowing a step. Hatching means unknown, the words say why. */
export const Gaps = {
  ...story(
    receipt({
      status: "incomplete",
      notices: [{text: "5 of 6 steps are unknown."}],
      steps: [
        SCORE,
        ...Object.keys(WHY).map((gap, index) =>
          step(["Income estimate", "Score rule", "Declared income", "Import of 2019", "First filing"][index], "unknown", [], gap),
        ),
      ],
    }),
  ),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await expect(steps(surface).filter((item) => item.dataset.mark === "unknown")).toHaveLength(5);
    for (const words of Object.values(WHY)) await expect(textOf(surface)).toContain(words);
  },
};

/** A state that calls a step with a gap admitted, or a mark that is not known, is drawn as unknown all the same. */
export const GapWins = {
  ...story(
    receipt({steps: [{...step("Income estimate", "admitted", []), gap: "erased"}, step("Score rule", "certain", [])]}),
  ),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await expect(steps(surface).map((item) => item.dataset.mark)).toEqual(["unknown", "unknown"]);
    await expect(textOf(surface)).not.toContain("Admitted");
  },
};

/** It stops at a bound, and says which. */
export const Cut = {
  ...story(
    receipt({
      status: "incomplete",
      cut: "The receipt stops here. There is more that is not shown. Steps: 3 of at most 3. Levels: 2 of at most 8.",
    }),
  ),
  play: async ({canvasElement}) => {
    await expect(textOf(await drawn(canvasElement))).toContain("Steps: 3 of at most 3.");
  },
};

/** Read without an error, with nothing in it. */
export const NoSteps = story(receipt({status: "incomplete", steps: [], notices: [{text: "No steps are recorded."}]}));

/** The source answered that it could not read the receipt to the end. */
export const Failed = {
  ...story(
    receipt({
      status: "failed",
      notices: [{text: "This receipt could not be read in full."}, {text: "1 of 2 steps is unknown."}],
      steps: [SCORE, step("Step 2", "unknown", [], "failed")],
    }),
  ),
  play: async ({canvasElement}) => {
    await expect(textOf(await drawn(canvasElement))).toContain("could not be read in full");
  },
};

/** No state at all, as before the first answer or with a wrong binding. */
export const Unreadable = {
  ...story(null),
  play: async ({canvasElement}) => {
    await expect(textOf(await drawn(canvasElement))).toContain("This receipt could not be read.");
  },
};

/** A value that is hidden, one that is empty, and a step that gives none are three things. */
export const Masked = {
  ...story(
    receipt({
      steps: [
        step("Salary", "admitted", [value("Hidden. You do not have access to this value.", "masked")]),
        step("Middle name", "admitted", [value("Empty", "empty")]),
        step("Review", "proposed", [value("This step gives no value.", "none")]),
      ],
    }),
  ),
  play: async ({canvasElement}) => {
    const text = textOf(await drawn(canvasElement));
    for (const words of ["Hidden.", "Empty", "This step gives no value."]) await expect(text).toContain(words);
  },
};

// A page with the value beside its receipt: what the server does with a choice is played back through `feed`.
const FIELD = {
  id: "score",
  component: "fieldDisplay",
  label: "Risk score",
  value: at("/detail/case/score"),
  receipt: {
    label: "Receipt for Risk score",
    action: "context_select",
    context: {context: "receipt", value: at("/detail/case/_receipt_score/0/address"), contexts: at("/context")},
  },
  receiptAddress: at("/detail/case/_receipt_score/0/address"),
};
const DATA = {
  receipt: {why: NONE},
  context: {receipt: {value: ""}},
  detail: {case: {score: 72, _receipt_score: [{address: "score/1042"}]}},
};
const answer = (canvasElement, value) => {
  const host = deepElements(canvasElement).find((element) => element.story);
  host.story.feed([{version: "1.0", updateDataModel: {surfaceId: "story", path: "/receipt/why", value}}]);
};
const focused = () => {
  let active = document.activeElement;
  while (active?.shadowRoot?.activeElement) active = active.shadowRoot.activeElement;
  return active;
};
const opener = (canvasElement) => find(canvasElement, "[data-a2ui-action='context_select'] button");

/** Choosing a value opens the drawer. Closing it gives the focus back, and the same value opens it again. */
export const FromAValue = {
  ...story(NONE, {
    args: {presentation: "drawer"},
    wrap: [{component: "entityPage", title: "Case 1042", children: ["score", "subject"]}],
    children: [FIELD],
    data: DATA,
  }),
  play: async ({canvasElement}) => {
    const button = await opener(canvasElement);
    for (let round = 0; round < 2; round += 1) {
      await userEvent.click(button);
      answer(canvasElement, receipt());
      const dialog = await find(canvasElement, "dialog");
      await waitFor(() => expect(dialog.contains(focused())).toBe(true));
      await userEvent.click(dialog.querySelector("button"));
      await waitFor(() => expect(focused()).toBe(button));
      answer(canvasElement, NONE);
      await drawn(canvasElement);
      await expect(deepElements(canvasElement).some((element) => element.matches("dialog"))).toBe(false);
    }
  },
};

const pane = (name, label, more) => ({
  id: `layout_${name}`, name, label, weight: 1, min: 0, expanded: false, collapse: false, ...more,
});
const beside = (width) =>
  story(NONE, {
    wrap: [
      {component: "entityPage", title: "Case 1042"},
      {
        component: "splitView",
        columns: [
          pane("record", "The case", {weight: 2, expanded: true, childIds: ["score"]}),
          pane("receipt", "Receipt", {childIds: ["subject"]}),
        ],
        children: ["score", "subject"],
      },
    ],
    children: [FIELD],
    data: DATA,
    width,
  });

/** In a column of the page. The focus stays on the button, and the receipt appears beside the value. */
export const Pane = {
  ...beside(1100),
  play: async ({canvasElement}) => {
    const button = await opener(canvasElement);
    await userEvent.click(button);
    answer(canvasElement, receipt());
    await waitFor(() => expect(steps(canvasElement)).toHaveLength(3));
    await expect(focused()).toBe(button);
  },
};

/** Where that column is behind a tab, it comes forward. Closing goes back to the value. */
export const PaneBehindATab = {
  ...beside(420),
  play: async ({canvasElement}) => {
    const button = await opener(canvasElement);
    const split = await find(canvasElement, "[data-active]");
    const shown = (name) => waitFor(() => expect(split.getAttribute("data-active")).toBe(name));
    await shown("record");
    await userEvent.click(button);
    answer(canvasElement, receipt());
    await shown("receipt");
    const close = await find(canvasElement, ".receipt button");
    await userEvent.click(close);
    answer(canvasElement, NONE);
    await shown("record");
    await waitFor(() => expect(focused()).toBe(button));
  },
};

const LONG =
  "Donaudampfschifffahrtsgesellschaftskapitänsmütze was renamed in every contract that had ever mentioned it, at the request of the archive";

const long = receipt({
  status: "incomplete",
  subject: LONG,
  notices: [{text: "1 of 2 steps is unknown."}],
  steps: [
    step(LONG, "admitted", [row("relation", "Relation", LONG), value(LONG), row("fact", "Summary", LONG), row("fact", "Correlation", "3f1c9a52-7f0e-4a37-9f43-0d1b1c4f7a66")]),
    step(LONG, "unknown", [], "unreadable"),
  ],
  cut: "The receipt stops here. There is more that is not shown. Steps: 2 of at most 2. Levels: 1 of at most 8.",
});

export const LongText = story(long, {args: {label: LONG}});

export const Narrow = story(long, {width: 360});
