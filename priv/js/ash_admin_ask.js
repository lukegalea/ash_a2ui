/**
 * The question an action's button asks first, in the host's words (3.106, `AshA2ui.ActionConfirmation`).
 *
 * A row action's entry, or a field action's, may carry `ask`: `{path, confirmLabel, cancelLabel}`. `path` is where its
 * record carries the question, `{title, body?}`, filled by the server from that record (row-relative in a table, a data
 * model path on a card). Pressing the button opens the confirmation dialog with those words. Its confirm runs the call
 * the button would have sent, for the record it was asked about; cancel, Escape and the backdrop send nothing.
 *
 * A record that carries no question (a renderer reading an older payload, a record not read yet) still asks, with the
 * action's own label as the title: a button that asks never runs unasked.
 */

const isText = (each) => typeof each === "string" && each.trim() !== "";

/** The words of `ask` for a record, `read(path)` reading it; `label` the button's own words. `null` without `ask`. */
export function askTexts(ask, read, label = "") {
  if (!ask || typeof ask !== "object" || typeof ask.path !== "string") return null;
  const said = read(ask.path);
  const words = said && typeof said === "object" ? said : {};
  return {
    title: isText(words.title) ? words.title : label,
    body: isText(words.body) ? words.body : "",
    confirmLabel: isText(ask.confirmLabel) ? ask.confirmLabel : label || "Confirm",
    cancelLabel: isText(ask.cancelLabel) ? ask.cancelLabel : "Cancel",
  };
}

/**
 * The dialog of `host` (an element with a `renderRoot`), as `{open, close}`. `open(texts)` asks with `askTexts`'s words,
 * `texts.destructive` making its confirm button red, and calls `texts.run()` once confirmed.
 */
export function createConfirm(host, {tag}) {
  let dialog = null;

  const close = () => {
    if (!dialog) return;
    const closing = dialog;
    dialog = null;
    closing.open = false;
    closing.remove();
  };

  const open = ({title, body = "", confirmLabel, cancelLabel, destructive = false, run}) => {
    close();
    const asking = document.createElement(tag);
    asking.title = title;
    asking.body = body;
    asking.confirmLabel = confirmLabel;
    asking.cancelLabel = cancelLabel;
    asking.destructive = destructive === true;
    asking.addEventListener("cancel", close);
    asking.addEventListener("confirm", () => {
      if (dialog !== asking) return;
      close();
      run();
    });

    dialog = asking;
    host.renderRoot.append(asking);
    // Open last: it takes the focus once it is there.
    asking.open = true;
  };

  return {open, close};
}
