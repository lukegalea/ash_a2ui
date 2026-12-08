// The splitView's focus handling with its element rendered into light DOM,
// as the upstream @a2ui/lit renders custom-catalog elements. See
// admin_split_focus_cases.mjs.

import {admin, mergedCatalog} from "./light_dom_catalogs.mjs";
import {mountHook} from "./harness.mjs";
import {splitFocusCases} from "./admin_split_focus_cases.mjs";

splitFocusCases({mode: "light DOM", admin, mergedCatalog, mountHook});
