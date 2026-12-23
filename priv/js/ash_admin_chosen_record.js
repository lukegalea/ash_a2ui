/**
 * The place of a detail card for its context's record (3.85, `no_record_text`): `child`, the card's fields, while there
 * is a record, and one line in their place while there is none.
 *
 *   record   the record, `/detail/<context>`
 *   chosen   the id of the chosen one, `/context/<context>/value`
 *   name     what the record is called, `/detail/<context>/_record_name`; empty where no name is known, never its id
 *   child    the card's fields
 *   strings  every word that it can say
 *
 * The line is a live region that stays in the page: a screen reader hears what was chosen, and that nothing is any more.
 * With a record it is only for a screen reader, since the fields are seen. Nothing here takes the focus, which stays on
 * the button that chose.
 *
 * Several cards may be of one record, and a choice is said once: by the first of them that is in view. The line of the
 * others is not a live region. It has words only to see, while there is no record.
 *
 * `model()` is what it draws. A host that draws it itself keeps the live region.
 */
export function defineChosenRecordElement({A2uiLitElement, A2uiController, api, tag, lit, shared, str}) {
  if (customElements.get(tag)) return;
  const {html, css, nothing} = lit;
  const cards = new Set();

  /** What tells the cards of one record: their surface, and where it has the record. */
  const placeOf = ({context}) => {
    const path = context?.componentModel?.properties?.record?.["@path"];
    return path === undefined ? undefined : `${context.dataContext?.surface?.id} ${path}`;
  };

  class AshAdminChosenRecord extends A2uiLitElement {
    static styles = [
      shared,
      css`
        :host {
          display: block;
          position: relative;
        }
        .no-record {
          margin: 0;
          color: var(--am-text-muted);
        }
      `,
    ];

    createController() {
      return new A2uiController(this, api);
    }

    connectedCallback() {
      super.connectedCallback();
      cards.add(this);
    }

    disconnectedCallback() {
      super.disconnectedCallback();
      cards.delete(this);
    }

    /** Whether this is the card that says what is chosen: the first in view of those of its record. */
    speaks() {
      const place = placeOf(this);
      const ofOne = [...cards].filter((card) => placeOf(card) === place);
      return place === undefined || (ofOne.find((card) => card.checkVisibility()) ?? ofOne[0]) === this;
    }

    /** `state` (`shown`, `none` or `unread`), and what to say of it. */
    model() {
      const props = this.controller?.props;
      if (!props) return null;
      const words = props.strings || {};
      const {record} = props;
      if (record && typeof record === "object" && Object.keys(record).length > 0) {
        const name = str(props.name).trim();
        return {state: "shown", text: name === "" ? str(words.unnamed) : str(words.shown).replace("%{record}", () => name)};
      }
      return str(props.chosen) === "" ? {state: "none", text: str(words.none)} : {state: "unread", text: str(words.unread)};
    }

    render() {
      const model = this.model();
      if (!model) return nothing;
      const shown = model.state === "shown";
      const speaks = this.speaks();
      return html`<p class=${shown ? "sr-only" : "no-record"} role=${speaks ? "status" : nothing} data-a2ui-chosen-record=${model.state}>${shown && !speaks ? nothing : model.text}</p>
        ${shown ? this.renderNode(this.controller.props.child) : nothing}`;
    }
  }

  customElements.define(tag, AshAdminChosenRecord);
}
