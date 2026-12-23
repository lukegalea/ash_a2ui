// A refresh that nobody asked for, while a person is at work: somebody else wrote a record, and the page reads itself
// again. What the person has open, typed, chosen and focused stays (`AshA2ui.Refresh`), and what the server means to
// change still changes. Drawn through the LiveView hook, with the messages that the server sends, recorded by
// `priv/js/probe/record_refresh.exs`.

import {expect, fn, userEvent, waitFor} from "storybook/test";

import {mountHook} from "../../support/runtime.js";
import {deepElements, drawn, textOf} from "../../support/surface.js";

const load = (name) =>
  import(`../../../priv/js/probe/fixtures/refresh_${name}_payload.json`).then((module) => module.default);

export default {
  title: "Surfaces/Refresh",
  args: {onAction: fn()},
  argTypes: {onAction: {table: {disable: true}}},
  render: ({onAction}, {loaded}) => mountHook(loaded.messages, {onAction}),
};

// --- what a play function does ----------------------------------------------

/** The component `id` (its element), in the `at`th place it is drawn in. */
const component = (surface, id, at = 0) =>
  deepElements(surface).filter((element) => element.context?.componentModel?.id === id)[at];

const within = (element, selector) => deepElements(element).find((each) => each.matches(selector));

/** The control of the component `id`, when it is drawn. */
async function control(surface, id, {at = 0, selector = "input, textarea, select"} = {}) {
  let found;
  await waitFor(() => {
    const holder = component(surface, id, at);
    found = holder && within(holder, selector);
    expect(found, `no control in ${id}`).toBeTruthy();
  });
  return found;
}

const button = (surface, id, at) => control(surface, id, {at, selector: "button"});

const active = () => {
  let element = document.activeElement;
  while (element?.shadowRoot?.activeElement) element = element.shadowRoot.activeElement;
  return element;
};

async function type(input, text) {
  input.focus();
  input.value = text;
  input.dispatchEvent(new InputEvent("input", {bubbles: true, composed: true}));
  input.dispatchEvent(new Event("change", {bubbles: true, composed: true}));
}

/** Whatever was going to happen has happened: a few frames, and nothing left to draw. */
const settled = async (canvasElement) => {
  await drawn(canvasElement);
  await new Promise((resolve) => setTimeout(resolve, 50));
};

const modelOf = (story) => story.surface().dataModel;

// With `VITE_REFRESH_BEFORE=1`, each refresh is the one a server sent before `AshA2ui.Refresh`: the whole data model.
const BEFORE = Boolean(import.meta.env?.VITE_REFRESH_BEFORE);

/** The surface, its `story`, and the fixture's scene `name`. */
async function begin({canvasElement, loaded}, name) {
  const surface = await drawn(canvasElement);
  const recorded = loaded.scenes[name];
  const scene = BEFORE ? {...recorded, ...Object.fromEntries(Object.keys(recorded).map((key) => [key, recorded[`${key}_before`] ?? recorded[key]]))} : recorded;
  return {surface, story: canvasElement.firstElementChild.story, scene};
}

const inBoth = (story, fixture = "") =>
  ["admin", "basic"].map((catalog) => ({...story, loaders: [() => load(`${fixture}${catalog}`)]}));

// --- a form -----------------------------------------------------------------

async function fillForm(surface, {title, due}) {
  await type(await control(surface, "form_input_title"), title);
  await type(await control(surface, "form_input_due_on"), due);
  await userEvent.click(await control(surface, "form_input_urgent", {selector: "input, [role=checkbox], [role=switch]"}));
}

// The form of a new record: what is typed, dated and ticked stays, with what the server said of it, the caret where it
// is, and the page where it was scrolled to. The list beside it has the new record.
const creating = {
  play: async (context) => {
    const {surface, story, scene} = await begin(context, "create");
    await userEvent.click(await button(surface, "create_button"));
    story.answer(scene.open[0]);
    await fillForm(surface, {title: "No", due: "2026-05-01"});
    await userEvent.click(await button(surface, "form_submit_button"));
    story.answer(scene.open[1]);
    const title = await control(surface, "form_input_title");
    await type(title, "Now a longer title");
    title.setSelectionRange(3, 3);
    await settled(context.canvasElement);
    const said = modelOf(story).get("/errors/title");
    const scrolled = document.scrollingElement.scrollTop;

    story.push(scene.moved);
    await settled(context.canvasElement);

    expect(textOf(surface)).toContain("Access cards");
    expect(await control(surface, "form_input_title")).toBe(title);
    expect(title.value).toBe("Now a longer title");
    expect(active()).toBe(title);
    expect(title.selectionStart).toBe(3);
    expect(document.scrollingElement.scrollTop).toBe(scrolled);
    expect((await control(surface, "form_input_due_on")).value).toBe("2026-05-01");
    expect(modelOf(story).get("/form/urgent")).toBe(true);
    expect(said).toBeTruthy();
    expect(textOf(surface)).toContain(said);
  },
};
const newRecord = inBoth(creating);
export const NewRecord = {...newRecord[0]};
export const NewRecordBasic = {...newRecord[1]};
const newRecordComposed = inBoth(
  {
    play: async (context) => {
      const {surface, story, scene} = await begin(context, "create");
      await userEvent.click(await button(surface, "create_button"));
      story.answer(scene.open[0]);
      await fillForm(surface, {title: "Half a ti", due: "2026-05-01"});
      story.push(scene.moved);
      await settled(context.canvasElement);
      expect(textOf(surface)).toContain("Access cards");
      expect((await control(surface, "form_input_title")).value).toBe("Half a ti");
      expect((await control(surface, "form_input_due_on")).value).toBe("2026-05-01");
      expect(modelOf(story).get("/form/urgent")).toBe(true);
    },
  },
  "composed_",
);
export const NewRecordComposed = {...newRecordComposed[0]};
export const NewRecordComposedBasic = {...newRecordComposed[1]};

// A form in steps stays on its step, with what the steps before it hold.
const steps = inBoth(
  {
    play: async (context) => {
      const {surface, story, scene} = await begin(context, "create");
      await userEvent.click(await button(surface, "create_button"));
      story.answer(scene.open[0]);
      await type(await control(surface, "form_input_title"), "Paint the hall");
      await userEvent.click(await button(surface, "form_wizard_next_button"));
      story.answer(scene.open[1]);
      const due = await control(surface, "form_input_due_on");
      await type(due, "2026-05-01");
      story.push(scene.moved);
      await settled(context.canvasElement);
      expect(textOf(surface)).toContain("Access cards");
      expect((await control(surface, "form_input_due_on")).value).toBe("2026-05-01");
      expect(component(surface, "form_input_title")).toBeFalsy();
      expect(modelOf(story).get("/form/title")).toBe("Paint the hall");
    },
  },
  "steps_",
);
export const Steps = {...steps[0]};
export const StepsBasic = {...steps[1]};

// A file that was picked is still picked.
export const PickedFile = {
  loaders: [() => load("admin")],
  play: async (context) => {
    const {surface, story, scene} = await begin(context, "create");
    await userEvent.click(await button(surface, "create_button"));
    story.answer(scene.open[0]);
    const input = await control(surface, "form_input_files", {selector: "input[type=file]"});
    await userEvent.upload(input, new File(["plan"], "plan.pdf", {type: "application/pdf"}));
    await waitFor(() => expect(textOf(surface)).toContain("plan.pdf"));
    story.push(scene.moved);
    await settled(context.canvasElement);
    expect(textOf(surface)).toContain("plan.pdf");
  },
};

const ROOF = "Roof repair";

async function startEdit(context) {
  const begun = await begin(context, "edit");
  const {surface, story, scene} = begun;
  await userEvent.click(await opener(surface, "start_edit", 1));
  expect(story.calls.at(-1).name).toBe("start_edit");
  story.answer(scene.open[0]);
  expect((await control(surface, "form_input_title")).value).toBe(ROOF);
  return begun;
}

// Somebody else changed the record that is open. What the person changed or cleared stays theirs. What they left alone
// is as it is now, with the name of the person it is given to, and the field they are in waits until they leave it.
const changedUnderneath = inBoth({
  play: async (context) => {
    const {surface, story, scene} = await startEdit(context);
    await type(await control(surface, "form_input_title"), "Roof repair and gutters");
    const due = await control(surface, "form_input_due_on");
    due.focus();

    story.push(scene.changed);
    await settled(context.canvasElement);
    expect(textOf(surface)).toContain("north side");
    expect((await control(surface, "form_input_title")).value).toBe("Roof repair and gutters");
    expect(modelOf(story).get("/form/urgent")).toBe(true);
    expect(modelOf(story).get("/select/person_id/label")).toBe("Bob");
    expect(active()).toBe(due);
    expect(due.value).toBe("2026-03-02");

    (await control(surface, "form_input_title")).focus();
    await waitFor(() => expect(due.value).toBe("2026-04-01"));
    expect((await control(surface, "form_input_title")).value).toBe("Roof repair and gutters");
  },
});
export const ChangedUnderneath = {...changedUnderneath[0]};
export const ChangedUnderneathBasic = {...changedUnderneath[1]};

// A choice that is being made: the words that were typed to find it stay, and the list of what they find.
const choiceHalfMade = inBoth({
  play: async (context) => {
    const {surface, story, scene} = await startEdit(context);
    const person = await control(surface, "form_select_person_id");
    await userEvent.type(person, "Bo");
    story.push(scene.changed);
    await settled(context.canvasElement);
    expect(active()).toBe(person);
    expect(person.value).toBe("Bo");
    expect(modelOf(story).get("/select/person_id/search")).toBe("Bo");
  },
});
export const ChoiceHalfMade = {...choiceHalfMade[0]};
export const ChoiceHalfMadeBasic = {...choiceHalfMade[1]};

const changedUnderneathComposed = inBoth(
  {
    play: async (context) => {
      const {surface, story, scene} = await startEdit(context);
      const title = await control(surface, "form_input_title");
      await type(title, "");
      story.push(scene.changed);
      await settled(context.canvasElement);
      expect(title.value).toBe("");
      expect((await control(surface, "form_input_due_on")).value).toBe("2026-04-01");
      expect(active()).toBe(title);

      story.push(scene.gone);
      await waitFor(() => expect(component(surface, "form_input_title")).toBeFalsy());
      expect(textOf(surface)).toContain("no longer available");
    },
  },
  "composed_",
);
export const ChangedUnderneathComposed = {...changedUnderneathComposed[0]};
export const ChangedUnderneathComposedBasic = {...changedUnderneathComposed[1]};

// Rows of a form that the person wrote in, added or took out stay as they made them.
const rowsOfAForm = inBoth({
  play: async (context) => {
    const {surface, story, scene} = await startEdit(context);
    const body = await control(surface, "nested_steps_input_body");
    expect(body.value).toBe("Order the tiles");
    await userEvent.click(await button(surface, "nested_steps_add_button"));
    const rows = modelOf(story).get("/form/steps");
    story.push([
      {
        version: "1.0",
        updateDataModel: {
          surfaceId: story.surface().id,
          path: "/form/steps",
          value: [...rows, {_row: "new", body: null}],
        },
      },
    ]);
    await type(await control(surface, "nested_steps_input_body", {at: 1}), "Book the scaffold");
    story.push(scene.changed);
    await settled(context.canvasElement);
    expect((await control(surface, "nested_steps_input_body")).value).toBe("Order the tiles");
    expect((await control(surface, "nested_steps_input_body", {at: 1})).value).toBe("Book the scaffold");
  },
});
export const RowsOfAForm = {...rowsOfAForm[0]};
export const RowsOfAFormBasic = {...rowsOfAForm[1]};

// A value that may no longer be read is taken out of the form, also where the person wrote in it.
const withdrawn = inBoth({
  play: async (context) => {
    const {surface, story, scene} = await startEdit(context);
    await type(await control(surface, "form_input_title"), "Roof repair and gutters");
    await type(await control(surface, "form_input_fee"), "120.00 or more");
    story.push(scene.sealed);
    await settled(context.canvasElement);
    expect((await control(surface, "form_input_fee")).value).toBe("");
    expect(JSON.stringify(modelOf(story).get("/"))).not.toContain("120.00");
    expect((await control(surface, "form_input_title")).value).toBe("Roof repair and gutters");
  },
});
export const Withdrawn = {...withdrawn[0]};
export const WithdrawnBasic = {...withdrawn[1]};

// The record is gone, or no longer theirs to read: the form closes, and the page says why.
const recordGone = inBoth({
  play: async (context) => {
    const {surface, story, scene} = await startEdit(context);
    await type(await control(surface, "form_input_title"), "Roof repair and gutters");
    story.push(scene.gone);
    await waitFor(() => expect(component(surface, "form_input_title")).toBeFalsy());
    expect(textOf(surface)).toContain("no longer available");
    expect(modelOf(story).get("/form/title")).toBeFalsy();
  },
});
export const RecordGone = {...recordGone[0]};
export const RecordGoneBasic = {...recordGone[1]};

// The answer to the person's own act still closes the form and empties it, and the next record is not given what was
// typed for the last one.
const ownAnswer = inBoth({
  play: async (context) => {
    const {surface, story, scene} = await startEdit(context);
    await type(await control(surface, "form_input_title"), "Roof repair and gutters");
    story.push(scene.changed);
    await userEvent.click(await button(surface, "form_cancel_button"));
    // What closes it is what a server sends for a cancel: the same writes as for a record that is gone.
    story.answer(scene.gone);
    await waitFor(() => expect(component(surface, "form_input_title")).toBeFalsy());

    story.push(context.loaded.scenes.edit.open[0]);
    expect((await control(surface, "form_input_title")).value).toBe(ROOF);
    expect((await control(surface, "form_input_due_on")).value).toBe("2026-03-02");
  },
});
export const OwnAnswer = {...ownAnswer[0]};
export const OwnAnswerBasic = {...ownAnswer[1]};

// --- a dialog on a row ------------------------------------------------------

/** The button of `action` on the `at`th row. In a grid it can be in the row's menu, which this opens. */
async function opener(surface, action, at) {
  const row = deepElements(surface).filter((each) => each.matches("[data-a2ui-row-id]"))[at];
  if (!row) return control(surface, action === "start_edit" ? "edit_button" : `row_action_${action}_button`, {at, selector: "button"});
  const inRow = () => within(row, `[data-a2ui-action=${action}] button`);
  if (!inRow()) await userEvent.click(within(row, "button[aria-haspopup]"));
  await waitFor(() => expect(inRow(), `no ${action} on the row`).toBeTruthy());
  return inRow();
}
const dialog = (surface) => deepElements(surface).find((each) => each.matches("[role=dialog], dialog[open]"));
const inDialog = (surface, label) =>
  deepElements(dialog(surface)).find((each) => each.matches("button") && textOf(each) === label);
const recordOf = (context) => context.loaded.messages[0].createSurface.dataModel.records[1];

async function startPrompt(context) {
  const begun = await begin(context, "prompt");
  const {surface, story, scene} = begun;
  expect(recordOf(context).title).toBe(ROOF);
  await userEvent.click(await opener(surface, "complete", 1));
  story.answer(scene.open[0]);
  const reason = await control(surface, "row_action_complete_prompt_input_reason");
  await type(reason, "Because the ti");
  reason.setSelectionRange(4, 4);
  return {...begun, reason};
}

// A dialog stays open over its record, with the half of a reason that is in it. Confirmed, it is that record's, whatever
// is in its place in the list by now.
const reasonHalfWritten = inBoth({
  play: async (context) => {
    const {surface, story, scene, reason} = await startPrompt(context);
    story.push(scene.moved);
    await settled(context.canvasElement);
    expect(dialog(surface)).toBeTruthy();
    expect(active()).toBe(reason);
    expect(reason.value).toBe("Because the ti");
    expect(reason.selectionStart).toBe(4);
    await userEvent.click(inDialog(surface, "Complete") ?? inDialog(surface, "Confirm"));
    const {name, context: sent} = story.calls.at(-1);
    expect([name, sent.recordId, sent.values.reason]).toEqual(["invoke", recordOf(context).id, "Because the ti"]);
  },
});
export const ReasonHalfWritten = {...reasonHalfWritten[0]};
export const ReasonHalfWrittenBasic = {...reasonHalfWritten[1]};

// The record is still there and no longer in this list, as when it has left the page that is shown.
const reasonOutOfTheList = inBoth({
  play: async (context) => {
    const {surface, story, reason} = await startPrompt(context);
    const others = modelOf(story).get("/records").filter((row) => row.title !== ROOF).slice(0, 1);
    story.push([{version: "1.0", updateDataModel: {surfaceId: story.surface().id, path: "/records", value: others}}]);
    await settled(context.canvasElement);
    expect(dialog(surface)).toBeTruthy();
    expect((await control(dialog(surface), "row_action_complete_prompt_input_reason")).value).toBe("Because the ti");
    expect(active()).toBe(reason);
    expect(reason.selectionStart).toBe(4);
    await userEvent.keyboard("-");
    expect(modelOf(story).get("/prompt/values/complete/reason")).toBe("Beca-use the ti");
    await userEvent.click(inDialog(surface, "Complete") ?? inDialog(surface, "Confirm"));
    expect(story.calls.at(-1).context.recordId).toBe(recordOf(context).id);
  },
});
export const ReasonOutOfTheList = {...reasonOutOfTheList[0]};
export const ReasonOutOfTheListBasic = {...reasonOutOfTheList[1]};

// What may not be read is taken out of it, and it closes when the record can no longer be acted on.
const reasonForNothing = inBoth({
  play: async (context) => {
    const {surface, story, scene} = await startPrompt(context);
    expect((await control(surface, "row_action_complete_prompt_input_fee")).value).toBe("120.00");
    story.push(scene.sealed);
    await settled(context.canvasElement);
    expect((await control(surface, "row_action_complete_prompt_input_fee")).value).toBe("");
    expect((await control(surface, "row_action_complete_prompt_input_reason")).value).toBe("Because the ti");
    story.push(scene.gone);
    await waitFor(() => expect(dialog(surface)).toBeFalsy());
    await waitFor(() => expect(textOf(surface)).toContain("no longer available"));
  },
});
export const ReasonForNothing = {...reasonForNothing[0]};
export const ReasonForNothingBasic = {...reasonForNothing[1]};

// A confirmation is of the record it was asked about.
export const Confirmation = {
  loaders: [() => load("admin")],
  play: async (context) => {
    const {surface, story, scene} = await begin(context, "list");
    await userEvent.click(await opener(surface, "destroy", 1));
    await waitFor(() => expect(dialog(surface)).toBeTruthy());
    story.push(scene.moved);
    await settled(context.canvasElement);
    expect(dialog(surface)).toBeTruthy();
    await userEvent.click(inDialog(surface, "Destroy") ?? inDialog(surface, "Delete"));
    const {name, context: sent} = story.calls.at(-1);
    expect([name, sent.action, sent.recordId]).toEqual(["invoke", "destroy", recordOf(context).id]);
  },
};

// --- the list ---------------------------------------------------------------

// Words and filters that are not applied yet stay in their controls.
const filtersNotApplied = inBoth({
  play: async (context) => {
    const {surface, story, scene} = await begin(context, "list");
    const search = await control(surface, "query_search_input");
    await type(search, "roo");
    search.setSelectionRange(1, 1);
    modelOf(story).set("/query/filters/state", ["open"]);
    story.push(scene.moved);
    await settled(context.canvasElement);
    expect(textOf(surface)).toContain("Access cards");
    expect(search.value).toBe("roo");
    expect(active()).toBe(search);
    expect(search.selectionStart).toBe(1);
    expect(modelOf(story).get("/query/filters/state")).toEqual(["open"]);
  },
});
export const FiltersNotApplied = {...filtersNotApplied[0]};
export const FiltersNotAppliedBasic = {...filtersNotApplied[1]};

// The focus is on a button of a record, and goes with it when the rows move: a key is never for the record that came
// into its place.
const focusOnARow = inBoth({
  play: async (context) => {
    const {surface, story, scene} = await begin(context, "list");
    (await opener(surface, "start_edit", 1)).focus();
    story.push(scene.moved);
    await settled(context.canvasElement);
    const moved = await opener(surface, "start_edit", 2);
    await waitFor(() => expect(active()).toBe(moved));
  },
});
export const FocusOnARow = {...focusOnARow[0]};
export const FocusOnARowBasic = {...focusOnARow[1]};

// What is typed into a cell of a list, and not saved, goes with its record, and so does the caret.
const cellOfAList = inBoth(
  {
    play: async (context) => {
      const {surface, story, scene} = await begin(context, "list");
      const at = modelOf(story).get("/records").findIndex(({title}) => title === ROOF);
      const cell = await control(surface, "table_cell_title_input", {at});
      await type(cell, "Roof repair and gutters");
      cell.setSelectionRange(4, 4);
      story.push(scene.moved);
      await settled(context.canvasElement);
      const now = modelOf(story).get("/records").findIndex(({id}) => id === story.surface().roof);
      expect(now).toBe(-1);
      const titles = modelOf(story).get("/records").map(({title}) => title);
      expect(titles).toContain("Roof repair and gutters");
      expect(titles).toContain("Access cards");
      const there = await control(surface, "table_cell_title_input", {at: titles.indexOf("Roof repair and gutters")});
      expect(there.value).toBe("Roof repair and gutters");
      await waitFor(() => expect(active()).toBe(there));
      expect(there.selectionStart).toBe(4);
    },
  },
  "cells_",
);
export const CellOfAList = {...cellOfAList[0]};
export const CellOfAListBasic = {...cellOfAList[1]};
