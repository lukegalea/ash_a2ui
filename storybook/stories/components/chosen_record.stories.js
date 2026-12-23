import {expect, waitFor} from "storybook/test";

import {at, basic, componentMeta, createSurface, deepElements, drawn, find, renderMessages, textOf} from "../../support/surface.js";

const RECORD = {id: "r1", title: "Moving house", reason: null};
const field = (id, label) => ({id, component: "fieldDisplay", label, value: at(`/detail/request/${id}`)});
/** A record as it is sent, with what it is called. */
const called = (name, record = RECORD) => ({...record, _record_name: name});
/** What the surface holds: the record that was read, and the id that is chosen. */
const holding = (detail, value = "") => ({data: {detail: {request: detail}, context: {request: {value}}}});

export default {
  title: "Catalog/chosenRecord",
  ...componentMeta("chosenRecord", {
    parameters: {
      wrap: "page",
      children: [
        basic("fields", "Column", {children: ["title", "reason"]}),
        field("title", "Title"),
        field("reason", "Reason"),
      ],
    },
  }),
};

const args = {
  record: at("/detail/request"),
  chosen: at("/context/request/value"),
  name: at("/detail/request/_record_name"),
  child: "fields",
  strings: {
    none: "Choose a request to see it here.",
    unread: "What is chosen could not be read.",
    shown: "%{record} is shown.",
    unnamed: "What is chosen is shown.",
  },
};

const fields = (surface) => deepElements(surface).filter((element) => element.localName === "ash-admin-field-display");
/** The card says `words` in its live region, which is seen only without a record, and has `count` fields. */
const says = async (surface, state, words, count) => {
  await waitFor(async () => {
    const line = await find(surface, "[data-a2ui-chosen-record]");
    expect(line.getAttribute("data-a2ui-chosen-record")).toBe(state);
    expect(line.getAttribute("role")).toBe("status");
    expect(textOf(line)).toBe(words);
    expect(line.getBoundingClientRect().width > 2).toBe(count === 0);
    expect(fields(surface)).toHaveLength(count);
  });
};
const story = (parameters, ...expected) => ({
  args,
  parameters,
  play: async ({canvasElement}) => says(await drawn(canvasElement), ...expected),
});

export const NothingChosen = story(holding({}), "none", "Choose a request to see it here.", 0);
export const Unread = story(holding({}, "r1"), "unread", "What is chosen could not be read.", 0);
export const Narrow = story({...holding({}), width: 360}, "none", "Choose a request to see it here.", 0);
// A record without a value for a field draws it as ever.
export const Shown = story(holding(called("Moving house"), "r1"), "shown", "Moving house is shown.", 2);
export const ShownWithoutAName = story(holding(called("", {...RECORD, title: null}), "r1"), "shown", "What is chosen is shown.", 2);
// A name is drawn as it is, also one that reads as a pattern of a replacement.
export const ShownWithAnOddName = story(holding(called("$& <b>%{record}</b>"), "r1"), "shown", "$& <b>%{record}</b> is shown.", 2);

// The line that a screen reader listens to is the same element before, during and after.
export const ChosenAndCleared = {
  args,
  parameters: holding({}),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const holds = (detail, value) =>
      canvasElement.firstElementChild.story.feed(
        Object.entries({"/detail/request": detail, "/context/request": {value}}).map(([path, value]) => ({
          version: "1.0",
          updateDataModel: {surfaceId: "story", path, value},
        })),
      );
    const line = await find(surface, "[data-a2ui-chosen-record]");
    await says(surface, "none", "Choose a request to see it here.", 0);
    holds(called("Moving house"), "r1");
    await says(surface, "shown", "Moving house is shown.", 2);
    holds(called("Study leave", {...RECORD, id: "r2", title: "Study leave"}), "r2");
    await says(surface, "shown", "Study leave is shown.", 2);
    holds({}, "");
    await says(surface, "none", "Choose a request to see it here.", 0);
    expect(await find(surface, "[data-a2ui-chosen-record]")).toBe(line);
  },
};

// Three cards of one record: each has its words to see while there is none, and the choice is said by one of them, the
// first that is in view.
const CARDS = ["first", "second", "third"];
const none = (name) => `Nothing in the ${name} card.`;
export const SeveralOfOneRecord = {
  render: ({onAction}) =>
    renderMessages(
      createSurface(
        [
          {id: "root", component: "entityPage", title: "Case", children: CARDS.map((name) => `${name}_card`)},
          ...CARDS.flatMap((name) => [
            {...args, id: `${name}_card`, component: "chosenRecord", child: `${name}_field`, strings: {...args.strings, none: none(name)}},
            {...field("title", "Title"), id: `${name}_field`},
          ]),
        ],
        holding({}).data,
      ),
      {onAction},
    ),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const cards = () => deepElements(surface).filter((element) => element.localName === "ash-admin-chosen-record");
    const lines = (selector) => deepElements(surface).filter((element) => element.matches(selector)).map(textOf);
    const holds = (detail) =>
      canvasElement.firstElementChild.story.feed([
        {version: "1.0", updateDataModel: {surfaceId: "story", path: "/detail/request", value: detail}},
      ]);
    const says = (seen, said) =>
      waitFor(() => {
        expect(lines("[data-a2ui-chosen-record]")).toEqual(seen);
        expect(lines("[role=status][data-a2ui-chosen-record]")).toEqual(said);
      });

    await says(CARDS.map(none), [none("first")]);
    holds(called("Moving house"));
    await says(["Moving house is shown.", "", ""], ["Moving house is shown."]);
    expect(fields(surface)).toHaveLength(3);
    holds({});
    await says(CARDS.map(none), [none("first")]);

    // In a column that is not in view nothing is heard.
    cards()[0].style.display = "none";
    holds(called("Study leave"));
    await says(["", "Study leave is shown.", ""], ["Study leave is shown."]);
  },
};
