/**
 * The prompt dialog of an action that declares `prompt_fields` (1.2): the values that it asks for before it is run.
 * A dataGrid's rowActions entry opens it on its row, and (3.91) a button of the page header or of the pinned acts on
 * the record of its context.
 *
 *   entry.prompt  {content, title, confirmLabel?, cancelLabel?, open}
 *
 * The button sends `open` (the server fills `/prompt/values/<action>` from the record) and the dialog shows the
 * component `content` names, the prompt's inputs. Nothing is run until Confirm, which sends the entry's own envelope
 * (an act's `prompt.confirm`), whose `values` bind that state. The dialog stays open with the words of a failure, and
 * closes on success, or when a refresh says that its record is gone (`gone`, the element's watch of it).
 *
 * `createPrompt(deps)` returns what an element calls with itself as `host`. The open dialog is `host._amPrompt`,
 * `{entry, busy, error, restoreFocus, focused, gone?}` and whatever the element keeps with it.
 */

/** The dialog's styles, for the element that draws it. */
export const promptStyles = (css) => css`
  .prompt-overlay {
    position: fixed;
    inset: 0;
    z-index: 80;
    display: grid;
    place-items: center;
    padding: var(--am-space-l);
    background: rgb(15 23 42 / 0.45);
  }
  .prompt-dialog {
    width: min(32rem, 100%);
    max-height: calc(100vh - 2 * var(--am-space-l));
    overflow: auto;
    background: var(--am-surface);
    color: var(--am-text);
    border: 1px solid var(--am-border);
    border-radius: var(--am-radius-l);
    box-shadow: var(--am-shadow-3);
    padding: var(--am-space-xl);
  }
  .prompt-focus-guard {
    position: absolute;
    width: 1px;
    height: 1px;
    overflow: hidden;
    clip-path: inset(50%);
    outline: none;
  }
  .prompt-title {
    margin: 0 0 var(--am-space-m);
    font-size: var(--am-font-size-l);
    font-weight: var(--am-font-weight-semibold);
    line-height: var(--am-line-height-tight);
  }
  .prompt-title:focus {
    outline: none;
  }
  .prompt-title:focus-visible {
    outline: 2px solid var(--am-focus);
    outline-offset: 2px;
  }
  .prompt-error {
    margin: 0 0 var(--am-space-m);
    color: var(--am-error);
    font-size: var(--am-font-size-s);
    font-weight: var(--am-font-weight-medium);
  }
  .prompt-actions {
    display: flex;
    justify-content: flex-end;
    gap: var(--am-space-s);
    margin-top: var(--am-space-l);
  }
`;

/** Whether `entry` asks for values first. */
export const hasPrompt = (entry) => typeof entry?.prompt?.content === "string";

export function createPrompt({lit, renderActionButton, isDanger, str, focusedIn, release}) {
  const {html, nothing} = lit;

  const heading = (host) => host.renderRoot?.querySelector("[data-prompt-heading]") ?? null;

  /** Opens the prompt of `entry`; `own` is kept with it. */
  const open = (host, entry, own = {}) => {
    host._amPrompt = {
      entry,
      busy: false,
      error: "",
      restoreFocus: focusedIn(host) || document.activeElement,
      focused: false,
      ...own,
    };
    host.requestUpdate();
  };

  const close = (host) => {
    const prompt = host._amPrompt;
    host._amPrompt = null;
    release(prompt?.gone);
    host.requestUpdate();
    if (prompt?.restoreFocus?.isConnected) prompt.restoreFocus.focus();
  };

  /** Confirm was sent: the dialog waits for its outcome. */
  const sent = (host) => {
    host._amPrompt.busy = true;
    host._amPrompt.error = "";
    host.requestUpdate();
  };

  /**
   * The outcome of a Confirm came: the dialog closes on success and says the failure otherwise, then `then()` runs.
   * False where no prompt waited for it.
   */
  const settle = (host, then = () => {}) => {
    const prompt = host._amPrompt;
    if (!prompt || !prompt.busy) return false;
    // The outcome batch is processed synchronously; read it once the whole batch has landed.
    Promise.resolve().then(() => {
      if (host._amPrompt !== prompt) return;
      prompt.busy = false;
      const dataModel = host.context?.dataContext?.surface?.dataModel;
      if (dataModel?.get("/ui/feedback/kind") === "success") {
        close(host);
      } else {
        prompt.error = str(dataModel?.get("/ui/feedback/message"));
        host.requestUpdate();
      }
      then();
    });
    return true;
  };

  /** After a render: an opened dialog takes the focus. */
  const focus = (host) => {
    if (host._amPrompt && !host._amPrompt.focused) {
      host._amPrompt.focused = true;
      heading(host)?.focus();
    }
  };

  const lastButton = (host) => {
    const buttons = [...host.renderRoot.querySelectorAll(".prompt-dialog :is(button, [data-am-button])")].filter(
      (element) => !element.hasAttribute("disabled"),
    );
    return buttons[buttons.length - 1] ?? null;
  };

  const onKey = (host, event) => {
    if (event.key === "Escape") {
      event.preventDefault();
      close(host);
      return;
    }
    if (event.key === "Tab") {
      // Focus trap over the dialog's own buttons (the inputs live in nested shadow roots and take focus in between):
      // Tab from the last button wraps to the heading, Shift+Tab from the heading to the last button. Shift+Tab from
      // the first input lands on the start guard, which does the same (onGuardFocus).
      const last = lastButton(host);
      if (!last) return;
      const active = focusedIn(host);
      const top = heading(host);
      if (!event.shiftKey && active === last) {
        event.preventDefault();
        top?.focus();
      } else if (event.shiftKey && active === top) {
        event.preventDefault();
        last.focus();
      }
    }
  };

  const onGuardFocus = (host) => {
    (lastButton(host) ?? heading(host))?.focus();
  };

  /** The open dialog, with `ref` (the content's ref) in it; `onConfirm` sends the entry. */
  const render = (host, ref, onConfirm) => {
    const prompt = host._amPrompt;
    const spec = prompt.entry.prompt || {};
    const title = str(spec.title) || str(prompt.entry.label);
    return html`
      <div
        class="prompt-overlay"
        @keydown=${(event) => onKey(host, event)}
        @pointerdown=${(event) => {
          if (event.target === event.currentTarget) close(host);
        }}
      >
        <div class="prompt-dialog" role="dialog" aria-modal="true" aria-labelledby="am-prompt-title">
          <span class="prompt-focus-guard" tabindex="0" data-prompt-focus-guard @focus=${() => onGuardFocus(host)}></span>
          <h2 class="prompt-title" id="am-prompt-title" tabindex="-1" data-prompt-heading>${title}</h2>
          ${prompt.error ? html`<p class="prompt-error" role="alert">${prompt.error}</p>` : nothing}
          ${ref ? html`${host.renderNode(ref)}` : nothing}
          <div class="prompt-actions">
            ${renderActionButton({label: str(spec.cancelLabel) || "Cancel", onClick: () => close(host)})}
            ${renderActionButton({
              label: str(spec.confirmLabel) || "Confirm",
              tone: "primary",
              destructive: isDanger(prompt.entry),
              busy: prompt.busy,
              onClick: onConfirm,
            })}
          </div>
        </div>
      </div>
    `;
  };

  return {open, close, sent, settle, focus, lastButton, onKey, onGuardFocus, render};
}
