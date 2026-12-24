import {expect} from "storybook/test";

import {ashAction, at, basic, componentMeta, deepElements, drawn, find, textOf} from "../../support/surface.js";

// An action bar sits in a panel that is open for create or edit.
const edit = [
  {component: "entityPage", title: "Case"},
  {component: "recordPanel", mode: "edit", title: "Edit case 1042", recordId: "case-1042"},
];

export default {title: "Catalog/actionBar", ...componentMeta("actionBar", {parameters: {wrap: edit}})};

const submit = ashAction("submit_form", {values: at("/form"), recordId: at("/form/id")});

/** A secondary button: a basic Button over a Text. */
const secondary = (id, label, action, variant) => [
  basic(`${id}_button`, "Button", {child: `${id}_text`, action: ashAction(action), ...(variant ? {variant} : {})}),
  basic(`${id}_text`, "Text", {text: label}),
];

const cancel = secondary("cancel", "Cancel", "cancel_record_task");
const data = {form: {id: "case-1042", title: "Annual review"}};

export const Plain = {
  args: {primaryLabel: "Save case", busy: false, action: submit, children: ["cancel_button"]},
  parameters: {children: cancel, data},
};

/** The primary button sends submit_form, and is busy until the server answers. */
export const Submit = {
  args: Plain.args,
  parameters: Plain.parameters,
  play: async ({canvasElement, args}) => {
    const surface = await drawn(canvasElement);
    const save = await find(surface, "[data-a2ui-action=submit_form] button");
    await expect(save).toBeEnabled();
    save.click();
    await expect(args.onAction).toHaveBeenCalledWith(expect.objectContaining({name: "submit_form"}));
    await expect(save).toBeDisabled();
    await expect(save).toHaveAttribute("aria-busy", "true");
  },
};

export const Destructive = {
  args: {primaryLabel: "Delete case", destructive: true, busy: false, action: ashAction("submit_form", {recordId: at("/form/id")}), children: ["cancel_button"]},
  parameters: {children: cancel, data},
};

/** The bound label is empty, so there is no primary button. A view panel keeps only its way out. */
export const PrimaryHidden = {
  args: {primaryLabel: at("/ui/panel/primary_label"), busy: false, action: submit, children: ["close_button"]},
  parameters: {
    wrap: "panel",
    children: secondary("close", "Close", "cancel_record_task"),
    data: {...data, ui: {panel: {primary_label: ""}}},
  },
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await expect(textOf(surface)).toContain("Close");
    await expect(deepElements(surface).find((element) => element.matches("[data-a2ui-action=submit_form]"))).toBeUndefined();
  },
};

export const Busy = {
  args: {...Plain.args, busy: true},
  parameters: Plain.parameters,
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const save = await find(surface, "[data-a2ui-action=submit_form] button");
    await expect(save).toBeDisabled();
  },
};

/** Secondary buttons follow the primary one, in the order the encoder listed them. */
export const SeveralSecondaries = {
  args: {primaryLabel: "Save and close", busy: false, action: submit, children: ["draft_button", "preview_button", "cancel_button"]},
  parameters: {
    children: [...secondary("draft", "Save draft", "save_draft"), ...secondary("preview", "Preview letter", "preview_letter", "borderless"), ...cancel],
    data,
  },
};

export const LongText = {
  args: {
    primaryLabel: "Save the review and send the letter to every owner who is named on the lease",
    busy: false,
    action: submit,
    children: ["draft_button", "cancel_button"],
  },
  parameters: {
    children: [
      ...secondary("draft", "Save as a draft and come back to it when the owner has answered the letter", "save_draft"),
      ...secondary("cancel", "Cancel and discard Averyveryverylongunbrokenreferencenumber-0000000000000001042", "cancel_record_task"),
    ],
    data,
  },
};

export const Narrow = {
  args: SeveralSecondaries.args,
  parameters: {...SeveralSecondaries.parameters, width: 360},
};

// --- 3.100: a form's submit as the person goes through it ----------------------

const signers = {
  form: {id: "contract-42", vendor_signer_name: "Tom Becker", vendor_signer_email: "tom@clearview.ca", pmc_signer_name: "Marcus Chen"},
  page: {contract: "/contracts/42"},
  ui: {panel: {required: ["/form/vendor_signer_name", "/form/vendor_signer_email", "/form/pmc_signer_name"]}},
};

const send = {
  primaryLabel: "Send for signature",
  busy: false,
  action: submit,
  children: [],
  confirm: {
    title: "Send for signature?",
    body: "%{vendor_signer_name} and %{pmc_signer_name} will each get an email to sign the contract.",
    cancelLabel: "Cancel",
  },
  submitWorking: {title: "Sending for signature", body: "Sending the contract to %{vendor_signer_name} and %{pmc_signer_name}…"},
  submitFailed: {
    title: "Couldn't send for signature",
    body: "Nothing was sent. Your signers and message are still here.",
    retryLabel: "Try again",
    backLabel: "Cancel",
    messagePath: "/ui/panel/failed_message",
  },
  cancel: {label: "Cancel", href: "/contracts", pagePath: "/page/contract", live: "navigate"},
  pinned: true,
  required: at("/ui/panel/required"),
};

/** The send screen's bar: pinned, its way out first; a press asks first, naming the signers, and sends nothing until confirmed. */
export const ConfirmBeforeSubmit = {
  args: send,
  parameters: {data: signers},
  play: async ({canvasElement, args}) => {
    const surface = await drawn(canvasElement);
    const cancel = await find(surface, "[data-a2ui-form-cancel]");
    await expect(cancel).toHaveAttribute("href", "/contracts/42");
    const button = await find(surface, "[data-a2ui-action=submit_form] button");
    await expect(button).toBeEnabled();
    button.click();
    const dialog = await find(surface, "ash-admin-confirm-dialog");
    await expect(dialog.body).toBe("Tom Becker and Marcus Chen will each get an email to sign the contract.");
    await expect(args.onAction).not.toHaveBeenCalled();
  },
};

/** A field the action requires is empty: the submit is held. */
export const HeldWhileEmpty = {
  args: send,
  parameters: {data: {...signers, form: {...signers.form, pmc_signer_name: ""}}},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const button = await find(surface, "[data-a2ui-action=submit_form] button");
    await expect(button).toBeDisabled();
  },
};

export const PinnedNarrow = {
  args: send,
  parameters: {data: signers, width: 360},
};
