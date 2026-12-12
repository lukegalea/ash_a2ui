// Whole surfaces as the encoder sent them: the wire payloads the browser probes replay, recorded from the test
// resources by `priv/js/probe/record_*.exs`.

import {fn} from "storybook/test";

import {drawn, renderMessages} from "../../support/surface.js";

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
export const Diagram = {loaders: [() => load("diagram_admin")]};
export const ReviewWithDocument = {loaders: [() => load("document_admin")]};
export const SearchAndFilters = {loaders: [() => load("hub_admin")]};
export const NoResults = {loaders: [() => load("hub_admin_no_results")]};
export const Dossier = {loaders: [() => load("manifest_dossier_admin")]};
export const Notes = {loaders: [() => load("manifest_notes_admin")]};
export const PseudoLocale = {loaders: [() => load("manifest_notes_admin_pseudo")]};
export const Swimlanes = {loaders: [() => load("swimlanes_admin")]};
export const BasicFallback = {loaders: [() => load("manifest_notes_basic")]};
