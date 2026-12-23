// Every button a surface draws for an action, in both catalogs and in each of its states: the three emphases, each as
// it is and with the tone of an action that refuses, removes or stops (`tone :danger`).

import {expect, fn, waitFor} from "storybook/test";

import {ashAction, at, basic, createSurface, deepElements, drawn, find, renderMessages, textOf} from "../../support/surface.js";
import {contrastOf, faceOf, hold, inkColor, isRed} from "../../support/states.js";

const DANGER = {"@metadata": {extensions: {ash_a2ui: {tone: "danger"}}}};

/** A basic Button over its Text, as the encoder writes one. */
const button = (id, label, {variant, danger} = {}) => [
  basic(id, "Button", {child: `${id}_text`, action: ashAction(id), ...(variant ? {variant} : {}), ...(danger ? DANGER : {})}),
  basic(`${id}_text`, "Text", {text: label}),
];

const BASIC_BUTTONS = [
  button("save_button", "Save", {variant: "primary"}),
  button("reject_button", "Reject", {variant: "primary", danger: true}),
  button("preview_button", "Preview"),
  button("withdraw_button", "Withdraw", {danger: true}),
  button("later_button", "Later", {variant: "borderless"}),
  button("leave_button", "Leave", {variant: "borderless", danger: true}),
  // The ids of row actions, which the merged catalog draws in its quiet tier.
  button("row_action_assign_button", "Assign"),
  button("row_action_strike_button", "Strike", {danger: true}),
  button("row_action_strike_confirm_button", "Confirm", {variant: "primary", danger: true}),
];

const rowAction = (label, name, extra = {}) => ({
  label,
  action: "invoke",
  context: {action: name, recordId: at("id"), component: "cases"},
  ...extra,
});

const headerAction = (name, label, variant, extra = {}) => ({
  name,
  label,
  variant,
  action: {label, action: "page_action", context: {action: name, recordId: at("/detail/case/id")}},
  ...extra,
});

const link = (name, label, variant, extra = {}) => ({name, label, variant, href: "#next", ...extra});

const HEADER = {
  context: "case",
  path: "/detail/case",
  title: "title",
  breadcrumb: [],
  tags: [],
  meta: [],
  actions: [
    headerAction("approve", "Approve", "primary"),
    headerAction("reject", "Reject", "primary", {tone: "danger"}),
    headerAction("assign", "Assign", "secondary"),
    headerAction("withdraw", "Withdraw", "secondary", {tone: "danger"}),
    headerAction("watch", "Watch", "quiet"),
    headerAction("leave", "Leave", "quiet", {tone: "danger"}),
  ],
};

const board = () =>
  createSurface(
    [
      {id: "root", component: "entityPage", title: "Case", header: HEADER, children: ["grid", "basic", "steps"]},
      {
        id: "grid",
        component: "dataGrid",
        label: "Cases",
        rows: at("/records"),
        rowId: "id",
        columns: [{label: "Case", path: "title"}],
        actionsLabel: "Actions",
        rowActions: [rowAction("Assign", "assign"), rowAction("Reject", "reject", {tone: "danger"})],
        children: [],
      },
      basic("basic", "Row", {children: BASIC_BUTTONS.map(([own]) => own.id)}),
      ...BASIC_BUTTONS.flat(),
      {
        id: "steps",
        component: "stepBar",
        label: "Step actions",
        actions: [
          link("draft", "Keep as draft", "secondary"),
          link("stop", "Stop here", "secondary", {tone: "danger"}),
          link("next", "Continue", "primary"),
          link("refuse", "Refuse", "primary", {tone: "danger"}),
        ],
      },
    ],
    {records: [{id: "case-1042", title: "Annual review"}], detail: {case: {id: "case-1042", title: "Annual review"}}},
  );

/** The words of the buttons that refuse, remove or stop. Every other button of the board does not. */
const REFUSALS = ["Reject", "Withdraw", "Leave", "Strike", "Confirm", "Stop here ›", "Refuse ›"];
// The grid has its row actions twice, in the table and on the cards of a narrow page, and shows one of the two.
const controls = (surface) =>
  deepElements(surface).filter((element) => element.matches("button, a.am-btn") && element.getClientRects().length > 0);
const labelled = (surface, label) => controls(surface).filter((element) => textOf(element) === label);

/** Red where the action refuses: in the face of a filled button, in the words of any other. */
const red = (element) => isRed(faceOf(element)) || isRed(inkColor(element));

const meta = {
  title: "Surfaces/Buttons",
  args: {onAction: fn()},
  argTypes: {onAction: {table: {disable: true}}},
  render: ({onAction}) => renderMessages(board(), {onAction}),
};
export default meta;

/** Draws the board with every button held in `state`, and reads each one. */
const inState = (state) => ({
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const buttons = controls(surface);
    expect(buttons.length).toBe(21);
    for (const element of buttons) hold(element, state);
    for (const element of buttons) {
      const name = `${textOf(element)} (${element.className})`;
      expect(red(element), `${name}, ${inkColor(element)} on ${faceOf(element)}, is red`).toBe(REFUSALS.includes(textOf(element)));
      // WCAG asks nothing of a disabled control's words.
      if (state !== "disabled") expect(contrastOf(element), `${name} on ${faceOf(element)}`).toBeGreaterThanOrEqual(4.5);
    }
  },
});

export const Rest = inState("rest");
export const Hovered = inState("hover");
export const Pressed = inState("active");
export const Focused = inState("focus");
export const Disabled = inState("disabled");

/** The tone is colour: the action goes out on the click, with no dialog, and the button is busy until the answer. */
export const Busy = {
  play: async ({canvasElement, args}) => {
    const surface = await drawn(canvasElement);
    const reject = await find(surface, '[data-a2ui-action="reject"][class="row-action"] button');
    reject.click();
    await waitFor(() => expect(args.onAction).toHaveBeenCalledTimes(1));
    expect(args.onAction.mock.calls[0][0]).toEqual({
      name: "invoke",
      context: {action: "reject", recordId: "case-1042", component: "cases"},
    });
    expect(deepElements(surface).find((element) => element.matches("ash-admin-confirm-dialog"))?.open ?? false).toBe(false);
    await waitFor(() => expect(reject).toHaveAttribute("aria-busy", "true"));
    expect(red(reject)).toBe(true);

    const withdraw = await find(surface, '[data-a2ui-action="withdraw"] button');
    withdraw.click();
    await waitFor(() => expect(withdraw).toHaveAttribute("aria-busy", "true"));
    expect(red(withdraw)).toBe(true);
  },
};

export const Narrow = {
  ...Rest,
  render: ({onAction}) => renderMessages(board(), {onAction, width: 360}),
};

const RAISED = {
  "--ash-admin-button-background": "light-dark(#fffbeb, #292524)",
  "--ash-admin-button-border": "light-dark(#292524, #d6d3d1)",
  "--ash-admin-button-border-width": "2px",
  "--ash-admin-button-radius": "2px",
  "--ash-admin-button-shadow": "0 3px 0 0 rgb(120 113 108)",
  "--ash-admin-button-press-shadow": "0 1px 0 0 rgb(120 113 108)",
  "--ash-admin-button-press-transform": "translateY(2px)",
  "--ash-admin-button-disabled-shadow": "none",
  "--ash-admin-button-quiet-border": "light-dark(#292524, #d6d3d1)",
  "--ash-admin-button-quiet-shadow": "0 2px 0 0 rgb(120 113 108)",
  "--ash-admin-button-quiet-press-transform": "translateY(1px)",
  "--a2ui-button-box-shadow": "0 3px 0 0 rgb(120 113 108)",
  "--a2ui-button-press-transform": "translateY(2px)",
  "--a2ui-button-quiet-box-shadow": "0 2px 0 0 rgb(120 113 108)",
  "--a2ui-button-quiet-press-transform": "translateY(1px)",
  "--a2ui-button-disabled-box-shadow": "none",
  // One red under white and another on the page, which no single red does on a dark one.
  "--ash-admin-destructive": "#b91c1c",
  "--ash-admin-destructive-hover": "#991b1b",
  "--ash-admin-on-destructive": "#ffffff",
  "--ash-admin-destructive-text": "light-dark(#b91c1c, #fca5a5)",
  "--a2ui-button-danger-background": "#b91c1c",
  "--a2ui-button-danger-color": "#ffffff",
  "--a2ui-button-danger-text": "light-dark(#b91c1c, #fca5a5)",
};

/** The same board with a theme's own face, edge, corner, raise and press. The tokens reach every button. */
const themed = (state) => ({
  render: ({onAction}) => {
    const host = renderMessages(board(), {onAction});
    for (const [name, value] of Object.entries(RAISED)) host.style.setProperty(name, value);
    return host;
  },
  play: async ({canvasElement}) => {
    await inState(state).play({canvasElement});
    const surface = canvasElement.querySelector("a2ui-surface");
    for (const element of controls(surface)) {
      const {boxShadow, transform} = getComputedStyle(element);
      const name = `${textOf(element)} (${element.className})`;
      // A borderless basic Button is a link in a button's clothes: it has no box to raise.
      const boxed = !element.matches(".borderless");
      expect(boxShadow !== "none", `${name} is raised`).toBe(boxed && state === "rest");
      if (state === "disabled") expect(transform, name).toBe("none");
    }
    const style = (label) => getComputedStyle(labelled(surface, label)[0]);
    expect(style("Approve").borderRadius).toBe("2px");
    expect(style("Withdraw").borderTopWidth).toBe("2px");
  },
});

export const ThemedRest = themed("rest");
export const ThemedDisabled = themed("disabled");

/** A press moves every button the theme raised. */
export const ThemedPressed = {
  ...ThemedRest,
  play: async ({canvasElement}) => {
    await inState("active").play({canvasElement});
    for (const element of controls(canvasElement.querySelector("a2ui-surface")).filter((one) => !one.matches(".borderless"))) {
      expect(getComputedStyle(element).transform, `${textOf(element)} (${element.className})`).not.toBe("none");
    }
  },
};

const DIFF = {
  status: "ok",
  notices: [],
  title: "Fuel pump",
  left: {label: "As fitted", link: []},
  right: {label: "As proposed", link: []},
  counts: "",
  id: "pump",
  fingerprint: "MQ==",
  opened: "MQ==",
  hunks: [
    {key: "pump", header: "", notes: [], lines: [{kind: "added", said: "Added", left: null, right: "pressure: 6 bar", notes: [], receipt: []}]},
  ],
};

/** A choice of two, in the admin catalog's outlined and quiet buttons. */
const chosen = (tokens) => ({
  render: ({onAction}) => {
    const host = renderMessages(
      createSurface([basic("root", "Column", {children: ["diff"]}), {id: "diff", component: "diffView", label: "What changes", diff: at("/diff")}], {diff: DIFF}),
      {onAction},
    );
    for (const [name, value] of Object.entries(tokens)) host.style.setProperty(name, value);
    return host;
  },
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const [on, off] = ["true", "false"].map((state) => controls(surface).find((element) => element.ariaPressed === state));
    for (const element of [on, off]) element.style.transitionDuration = "0s";
    const [pressed, other] = [getComputedStyle(on), getComputedStyle(off)];
    // Two lines for one, and bold words: not by colour alone.
    expect(pressed.boxShadow).toContain("inset");
    // A theme may raise every button. Only the chosen one has a line inside its edge.
    expect(other.boxShadow).not.toContain("inset");
    expect(Number(pressed.fontWeight)).toBeGreaterThan(Number(other.fontWeight));
    expect(faceOf(on)).not.toEqual(faceOf(off));
    for (const state of ["rest", "hover"]) {
      hold(on, state);
      expect(contrastOf(on), state).toBeGreaterThanOrEqual(4.5);
    }
    const probe = (value) => {
      const twin = Object.assign(document.createElement("span"), {style: `color: ${value}`});
      on.append(twin);
      const {color} = getComputedStyle(twin);
      twin.remove();
      return color;
    };
    for (const [token, said] of [["--ash-admin-button-chosen-background", "backgroundColor"], ["--ash-admin-button-chosen-border", "borderTopColor"]])
      if (tokens[token]) expect(pressed[said]).toBe(probe(tokens[token]));
  },
});

/** The one that is chosen. */
export const Chosen = chosen({});
export const ChosenThemed = chosen({
  "--ash-admin-button-chosen-background": "light-dark(#fde68a, #78350f)",
  "--ash-admin-button-chosen-border": "light-dark(#78350f, #fde68a)",
});
/** Where a theme raises its buttons. */
export const ChosenRaised = chosen({"--ash-admin-button-shadow": "0 2px 0 #334155", "--ash-admin-button-quiet-shadow": "0 2px 0 #334155"});

const UNDERLINED = {
  "--a2ui-button-borderless-decoration": "underline",
  "--a2ui-button-borderless-decoration-thickness": "1px",
  "--a2ui-button-borderless-underline-offset": "3px",
  "--a2ui-button-borderless-hover-decoration-thickness": "2px",
  "--ash-admin-button-quiet-decoration": "underline",
  "--ash-admin-button-quiet-decoration-thickness": "1px",
  "--ash-admin-button-quiet-underline-offset": "3px",
  "--ash-admin-button-quiet-hover-decoration-thickness": "2px",
};
const STATES = {rest: "At rest", hover: "Under the pointer", focus: "Focused", disabled: "Disabled"};

/** A value with a quiet button of the admin catalog beside it. */
const fact = (id, label, value, action, extra = {}) => ({
  id,
  component: "fieldDisplay",
  label,
  value,
  action: {label: action, action: "field_action", context: {field: id}, ...extra},
});

/** What both catalogs draw as words alone, in each state, with a reference link, which has its own tokens. */
const wordsAlone = () => {
  const rows = Object.entries(STATES).map(([state, title]) => [
    basic(state, "Row", {align: "center", children: ["title", "select", "leave", "owner_link"].map((part) => `${state}_${part}`)}),
    basic(`${state}_title`, "Text", {text: title}),
    ...button(`${state}_select`, "Select part", {variant: "borderless"}),
    ...button(`${state}_leave`, "Leave", {variant: "borderless", danger: true}),
    basic(`${state}_owner_link`, "Button", {child: `${state}_owner`, variant: "borderless", action: ashAction("open_surface")}),
    basic(`${state}_owner`, "Text", {text: "Ana Reyes"}),
    fact(`${state}_due`, "Due", "12 March", "Extend"),
    fact(`${state}_rate`, "Rate", "4 %", "Clear rate", {tone: "danger"}),
  ]);
  const children = Object.keys(STATES).flatMap((state) => [state, `${state}_due`, `${state}_rate`]);
  return createSurface([basic("root", "Column", {children}), ...rows.flat()]);
};

/**
 * A button that is words alone, in a theme that underlines it so that it is known for a button before the pointer is on
 * it. The line is thicker under the pointer. A disabled one keeps the line it has at rest.
 */
export const Underlined = {
  render: ({onAction}) => {
    const host = renderMessages(wordsAlone(), {onAction});
    for (const [name, value] of Object.entries(UNDERLINED)) host.style.setProperty(name, value);
    return host;
  },
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const rows = Object.entries(STATES).map(([state], index) => [
      state,
      ...["Select part", "Leave", "Extend", "Clear rate", "Ana Reyes"].map((label) => {
        const same = labelled(surface, label);
        expect(same.length, label).toBe(4);
        return same[index];
      }),
    ]);
    for (const [state, ...buttons] of rows) for (const element of buttons) hold(element, state);
    for (const [state, ...buttons] of rows) {
      const reference = buttons.pop();
      for (const element of buttons) {
        const {textDecorationLine, textDecorationThickness, textUnderlineOffset} = getComputedStyle(element);
        expect([textDecorationLine, textDecorationThickness, textUnderlineOffset], `${textOf(element)}, ${state}`).toEqual([
          "underline",
          state === "hover" ? "2px" : "1px",
          "3px",
        ]);
        if (state !== "disabled") expect(contrastOf(element), `${textOf(element)}, ${state}`).toBeGreaterThanOrEqual(4.5);
      }
      expect(getComputedStyle(reference).textUnderlineOffset, "a reference link has its own line").not.toBe("3px");
    }
  },
};

const lineOf = (element) => {
  const {textDecorationLine, textDecorationThickness} = getComputedStyle(element);
  return textDecorationLine === "none" ? "none" : `${textDecorationLine} ${textDecorationThickness}`;
};

/** A host with every button token of the page's theme taken away. Its reds stay: they are chosen for its page. */
const unthemed = (messages, onAction, tokens = {}) => {
  const host = renderMessages(messages, {onAction});
  const shape = Object.keys({...RAISED, ...UNDERLINED, "--ash-admin-button-quiet-background": ""});
  for (const name of shape.filter((name) => !/destructive|danger/.test(name))) host.style.setProperty(name, "initial");
  host.style.setProperty("--ash-admin-radius-m", "5px");
  for (const [name, value] of Object.entries(tokens)) host.style.setProperty(name, value);
  return host;
};

/** Without a theme's button tokens the buttons are flat: no raise, no press, and a line only under words alone. */
export const Defaults = {
  render: ({onAction}) => unthemed(board(), onAction),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const boxed = ["Approve", "Assign", "Withdraw", "Save", "Preview", "Strike"];
    const lines = (labels) => labels.map((label) => lineOf(labelled(surface, label)[0]));
    expect(lines(boxed)).toEqual(boxed.map(() => "none"));
    expect(lines(["Watch", "Leave", "Later"])).toEqual(Array(3).fill("underline 1px"));
    for (const element of controls(surface)) hold(element, "active");
    expect(lines(boxed)).toEqual(boxed.map(() => "none"));
    expect(lines(["Watch", "Leave", "Later"])).toEqual(Array(3).fill("underline 2px"));
    const look = (label) => {
      const {boxShadow, transform, borderTopWidth, borderRadius} = getComputedStyle(labelled(surface, label)[0]);
      return {boxShadow, transform, borderTopWidth, borderRadius};
    };
    const flat = {boxShadow: "none", transform: "none", borderTopWidth: "1px", borderRadius: "5px"};
    for (const label of ["Approve", "Reject", "Watch", "Leave"]) expect(look(label), label).toEqual(flat);
    // The basic catalog's quiet tier, beside a filled button whose press takes its raise away.
    const strike = getComputedStyle(labelled(surface, "Strike")[0]);
    expect([strike.boxShadow, strike.transform]).toEqual(["none", "none"]);
  },
};

/** The line of the admin catalog's quiet button, and of a borderless one, under a theme that sets `tokens`. */
const withLines = (tokens, quiet, borderless) => ({
  render: ({onAction}) => unthemed(board(), onAction, tokens),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    expect([lineOf(labelled(surface, "Watch")[0]), lineOf(labelled(surface, "Later")[0])]).toEqual([quiet, borderless]);
  },
});

/** A quiet button that the theme gave an edge is no longer words alone, so it has no line. */
export const QuietWithAnEdge = withLines({"--ash-admin-button-quiet-border": "currentColor"}, "none", "underline 1px");

/** The same for a ground. */
export const QuietWithAGround = withLines(
  {"--ash-admin-button-quiet-background": "light-dark(#eef2ff, #020617)"},
  "none",
  "underline 1px",
);

/** A theme that says in its tokens what the defaults are has not given the button an edge. */
export const QuietSaidTransparent = withLines(
  {"--ash-admin-button-quiet-border": "transparent", "--ash-admin-button-quiet-background": "transparent"},
  "underline 1px",
  "underline 1px",
);

/** The tokens that take the line away, for a theme that tells its buttons another way. */
export const NoLines = withLines(
  {"--ash-admin-button-quiet-decoration": "none", "--a2ui-button-borderless-decoration": "none"},
  "none",
  "none",
);

/** The button of a reference, in a row template: each row has it, whatever the row holds. */
const REFERENCES = [
  {note: "Kickoff", person: "Ana Reyes", due: "2030-03-12", _links: {person: {surface: "person", recordId: "1"}, note: {surface: "note", recordId: "1"}, due: {surface: "day", recordId: "1"}}},
  {note: "No person", person: "", due: null, _links: {}},
  // The reader may not open this person, whose id the row still has.
  {note: "A hidden person", person: "7f3a", due: null, _links: {}},
  // The person has no name. A note without a title is a heading without words.
  {note: "", person: "", due: null, _links: {person: {surface: "person", recordId: "4"}, note: {surface: "note", recordId: "4"}}},
];
const reference = (field, text) => [
  basic(`value_${field}_link`, "Button", {
    child: `value_${field}`,
    variant: "borderless",
    action: ashAction("open_surface", {field, surface: at(`_links/${field}/surface`), recordId: at(`_links/${field}/recordId`)}),
  }),
  basic(`value_${field}`, "Text", {text}),
];
const references = () =>
  createSurface(
    [
      basic("root", "List", {children: {componentId: "row", path: "/rows"}}),
      basic("row", "Row", {align: "center", children: ["value_note_link", "value_person_link", "value_due_link"]}),
      ...reference("note", {"@call": "formatString", args: {value: "#### ${note}"}}),
      ...reference("person", at("person")),
      ...reference("due", {"@call": "formatDate", args: {value: at("due"), format: "MMM d, yyyy"}}),
    ],
    {rows: REFERENCES},
  );

/** A row without a reference has the text a plain cell would have, and no button. */
export const References = {
  render: ({onAction}) => renderMessages(references(), {onAction}),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const labels = () => controls(surface).map(textOf);
    await waitFor(() => expect(labels()).toEqual(["Kickoff", "Ana Reyes", "Mar 12, 2030"]));
    for (const words of ["No person", "A hidden person", "7f3a"]) await expect(textOf(surface)).toContain(words);

    // The button comes and goes with the reference, also after it was moved.
    const moved = deepElements(surface).filter((element) => element.localName === "ash-a2ui-button");
    for (const element of moved) element.parentNode.insertBefore(element, element.nextSibling);
    const set = (path, value) =>
      canvasElement.firstElementChild.story.feed([{version: "1.0", updateDataModel: {surfaceId: "story", path, value}}]);
    set("/rows/0/_links", {});
    set("/rows/2/_links", {person: {surface: "person", recordId: "3"}});
    await waitFor(() => expect(labels()).toEqual(["7f3a"]));
    set("/rows/2/person", "");
    await waitFor(() => expect(labels()).toEqual([]));
    set("/rows/0/_links", REFERENCES[0]._links);
    await waitFor(() => expect(labels()).toEqual(["Kickoff", "Ana Reyes", "Mar 12, 2030"]));
  },
};
