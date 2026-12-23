// A moment in a list of basic components reads as it does in the admin dataGrid.

import test from "node:test";
import assert from "node:assert/strict";

import {momentWords} from "../../priv/js/ash_a2ui_catalog.js";
import {formatDisplayValue} from "../../priv/js/ash_admin_tokens.js";

test("the two catalogs write a moment and a day alike", () => {
  for (const text of [
    "2026-03-02T09:30:00Z",
    "2026-03-02T09:30:00.123456Z",
    "2026-03-02T23:30:00-05:00",
    "2026-03-02T09:30:00",
    "2026-12-31",
    "2026-13-45T10:00:00Z",
  ])
    assert.equal(momentWords(text), formatDisplayValue(text, "datetime"), text);
});

test("what is no date stays as it is written", () => {
  for (const text of ["2026-13-45T10:00:00Z", "2026-13-45"]) assert.equal(momentWords(text), text);
});
