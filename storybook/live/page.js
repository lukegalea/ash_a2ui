// The script of the page in test/live/page.exs: the hook and the catalogs as a host wires them, with what the
// stories use for the rest.

import {Catalog, MessageProcessor} from "@a2ui/web_core";

import {Socket} from "../../deps/phoenix/priv/static/phoenix.mjs";
import {LiveSocket} from "../../deps/phoenix_live_view/priv/static/phoenix_live_view.esm.js";
import {AshA2ui, configureAshA2ui} from "../../priv/js/ash_a2ui_hook.js";
import {AshA2uiShell} from "../../priv/js/ash_a2ui_shell_hook.js";
import "../../priv/js/ash_a2ui_theme.css";
import {adminCatalog, ashCatalog} from "../support/runtime.js";

configureAshA2ui({MessageProcessor, Catalog, catalogs: [ashCatalog, adminCatalog]});

const token = document.querySelector("meta[name=csrf-token]").content;
window.liveSocket = new LiveSocket("/live", Socket, {hooks: {AshA2ui, AshA2uiShell}, params: {_csrf_token: token}});
window.liveSocket.connect();

// What the shell of /shell opened, for its test.
window.opened = [];
window.addEventListener("phx:opened", ({detail}) => window.opened.push(detail));
