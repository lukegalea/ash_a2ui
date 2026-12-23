/**
 * What an act will do, shown before it is confirmed (3.75, `AshA2ui.Effects`).
 *
 * An entry with `effects` (`{title, cancelLabel, label, reading, none, unknown}`, every word of it the server's) is asked
 * about in the confirmation dialog before it is run. The dialog opens at once and asks the server what the act does to
 * this record. Only an answer that says it is known and has an empty list is drawn as `none`. Any other answer, a
 * failure, and none within `PATIENCE` are drawn as not known (`readEffects`).
 *
 * While it is read, the act cannot be confirmed. What is confirmed is run on the record that the preview was read for,
 * whatever has come into its place on the page since.
 */

/** The call that asks: the context of the press, with the press's own name under `of`. */
export const EFFECTS_ACTION = "act_effects";

/** How long the dialog waits for what the act does, in ms. An answer that comes later is still drawn. */
export const PATIENCE = 10_000;

const isText = (each) => typeof each === "string" && each.trim() !== "";
const UNKNOWN = "What this does is not known. It can have effects that are not shown here.";

/** What an `answer` says, as `{state, label, lines}`: `known` with its effects, `none`, or `unknown` with why. */
export function readEffects(answer, words = {}) {
  const label = isText(words.label) ? words.label : "What this does:";
  const list = answer?.known === true ? answer.effects : undefined;
  if (Array.isArray(list) && list.length === 0 && isText(words.none)) return {state: "none", label, lines: [words.none]};
  if (Array.isArray(list) && list.length > 0 && list.every(isText)) return {state: "known", label, lines: list};
  const why = answer?.known === false && isText(answer.why) ? answer.why : isText(words.unknown) ? words.unknown : UNKNOWN;
  return {state: "unknown", label, lines: [why]};
}

/**
 * The dialog of `host` (an element with a `context` and a `renderRoot`), as `{open, close}`. `open(act)` asks about one:
 *
 *   act.effects      as the wire has it
 *   act.label        the act's own words, for the button that confirms
 *   act.body         a line over the effects, if any
 *   act.destructive  whether that button is a red one
 *   act.spec         the press (an `actionSpec`), and `act.basePath` where its bindings are resolved
 *   act.run(update)  runs it: `update` is for `dispatchActionSpec`, and names the record that was asked about
 */
export function createAsk(host, {tag, dispatch}) {
  let dialog = null;
  let timer = null;

  const close = () => {
    clearTimeout(timer);
    if (!dialog) return;
    const closing = dialog;
    dialog = null;
    closing.open = false;
    closing.remove();
  };

  const open = ({effects, label, body = "", destructive = false, spec, basePath, run}) => {
    close();
    const words = effects && typeof effects === "object" ? effects : {};
    const asking = document.createElement(tag);
    let recordId;
    const show = (read) => {
      if (dialog === asking) asking.effects = read;
    };

    asking.title = isText(words.title) ? words.title : label;
    asking.body = body;
    asking.confirmLabel = label;
    asking.cancelLabel = isText(words.cancelLabel) ? words.cancelLabel : "Cancel";
    asking.destructive = destructive;
    asking.effects = {state: "reading", label: "", lines: [isText(words.reading) ? words.reading : "Reading what this does…"]};
    asking.addEventListener("cancel", close);
    asking.addEventListener("confirm", () => {
      if (dialog !== asking) return;
      close();
      run((context) => ({...context, recordId}));
    });

    dialog = asking;
    host.renderRoot.append(asking);
    // Open last: it takes the focus once it is there.
    asking.open = true;

    timer = setTimeout(() => show(readEffects(undefined, words)), PATIENCE);
    const answered = (answer) => {
      if (dialog === asking) clearTimeout(timer);
      show(readEffects(answer, words));
    };
    const ask = (context) => {
      recordId = context.recordId;
      return {...context, of: spec.name};
    };
    Promise.resolve()
      .then(() => dispatch(host.context, {...spec, name: EFFECTS_ACTION}, {basePath, update: ask}))
      .then(answered, () => answered(undefined));
  };

  return {open, close};
}
