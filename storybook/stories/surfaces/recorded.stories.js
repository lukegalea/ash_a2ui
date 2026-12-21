// Whole surfaces as the encoder sent them: the wire payloads the browser probes replay, recorded from the test
// resources by `priv/js/probe/record_*.exs`.

import {expect, fn, userEvent, waitFor} from "storybook/test";

import {deepElements, drawn, renderMessages, textOf} from "../../support/surface.js";

const load = (name) => import(`../../../priv/js/probe/fixtures/${name}_payload.json`).then((module) => module.default);

export default {
  title: "Surfaces/Recorded",
  args: {onAction: fn()},
  argTypes: {onAction: {table: {disable: true}}},
  render: ({onAction}, {loaded}) => renderMessages(loaded.messages, {onAction}),
  play: ({canvasElement}) => drawn(canvasElement),
};

export const RowActions = {loaders: [() => load("adoption_admin")]};
export const PromptBoard = {loaders: [() => load("adoption_prompt_board_admin")]};
export const Calendar = {loaders: [() => load("calendar_admin")]};
// The badges are drawn after the diagram, and the accessibility check has to see them.
export const Diagram = {
  loaders: [() => load("diagram_admin")],
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const badge = () => deepElements(surface).find((element) => element.matches(".diagram-markers .marker"));
    await waitFor(() => expect(badge()).toBeTruthy(), {timeout: 13_000});
  },
};
export const ReviewWithDocument = {loaders: [() => load("document_admin")]};
export const SearchAndFilters = {loaders: [() => load("hub_admin")]};
export const NoResults = {loaders: [() => load("hub_admin_no_results")]};
export const Dossier = {loaders: [() => load("manifest_dossier_admin")]};
export const Notes = {loaders: [() => load("manifest_notes_admin")]};
export const PseudoLocale = {loaders: [() => load("manifest_notes_admin_pseudo")]};
export const Swimlanes = {loaders: [() => load("swimlanes_admin")]};
// A count its `counts_source` did not give is said in words on the cell, its row and its column, never as 0.
export const SwimlanesNotCounted = {
  loaders: [() => load("swimlanes_not_counted_admin")],
  play: async ({canvasElement}) => {
    await drawn(canvasElement);
    expect(textOf(canvasElement).match(/Not known/g)).toHaveLength(3);
  },
};
export const BasicFallback = {loaders: [() => load("manifest_notes_basic")]};
// With `link_buttons: true` the basic composition has a button over the value of every linked field, in every row. The
// second note has no person and no subject, and no note is open yet: none of those is drawn as a button.
const linkButtons = (surface) =>
  deepElements(surface).filter((element) => element.localName === "button" && element.matches(".nb-link"));
export const LinkButtons = {
  loaders: [async () => ({...(await load("link_buttons")), reply: await load("link_buttons_select")})],
  play: async ({canvasElement, loaded}) => {
    const surface = await drawn(canvasElement);
    const buttons = () => deepElements(surface).filter((element) => element.localName === "button");
    const named = () => buttons().every((button) => textOf(button) !== "");
    await waitFor(() => expect(linkButtons(surface)).toHaveLength(2));
    await expect(named()).toBe(true);
    // Opening the first note gives its detail a person.
    canvasElement.firstElementChild.story.feed(loaded.reply.messages);
    await waitFor(() => expect(linkButtons(surface)).toHaveLength(3));
    await expect(named()).toBe(true);
  },
};

// A surface in a world that is not the live one (`AshA2ui.World`) says so first, and over each part that shows the
// live records beside it.
const says = (...texts) => async ({canvasElement}) => {
  await drawn(canvasElement);
  for (const text of texts) await expect(textOf(canvasElement)).toContain(text);
};
export const World = {
  loaders: [() => load("worlds_admin")],
  play: says("You are looking at Simulation october, not at the live records.", "These are the live records."),
};
export const WorldBasic = {loaders: [() => load("worlds_basic")], play: World.play};
// The host's words are drawn as it wrote them, not as Markdown.
export const WorldLongName = {loaders: [() => load("worlds_long_admin")], play: says("rerun of *October*, with")};
export const WorldNarrow = {
  loaders: [() => load("worlds_long_admin")],
  render: ({onAction}, {loaded}) => renderMessages(loaded.messages, {onAction, width: 360}),
};
export const WorldRefused = {
  loaders: [() => load("worlds_refused_admin")],
  play: says("This world could not be opened. No records are shown."),
};

// A `:tree` (`AshA2ui.Tree`): what could not be read, and an entry that is also above itself, are said in both
// catalogs. The host's words are drawn as it wrote them.
export const Tree = {
  loaders: [() => load("tree_admin")],
  play: says("What is below this could not be read.", "This entry is also above", "Fuel *pump*"),
};
export const TreeBasic = {loaders: [() => load("tree_basic")], play: Tree.play};
export const TreeBasicNarrow = {
  loaders: [() => load("tree_basic")],
  render: ({onAction}, {loaded}) => renderMessages(loaded.messages, {onAction, width: 360}),
};

// A `:graph` (`AshA2ui.Graph`): what is not resolved, and what is only declared, are said in both catalogs.
export const Graph = {
  loaders: [() => load("graph_admin")],
  play: says("What feeds what", "Not resolved: 2", "(declared, not observed)", "*FP_22_01* <b>C</b>"),
};
export const GraphBasic = {loaders: [() => load("graph_basic")], play: Graph.play};
export const GraphBasicNarrow = {
  loaders: [() => load("graph_basic")],
  render: ({onAction}, {loaded}) => renderMessages(loaded.messages, {onAction, width: 360}),
};

// A `:diff` (`AshA2ui.Diff`): what could not be compared, and that it changed since it was opened, are said in both
// catalogs. A line is drawn as it is written.
export const Diff = {
  loaders: [() => load("diff_admin")],
  play: says("Not known whether it differs", "This changed since you opened it.", "*FP_22_01* <b>C</b>"),
};
export const DiffBasic = {loaders: [() => load("diff_basic")], play: Diff.play};
export const DiffBasicNarrow = {
  loaders: [() => load("diff_basic")],
  render: ({onAction}, {loaded}) => renderMessages(loaded.messages, {onAction, width: 360}),
};

// What the recipes of `AshA2ui.Dynamic` make: the arrangement a person wrote, over the bindings of a spec.
export const RecipeReview = {
  loaders: [() => load("recipe_review")],
  play: says("Check the fuel pump", "Not known whether it differs"),
};
export const RecipeReviewNarrow = {
  loaders: [() => load("recipe_review")],
  render: ({onAction}, {loaded}) => renderMessages(loaded.messages, {onAction, width: 360}),
};
export const RecipeDirectory = {loaders: [() => load("recipe_directory")], play: says("Survey the hull", "Ana Reyes")};
export const RecipeCompare = {
  loaders: [() => load("recipe_compare")],
  play: says("Check the fuel pump", "Order dressings"),
};

// Fields, components and a board named as predicates (`:complete?` beside `:complete`). An id with a `?` in it would
// leave the page empty.
export const PredicateNames = {
  loaders: [() => load("predicate_names_admin")],
  play: async (story) => {
    await says("Every lane", "Nightly", "Third")(story);
    const bands = deepElements(story.canvasElement).filter((element) => element.dataset.swimlaneTone === "danger");
    expect(bands).toHaveLength(1);
  },
};
export const PredicateNamesBasic = {loaders: [() => load("predicate_names_basic")], play: PredicateNames.play};

// A list with bulk actions is drawn with basic components: the dates and the line under the rows are as in a grid, and
// the buttons over it take as many lines as they need.
export const BulkList = {
  loaders: [() => load("bulk_list_admin")],
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await waitFor(() => expect(textOf(surface)).toMatch(/Mar 2, 2026/));
    await expect(textOf(surface)).not.toMatch(/\d{4}-\d{2}-\d{2}/);
    await expect(textOf(surface)).toContain("Field team: 3 people are away in July");
    const link = deepElements(surface).find((element) => element.localName === "a");
    await expect(textOf(link)).toBe("Every *request* [all teams]");
    await expect(link.getAttribute("href")).toBe("/requests?all=1");
    const buttons = deepElements(surface).filter((element) => element.localName === "button" && textOf(element) !== "");
    const edge = canvasElement.firstElementChild.getBoundingClientRect().right;
    await expect(buttons.filter((button) => button.getBoundingClientRect().right > edge)).toEqual([]);
  },
};
export const BulkListNarrow = {
  ...BulkList,
  render: ({onAction}, {loaded}) => renderMessages(loaded.messages, {onAction, width: 360}),
};
// What is there in place of a date is drawn as it is sent.
export const BulkListMasked = {
  loaders: [
    async () => {
      const recorded = structuredClone(await load("bulk_list_admin"));
      const {cards, requests} = recorded.messages[0].createSurface.dataModel.records;
      [requests[0].filed_at, cards[0].filed_at] = ["Not shown to you", "Not shown to you"];
      requests[1].filed_at = null;
      return recorded;
    },
  ],
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await waitFor(() => expect(textOf(surface).match(/Not shown to you/g)).toHaveLength(2));
    await expect(textOf(surface)).not.toContain("—");
  },
};

// More buttons on a row than a phone is wide. What does not fit on one line goes on in another, and what fits stays as
// it is, also after the place was narrower.
const rowOf = (surface, id) =>
  deepElements(surface).find(
    (element) => element.localName === "ash-a2ui-row" && element.context.componentModel.id === id && element.checkVisibility(),
  );
const past = (frame) => {
  const edge = frame.getBoundingClientRect().right + 1;
  return deepElements(frame).filter((element) => element.localName === "button" && element.getBoundingClientRect().right > edge);
};
export const BulkDesk = {
  loaders: [() => load("bulk_desk_admin")],
  render: ({onAction}, {loaded}) => renderMessages(loaded.messages, {onAction, width: 1100}),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const frame = canvasElement.firstElementChild;
    const places = () =>
      ["record_row_desk_header", "record_row_desk_header_right", "record_row_rows_content"].flatMap((id) =>
        [...rowOf(surface, id).children].map((child) => Math.round(child.getBoundingClientRect().top)),
      );
    const wraps = (id) => getComputedStyle(rowOf(surface, id)).flexWrap;
    await waitFor(() => expect(textOf(surface)).toContain("Ask for more information"));
    await waitFor(() => expect(wraps("record_row_desk_header")).toBe("nowrap"));
    const before = places();

    frame.style.width = "320px";
    await waitFor(() => expect(wraps("record_row_desk_header_right")).toBe("wrap"));
    await expect(past(frame)).toEqual([]);

    frame.style.width = "1100px";
    await waitFor(() => expect(wraps("record_row_desk_header")).toBe("nowrap"));
    await waitFor(() => expect(places()).toEqual(before));
  },
};
export const BulkDeskNarrow = {
  loaders: BulkDesk.loaders,
  render: ({onAction}, {loaded}) => renderMessages(loaded.messages, {onAction, width: 360}),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await waitFor(() => expect(textOf(surface)).toContain("Ask for more information"));
    await waitFor(() => expect(past(canvasElement.firstElementChild)).toEqual([]));
  },
};
// The stages of a board stay beside each other, in a frame that scrolls. The cards in them fit, also with a word that is
// longer than they are.
export const SwimlanesNarrow = {
  loaders: Swimlanes.loaders,
  render: ({onAction}, {loaded}) => renderMessages(loaded.messages, {onAction, width: 360}),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const rows = deepElements(surface).filter((element) => element.localName === "ash-a2ui-row" && element.checkVisibility());
    const stages = rows.find((row) => /^board_.+_stages$/.test(row.context.componentModel.id));
    await expect(getComputedStyle(stages).flexWrap).toBe("nowrap");
    const cards = rows.filter((row) => row.context.componentModel.id.startsWith("record_row_"));
    await expect(cards.length).toBeGreaterThan(3);
    const over = () => cards.filter((row) => row.scrollWidth > row.clientWidth + 1).map((row) => row.context.componentModel.id);
    await waitFor(() => expect(over()).toEqual([]));
    // The lanes do not fit, so their frame is a tab stop: the keyboard scrolls to the lanes out of view.
    const frame = () => deepElements(surface).find((element) => element.matches(".board-lanes"));
    await waitFor(() => expect(frame()).toHaveAttribute("tabindex", "0"));
    await expect(frame()).toHaveAttribute("role", "group");
    await expect(frame()).toHaveAttribute("aria-label", "Lanes");
  },
};

// Lanes that fit their frame are no tab stop.
export const SwimlanesWide = {
  loaders: Swimlanes.loaders,
  render: ({onAction}, {loaded}) => renderMessages(loaded.messages, {onAction, width: 2400}),
  tags: ["!dev", "!autodocs"],
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const frame = () => deepElements(surface).find((element) => element.matches(".board-lanes"));
    await waitFor(() => expect(frame()).toBeTruthy());
    await waitFor(() => expect(frame().tabIndex).toBe(-1));
    await expect(frame()).not.toHaveAttribute("role");
  },
};

// The same requests with `bulk_selection :grid`. A button over the grid sends the rows as they are ticked.
export const BulkGrid = {
  loaders: [() => load("bulk_grid_admin")],
  play: async ({canvasElement, args}) => {
    const surface = await drawn(canvasElement);
    const boxes = () =>
      deepElements(surface).filter((element) => element.matches("[data-a2ui-bulk-select]") && element.checkVisibility());
    await waitFor(() => expect(boxes().length).toBeGreaterThanOrEqual(7));
    await userEvent.click(boxes()[1]);
    await waitFor(() => expect(boxes()[1]).toBeChecked());
    const [approve] = deepElements(surface).filter(
      (element) => element.localName === "button" && textOf(element) === "Approve the request" && element.closest("ash-a2ui-button"),
    );
    await userEvent.click(approve);
    await waitFor(() => expect(args.onAction).toHaveBeenCalledTimes(1));
    const [{name, context}] = args.onAction.mock.calls[0];
    await expect(name).toBe("bulk_invoke");
    await expect(context.records.map((row) => row._selected)).toEqual([false, true, false]);
  },
};
export const BulkGridNarrow = {
  ...BulkGrid,
  render: ({onAction}, {loaded}) => renderMessages(loaded.messages, {onAction, width: 360}),
};

// Detail cards under a list (`no_record_text`): before a row is chosen two of them say so in one line, and the third,
// which does not ask for it, draws its label with a dash.
const cards = (none, fields) => async ({canvasElement}) => {
  const surface = await drawn(canvasElement);
  const all = (selector) => deepElements(surface).filter((element) => element.matches(selector));
  await waitFor(() => expect(all("[data-a2ui-chosen-record=none]").map((line) => textOf(line))).toEqual(none));
  expect(all("ash-admin-field-display")).toHaveLength(fields);
};
export const DetailWithoutARecord = {
  loaders: [() => load("detail_none_admin")],
  play: cards(["Choose a request to see it here.", "Nothing is chosen."], 1),
};
export const DetailWithoutARecordNarrow = {
  ...DetailWithoutARecord,
  render: ({onAction}, {loaded}) => renderMessages(loaded.messages, {onAction, width: 360}),
};
export const DetailWithARecord = {loaders: [() => load("detail_chosen_admin")], play: cards([], 9)};

// A timeline's moments are written as the page's datetime fields are, in the reader's language, each leading its row
// as a caption. A record with no moment has an empty caption.
export const Timeline = {
  loaders: [() => load("timeline_admin")],
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await waitFor(() => expect(textOf(surface)).toMatch(/Mar \d{1,2}, 2026/));
    await expect(textOf(surface)).not.toMatch(/\d{4}-\d{2}-\d{2}/);
    const captions = deepElements(surface).filter((element) => element.matches(".a2ui-text-caption") && /2026/.test(textOf(element)));
    // Each of the three moments leads its row as a caption.
    await expect(captions.length).toBeGreaterThanOrEqual(3);
  },
};
export const TimelineNarrow = {
  ...Timeline,
  render: ({onAction}, {loaded}) => renderMessages(loaded.messages, {onAction, width: 360}),
};

// With a row layout each record is a card, its moment above its title, so that the title keeps the card's width on a
// narrow screen too.
export const TimelineCards = {
  loaders: [() => load("timeline_cards_admin")],
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await waitFor(() => expect(textOf(surface)).toMatch(/Mar \d{1,2}, 2026/));
    await expect(textOf(surface)).not.toMatch(/\d{4}-\d{2}-\d{2}/);
    const moments = deepElements(surface).filter(
      (element) => element.matches(".a2ui-text-caption") && /Mar \d{1,2}, 2026/.test(textOf(element)),
    );
    const titles = deepElements(surface).filter((element) => element.localName === "h4");
    await expect(moments).toHaveLength(3);
    // Oldest first: each moment is above the title of its own card.
    const [intake] = titles.filter((element) => textOf(element) === "Intake");
    await expect(moments[0].getBoundingClientRect().bottom).toBeLessThanOrEqual(intake.getBoundingClientRect().top + 1);
    await expect(moments[0].getBoundingClientRect().left).toBeCloseTo(intake.getBoundingClientRect().left, -1);
  },
};
export const TimelineCardsNarrow = {
  ...TimelineCards,
  render: ({onAction}, {loaded}) => renderMessages(loaded.messages, {onAction, width: 360}),
};
