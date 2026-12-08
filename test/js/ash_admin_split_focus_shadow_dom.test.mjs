// The splitView's focus handling with its element rendered into shadow DOM
// (this repository's rendering). See admin_split_focus_cases.mjs.

import {admin, mergedCatalog} from "./catalogs.mjs";
import {mountHook} from "./harness.mjs";
import {splitFocusCases} from "./admin_split_focus_cases.mjs";

splitFocusCases({mode: "shadow DOM", admin, mergedCatalog, mountHook});
