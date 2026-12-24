import {expect, userEvent, waitFor} from "storybook/test";

import {at, componentMeta, deepElements, drawn, find, textOf} from "../../support/surface.js";

// Why an act cannot be done now: `refusal` on the buttons of a table, of a page header and of the pinned acts. The
// table is the component here; the page around it has the header.

const UNPAID = "The fee is not paid.";
const UNCONFIRMED = "The delivery is not confirmed by the depot.";
const UNKNOWN = "Whether this can be done now is not known.";
const WITHHELD = "A reason is withheld. You do not have access to it.";
const LONG =
  "The amended and restated agreement of the fourteenth of March names a counterparty that has not signed the annex on storage, handling and insurance.";

const refusal = (action) => ({path: `_refused_${action}`, label: "Not available now:", unknown: UNKNOWN});

const rowAct = (name, label, more = {}) => ({
  label,
  action: "invoke",
  context: {action: name, recordId: at("id"), component: "parcels"},
  refusal: refusal(name),
  ...more,
});
const RELEASE = rowAct("release", "Release");
const RECALL = rowAct("recall", "Recall");
const SCRAP = rowAct("scrap", "Scrap", {destructive: true, confirmTitle: "Scrap this parcel?", confirmBody: "This action cannot be undone."});

const parcel = (id, name, refused, more = {}) => ({id, name, _refused_release: refused, _refused_recall: [], _refused_scrap: [], ...more});
const PARCELS = [parcel("p1", "Crate 12", [UNPAID, UNCONFIRMED]), parcel("p2", "Crate 13", [])];

const pageAct = (name, label, variant = "secondary") => ({
  name,
  label,
  variant,
  visible: `_header_action_${name}`,
  refusal: refusal(name),
  action: {label, action: "page_action", context: {action: name, recordId: at("/detail/parcel/id")}},
});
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
    actions: [pageAct("release", "Release", "primary"), pageAct("recall", "Recall")],
  },
};
const chosen = (refused) => parcel("p1", "Crate 12", refused, {_header_action_release: true, _header_action_recall: true});
const holding = (records, refused = records[0]?._refused_release) => ({data: {records, query: {page: 1, sort: null}, detail: {parcel: chosen(refused)}}});

const meta = componentMeta("dataGrid", {parameters: {wrap: [page], ...holding(PARCELS)}});
export default {
  title: "Catalog/refusals",
  ...meta,
  args: {
    ...meta.args,
    rows: at("/records"),
    rowId: "id",
    label: "Parcels",
    columns: [{label: "Parcel", path: "name"}],
    rowActions: [RELEASE, RECALL],
    actionsLabel: "Actions",
    children: [],
  },
};

const words = (surface) => deepElements(surface).filter((each) => each.matches(".am-why"));
const shown = (surface) => words(surface).filter((each) => each.matches(":popover-open"));
const reasons = (each) => [...each.querySelectorAll("[data-reason]")].map((reason) => reason.textContent);
/** The buttons of `act` that are drawn, the header's first. */
const buttons = (surface, act) =>
  deepElements(surface).filter((each) => each.matches(`[data-a2ui-action="${act}"] [data-am-button]`) && each.checkVisibility());

/** It is not available, says so to everyone, and nothing covers or cuts its words. */
const refuses = async (surface, button, expected) => {
  await expect(button).toHaveAttribute("aria-disabled", "true");
  await expect(button).not.toBeDisabled();
  const box = button.getRootNode().getElementById(button.getAttribute("aria-describedby"));
  expect(reasons(box)).toEqual(expected);
  expect(box.textContent).toContain("Not available now:");
  return box;
};
const feed = (canvasElement, path, value) =>
  canvasElement.firstElementChild.story.feed([{version: "1.0", updateDataModel: {surfaceId: "story", path, value}}]);

/** A press shows and says the reasons, in the header as in the row, and sends nothing. */
export const Pressed = {
  play: async ({canvasElement, args: {onAction}}) => {
    const surface = await drawn(canvasElement);
    const [inHeader, inRow, free] = buttons(surface, "release");
    expect(shown(surface)).toHaveLength(0);
    await refuses(surface, inRow, [UNPAID, UNCONFIRMED]);
    const box = await refuses(surface, inHeader, [UNPAID, UNCONFIRMED]);

    await userEvent.click(inHeader);
    expect(shown(surface)).toEqual([box]);
    const said = () => document.querySelector("body > [data-am-said][aria-live]").textContent;
    await waitFor(() => expect(said()).toBe(`Not available now: ${UNPAID} ${UNCONFIRMED}`));
    await userEvent.click(inRow);
    expect(shown(surface)).toEqual([await refuses(surface, inRow, [UNPAID, UNCONFIRMED])]);
    expect(onAction).not.toHaveBeenCalled();

    // Nothing speaks against the other parcel's.
    await expect(free).not.toHaveAttribute("aria-disabled");
    await userEvent.click(free);
    await waitFor(() => expect(onAction).toHaveBeenCalledTimes(1));
    expect(onAction.mock.calls[0][0].context.recordId).toBe("p2");
    expect(shown(surface)).toHaveLength(0);
  },
};

/** The keyboard reaches it and shows its reasons; Escape takes them away, and Enter shows them and sends nothing. */
export const WithTheKeyboard = {
  play: async ({canvasElement, args: {onAction}}) => {
    const surface = await drawn(canvasElement);
    const [button] = buttons(surface, "release");
    (await find(surface, "nav a")).focus();
    await userEvent.tab();
    expect(button.getRootNode().activeElement).toBe(button);
    expect(shown(surface)).toHaveLength(1);
    await userEvent.keyboard("{Escape}");
    expect(shown(surface)).toHaveLength(0);
    expect(button.getRootNode().activeElement).toBe(button);
    await userEvent.keyboard("{Enter}");
    expect(shown(surface)).toHaveLength(1);
    await userEvent.tab();
    expect(shown(surface)).toHaveLength(0);
    expect(onAction).not.toHaveBeenCalled();
  },
};

/** The pointer shows them, and can go to them. */
export const UnderThePointer = {
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const [button] = buttons(surface, "release");
    const person = userEvent.setup();
    await person.hover(button);
    const [box] = shown(surface);
    await person.hover(box);
    expect(shown(surface)).toEqual([box]);
    await person.hover(await find(surface, "h1"));
    await waitFor(() => expect(shown(surface)).toHaveLength(0));
  },
};

/** When nothing speaks against it any more it is the same button, which has kept the focus; and the other way round. */
export const Lifted = {
  play: async ({canvasElement, args: {onAction}}) => {
    const surface = await drawn(canvasElement);
    const [button] = buttons(surface, "release");
    button.focus();
    feed(canvasElement, "/detail/parcel", chosen([]));
    await waitFor(() => expect(button).not.toHaveAttribute("aria-disabled"));
    await expect(button).not.toHaveAttribute("aria-describedby");
    expect(button.getRootNode().activeElement).toBe(button);
    expect(shown(surface)).toHaveLength(0);
    await userEvent.keyboard("{Enter}");
    await waitFor(() => expect(onAction).toHaveBeenCalledTimes(1));
    feed(canvasElement, "/detail/parcel", chosen([UNPAID]));
    await waitFor(() => expect(button).toHaveAttribute("aria-disabled", "true"));
  },
};

const unread = [
  ["missing", undefined],
  ["nil", null],
  ["true", true],
  ["words that are no list", UNPAID],
  ["an object", {}],
  ["a list with a blank", [UNPAID, " "]],
  ["a list of something else", [7]],
];

/** Only an empty list is a yes. Whatever else the record holds, or does not hold, is not known, and runs nothing. */
export const NotKnown = {
  parameters: holding(
    unread.map(([name, value], index) => {
      const row = parcel(`p${index}`, name, value);
      if (value === undefined) delete row._refused_release;
      return row;
    }),
    null,
  ),
  play: async ({canvasElement, args: {onAction}}) => {
    const surface = await drawn(canvasElement);
    const all = buttons(surface, "release");
    expect(all).toHaveLength(unread.length + 1);
    for (const button of all) {
      await refuses(surface, button, [UNKNOWN]);
      await userEvent.click(button);
    }
    expect(onAction).not.toHaveBeenCalled();
  },
};

/** A reason that the reader may not know: there is one, and it is not said which. */
export const Withheld = {
  parameters: holding([parcel("p1", "Crate 12", [UNPAID, WITHHELD])]),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const [button] = buttons(surface, "release");
    const box = await refuses(surface, button, [UNPAID, WITHHELD]);
    await userEvent.click(button);
    expect(getComputedStyle(box.firstElementChild).fontWeight).toBe("600");
  },
};

/** In the menu of a row too, which stays open. One that asks first does not ask. */
export const InTheMenu = {
  args: {rowActions: [RECALL, RELEASE, SCRAP, rowAct("recall", "Recall again")]},
  parameters: holding([parcel("p1", "Crate 12", [UNPAID], {_refused_scrap: [UNCONFIRMED]})]),
  play: async ({canvasElement, args: {onAction}}) => {
    const surface = await drawn(canvasElement);
    (await find(surface, '[data-a2ui-reveal="actions"]')).click();
    const item = await find(surface, '[role="menuitem"][aria-disabled="true"]');
    await userEvent.click(item);
    expect(shown(surface)).toHaveLength(1);
    expect(deepElements(surface).some((each) => each.matches('[role="menu"]'))).toBe(true);
    expect(deepElements(surface).some((each) => each.matches('[role="alertdialog"], [role="dialog"]'))).toBe(false);
    expect(onAction).not.toHaveBeenCalled();
    await userEvent.keyboard("{Escape}");
    expect(deepElements(surface).some((each) => each.matches('[role="menu"]'))).toBe(true);
  },
};

const inside = async ({canvasElement}) => {
  const surface = await drawn(canvasElement);
  const all = buttons(surface, "release");
  for (const button of [all[0], all.at(-1)]) {
    await userEvent.click(button);
    const [box] = shown(surface);
    const {left, right, top, bottom} = box.getBoundingClientRect();
    expect(left).toBeGreaterThanOrEqual(0);
    expect(right).toBeLessThanOrEqual(document.documentElement.clientWidth);
    expect(top).toBeGreaterThanOrEqual(0);
    expect(bottom).toBeLessThanOrEqual(document.documentElement.clientHeight + 1);
  }
};

/** Many and long reasons wrap in the window. */
export const LongText = {
  parameters: holding([parcel("p1", "Crate 12", [LONG, UNPAID, LONG.replaceAll(" ", "")])]),
  play: inside,
};

export const Narrow = {
  parameters: {...holding([parcel("p1", "Crate 12", [LONG, UNPAID])]), width: 320},
  play: inside,
};

/** A table without a row has no button, and the header's is as it was. */
export const Empty = {
  parameters: holding([], [UNPAID]),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    expect(buttons(surface, "release")).toHaveLength(1);
    expect(textOf(surface)).toContain("Not available now:");
  },
};

export const Themed = {
  play: async ({canvasElement}) => {
    const host = canvasElement.firstElementChild;
    for (const [name, value] of Object.entries({ink: "#7a2e0e", ground: "#fff4e5", edge: "#b54708"}))
      host.style.setProperty(`--ash-admin-refused-${name}`, value);
    const surface = await drawn(canvasElement);
    const [button] = buttons(surface, "release");
    await waitFor(() => expect(getComputedStyle(button).color).toBe("rgb(122, 46, 14)"));
    await waitFor(() => expect(getComputedStyle(button).backgroundColor).toBe("rgb(255, 244, 229)"));
  },
};

/** 3.102: the reasons drawn as the theme's tooltips: its ground, ink and edge, and the reasons alone. */
export const ThemedTip = {
  play: async ({canvasElement}) => {
    const host = canvasElement.firstElementChild;
    const tokens = {"tip-ground": "#1d2939", "tip-ink": "#ffffff", "tip-edge": "#1d2939", "tip-label": "none"};
    for (const [name, value] of Object.entries(tokens)) host.style.setProperty(`--ash-admin-refused-${name}`, value);
    const surface = await drawn(canvasElement);
    const [button] = buttons(surface, "release");
    await userEvent.click(button);
    const [box] = shown(surface);
    await waitFor(() => expect(getComputedStyle(box).backgroundColor).toBe("rgb(29, 41, 57)"));
    expect(getComputedStyle(box).color).toBe("rgb(255, 255, 255)");
    expect(getComputedStyle(box.querySelector("[data-label]")).display).toBe("none");
    expect(reasons(box)).toEqual([UNPAID, UNCONFIRMED]);
  },
};

// 3.102: a link of the header that leads to an action, as to the page where it is filled in and sent.
const SEND = "send";
const linked = {
  ...page,
  header: {
    ...page.header,
    actions: [
      {name: SEND, label: "Send for approval", variant: "primary", href: "send_url", visible: `_header_action_${SEND}`, refusal: refusal(SEND)},
    ],
  },
};
const leading = (refused) => ({
  wrap: [linked],
  data: {
    records: PARCELS,
    query: {page: 1, sort: null},
    detail: {parcel: {...chosen([]), send_url: "#send", [`_header_action_${SEND}`]: true, [`_refused_${SEND}`]: refused}},
  },
});

/** While something speaks against the action, its link is a button that is not available and says why; then the link. */
export const ALinkThatLeadsToIt = {
  parameters: leading(["3 fields still need review."]),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const [button] = buttons(surface, SEND);
    await refuses(surface, button, ["3 fields still need review."]);
    await userEvent.click(button);
    expect(shown(surface)).toHaveLength(1);
    expect(location.hash).not.toBe("#send");

    feed(canvasElement, `/detail/parcel/_refused_${SEND}`, []);
    const link = await waitFor(() => {
      const found = deepElements(surface).find((each) => each.matches(`[data-a2ui-action="${SEND}"] a`));
      expect(found).toBeTruthy();
      return found;
    });
    await expect(link).toHaveAttribute("href", "#send");
    expect(link.textContent.trim()).toBe("Send for approval");
  },
};
