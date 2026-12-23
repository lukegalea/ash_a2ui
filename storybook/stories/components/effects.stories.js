import {expect, fn, userEvent, waitFor} from "storybook/test";

import {at, componentMeta, deepElements, drawn, find} from "../../support/surface.js";

// What an act will do, before it is confirmed: `effects` on the buttons of a table, of a page header and of the pinned
// acts, and the dialog that they open. The story answers the dialog's question as the server does.

const UNKNOWN = "What this does is not known. It can have effects that are not shown here.";
const HIDDEN = "What this does depends on something that you do not have access to. It can have effects that are not shown here.";
const READING = "Reading what this does…";
const LONG = [
  "The amended and restated agreement of the fourteenth of March is sent for signature to every counterparty that is named in the annex on storage, handling and insurance.",
  "Theamendedandrestatedagreementofthefourteenthof-Marchnamesacounterpartythathasnotsignedtheannexonstorage,handlingandinsurance.",
];
const MAIL = "The carrier is told by mail.";
const LOCK = "The parcel cannot be changed any more.";
const known = (...effects) => ({known: true, effects});

const effects = (label) => ({
  title: `${label} this record?`,
  cancelLabel: "Cancel",
  label: "What this does:",
  reading: READING,
  none: "Nothing besides the act itself.",
  unknown: UNKNOWN,
});
const rowAct = (name, label, more = {}) => ({
  label,
  action: "invoke",
  context: {action: name, recordId: at("id"), component: "parcels"},
  effects: effects(label),
  ...more,
});
const RELEASE = rowAct("release", "Release");
const SCRAP = rowAct("scrap", "Scrap", {
  destructive: true,
  confirmTitle: "Scrap this record?",
  confirmCancelLabel: "Cancel",
  confirmBody: "This action cannot be undone.",
});
const RENAME = rowAct("rename", "Rename", {effects: undefined});

const PARCELS = [
  {id: "p1", name: "Crate 12"},
  {id: "p2", name: "Crate 13"},
];
const page = {
  component: "entityPage",
  title: "Parcel",
  header: {
    context: "parcel",
    path: "/detail/parcel",
    title: "name",
    breadcrumbLabel: "Breadcrumb",
    breadcrumb: [{label: "Parcels", href: "#parcels"}],
    tags: [],
    meta: [],
    actions: [
      {
        name: "release",
        label: "Release",
        variant: "primary",
        visible: "_header_action_release",
        effects: effects("Release"),
        action: {label: "Release", action: "page_action", context: {action: "release", recordId: at("/detail/parcel/id")}},
      },
    ],
  },
};
const holding = (records) => ({
  data: {records, query: {page: 1, sort: null}, detail: {parcel: {...PARCELS[0], _header_action_release: true}}},
});
/** Answers the dialog's question with `answer`, or with what it returns, and nothing else. */
const telling = (answer) =>
  fn((call) => (call.name === "act_effects" ? (typeof answer === "function" ? answer(call) : answer) : undefined));

const meta = componentMeta("dataGrid", {parameters: {wrap: [page], ...holding(PARCELS)}});
export default {
  title: "Catalog/effects",
  ...meta,
  args: {
    ...meta.args,
    rows: at("/records"),
    rowId: "id",
    label: "Parcels",
    columns: [{label: "Parcel", path: "name"}],
    rowActions: [RELEASE, SCRAP, RENAME],
    actionsLabel: "Actions",
    children: [],
  },
};

const buttons = (surface, act) =>
  deepElements(surface).filter((each) => each.matches(`[data-a2ui-action="${act}"] [data-am-button]`) && each.checkVisibility());
const dialogs = (surface) => deepElements(surface).filter((each) => each.matches('[role="dialog"]') && each.checkVisibility());
const inDialog = (surface, words) =>
  [...dialogs(surface)[0].querySelectorAll("[data-am-button]")].find((each) => each.textContent.trim() === words);
const feed = (canvasElement, path, value) =>
  canvasElement.firstElementChild.story.feed([{version: "1.0", updateDataModel: {surfaceId: "story", path, value}}]);
/** What was sent besides the dialog's question. */
const sent = (onAction) => onAction.mock.calls.map(([call]) => call).filter((call) => call.name !== "act_effects");

/** Presses a button and waits for its dialog to have its answer. */
const asked = async (canvasElement, state, {act = "release", at: index = 1, press = userEvent.click} = {}) => {
  const surface = await drawn(canvasElement);
  await waitFor(() => expect(buttons(surface, act).length).toBeGreaterThan(index));
  await press(buttons(surface, act)[index]);
  const told = await find(surface, `[data-effects="${state}"]`);
  return {surface, told, lines: [...told.querySelectorAll("li, p")].map((each) => each.textContent)};
};

/** The dialog has what the act does to this record. Only confirming it runs it. */
export const Known = {
  args: {onAction: telling(known(MAIL, LOCK))},
  play: async ({canvasElement, args: {onAction}}) => {
    const {surface, lines} = await asked(canvasElement, "known");
    expect(lines).toEqual(["What this does:", MAIL, LOCK]);
    const [dialog] = dialogs(surface);
    await expect(dialog.querySelector("h2").textContent.trim()).toBe("Release this record?");
    await expect(dialog.getAttribute("aria-describedby")).toContain("am-dialog-effects");
    expect(onAction.mock.calls).toEqual([
      [{name: "act_effects", context: {action: "release", recordId: "p1", component: "parcels", of: "invoke"}}],
    ]);
  },
};

/** The press, confirmed: the act itself is sent, once and as it would have been. */
export const Confirmed = {
  args: Known.args,
  play: async ({canvasElement, args: {onAction}}) => {
    const {surface} = await asked(canvasElement, "known");
    await userEvent.click(inDialog(surface, "Release"));
    await waitFor(() => expect(dialogs(surface)).toEqual([]));
    expect(sent(onAction)).toEqual([{name: "invoke", context: {action: "release", recordId: "p1", component: "parcels"}}]);
  },
};

/** Escape and Cancel send nothing, and give the focus back to the button. */
export const Cancelled = {
  args: Known.args,
  play: async ({canvasElement, args: {onAction}}) => {
    const {surface} = await asked(canvasElement, "known");
    await userEvent.keyboard("{Escape}");
    await waitFor(() => expect(dialogs(surface)).toEqual([]));
    const button = buttons(surface, "release")[1];
    await expect(button.getRootNode().activeElement).toBe(button);
    await asked(canvasElement, "known");
    await userEvent.click(inDialog(surface, "Cancel"));
    await waitFor(() => expect(dialogs(surface)).toEqual([]));
    expect(sent(onAction)).toEqual([]);
  },
};

/** An empty list, and only that, says that there is nothing more. */
export const Nothing = {
  args: {onAction: telling(known())},
  play: async ({canvasElement}) => {
    const {lines} = await asked(canvasElement, "none");
    expect(lines).toEqual(["What this does:", "Nothing besides the act itself."]);
  },
};

/** It is there at once and says that it reads. It cannot be confirmed yet, and can be left. */
export const Reading = {
  args: {onAction: telling(() => new Promise(() => {}))},
  play: async ({canvasElement, args: {onAction}}) => {
    const {surface, lines} = await asked(canvasElement, "reading");
    expect(lines).toEqual([READING]);
    await expect(inDialog(surface, "Release")).toBeDisabled();
    inDialog(surface, "Release").click();
    expect(sent(onAction)).toEqual([]);
    await expect(inDialog(surface, "Cancel")).toBeEnabled();
  },
};

// What the story's page gets for each of these names: none of them says that nothing happens.
const ANSWERS = {
  "no answer": () => undefined,
  "a failure": () => Promise.reject(new Error("gone")),
  "a throw": () => {
    throw new Error("gone");
  },
  "an empty object": () => ({}),
  "an empty list that is not said to be known": () => ({effects: []}),
  "known, without a list": () => ({known: true}),
  "known, with words that are no list": () => ({known: true, effects: MAIL}),
  "known, with a blank": () => known(MAIL, " "),
  "not known, with an empty list": () => ({known: false, effects: []}),
};

/** Whatever else comes back is not known, and says that there can be effects. The reader decides. */
export const NotKnown = {
  args: {onAction: telling((call) => ANSWERS[call.context.recordId]())},
  parameters: holding(Object.keys(ANSWERS).map((name) => ({id: name, name}))),
  play: async ({canvasElement, args: {onAction}}) => {
    const names = Object.keys(ANSWERS);
    for (const [index, name] of names.entries()) {
      const {surface, lines} = await asked(canvasElement, "unknown", {at: index + 1});
      expect([name, ...lines]).toEqual([name, UNKNOWN]);
      await expect(inDialog(surface, "Release")).toBeEnabled();
      if (index === names.length - 1) return;
      await userEvent.keyboard("{Escape}");
      await waitFor(() => expect(dialogs(surface)).toEqual([]));
    }
    expect(sent(onAction)).toEqual([]);
  },
};

/** It depends on what the reader may not see: that is said, and not what. */
export const Hidden = {
  args: {onAction: telling({known: false, why: HIDDEN})},
  play: async ({canvasElement}) => {
    const {lines} = await asked(canvasElement, "unknown");
    expect(lines).toEqual([HIDDEN]);
  },
};

/** One effect is withheld: it is counted beside the one that is told. */
export const Withheld = {
  args: {onAction: telling(known(MAIL, "1 effect is withheld. You do not have access to it."))},
  play: async ({canvasElement}) => {
    const {lines} = await asked(canvasElement, "known");
    expect(lines).toHaveLength(3);
  },
};

/** A destroy says what it did before, and what goes with it. */
export const Destructive = {
  args: {onAction: telling(known("Its three scans are deleted."))},
  play: async ({canvasElement}) => {
    const {surface} = await asked(canvasElement, "known", {act: "scrap", at: 0});
    await expect(dialogs(surface)[0].querySelector(".dialog-body").textContent).toBe("This action cannot be undone.");
    await expect(inDialog(surface, "Scrap")).toHaveClass("am-btn-destructive");
  },
};

/** The rows change while it asks: what is confirmed is run on the record that it asked about. */
export const AnotherRowInItsPlace = {
  args: {onAction: telling(known(MAIL))},
  play: async ({canvasElement, args: {onAction}}) => {
    const {surface} = await asked(canvasElement, "known");
    feed(canvasElement, "/records", [...PARCELS].reverse());
    await waitFor(() => expect(deepElements(surface).find((each) => each.matches("tbody tr")).textContent).toContain("Crate 13"));
    await userEvent.click(inDialog(surface, "Release"));
    await waitFor(() => expect(sent(onAction)).toHaveLength(1));
    expect(sent(onAction)[0].context.recordId).toBe("p1");
  },
};

/** From the page's header, with the keyboard alone. The focus stays in the dialog until it is closed. */
export const OfThePage = {
  args: {onAction: telling(known(MAIL, LOCK))},
  play: async ({canvasElement, args: {onAction}}) => {
    const {surface} = await asked(canvasElement, "known", {
      at: 0,
      press: async (button) => {
        button.focus();
        await userEvent.keyboard("{Enter}");
      },
    });
    const active = () => dialogs(surface)[0].getRootNode().activeElement;
    await waitFor(() => expect(active()).toHaveAttribute("data-dialog-heading"));
    for (const words of ["Cancel", "Release", "Cancel"]) {
      await userEvent.tab();
      await expect(active().textContent.trim()).toBe(words);
    }
    await userEvent.tab();
    await userEvent.keyboard("{Enter}");
    await waitFor(() => expect(sent(onAction)).toEqual([{name: "page_action", context: {action: "release", recordId: "p1"}}]));
  },
};

/** An act without a preview is run when it is pressed, as before. */
export const WithoutOne = {
  args: {...Known.args, rowActions: [RENAME]},
  play: async ({canvasElement, args: {onAction}}) => {
    const surface = await drawn(canvasElement);
    await waitFor(() => expect(buttons(surface, "rename")).toHaveLength(2));
    await userEvent.click(buttons(surface, "rename")[0]);
    await waitFor(() => expect(sent(onAction)).toHaveLength(1));
    expect(dialogs(surface)).toEqual([]);
  },
};

export const LongText = {
  args: {onAction: telling(known(...LONG, MAIL, LOCK))},
  play: async ({canvasElement}) => {
    const {surface} = await asked(canvasElement, "known");
    const [dialog] = dialogs(surface);
    await expect(dialog.scrollWidth).toBeLessThanOrEqual(dialog.clientWidth);
  },
};

export const Narrow = {...LongText, parameters: {width: 320}};

/** The tokens of the line beside the effects. */
export const Themed = {
  args: {onAction: telling(known(MAIL, LOCK))},
  play: async ({canvasElement}) => {
    const {style} = canvasElement.firstElementChild;
    style.setProperty("--ash-admin-effects-edge", "#0e7490");
    style.setProperty("--ash-admin-effects-unknown-edge", "#be185d");
    const {told} = await asked(canvasElement, "known");
    const drawnAs = (color) => waitFor(() => expect(getComputedStyle(told).borderInlineStartColor).toBe(color));
    await drawnAs("rgb(14, 116, 144)");
    told.dataset.effects = "unknown";
    await drawnAs("rgb(190, 24, 93)");
  },
};
