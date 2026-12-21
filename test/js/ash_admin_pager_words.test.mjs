// Admin catalog 3.88: a pager's words come from its payload (`strings`), in the reader's language, and are English
// without them. How it looks is in storybook/stories/components/pagination.stories.js.

import test from "node:test";
import assert from "node:assert/strict";

import {adminCatalog} from "./catalogs.mjs";

const {pagerWords, pageWords} = adminCatalog;

const FRENCH = {previous: "Précédent", next: "Suivant", page: "Page %{page}", results: "Résultats", rowsPerPage: "Lignes par page"};

test("a pager's words are the payload's", () => {
  assert.deepEqual(pagerWords({strings: FRENCH}), FRENCH);
  assert.equal(pageWords(pagerWords({strings: FRENCH}), 9), "Page 9");
  assert.equal(pageWords(pagerWords({strings: {page: "%{page}e page"}}), 3), "3e page");
});

test("without words, or with an empty one, a pager is in English", () => {
  const english = {previous: "Previous", next: "Next", page: "Page %{page}", results: "Results", rowsPerPage: "Rows per page"};
  assert.deepEqual(pagerWords({}), english);
  assert.deepEqual(pagerWords(undefined), english);
  assert.deepEqual(pagerWords({strings: {next: "", previous: "Zurück"}}), {...english, previous: "Zurück"});
});
