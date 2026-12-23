// Admin catalog 3.78: which press is the key of an act, and which is somebody else's.

import test from "node:test";
import assert from "node:assert/strict";

import {keyOf, letterOf, takesLetters} from "../../priv/js/ash_admin_keys.js";

const pressed = (init) => letterOf({key: "v", code: "KeyV", ...init});

test("a letter alone is a key, whatever the keyboard and Caps Lock make of it", () => {
  assert.equal(pressed({}), "v");
  assert.equal(pressed({key: "V"}), "v");
  // Cyrillic and Greek, where V is.
  assert.equal(pressed({key: "\u043c"}), "v");
  assert.equal(pressed({key: "\u03c9"}), "v");
  // On a French keyboard the key that says A is where Q is elsewhere.
  assert.equal(pressed({key: "a", code: "KeyQ"}), "a");
});

test("anything else is not", () => {
  for (const init of [
    {ctrlKey: true},
    {altKey: true},
    {metaKey: true},
    {shiftKey: true, key: "V"},
    {repeat: true},
    {isComposing: true},
    {defaultPrevented: true},
    {key: "Enter", code: "Enter"},
    {key: "1", code: "Digit1"},
    {key: "Dead"},
    {key: "\u00e9"},
    {key: undefined, code: undefined},
  ])
    assert.equal(pressed(init), null, JSON.stringify(init));
});

const element = (localName, {type, role = null, editable = false} = {}) => ({localName, type, isContentEditable: editable, getAttribute: (name) => (name === "role" ? role : null)});

test("what takes letters itself keeps them, and so does everything in it", () => {
  for (const each of [
    element("input", {type: "text"}),
    element("input", {type: "search"}),
    element("input", {type: "date"}),
    element("textarea"),
    element("select"),
    element("div", {editable: true}),
    ...["textbox", "searchbox", "combobox", "listbox", "menu", "tree", "spinbutton", "application"].map((role) => element("div", {role})),
  ])
    assert.equal(takesLetters([element("span"), each, element("main")]), true, JSON.stringify(each));
  for (const each of [element("button"), element("a"), element("tr"), element("td", {role: "gridcell"}), element("input", {type: "checkbox"})])
    assert.equal(takesLetters([each, {}, element("main")]), false, JSON.stringify(each));
});

test("a key that the server did not send as one letter is none", () => {
  for (const key of [undefined, null, "", "V", "vv", "1", "ctrl+v", 7, ["v"]]) assert.equal(keyOf({key}), null);
  assert.equal(keyOf({key: "v"}), "v");
  assert.equal(keyOf(undefined), null);
});
