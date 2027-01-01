/**
 * AshA2ui.Manifest probe — the browser gate for the manifest and the
 * selection attributes the catalogs draw for it. Per recorded case (both
 * catalogs, a translated one, and the admin grid's narrow layout):
 *
 *   - every table's `component_id` names a rendered element, and each of its
 *     rows is found by `data-a2ui-row-id` (one visible element per record);
 *   - every row action renders on exactly the rows its `visible_when` (the
 *     server's `_visible_<action>` verdict) allows, as a control carrying
 *     `data-a2ui-action` whose button's accessible name is the manifest's
 *     `label`, in the row or, past the first ones, in the menu the table's
 *     `<table>.reveal.actions` anchor opens (a menuitem there);
 *   - clicking it dispatches for that row: directly, or (`confirm`) through
 *     a prompt whose inputs are labelled with the `prompt_fields` labels and
 *     found by their `selector`, or
 *     a destructive confirmation, whose confirm button's accessible name is
 *     the manifest's `confirm_label`;
 *   - roles: the admin grid's rows are `row`s of a table named by the
 *     table's `label`; the basic composition has no `row` at all (why the
 *     attributes exist);
 *   - no console errors.
 *
 * And per form, page and wizard case (format 3), every selector the
 * manifest lists is found, after the interaction that draws it:
 *
 *   - a form's `open_selector` holds a button named `open_label`; clicking
 *     it sends the open event, and once the recorded reply is fed every
 *     field's `selector` and label are found, and `submit_selector` holds a
 *     button named `submit_label` that sends `submit_form` (create and
 *     edit);
 *   - a stepped form's steps: each step's `selector` while it is current,
 *     its `next_selector` and `back_selector` holding buttons named
 *     `next_label` and `back_label`, Next sending `wizard_next`, and the
 *     last step's submit;
 *   - a table's `search` input, its label and the control that applies it,
 *     and its `primary_action` on every row, named by `labels` for the
 *     row's `label_from` value;
 *   - the `page_header`, each header action by its `selector` and label,
 *     and each `sections` entry with its nav entry and its fields' labels;
 *   - every `locators` entry is found in at least one case of its catalog,
 *     and its `shadow` flag says whether each element found sits in a
 *     shadow root (true) or the document (false).
 *
 * A selector the manifest lists that is not found fails the probe.
 *
 * Fixtures are recorded wire payloads plus manifests (synthetic data):
 *
 *     MIX_ENV=test mix run priv/js/probe/record_manifest.exs
 *
 * Run:
 *
 *     node priv/js/probe/manifest_probe.mjs [--node-modules DIR] [--port N]
 *
 * `--node-modules` is any tree with @a2ui/lit + @a2ui/web_core 0.15.0 or
 * later and lit 3. Chrome comes from $CHROME, Playwright from
 * $PLAYWRIGHT_NODE_MODULES. Exit code is the verdict.
 */

import {cpSync, mkdirSync, mkdtempSync, rmSync, symlinkSync} from "node:fs";
import {fileURLToPath} from "node:url";
import {dirname, join, resolve} from "node:path";
import {spawn} from "node:child_process";
import {copyPage} from "./import_map.mjs";

const probeDir = dirname(fileURLToPath(import.meta.url));
const repoPrivJs = resolve(probeDir, "..");

const args = process.argv.slice(2);
const arg = (name, fallback) => {
  const index = args.indexOf(`--${name}`);
  return index !== -1 ? args[index + 1] : fallback;
};
const nodeModules = arg("node-modules", join(repoPrivJs, "../../../clinic-demo/assets/node_modules"));
const port = Number(arg("port", "4198"));
const executablePath = process.env.CHROME || "/usr/bin/google-chrome";
const playwrightModule = `${process.env.PLAYWRIGHT_NODE_MODULES ?? `${process.cwd()}/node_modules`}/playwright/index.mjs`;
const {chromium} = await import(playwrightModule);

const results = [];
const failures = [];

async function check(label, fn) {
  try {
    await fn();
    results.push(`ok    ${label}`);
    if (process.env.VERBOSE) console.log(`ok    ${label}`);
  } catch (error) {
    failures.push(`FAIL  ${label}: ${error.message.split("\n")[0]}`);
    if (process.env.VERBOSE) console.log(failures[failures.length - 1]);
  }
}

const expect = (actual, expected, note = "") => {
  const a = JSON.stringify(actual);
  const e = JSON.stringify(expected);
  if (a !== e) throw new Error(`${note} expected ${e}, got ${a}`);
};

async function serve() {
  const root = mkdtempSync(join("/tmp", "manifest-probe-"));
  symlinkSync(nodeModules, join(root, "nm"), "dir");
  symlinkSync(repoPrivJs, join(root, "catalog"), "dir");
  mkdirSync(join(root, "fixtures"), {recursive: true});
  cpSync(join(probeDir, "fixtures"), join(root, "fixtures"), {recursive: true});
  copyPage(probeDir, root, "manifest_probe.html", nodeModules);

  const server = spawn("python3", ["-m", "http.server", String(port), "--bind", "127.0.0.1", "--directory", root], {
    stdio: "ignore",
  });
  const base = `http://127.0.0.1:${port}`;
  for (let attempt = 0; attempt < 40; attempt++) {
    try {
      await fetch(`${base}/manifest_probe.html`, {method: "HEAD"});
      break;
    } catch {
      await new Promise((r) => setTimeout(r, 100));
    }
  }
  return {
    base,
    stop: () => {
      server.kill();
      rmSync(root, {recursive: true, force: true});
    },
  };
}

async function openCase(browser, base, name, viewport = {width: 1280, height: 900}) {
  const page = await browser.newPage({viewport});
  // A missing element fails its check in seconds, not after Playwright's 30.
  page.setDefaultTimeout(3000);
  const errors = [];
  page.on("pageerror", (error) => errors.push(`PAGEERROR: ${error.message.slice(0, 200)}`));
  page.on("console", (message) => {
    if (message.type() === "error") {
      if (message.location()?.url?.includes("favicon")) return;
      errors.push(`CONSOLE: ${message.text().slice(0, 200)}`);
    }
  });
  page.__errors = errors;
  await page.goto(`${base}/manifest_probe.html?payload=${name}`, {waitUntil: "load", timeout: 30000});
  await page.waitForFunction(() => window.__boot?.stage && window.__boot.stage !== "imports-done");
  await page.waitForTimeout(600);
  const stage = await page.evaluate(() => window.__boot);
  if (stage.stage === "error") throw new Error(`boot failed: ${stage.error}`);
  return page;
}

const manifestOf = (page) => page.evaluate(() => window.__manifest);
const rowsOf = (page, path) => page.evaluate((p) => window.__surface.dataModel.get(p) || [], path);
const dispatched = (page) => page.evaluate(() => window.__dispatched.splice(0));
const settle = (page) => page.waitForTimeout(300);

// Feed one of the case's recorded server replies (the probe has no server).
async function reply(page, name) {
  const fed = await page.evaluate((key) => {
    const messages = window.__replies[key];
    if (!messages) return false;
    window.__feed(messages);
    return true;
  }, name);
  if (!fed) throw new Error(`no recorded reply "${name}"`);
  await settle(page);
}

// Where every anchor was found, per catalog and locator name: whether each
// element sits in a shadow root. Checked against `locators` at the end.
const seen = {};
const locatorByAttribute = {};

async function note(page, manifest, name, locator) {
  const roots = await locator.evaluateAll((els) => els.map((el) => el.getRootNode() instanceof ShadowRoot));
  const byName = (seen[manifest.catalog] ??= {});
  const entry = (byName[name] ??= new Set());
  for (const shadow of roots) entry.add(shadow);
  return roots.length;
}

// The visible elements a manifest selector matches, recorded under the
// locator whose attribute the selector's last step names.
async function find(page, manifest, selector) {
  for (const [name, locator] of Object.entries(manifest.locators)) locatorByAttribute[locator.attribute] = name;
  const attribute = [...selector.matchAll(/\[(data-a2ui-[a-z-]+)/g)].pop()?.[1];
  const name = locatorByAttribute[attribute];
  if (!name) throw new Error(`${selector}: no locators entry names ${attribute}`);
  const locator = page.locator(selector).filter({visible: true});
  await note(page, manifest, name, locator);
  return locator;
}

async function expectFound(page, manifest, selector, count = 1) {
  const locator = await find(page, manifest, selector);
  const found = await locator.count();
  if (count === "some" ? found === 0 : found !== count) {
    throw new Error(`${selector}: expected ${count === "some" ? "at least one" : count} visible, found ${found}`);
  }
  return locator;
}

// The control a selector marks holds a button (or link) with this name.
async function expectNamed(locator, label, role = "button") {
  const named = locator.getByRole(role, {name: label, exact: true});
  const self = await locator.first().evaluate((el, want) => el.getAttribute("aria-label") === want || el.textContent.trim() === want, label);
  if ((await named.count()) === 0 && !self) throw new Error(`no ${role} named "${label}"`);
  return (await named.count()) > 0 ? named.first() : locator.first();
}

// The rendered row of `record` in `table`: the element carrying both the
// table's component id and the row id (basic), or a row inside the element
// carrying the component id (admin grid). Playwright's CSS crosses shadow
// roots; only the visible one counts (the admin grid draws a table and a
// card list, one of them hidden by the viewport).
function rowLocator(page, table, id) {
  const cid = JSON.stringify(table.component_id);
  const rid = JSON.stringify(String(id));
  return page
    .locator(`[data-a2ui-id=${cid}][data-a2ui-row-id=${rid}], [data-a2ui-id=${cid}] [data-a2ui-row-id=${rid}]`)
    .filter({visible: true});
}

// The table's "More actions" anchor (`<table>.reveal.actions`), when it has
// one: the row actions after the first ones sit in the menu it opens.
const actionsReveal = (manifest, table) =>
  (manifest.anchors ?? []).find((anchor) => anchor.id === `${table.id}.reveal.actions`);

// Runs `fn(scope)` with `scope` the place `action`'s control is on `rowEl`: the
// row itself, or the row's open "More actions" menu when the control is not in
// the row and the manifest names the anchor that reveals it. The menu is
// closed again after.
async function inRowOrMenu(page, manifest, table, rowEl, action, fn) {
  const inline = rowEl.locator(`[data-a2ui-action=${JSON.stringify(action.ash_action)}]`).filter({visible: true});
  const reveal = actionsReveal(manifest, table);
  const opener = reveal && rowEl.locator(reveal.selector).filter({visible: true});
  if ((await inline.count()) > 0 || !opener || (await opener.count()) === 0) return fn(rowEl, false);

  await opener.first().click();
  await page.waitForTimeout(150);
  try {
    return await fn(rowEl.locator(reveal.revealed_selector), true);
  } finally {
    if ((await rowEl.locator(reveal.revealed_selector).count()) > 0) await page.keyboard.press("Escape");
    await page.waitForTimeout(100);
  }
}

const offered = (row, action) => {
  const slot = row[`_visible_${action.ash_action}`];
  return Array.isArray(slot) ? slot.length > 0 : true;
};

async function checkRowsAndActions(page, caseName, {narrow = false} = {}) {
  const manifest = await manifestOf(page);

  // The format 2 anchors keep their names: record where they were found.
  await check(`${caseName}: the row anchors are where the locators say`, async () => {
    for (const name of ["component", "row_id", "action", "column"]) {
      if (!manifest.locators[name]) continue;
      const found = await note(page, manifest, name, page.locator(`[${manifest.locators[name].attribute}]`));
      if (found === 0) throw new Error(`no ${manifest.locators[name].attribute}`);
      expect(manifest.attributes[name], manifest.locators[name].attribute, `${name} attribute`);
    }
  });

  for (const table of manifest.tables) {
    const rows = await rowsOf(page, table.records_path);
    const actions = manifest.row_actions.filter((action) => action.table === table.id);

    await check(`${caseName}: ${table.id}: every record is one row by data-a2ui-row-id`, async () => {
      if (rows.length === 0) throw new Error("no rows recorded");
      for (const row of rows) expect(await rowLocator(page, table, row.id).count(), 1, `row ${row.id}`);
    });

    await check(`${caseName}: ${table.id}: row actions render where visible_when allows, named by label`, async () => {
      for (const row of rows) {
        const rowEl = rowLocator(page, table, row.id);
        for (const action of actions) {
          const want = offered(row, action) ? 1 : 0;
          await inRowOrMenu(page, manifest, table, rowEl, action, async (scope, menu) => {
            const role = menu ? "menuitem" : "button";
            const control = scope.locator(`[data-a2ui-action=${JSON.stringify(action.ash_action)}]`).filter({visible: true});
            expect(await control.count(), want, `${action.id} control on ${row.id}${menu ? " (in More actions)" : ""}`);
            const named = scope.getByRole(role, {name: action.label, exact: true});
            expect(await named.count(), want, `${action.id} ${role} "${action.label}" on ${row.id}`);
            if (want) {
              expect(await control.getByRole(role, {name: action.label, exact: true}).count(), 1,
                `${action.id}: the attribute marks the labelled ${role}`);
            }
          });
        }
      }
    });

    for (const action of actions) {
      const row = rows.find((candidate) => offered(candidate, action));
      if (!row) {
        await check(`${caseName}: ${action.id}: offered on no row, so no control anywhere`, async () => {
          expect(await page.locator(`[data-a2ui-action=${JSON.stringify(action.ash_action)}]`).filter({visible: true}).count(), 0);
        });
        continue;
      }

      await check(`${caseName}: ${action.id}: clicking it acts on its row (confirm: ${action.confirm})`, async () => {
        await dispatched(page);
        const rowEl = rowLocator(page, table, row.id);
        const inline = rowEl.getByRole("button", {name: action.label, exact: true});
        const reveal = actionsReveal(manifest, table);
        if ((await inline.count()) === 0 && reveal) {
          await rowEl.locator(reveal.selector).filter({visible: true}).first().click();
          await page.waitForTimeout(150);
          await rowEl.locator(reveal.revealed_selector).getByRole("menuitem", {name: action.label, exact: true}).click();
        } else {
          await inline.click();
        }
        await page.waitForTimeout(200);

        if (action.confirm === "prompt") {
          for (const field of action.prompt_fields) {
            const input = page.getByLabel(field.label, {exact: true}).filter({visible: true});
            expect(await input.count(), 1, `prompt input "${field.label}"`);
            if (field.selector) await expectFound(page, manifest, field.selector);
          }
          // The confirm reads as the act does (#395), so it is looked for in the dialog and not on the page behind it.
          await page.getByRole("dialog").getByRole("button", {name: action.confirm_label, exact: true}).filter({visible: true}).click();
          await page.waitForTimeout(200);
        } else if (action.confirm === "destructive") {
          await page.getByRole("button", {name: action.confirm_label, exact: true}).filter({visible: true}).last().click();
          await page.waitForTimeout(200);
        }

        const invoke = (await dispatched(page)).filter((event) => event.name === "invoke");
        expect(invoke.map((event) => [event.context.action, event.context.recordId]), [[action.ash_action, row.id]]);
      });

      // Close a prompt still open (the probe has no server to answer); the
      // dialogs' Cancel is in the reader's language.
      await page.keyboard.press("Escape");
      for (const close of await page.getByRole("button", {name: /^⟦?(Cancel|Close|×)⟧?$/}).filter({visible: true}).all()) {
        await close.click().catch(() => {});
      }
    }

    await check(`${caseName}: ${table.id}: roles`, async () => {
      if (narrow) {
        // The narrow layout is a card list: no visible table, no row role.
        expect(await page.getByRole("table").count(), 0, "visible tables");
        expect(await page.getByRole("row").count(), 0, "visible rows");
      } else if (manifest.catalog === "admin_v1") {
        const grid = page.getByRole("table", {name: table.label, exact: true});
        expect(await grid.count(), 1, `table named "${table.label}"`);
        expect(await grid.getByRole("row").count(), rows.length + 1, "rows + header");
      } else {
        expect(await page.getByRole("row").count(), 0, "basic rows have no row role");
      }
    });
  }

  // A refresh that moves records between positions: each rendered row's
  // data-a2ui-row-id follows its record, not its position.
  for (const table of manifest.tables) {
    await check(`${caseName}: ${table.id}: row ids follow a refresh that reorders the rows`, async () => {
      const rows = await rowsOf(page, table.records_path);
      if (rows.length < 2) return;
      await page.evaluate(
        ({path, value}) => {
          const surface = window.__surface;
          window.__feed([
            {version: "1.0", updateDataModel: {surfaceId: surface.id, path, value}},
          ]);
        },
        {path: table.records_path, value: [...rows].reverse()},
      );
      await page.waitForTimeout(300);
      const first = table.columns[0].name;
      for (const row of rows) {
        const rowEl = rowLocator(page, table, row.id);
        expect(await rowEl.count(), 1, `row ${row.id}`);
        const text = await rowEl.evaluate((el) => {
          // Text across shadow roots: innerText stops at a custom element's root.
          const walk = (node) =>
            node.nodeType === Node.TEXT_NODE
              ? node.textContent
              : [...(node.shadowRoot ? [node.shadowRoot] : []), ...node.childNodes].map(walk).join(" ");
          return walk(el);
        });
        if (!text.includes(String(row[first]))) throw new Error(`row ${row.id} shows "${text}", not ${row[first]}`);
      }
    });
  }

  await check(`${caseName}: no console errors`, async () => expect(page.__errors, []));
}

async function checkFields(page, manifest, form, fields, label) {
  for (const field of form.fields.filter((candidate) => fields.includes(candidate.name))) {
    await expectFound(page, manifest, field.selector);
    const labelled = page.getByLabel(field.label, {exact: true}).filter({visible: true});
    if ((await labelled.count()) === 0) throw new Error(`${label}: no input labelled "${field.label}"`);
  }
}

async function checkSubmit(page, manifest, form) {
  const submit = await expectFound(page, manifest, form.submit_selector);
  await dispatched(page);
  await (await expectNamed(submit, form.submit_label)).click();
  await settle(page);
  expect((await dispatched(page)).map((event) => event.name), ["submit_form"], "submit");
}

async function openForm(page, manifest, form) {
  const opener = await expectFound(page, manifest, form.open_selector, "some");
  await dispatched(page);
  await (await expectNamed(opener.first(), form.open_label)).click();
  await settle(page);
  const event = form.mode === "create" ? "start_create" : "start_edit";
  expect((await dispatched(page)).map((sent) => sent.name), [event], "open");
  await reply(page, event);
}

async function checkForms(page, caseName) {
  const manifest = await manifestOf(page);
  if (manifest.forms.length === 0) throw new Error("the case has no forms");

  for (const form of manifest.forms) {
    await check(`${caseName}: ${form.id}: opened by "${form.open_label}", fields and submit found`, async () => {
      await openForm(page, manifest, form);

      if (form.steps.length === 0) {
        await checkFields(page, manifest, form, form.fields.map((field) => field.name), form.id);
        await checkSubmit(page, manifest, form);
        return;
      }

      for (const [index, step] of form.steps.entries()) {
        const current = await expectFound(page, manifest, step.selector);
        const heading = await current.evaluate((el) => el.textContent);
        if (!heading.includes(step.title)) throw new Error(`${step.id}: no "${step.title}" heading`);
        await checkFields(page, manifest, form, step.fields, step.id);
        for (const other of form.steps.filter((candidate) => candidate !== step)) {
          expect(await page.locator(other.selector).filter({visible: true}).count(), 0, `${other.id} hidden on ${step.id}`);
        }
        if (step.back_selector) await expectNamed(await expectFound(page, manifest, step.back_selector), step.back_label);

        if (step.next_selector) {
          const next = await expectNamed(await expectFound(page, manifest, step.next_selector), step.next_label);
          await dispatched(page);
          await next.click();
          await settle(page);
          expect((await dispatched(page)).map((event) => [event.name, event.context.index]), [["wizard_next", index]], "next");
          await reply(page, `wizard_next_${index}`);
        } else {
          await checkSubmit(page, manifest, form);
        }
      }
    });
  }
}

async function checkTableExtras(page, caseName) {
  const manifest = await manifestOf(page);

  for (const table of manifest.tables) {
    if (table.search) {
      await check(`${caseName}: ${table.id}: search found by its selector and label`, async () => {
        await expectFound(page, manifest, table.search.selector);
        expect(await page.getByLabel(table.search.label, {exact: true}).filter({visible: true}).count(), 1, "search label");
      });
    }

    if (table.search?.apply_selector) {
      await check(`${caseName}: ${table.id}: the control that applies the search found by its selector`, async () => {
        await expectFound(page, manifest, table.search.apply_selector);
      });
    }

    if (table.primary_action) {
      await check(`${caseName}: ${table.id}: the primary action is on every row, named per label_from`, async () => {
        const action = table.primary_action;
        const rows = await rowsOf(page, table.records_path);
        if (rows.length === 0) throw new Error("no rows recorded");
        await find(page, manifest, action.selector);
        for (const row of rows) {
          const value = row._values?.[action.label_from];
          const label = action.labels.find((entry) => entry.value === value)?.label ?? action.label;
          const control = rowLocator(page, table, row.id).locator(action.selector);
          await note(page, manifest, "primary_action", control);
          expect(await control.count(), 1, `primary action on ${row.id}`);
          await expectNamed(control, label);
        }
      });
    }
  }
}

async function checkPage(page, caseName) {
  const manifest = await manifestOf(page);
  const header = manifest.page_header;

  await check(`${caseName}: page header and its actions found by selector and label`, async () => {
    if (!header) throw new Error("no page_header");
    await expectFound(page, manifest, header.selector);
    for (const action of header.actions) {
      const control = await expectFound(page, manifest, action.selector);
      await expectNamed(control, action.label, action.href_field ? "link" : "button");
    }
    if (!header.actions.some((action) => action.name === header.primary_action)) throw new Error("primary_action is not an action");
  });

  await check(`${caseName}: sections found by selector, named in the nav, with their fields`, async () => {
    if (manifest.sections.length === 0) throw new Error("no sections");
    for (const section of manifest.sections) {
      const element = await expectFound(page, manifest, section.selector);
      const text = await element.evaluate((el) => {
        const walk = (node) =>
          node.nodeType === Node.TEXT_NODE
            ? node.textContent
            : [...(node.shadowRoot ? [node.shadowRoot] : []), ...node.childNodes].map(walk).join(" ");
        return walk(el);
      });
      for (const field of section.fields) {
        if (!text.includes(field.label)) throw new Error(`${section.id}: no "${field.label}"`);
      }
      const entry = page.getByRole("link", {name: section.label, exact: true}).or(page.getByRole("button", {name: section.label, exact: true}));
      if ((await entry.filter({visible: true}).count()) === 0) throw new Error(`no nav entry "${section.label}"`);
    }
  });
}

async function checkLocators(manifests) {
  for (const manifest of manifests) {
    await check(`${manifest.catalog}: every locator is found, in a shadow root exactly when it says`, async () => {
      for (const [name, locator] of Object.entries(manifest.locators)) {
        const roots = seen[manifest.catalog]?.[name];
        if (!roots || roots.size === 0) throw new Error(`${name} (${locator.attribute}) never found`);
        expect([...roots], [locator.shadow], `${name} shadow`);
      }
    });
  }
}

async function main() {
  const {base, stop} = await serve();
  const browser = await chromium.launch({executablePath});

  try {
    for (const name of [
      "manifest_tasks_admin",
      "manifest_tasks_admin_pseudo",
      "manifest_tasks_basic",
      "manifest_referrals_admin",
      "manifest_referrals_basic",
    ]) {
      const page = await openCase(browser, base, name);
      await checkRowsAndActions(page, name);
      await page.close();
    }

    const lastManifest = {};

    for (const name of ["manifest_notes_admin", "manifest_notes_admin_pseudo", "manifest_notes_basic"]) {
      const page = await openCase(browser, base, name);
      lastManifest[(await manifestOf(page)).catalog] = await manifestOf(page);
      await checkTableExtras(page, name);
      await checkForms(page, name);
      await check(`${name}: no console errors`, async () => expect(page.__errors, []));
      await page.close();
    }

    for (const name of ["manifest_enrollments_admin", "manifest_enrollments_basic"]) {
      const page = await openCase(browser, base, name);
      const manifest = await manifestOf(page);
      // The stepped create form; its edit form draws the same steps.
      manifest.forms = manifest.forms.filter((form) => form.mode === "create");
      await page.evaluate((m) => (window.__manifest = m), manifest);
      await checkForms(page, name);
      await check(`${name}: no console errors`, async () => expect(page.__errors, []));
      await page.close();
    }

    for (const name of ["manifest_dossier_admin", "manifest_dossier_admin_pseudo"]) {
      const page = await openCase(browser, base, name);
      await checkPage(page, name);
      await check(`${name}: no console errors`, async () => expect(page.__errors, []));
      await page.close();
    }

    await checkLocators(Object.values(lastManifest));

    // The admin grid's narrow layout: cards, not table rows.
    const narrow = await openCase(browser, base, "manifest_referrals_admin", {width: 420, height: 900});
    await check("manifest_referrals_admin (narrow): the table is hidden, so tr finds no visible row", async () => {
      expect(await narrow.locator("tr[data-a2ui-row-id]").filter({visible: true}).count(), 0);
    });
    await checkRowsAndActions(narrow, "manifest_referrals_admin (narrow)", {narrow: true});
    await narrow.close();
  } finally {
    await browser.close();
    stop();
  }

  for (const line of results) console.log(line);
  for (const line of failures) console.log(line);
  console.log(`\n${results.length} passed, ${failures.length} failed`);
  process.exit(failures.length === 0 ? 0 : 1);
}

await main();
