import {expect, waitFor} from "storybook/test";

import {at, componentMeta, deepElements, drawn, find, textOf} from "../../support/surface.js";

export default {title: "Catalog/editableDocument", ...componentMeta("editableDocument", {parameters: {wrap: "page"}})};

const PROPS = {
  label: "Maintenance agreement",
  hint: "Click any highlighted or underlined value to edit it.",
  document: at("/document/agreement"),
  draft: at("/ui/document/agreement"),
  check: at("/ui/document_check/agreement"),
  submitLabel: "Generate",
  pendingStatus: "%{count} pending review",
  pendingStatusOne: "1 pending review",
  confirmLabel: "Mark as reviewed",
  removeRowLabel: "Remove row",
  checkAction: {action: "document_check", context: {document: "agreement", draft: at("/ui/document/agreement")}},
  submitAction: {action: "document_submit", context: {document: "agreement", draft: at("/ui/document/agreement")}},
};

const DOCUMENT = {
  blocks: [
    {kind: "title", runs: [{text: "Maintenance agreement"}]},
    {
      kind: "paragraph",
      runs: [
        {text: "This agreement is made on "},
        {field: "starts_on"},
        {text: " with "},
        {field: "client"},
        {text: " until "},
        {field: "ends_on"},
        {text: "."},
      ],
    },
    {
      kind: "paragraph",
      runs: [
        {text: "It renews by "},
        {field: "renewal"},
        {text: " with "},
        {field: "notice_days"},
        {text: " days' notice, for a fee of "},
        {field: "fee"},
        {text: "."},
      ],
    },
    {kind: "page_break"},
    {kind: "heading", runs: [{text: "Schedule A"}]},
    {kind: "rows", field: "lines"},
  ],
  error: "",
  fields: {
    starts_on: {kind: "date", label: "Start date", options: [], source: "From the request"},
    client: {kind: "text", label: "Client", options: [], source: "From the request"},
    ends_on: {kind: "date", label: "Ends on", options: [], source: ""},
    renewal: {kind: "choice", label: "Renewal", options: ["Renew", "Extend", "End"], source: "From the request"},
    notice_days: {kind: "number", label: "Notice period", options: [], source: ""},
    fee: {kind: "money", label: "Fee", options: [], source: ""},
  },
  rows: {
    lines: {
      addLabel: "Add line",
      addable: true,
      columns: [
        {field: "site", kind: "text", label: "Site"},
        {field: "service", kind: "text", label: "Service"},
        {field: "price", kind: "number", label: "Price"},
      ],
      label: "Lines",
      source: "From the quote",
      total: "price",
      totalLabel: "Total contract value",
      totalNote: "",
    },
  },
};

const cell = (text, state = "filled") => ({text, state});
const row = (key, site, service, price, state = "filled") => ({
  key,
  cells: {site: cell(site, state), service: cell(service, state), price: cell(price, state)},
});

const VALUES = {
  starts_on: cell("Nov 15, 2026"),
  client: cell("Westfield Tenants Association"),
  ends_on: cell("Apr 15, 2027", "typed"),
  renewal: cell("", "missing"),
  notice_days: cell("", "empty"),
  fee: cell("", "empty"),
};

const LINES = [row("r0", "Riverside", "Snow removal", "5,000"), row("r1", "Plaza", "Salt", "850.50")];

const model = ({document = {}, values = {}, lines = LINES, errors = {}, rowErrors = {}, total = "5,850.50"} = {}) => ({
  document: {agreement: {...DOCUMENT, ...document}},
  ui: {
    document: {agreement: {values: {...VALUES, ...values}, rows: {lines}}},
    document_check: {agreement: {errors, rowErrors: {lines: rowErrors}, totals: {lines: total}}},
  },
});

const reviewed = (values) => Object.fromEntries(Object.entries(values).map(([key, value]) => [key, value.state === "filled" || value.state === "missing" ? {...value, state: "reviewed"} : value]));

const READY = model({
  values: {...reviewed(VALUES), renewal: cell("Renew", "typed"), notice_days: cell("30", "typed"), fee: cell("1,200.00", "typed")},
  lines: LINES.map((line) => ({...line, cells: reviewed(line.cells)})),
});

const button = (root, label) =>
  deepElements(root).find((element) => element.matches("[data-am-button]") && textOf(element).includes(label));

/** Values by state: filled and missing wait for review, typed and empty do not. Two pages and a table with a total. */
export const Review = {args: PROPS, parameters: {data: model()}};

/** Nothing waits: no pending tag, and the submit is ready. */
export const AllReviewed = {args: PROPS, parameters: {data: READY}};

/** The server's messages sit at the values and cells it refused. */
export const CheckErrors = {
  args: PROPS,
  parameters: {
    data: model({
      values: {notice_days: cell("soon", "typed"), fee: cell("lots", "typed")},
      errors: {notice_days: "is not a number", fee: "is not an amount"},
      rowErrors: [{}, {price: "is not a number"}],
      total: "",
    }),
  },
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await waitFor(() => expect(textOf(surface)).toContain("is not a number"));
    await expect(textOf(surface)).toContain("is not an amount");
  },
};

/** The document could not be built, so its message is drawn in its place. */
export const TemplateError = {
  args: PROPS,
  parameters: {data: model({document: {error: "The template for this agreement could not be read."}})},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await expect(textOf(surface)).toContain("The template for this agreement could not be read.");
  },
};

/** With submitWhilePending false the submit stays disabled while any value waits. */
export const SubmitBlocked = {
  args: {...PROPS, submitWhilePending: false, firstPendingLabel: "Go to the first value waiting"},
  parameters: {data: model()},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await expect(button(surface, "Generate")).toBeDisabled();
  },
};

/** A person edits a value where it sits: the text is kept as typed and the server is asked to check it. */
export const EditValue = {
  args: PROPS,
  parameters: {data: model()},
  play: async ({canvasElement, args}) => {
    const surface = await drawn(canvasElement);
    const hole = await find(surface, "[data-a2ui-hole='field:client']");
    hole.querySelector("[data-a2ui-hole-value]").click();
    const input = await waitFor(() => {
      const found = hole.querySelector("input");
      expect(found).toBeTruthy();
      return found;
    });
    input.value = "Lakeside Tenants Association";
    input.dispatchEvent(new KeyboardEvent("keydown", {key: "Enter", bubbles: true}));
    await waitFor(() => expect(textOf(hole)).toContain("Lakeside Tenants Association"));
    await expect(hole).toHaveAttribute("data-state", "typed");
    await waitFor(() =>
      expect(args.onAction).toHaveBeenCalledWith(
        expect.objectContaining({name: "document_check", context: expect.objectContaining({document: "agreement"})}),
      ),
    );
  },
};

/** The submit sends the drafts as they stand. */
export const Submit = {
  args: PROPS,
  parameters: {data: READY},
  play: async ({canvasElement, args}) => {
    const surface = await drawn(canvasElement);
    button(surface, "Generate").click();
    await waitFor(() => expect(args.onAction).toHaveBeenCalledWith(expect.objectContaining({name: "document_submit"})));
  },
};

/** Values still wait, so the submit asks first and sends nothing until the person confirms. */
export const ConfirmPending = {
  args: {
    ...PROPS,
    confirmPending: {
      title: "Generate with %{count} values not reviewed?",
      titleOne: "Generate with 1 value not reviewed?",
      body: "%{count} values still wait for review.",
      confirmLabel: "Generate anyway",
      cancelLabel: "Cancel",
    },
  },
  parameters: {data: model()},
  play: async ({canvasElement, args}) => {
    const surface = await drawn(canvasElement);
    button(surface, "Generate").click();
    const dialog = await find(surface, "ash-admin-confirm-dialog");
    await waitFor(() => expect(textOf(dialog)).toContain("values not reviewed"));
    await expect(args.onAction).not.toHaveBeenCalledWith(expect.objectContaining({name: "document_submit"}));
    button(dialog.renderRoot, "Generate anyway").click();
    await waitFor(() =>
      expect(args.onAction).toHaveBeenCalledWith(
        expect.objectContaining({name: "document_submit", context: expect.objectContaining({confirmed: true})}),
      ),
    );
  },
};

/** 3.107: the rows count as one value waiting (`pendingAsOne`): the status and the confirmation say 4, not 9. */
export const RowsCountAsOne = {
  args: {
    ...PROPS,
    pendingAsOne: ["lines"],
    confirmPending: {
      title: "Generate with %{count} values not reviewed?",
      titleOne: "Generate with 1 value not reviewed?",
      confirmLabel: "Generate anyway",
      cancelLabel: "Cancel",
    },
  },
  parameters: {data: model()},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await waitFor(() => expect(textOf(surface)).toContain("4 pending review"));
    button(surface, "Generate").click();
    const dialog = await find(surface, "ash-admin-confirm-dialog");
    await waitFor(() => expect(textOf(dialog)).toContain("Generate with 4 values not reviewed?"));
  },
};

export const LongText = {
  args: {
    ...PROPS,
    label: "Maintenance agreement for the shared grounds, walkways and car parks of every building in the estate",
    hint:
      "Click any highlighted or underlined value to edit it. A value you leave as it is counts as reviewed once " +
      "you mark it, and the server checks every value again when you generate the agreement.",
  },
  parameters: {
    data: model({
      document: {
        fields: {
          ...DOCUMENT.fields,
          client: {kind: "text", label: "Client as named on the signed request form", options: [], source: "From the request"},
        },
      },
      values: {
        client: cell("Westfield and District Tenants and Residents Association, referencereferencereference-0000000000000001042"),
      },
      lines: [
        row("r0", "Riverside north car park and the connecting covered walkway", "Snow removal and gritting of every path", "5,000"),
        row("r1", "Plaza-averyveryveryverylongunbrokensitenamewithoutanyspaces-0000042", "Salt", "850.50"),
      ],
    }),
  },
};

export const Narrow = {args: PROPS, parameters: {data: model(), width: 360}};
