// The shell's launcher while it looks a typed reference up, and what it says of it. The server draws the shell
// (`AshA2ui.Shell.Component`), so a story is the HTML that it drew, recorded by `priv/js/probe/record_shell.exs`. The
// keys, and what a person's typing does, are in test/live/shell_test.exs.

import {expect} from "storybook/test";

import states from "../../../priv/js/probe/fixtures/shell.json";

const draw = (html, width) => {
  const host = document.createElement("div");
  // The shell covers the window. A frame that is a containing block stands in for one.
  host.style.cssText = `position:relative;transform:translate(0);height:640px;${width ? `width:${width}px` : ""}`;
  host.innerHTML = html;
  return host;
};

const story = (state, {width, says = [], never = []} = {}) => ({
  render: () => draw(states[state], width),
  play: async ({canvasElement}) => {
    const dialog = canvasElement.querySelector("[role=dialog]");
    for (const text of says) await expect(dialog).toHaveTextContent(text);
    for (const text of never) await expect(dialog).not.toHaveTextContent(text);
    // Nothing is wider than the dialog, a label of any length included.
    for (const row of dialog.querySelectorAll("li, [role=status], [role=alert]"))
      await expect(row.scrollWidth).toBeLessThanOrEqual(row.clientWidth + 1);
  },
});

export default {title: "Surfaces/Shell records"};

export const AtRest = story("at_rest", {says: ["Calendar"]});
export const Looking = story("looking", {says: ["Looking for records"], never: ["No record"]});
/** Records with one reference are told apart by their own names. One has none, and is listed by what was typed. */
export const Found = story("found", {says: ["Laundry, east wing", "Tenders · matched on Number", "4 records found."]});
/** The records follow the surfaces, so that their coming moves no row. Here the highlight is on the record. */
export const FoundBesideSurfaces = story("found_beside_surfaces", {says: ["What was agreed", "1 record found."]});
export const MoreThanListed = story("more_than_listed", {says: ["There are more records. The first 5 are listed."]});
export const NothingFound = story("nothing_found", {says: ["No record found."]});
export const NotSearched = story("not_searched", {says: ["Could not search Contracts."], never: ["No record"]});
export const FoundAndNotSearched = story("found_and_not_searched", {
  says: ["Laundry for three sites", "1 record found.", "Could not search Contracts."],
});
export const Unavailable = story("unavailable", {says: ["Records could not be searched."], never: ["No record"]});
export const FoundNarrow = story("found", {width: 360, says: ["Laundry, east wing"]});
export const NotSearchedNarrow = story("found_and_not_searched", {width: 360, says: ["Could not search Contracts."]});
