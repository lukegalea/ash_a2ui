// The heading of a page about one record: its name, the kind of record over it, its state and what can be done. It is
// what a `page_header` sends, declared or in a composed spec.

import {expect, fn, waitFor} from "storybook/test";

import {at, basic, createSurface, deepElements, drawn, find, renderMessages, textOf} from "../../support/surface.js";

export default {title: "Surfaces/RecordHeader", parameters: {controls: {disable: true}}};

const act = (name, label, more = {}) => ({
  name,
  label,
  variant: "secondary",
  visible: `_header_action_${name}`,
  action: {
    label,
    action: "page_action",
    context: {action: name, recordId: at("/detail/account/id"), contexts: at("/context")},
  },
  ...more,
});

// The host's word: closing is drawn in red, also where the spec asks for the main button.
const ACTIONS = [act("greet", "Say hello"), act("close", "Close account", {variant: "primary", tone: "danger"})];

const ACCOUNT = {
  id: "0194a1c2-5f3e-7a10-9c55-2b7d7f1e0a44",
  name: "Ana Whitfield",
  state: "Active",
  state_tone: "success",
  steward: "Looked after by Tomas Reyes",
  _header_action_greet: true,
  _header_action_close: true,
};

const story = (account, play, {actions = ACTIONS, width, breadcrumb = [], detail} = {}) => ({
  args: {onAction: fn()},
  render: ({onAction}) =>
    renderMessages(
      createSurface(
        [
          {
            id: "root",
            component: "entityPage",
            title: "Account",
            eyebrow: "Account",
            header: {
              context: "account",
              path: "/detail/account",
              title: "name",
              breadcrumbLabel: "Breadcrumb",
              breadcrumb,
              tags: [{field: "state", tone: "state_tone"}],
              meta: [{field: "steward"}],
              actions,
            },
            children: ["card"],
          },
          basic("card", "Card", {child: "fields"}),
          basic("fields", "Column", {children: ["state"]}),
          {id: "state", component: "fieldDisplay", label: "State", value: at("/detail/account/state")},
        ],
        {detail: detail ?? {account: {...ACCOUNT, ...account}}},
      ),
      {onAction, width},
    ),
  play: async ({canvasElement, args}) => {
    const surface = await drawn(canvasElement);
    const header = await find(surface, "[data-a2ui-page-header]");
    expect(header.scrollWidth, "nothing runs out of the header").toBeLessThanOrEqual(header.clientWidth);
    await play?.({header, args});
  },
});

const names = (header) =>
  deepElements(header).filter((element) => element.matches("[data-a2ui-action]")).map((element) => element.dataset.a2uiAction);

/** The name is the title, and it is there once: a breadcrumb with no step before this page is left out. */
export const Wide = story({}, async ({header, args}) => {
  const title = header.querySelector("h1");
  const kind = header.querySelector("[data-a2ui-eyebrow]");
  expect(title.textContent).toBe("Ana Whitfield");
  expect(kind.textContent).toBe("Account");
  expect(parseFloat(getComputedStyle(kind).fontSize)).toBeLessThan(parseFloat(getComputedStyle(title).fontSize));
  expect(textOf(header).split("Ana Whitfield")).toHaveLength(2);
  expect(names(header)).toEqual(["greet", "close"]);

  (await find(header, "[data-a2ui-action=close] button")).click();
  await waitFor(() =>
    expect(args.onAction).toHaveBeenCalledWith(
      expect.objectContaining({name: "page_action", context: expect.objectContaining({action: "close"})}),
    ),
  );
});

export const Phone = story({}, undefined, {width: 360});

const LONG = {
  name:
    "The estate of Ana Maria Whitfield-Montgomery and her successors in the harbour district, " +
    "Averyveryverylongunbrokenreferencenumber-0000000000000001042",
  steward: "Looked after by the legal and property team of the harbour authority until the end of the year",
};

export const LongName = story(LONG);
export const LongNamePhone = story(LONG, undefined, {width: 360});

/** A reader who may run nothing has no empty place where the buttons were. */
export const NoActions = story({_header_action_greet: false, _header_action_close: false}, ({header}) => {
  expect(names(header)).toEqual([]);
  expect(header.querySelector(".page-actions")).toBe(null);
});

/** A name that the reader may not see is said to be hidden. The id does not take its place. */
export const HiddenName = story({name: "Hidden", _masked: {name: true}}, ({header}) => {
  expect(header.querySelector("h1").textContent).toBe("Hidden");
  expect(textOf(header)).not.toContain(ACCOUNT.id);
});

/** A page with no record to name (none chosen, or an id that has none) is headed with the page's own title. */
export const NoRecord = story(
  {},
  ({header}) => {
    expect(header.querySelector("h1").textContent).toBe("Account");
    expect(header.querySelector("[aria-current=page]").textContent).toBe("Account");
    expect(names(header)).toEqual([]);
  },
  {detail: {}, breadcrumb: [{label: "Accounts", href: "/accounts"}]},
);
