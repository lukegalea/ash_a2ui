/**
 * The admin catalog's `worldPicker` element (catalog 3.55): which world a
 * surface shows (see `AshA2ui.World`), in words, with a button to the live
 * records and, where the surface declares it, one that makes a new world from
 * the one shown.
 *
 * The state is bound at `world` (`/world`). It is said and never guessed: a
 * state the element cannot read is drawn as records of which nothing is known,
 * not as the live ones. The text is drawn as text.
 *
 * Nothing here holds a reference. `liveAction` says "the live one" and
 * `forkAction` says nothing: the server knows which world the page shows.
 */

const DEFAULT_STRINGS = {
  showLive: "Show the live records",
  unavailable: "It is not known which records this page shows.",
};

const text = (value) => (typeof value === "string" ? value.trim() : "");

/** The bound state with only what can be drawn left in it, or null. */
export function readWorld(value) {
  if (!value || typeof value !== "object" || Array.isArray(value)) return null;
  const said = text(value.text);
  if (said === "") return null;
  if (value.refused === true) return {kind: "refused", text: said};
  return {kind: value.live === true ? "live" : "other", text: said};
}

export function defineWorldPickerElement({
  A2uiLitElement,
  A2uiController,
  api,
  tag,
  lit,
  styles,
  renderActionButton,
  dispatchActionSpec,
  applyWeight,
  catalogId,
}) {
  if (!api || customElements.get(tag)) return;
  const {html, css, nothing} = lit;

  class AshAdminWorldPicker extends A2uiLitElement {
    static properties = {_forking: {state: true}};

    static styles = [
      ...styles,
      css`
        :host {
          display: block;
          min-width: 0;
        }
        .world {
          display: flex;
          flex-wrap: wrap;
          align-items: center;
          gap: var(--am-space-xs) var(--am-space-m);
          padding: var(--am-space-s) var(--am-space-m);
          border: var(--am-border-width) solid var(--am-border-strong);
          border-inline-start-width: 4px;
          border-radius: var(--am-radius-s);
          background: var(--am-surface);
          color: var(--am-text);
        }
        .world[data-kind="other"] {
          border-inline-start-color: var(--am-primary);
        }
        .world[data-kind="refused"],
        .world[data-kind="unknown"] {
          border-inline-start-color: var(--am-error);
          background: var(--am-error-subtle);
        }
        .text {
          flex: 1 1 16rem;
          margin: 0;
          min-width: 0;
          overflow-wrap: anywhere;
        }
        .world[data-kind="other"] .text {
          font-weight: var(--am-font-weight-medium);
        }
        .buttons {
          display: flex;
          flex-wrap: wrap;
          gap: var(--am-space-xs);
        }
      `,
    ];

    createController() {
      return new A2uiController(this, api);
    }

    get props() {
      return this.controller?.props;
    }

    updated(changed) {
      super.updated(changed);
      if (this.props) applyWeight(this, this.props);
    }

    send(event) {
      if (!event || typeof event.name !== "string" || !this.context?.componentModel) return null;
      return dispatchActionSpec(this.context, {name: event.name, context: event.context ?? {}, catalogId});
    }

    // Each click makes a world: the button waits for the answer.
    fork() {
      if (this._forking) return;
      const sent = this.send(this.props?.forkAction);
      if (!sent) return;
      this._forking = true;
      const settled = () => {
        this._forking = false;
      };
      sent.then(settled, settled);
    }

    render() {
      const props = this.props;
      if (!props) return nothing;
      const words = {...DEFAULT_STRINGS, ...filled(props.strings)};
      const state = readWorld(props.world) ?? {kind: "unknown", text: words.unavailable};
      const canFork = typeof props.forkAction?.name === "string" && (state.kind === "live" || state.kind === "other");
      return html`<section class="world" data-kind=${state.kind} aria-label=${text(props.label) || "World"}>
        <p class="text" role="status">${state.text}</p>
        ${state.kind === "live" && !canFork
          ? nothing
          : html`<div class="buttons">
              ${state.kind === "live"
                ? nothing
                : renderActionButton({label: words.showLive, size: "sm", onClick: () => this.send(props.liveAction)})}
              ${canFork
                ? renderActionButton({
                    label: text(props.forkLabel) || "Fork",
                    size: "sm",
                    busy: this._forking === true,
                    onClick: () => this.fork(),
                  })
                : nothing}
            </div>`}
      </section>`;
    }
  }

  customElements.define(tag, AshAdminWorldPicker);
}

const filled = (strings) =>
  Object.fromEntries(Object.entries(strings ?? {}).filter(([, words]) => text(words) !== ""));
