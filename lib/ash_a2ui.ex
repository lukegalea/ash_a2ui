defmodule AshA2ui do
  @field %Spark.Dsl.Entity{
    name: :field,
    describe: """
    Per-field presentation overrides, shared across all components of the surface.
    """,
    examples: [
      """
      field :name do
        label "Provider Name"
        widget :text_field
      end
      """,
      """
      field :reminders_enabled do
        label "Remind every 3 days"
        help "A reminder goes out every 3 days until it is answered."
        widget :switch
        field_action :set_reminders
      end
      """
    ],
    target: AshA2ui.Field,
    args: [:name],
    schema: [
      name: [
        type: :atom,
        required: true,
        doc: """
        The name of the resource attribute/calculation/aggregate this field
        maps to, or a param or row key of a `:report` component (only `label`
        applies to a report name). An action argument is named by an
        `argument` entity instead.
        """
      ],
      label: [
        type: :string,
        doc: """
        Human-readable label. Defaults to a humanized version of the field
        name. When the field names a `:report` component's param or row key,
        the label reaches the param input, the row cell caption, the export
        column and the CSV header; `widget`, `hidden` and `order` apply to
        tables and forms only.
        """
      ],
      widget: [
        type: :atom,
        doc: """
        Widget override (e.g. `:text_field`, `:check_box`, `:choice_picker`,
        `:date_time_input`). Defaults via `AshA2ui.TypeMapper`; a form field
        over a file argument defaults to `:file_upload` (see `AshA2ui.Upload`).

        `:text_area` draws a text value as a multiline input (the basic
        `TextField`'s `longText` variant); with a `max_length` (declared, or
        the attribute's own `max_length` constraint) the admin catalog shows
        how many characters are used of it and stops the input there (3.101).

        `:switch` draws a boolean as a switch instead of a check box (admin
        catalog 3.101: `CheckBox` with `variant: "switch"`; the basic catalog
        draws its check box). On a `:detail` card, a switch with a
        `field_action` runs that action as soon as it is turned (see
        `field_action`).
        """
      ],
      max_length: [
        type: :pos_integer,
        doc: """
        The most characters a form's text input takes (admin catalog 3.101):
        the input shows how many are used of it ("120 / 500") and takes no
        more. A `:text_area` without one uses the attribute's `max_length`
        constraint, when it has one. Only on a `:text_field` or `:text_area`,
        and never above that constraint. The browser stops the typing; the
        action stays the rule, and its errors land on the field.
        """
      ],
      help: [
        type: :string,
        doc: """
        A line of help about the value, drawn by the admin catalog as an info
        mark beside the field's label whose tooltip is the text (3.101): on a
        form's input, and on a `:detail` card. Translated in the metadata
        domain.
        """
      ],
      default: [
        type: :any,
        doc: """
        The value a form's input starts with (admin catalog 3.103): on a
        create form, and on an edit form for an action argument or an
        attribute the record holds no value for (a value it holds is never
        replaced). Without one the input starts with the default
        of the form's action argument (or, on a create form, of the
        attribute) when that default is a value rather than a function, and
        empty otherwise. Sent in the form's own shape (`/form/<field>`), so
        a switch shows what an untouched submit sends. See
        `AshA2ui.StartValue`.
        """
      ],
      default_from: [
        type: :atom,
        doc: """
        A public field of the record an edit form edits (a context form's
        record, or the row being edited) whose value the input starts with
        (admin catalog 3.103), for an action argument the record does not
        hold: a calculation that works out a suggestion, for one. Read with
        the record, as the actor. Wins over `default` when the record has a
        value for it. Edit forms only (a create form has no record); never
        over a value the record holds. See `AshA2ui.StartValue`.
        """
      ],
      required: [
        type: :boolean,
        doc: """
        A form treats the input as required (admin catalog 3.103) even
        though its action takes it optional: with `submit_while_empty false`
        the submit is held while it is empty, and a text input (the admin
        `TextField`) marks its label. A check box or switch always holds a
        value, so it is never held for. The action stays the rule; the server
        refuses or takes an empty value as the action says. Forms only. See
        `AshA2ui.FormSubmit`.
        """
      ],
      order: [
        type: :non_neg_integer,
        default: 0,
        doc: "Sort order of the field within components. Lower comes first."
      ],
      hidden: [
        type: :boolean,
        default: false,
        doc: "Hide this field from all components."
      ],
      format: [
        type: :atom,
        doc: "Named formatter hint (e.g. `:date`) applied when rendering values."
      ],
      relationship: [
        type: :atom,
        doc: """
        The `belongs_to` relationship this form field selects a record for. Only needed as
        an explicit override (e.g. action-argument fields); fields whose name matches a
        `belongs_to` relationship's `source_attribute` are inferred automatically.
        """
      ],
      option_label: [
        type: :atom,
        doc: """
        The destination attribute shown as the option label of a relationship select.
        Defaults to the first existing public attribute of `[:name, :title, :label,
        :username, :email]` on the destination, else its primary key.
        """
      ],
      option_value: [
        type: :atom,
        doc: """
        The destination attribute submitted as the option value of a relationship select.
        Defaults to the destination's primary key (required explicitly when that primary
        key is composite).
        """
      ],
      option_sort: [
        type: :atom,
        doc: """
        The destination attribute the options of a relationship select are sorted by
        (ascending). Defaults to the resolved `option_label`.
        """
      ],
      option_limit: [
        type: :pos_integer,
        default: 100,
        doc: """
        Maximum number of options loaded for a relationship select (and returned per
        `option_search` request). Non-searchable option sets larger than this are
        truncated — declare `option_search` for genuinely large sets.
        """
      ],
      option_search: [
        type: {:list, :atom},
        default: [],
        doc: """
        Public string attributes of the destination searched (case-insensitive
        contains, OR'd) by the `"option_search"` client action. Non-empty turns the
        relationship select into a searchable select: a search input plus a result
        list refreshed through `/options/<field>`, instead of a static ChoicePicker.
        """
      ],
      source: [
        type: {:list, :atom},
        doc: """
        A relationship path (e.g. `[:user, :email]`) this table column reads its value
        through. Every step but the last must be a public relationship; the last must be
        a public attribute, calculation or aggregate of the final destination (a
        calculation terminal is loaded through the path — e.g. a decrypted display
        name). Source columns are table-only and not sortable.
        """
      ],
      link: [
        type:
          {:or,
           [
             :atom,
             {:tuple, [{:or, [:atom, :string]}, {:or, [:atom, {:list, :atom}]}]}
           ]},
        doc: """
        Renders this field as a reference link to another record. Either a public
        to-one relationship of the resource (`link :owner` — the link targets the
        loaded related record, so a target the actor cannot read is simply not
        linked), or `{surface_key, id_path}` for bare-id/polymorphic references
        (`link {:person, :subject_id}` — the id is read from `id_path`, a public
        attribute or calculation, or a relationship path ending in one). Rows carry the link at the
        reserved `_links/<field>` key as `%{"surface", "recordId", "label"}` (plus
        `"href"` when `config :ash_a2ui, :open_surface_url` is set). The surface key
        of a relationship link comes from the configured `AshA2ui.LinkResolver`,
        which may also veto links per actor.
        """
      ],
      links: [
        type: :atom,
        doc: """
        Renders this field as a list of reference links over a public to-many
        relationship (`has_many` / `many_to_many`), e.g. `links :participants`.
        The field may be virtual (not an attribute) — its cell value is then the
        links' labels joined with ", ". Rows carry the list at `_links/<field>`.
        Table/detail only.
        """
      ],
      link_url: [
        type: :atom,
        doc: """
        Renders this field as a plain link to a page or address rather than to a
        surface's record: `link_url :quote_request_url` names a public attribute
        or calculation of the same resource whose value is the URL (a path such as
        `/requests/42`, or an absolute address). The field's own value is the link
        text; a `nil` or `""` URL means no link. Rows carry `_links/<field>` as
        `%{"href", "label"}` with no `"surface"`, and renderers follow the href
        (admin catalog 1.13). Cannot be combined with `link`, `links` or `source`.
        Table/detail only.
        """
      ],
      pairs: [
        type: :boolean,
        doc: """
        The field's value is a list of `%{"term" => _, "value" => _}` maps (a
        `{:array, :map}` calculation): labeled values whose labels vary per
        record, such as a record's extracted terms. Its admin dataGrid column
        carries `"pairs": true` (admin catalog 1.16), and a renderer draws one
        labeled row per pair; renderers that ignore it show the raw list.
        A pair may also carry its own `review` (`AshA2ui.Review`'s shape), a
        `key` (its stable address in the record) and `action` (whether it
        offers the field's action, `true` when absent): each row carries the
        normalized items at `_pairs_<field>`, bound by the column's `items`
        (admin catalog 3.10, see `AshA2ui.Pairs`). With a `field_action`, a
        table draws its button per item, not per row (the column's
        `pairAction`), and the action receives the item's key as its `:item`
        argument, which it must declare. A review summary counts each item
        whose review still waits.
        """
      ],
      steps: [
        type: :boolean,
        doc: """
        The field's value is a list of steps (an `{:array, :map}` calculation),
        drawn on `:detail` cards as a numbered stepper: an order's fulfilment
        "Placed → Packed → Shipped → Delivered". Each step is a map with a
        `label` (required), an optional `text` (the line under the label: a
        date, "Not yet"), an optional `note` (a smaller line) and a `state`,
        one of `"complete"`, `"current"`, `"upcoming"` or `"overdue"` (atom or
        string keys and values). The step's place in the list gives its
        number. A step without a label is left out (the others are numbered
        without it); a missing or unknown state reads as `"upcoming"`; a value
        that is not a list draws no steps. The record carries the normalized
        steps at `_steps_<field>`, and the admin `fieldDisplay` binds them as
        `steps` (admin catalog 1.17); the basic catalog draws one Text row per
        step. Tables and panels show the raw value. Cannot be combined with
        `pairs`, a badge or a link.
        """
      ],
      download: [
        type: :boolean,
        doc: """
        With `link_url`: the link downloads its address (a file) instead of
        opening it. The link entry carries `"download" => true` (admin catalog
        1.15); the stock renderer draws an `<a download>`. Only with `link_url`.
        """
      ],
      link_label: [
        type: :atom,
        doc: """
        The destination attribute/calculation used as each link's label for `link
        :relationship` and `links`. Defaults to the cell's own display value for
        single links (when it is not the bare foreign key), else the first public
        attribute of `[:name, :title, :label, :username, :email]` on the
        destination, else its primary key.
        """
      ],
      note: [
        type: :string,
        doc: """
        A few words beside the field's label on `:detail` cards, saying how
        the value came to be: "Calculated", "From the signed copy". Admin
        catalog (`fieldDisplay`'s `note`); translated in the metadata domain.
        """
      ],
      hide_label: [
        type: :boolean,
        doc: """
        `true` draws this field's value on `:detail` cards and in the form's
        record panel without its label, for a value that says what it is. The
        label is still the value's name for a screen reader, and a `note` is
        still drawn. Table headings and form inputs keep theirs, and so does the
        basic catalog, which has no name apart from a label. Admin catalog 3.68.

        On the `row_field` of a `:matrix` whose cells have something beside them,
        the heading over the headings of the rows is not drawn either (3.83). It is
        still that column's name for a screen reader.
        """
      ],
      recalculate: [
        type: :boolean,
        doc: """
        On `:detail` cards, this field's value follows a person's unsaved
        changes to the record's editable cards (admin catalog 3.15): while a
        change waits for the `save_bar`, the server works the value out
        again with the changes applied and the cards show that result, before
        Save. A notice deadline that comes from an expiry date and a notice
        period, say. Discard puts the stored value back.

        The server's own rule decides it, never a copy in the browser: it runs
        each card's `update_action` with the changes, as the save would (its
        changes and the related records' actions included), reads the field
        again with the record, and rolls the transaction back, so nothing is
        written and nothing is notified. The context's resource must have a
        data layer with transactions. The field must be drawn on a `:detail`
        card whose context has an editable card, and must not be an editable
        field of that context. The admin `fieldDisplay` binds the result as
        `preview` (`/ui/preview/<context>/<field>`); the basic catalog shows
        the stored value.
        """
      ],
      review: [
        type: :atom,
        doc: """
        A public attribute, calculation or aggregate of the same resource
        that says how this field's value was filled in, for `:detail`
        cards and table rows: a map with a `state`, one of `"pending"` (filled in
        automatically, nobody has checked it yet), `"reviewed"` (a person
        checked it), `"missing"` (looked for and not found) or `"placed"`
        (admin catalog 3.95: written into the document by the application,
        nothing to review; drawn neutral, never counted), and an
        optional citation: `page` (a positive integer, the page of the
        source document the value came from), `href` (an address that
        opens the source at that place), `quote` (the words the value
        was read from) and `boxes` (where the value sits on the source's
        pages, `[%{page, x, y, width, height}]` as fractions of the page:
        the regions of a `document_pane` bound to the card, whose page
        tag then opens the pane there). Keys and the state may be atoms
        or strings. `nil`,
        or a value without a known state, means the field has no review.
        The record carries the normalized review at `_review_<field>` (see
        `AshA2ui.Review`), and the admin `fieldDisplay` binds it as `review`
        (admin catalog 3.1): the value is highlighted while pending, with
        its state in words and a page tag linking to the source. A table
        drawing the field carries each row's review at the same key, bound
        by the admin `dataGrid` column as `review` and by a column subtitle
        as `reviewPath` (admin catalog 3.3); every table drawing the field
        must have the named field too. The basic catalog shows the value
        alone.
        """
      ],
      receipt: [
        type: {:or, [{:literal, true}, {:tuple, [{:literal, :calc}, :atom]}]},
        doc: """
        Puts a button beside this field's value, in tables and on `:detail`
        cards, that opens the receipt of where it came from in the surface's
        `:receipt` component (see `AshA2ui.Receipt`). The address of the value
        is read from another public field of the same record: `receipt true`
        from `<field>_receipt`, `receipt {:calc, :name}` from `:name`. A record
        with no address there has no button. Admin catalog 3.53.
        """
      ],
      mark: [
        type: {:or, [{:one_of, AshA2ui.Mark.marks()}, {:tuple, [{:literal, :calc}, :atom]}]},
        doc: """
        Whether this field's value is a fact, a suggestion or not known, drawn
        with it in tables, on `:detail` cards and in the form's record panel:
        `:proposed`, `:observed`, `:admitted`, `:authorized`, `:unknown`,
        `:conflicting` or `:stale`, or `{:calc, :name}` to read the mark of each
        record from another public field. A record with no mark there, or one its reader
        may not see, is `:unknown`. One that says `:none` there has no mark (3.77). `:authorized` needs a resource that
        declares `effects`. See `AshA2ui.Mark`. Admin catalog 3.62.
        """
      ],
      evidence: [
        type: {:tuple, [{:literal, :calc}, :atom]},
        doc: """
        What the evidence for this field's value comes to, read from another
        public field of the record: `{:calc, :name}`, which returns `:observed`,
        `:inferred`, `:submitted`, `:accepted`, `:established`, `:unverified`,
        `:conflicting` or `:stale`. The state decides the value's `mark`, so
        declare one of the two. A record for which it returns `:none` has no mark.
        Anything else it returns is the mark `:unknown`. See `AshA2ui.Evidence`.
        Admin catalog 3.63.
        """
      ],
      mark_words: [
        type: :keyword_list,
        default: [],
        doc: """
        Short words of the host's own for what the `mark` or the `evidence` of this
        field says, by mark or by state: `mark_words accepted: "Signed off"`, or a
        word for a yes and one for a no of its `sign`:
        `mark_words admitted: [yes: "Confirmed", no: "Rejected"]`. Only an admitted
        or an authorized value has such a word alone. On any other it follows the
        mark's own ("Proposed: Rule"), and a word that is another mark's does not
        compile. Translated in the metadata domain. See `AshA2ui.Mark`. Admin
        catalog 3.76.
        """
      ],
      sign: [
        type: {:or, [{:one_of, [:yes_no]}, {:tuple, [{:literal, :calc}, :atom]}]},
        doc: """
        A tick or a cross beside this field's value, in tables and on `:detail`
        cards. `:yes_no` for a boolean field, or `{:calc, :name}` for a value that
        tells of a yes or a no, which is the public boolean `name` of the same
        record. What is neither `true` nor `false` has no cross. See `AshA2ui.Sign`.
        Admin catalog 3.76.
        """
      ],
      assurance: [
        type: {:tuple, [{:literal, :calc}, :atom]},
        doc: """
        How many of five steps this field's value has passed, drawn as ticks
        beside it: `{:calc, :name}`, another public field of the record that
        returns a whole number from 0 to 5. Anything else is "not known". See
        `AshA2ui.Gauge`. Admin catalog 3.64.
        """
      ],
      assurance_steps: [
        type: {:list, :string},
        default: [],
        doc: """
        The names of the five steps of this field's `assurance`, the first one first:
        "3 of 5: Property" for a value that passed the third, in place of "Assurance:
        3 of 5". A value that passed none, or of which that is not known, says so as
        without them. Translated in the metadata domain. See `AshA2ui.Gauge`.
        """
      ],
      assurance_empty_text: [
        type: {:tuple, [{:literal, :calc}, :atom]},
        doc: """
        What the record says of an `assurance` that it does not have:
        `{:calc, :name}`, another public field of the record, a text such as "No
        candidates yet". Where the number is `nil` the words follow "not known",
        which stays. Where there are none, or the reader may not see them, it says
        that alone. Not translated. See `AshA2ui.Gauge`.
        """
      ],
      disagreement: [
        type: {:tuple, [{:literal, :calc}, :atom]},
        doc: """
        How far the sources of this field's value disagree, drawn as a bar
        beside it: `{:calc, :name}`, another public field of the record that
        returns a number from 0.0 to 1.0. Anything else is "not known". See
        `AshA2ui.Gauge`. Admin catalog 3.64.
        """
      ],
      disagreement_empty_text: [
        type: {:tuple, [{:literal, :calc}, :atom]},
        doc: """
        What the record says of a `disagreement` that it does not have:
        `{:calc, :name}`, another public field of the record, a text such as "No
        candidates yet". Where the number is `nil` the words follow "not known",
        which stays. Where there are none, or the reader may not see them, it says
        that alone. Not translated. See `AshA2ui.Gauge`.
        """
      ],
      meter: [
        type:
          {:keyword_list,
           [
             maximum: [
               type: {:tuple, [{:literal, :calc}, :atom]},
               required: true,
               doc: "The field of the record that holds the limit."
             ],
             unlimited: [
               type: {:tuple, [{:literal, :calc}, :atom]},
               doc: "The field that is `true` for a record that has no limit."
             ],
             tone: [
               type:
                 {:or,
                  [{:one_of, AshA2ui.RowLayout.tones()}, {:tuple, [{:literal, :calc}, :atom]}]},
               doc: "The colour of the bar, or the field that names it."
             ]
           ]},
        doc: """
        Draws this field's number against its limit, as spent of a budget: a bar
        under the value, with words ("of 5,000", "over 5,000 by 1,250"). `maximum:
        {:calc, :name}` is the public field of the record that holds the limit. A
        limit that is `nil` is not known, and is not "no limit": a record has none
        when the field that `unlimited: {:calc, :name}` names is `true`. `tone` is a
        badge tone or `{:calc, :name}`; without one a value over its limit is
        `:danger`. See `AshA2ui.Meter`. Admin catalog 3.67.
        """
      ],
      claims: [
        type: {:tuple, [{:literal, :calc}, :atom]},
        doc: """
        What each source says of this field's value, drawn in the place of it
        while its `mark` or `evidence` is `:conflicting`: `{:calc, :name}`,
        another public field of the record that returns a list of `%{value:,
        source:, at:}`, with `:withheld` for a claim that the reader may not
        read. The record's own value is not shown then. See `AshA2ui.Claims`.
        Admin catalog 3.71.
        """
      ],
      field_action: [
        type: :atom,
        doc: """
        An update action of the record a `:detail` card shows, offered as a
        button beside this field (admin catalog 3.2), or of the row a table
        draws it in, offered in each row (3.9): choosing it runs the action
        on that record, as the actor, with the field's name (a string) as
        its `:field` argument when the action declares one (an action that
        marks the whole record needs none). The record is re-read first, as
        an authorized read: through the card's context, or through the
        table's own read and its context filters. Afterwards the card's
        record is re-read and re-sent; for a row, the records of the
        contexts its table is filtered by are (a review summary counting
        the table's rows reads them). The `action` entity of the same name
        gives the button its `label` (default: the humanized action name),
        its `icon` and the tables it `refreshes`; its `visible_when` gates
        row actions only. Several fields may share one action. The basic
        catalog draws no button. On a `pairs` field (3.10, tables only) the
        button is per item: the action runs for the item the person chose,
        its key as the `:item` argument, and only while the record offers
        it and the item does (see `pairs`).

        A boolean field drawn as a `:switch` on a `:detail` card is the
        action's control instead of a button (3.101): turning it runs the
        action at once, with the value the person chose as the field's input
        (the action accepts the attribute, or takes an argument of its name).
        The switch is drawn disabled while the record does not offer the
        action or `Ash.can?/3` says the actor may not run it with that value.
        A failure is said in the surface's feedback and the switch shows the
        stored value again; after a success it shows the record as read again.
        Not on a table.
        """
      ],
      field_action_visible: [
        type: :atom,
        doc: """
        A public attribute, calculation or aggregate of the same resource
        that says, per record, whether this field's `field_action` is
        offered: `true` offers it, anything else hides it. Enforced on the
        server too: the action is refused for a record it does not offer
        it on. Without it the action is offered on every record.
        """
      ],
      field_action_when: [
        type: :keyword_list,
        default: [],
        doc: """
        Records whose button runs another update action, as `field: action`
        pairs (admin catalog 3.105, as an editable card's
        `update_action_when`). On a record where `field` (a public boolean
        attribute, calculation or aggregate) is `true`, the button is offered
        whatever `field_action_visible` says, and choosing it runs `action`
        instead of `field_action`; the first pair that holds wins. The button
        is the same (`field_action`'s `action` entity gives its label and
        icon); the chosen action's own `action` entity, when declared, gives
        what it `refreshes` and the words of its outcome. `action` takes the
        field's name as `:field` when it declares that argument, and a
        `pairs` field's item as `:item`. The chosen action's policies and
        validations decide, as for `field_action`. For records whose review
        of a value is not the same write: a value an AI read on some, one a
        template filled on others. Not on a `:switch`.
        """
      ],
      edit: [
        type: {:or, [:atom, {:list, :atom}]},
        doc: """
        The attribute a person edits for this field on an editable `:detail`
        card (admin catalog 3.11), when the field shown is not the stored
        value itself: a display calculation (`:total_text`, a formatted
        amount) is edited as the attribute behind it (`:total`). The input
        starts from the attribute's value and its type picks the input (text,
        number, date, or a choice of an atom's `one_of` values). Defaults to
        the field itself. The card's `editable` `update_action` must accept
        it.

        A value kept on a related record is edited through its relationship:
        `[:term, :ends_on]` names an attribute of the record a `belongs_to` or
        `has_one` relationship leads to. The input starts from, and is typed
        by, that record's attribute (empty while there is no related record).
        A save sends it to the card's
        `update_action` as the relationship's argument: a map of the edited
        attributes and the related record's primary key
        (`%{"term" => %{"id" => ..., "ends_on" => "2027-06-30"}}`), the input
        `manage_relationship` takes, so the action updates the related record
        through an action of its own (`on_match: {:update, :correct}`). The
        `update_action` must take an argument named after the relationship.
        """
      ],
      empty_text: [
        type: {:or, [:string, {:tuple, [{:literal, :calc}, :atom]}]},
        doc: """
        What a `:detail` card shows for this field when the record has no
        value (`nil` or `""`), instead of a blank: "Not stated", "None". Shown
        muted by the admin catalog (`fieldDisplay`'s `emptyText`); the basic
        catalog shows the blank. A table's admin dataGrid column carries it too
        (catalog 1.14), for list rows ("No scope of work stated"). Translated in
        the metadata domain.

        `{:calc, :name}` reads the words from the record, so that a value that does
        not apply ("Does not apply") is told from one that is missing. `:name` is
        another public field of the record, a text. Where it is `nil` or may not be
        seen, the value is drawn as missing. Admin catalog 3.82: on cards, in every
        row and in the cells of a table. The words are those of the record, and are
        not translated.
        """
      ],
      badge_text: [
        type: :keyword_list,
        default: [],
        doc: """
        Draws this field as a badge on `:detail` cards, with the display text
        per value, matched like a `row_layout`'s `badge_text` (atom and
        boolean values). Unmatched values show their humanized value, an
        enumerated value its choice label. Declaring any of `badge_text`,
        `badge_tones` or `badge_help` makes the field a badge; its text, tone
        and help are served at `/detail/<context>/_badge_<field>`,
        `_badge_tone_<field>` and `_badge_help_<field>`, the same keys a row
        layout's badge uses.
        """
      ],
      badge_tones: [
        type: :keyword_list,
        default: [],
        doc: """
        The tone per value of a `:detail` badge (see `badge_text`), from the
        row layout badge tones (`AshA2ui.RowLayout.tones/0`). Unmatched values
        are `:neutral`.
        """
      ],
      badge_help: [
        type: :keyword_list,
        default: [],
        doc: """
        A short explanation per value of a `:detail` badge (see `badge_text`),
        shown as its tooltip by the admin catalog. Translated in the metadata
        domain. A `{name}` in it is filled from the record through
        `badge_help_values`.
        """
      ],
      badge_help_values: [
        type: :keyword_list,
        default: [],
        doc: """
        The record's own values in a `:detail` badge's help (admin catalog
        3.106), by name, as a `row_layout`'s `badge_help_values`:
        `badge_help_values who: :decided_by` fills `{who}` in its
        `badge_help` texts.
        """
      ]
    ]
  }

  @argument_texts [
    label: [
      type: :string,
      doc: """
      Human-readable label. Defaults to the `field` override of the same
      name, else the humanized name. Translated in the metadata domain.
      """
    ],
    help: [
      type: :string,
      doc: """
      A line of help about the value. An editable document's value and
      rows column header show it as their tooltip; a form's upload field
      shows it under its drop zone, and any other form input (admin catalog
      3.101) as the tooltip of an info mark beside its label. Translated in
      the metadata domain.
      """
    ],
    placeholder: [
      type: :string,
      doc: """
      The text an empty input shows: a form's text field, an editable
      document's empty value in place of its label in brackets, and a
      form's upload field's call to choose files. Translated in the
      metadata domain.
      """
    ]
  ]

  @argument_column %Spark.Dsl.Entity{
    name: :column,
    describe: """
    How the surface names one key of a list-of-maps argument's items: an
    editable document's rows column, for one.
    """,
    examples: [
      """
      column :site_id, label: "Site"
      """
    ],
    target: AshA2ui.Argument.Column,
    args: [:name],
    schema:
      [
        name: [
          type: :atom,
          required: true,
          doc: """
          A key of the argument's items: a field of a map's `fields`
          constraint, or an attribute of an embedded resource.
          """
        ]
      ] ++ @argument_texts
  }

  @argument %Spark.Dsl.Entity{
    name: :argument,
    describe: """
    How the surface names an action argument wherever it draws it as an
    input: a form field, a prompt field, a report or chart param, an
    editable document's value, and, through `column`, the keys of a
    list-of-maps argument's items (an editable document's rows columns).
    The argument counterpart of `field`, which names a field of the
    resource; a name is declared by one or the other. A form field over an
    `Ash.Type.File` argument, or a list of them, takes files: `accept`,
    `max_file_size` and `max_files` are its limits (admin catalog 3.41, see
    `AshA2ui.Upload`).
    """,
    examples: [
      """
      argument :starts_on do
        label "Effective from"
        help "The first day the terms apply."
      end
      """,
      """
      argument :message do
        label "Message (optional)"
        widget :text_area
        max_length 500
      end
      """,
      """
      argument :lines do
        column :site_id, label: "Site"
        column :unit_price, label: "Price", placeholder: "0.00"
      end
      """,
      """
      argument :attachments do
        label "Supporting documents"
        help "PDF, DOC or DOCX, up to 100 MB each"
        accept [".pdf", ".doc", ".docx"]
        max_file_size 100_000_000
        max_files 10
      end
      """
    ],
    target: AshA2ui.Argument,
    args: [:name],
    entities: [columns: [@argument_column]],
    schema:
      [
        name: [
          type: :atom,
          required: true,
          doc: "An argument of one of the resource's actions."
        ]
      ] ++
        @argument_texts ++
        [
          widget: [
            type: {:one_of, [:text_field, :text_area, :check_box, :switch]},
            doc: """
            How a form draws the argument (admin catalog 3.101), as a
            field's `widget` does: `:text_area` a multiline input for a
            string, `:switch` a switch for a boolean (`:text_field` and
            `:check_box` the plain ones). Without one a form draws a text
            input.
            """
          ],
          max_length: [
            type: :pos_integer,
            doc: """
            The most characters a form's text input for the argument takes,
            as a field's `max_length` (admin catalog 3.101). A `:text_area`
            without one uses the argument's `max_length` constraint, when
            it has one.
            """
          ],
          default: [
            type: :any,
            doc: """
            The value a form's input starts with (admin catalog 3.103): on a
            create form, and on an edit form for an action argument or an
            attribute the record holds no value for (a value it holds is never
            replaced). Without one the input starts with the default
            of the form's action argument (or, on a create form, of the
            attribute) when that default is a value rather than a function, and
            empty otherwise. Sent in the form's own shape (`/form/<field>`), so
            a switch shows what an untouched submit sends. See
            `AshA2ui.StartValue`.
            """
          ],
          default_from: [
            type: :atom,
            doc: """
            A public field of the record an edit form edits (a context form's
            record, or the row being edited) whose value the input starts with
            (admin catalog 3.103), for an action argument the record does not
            hold: a calculation that works out a suggestion, for one. Read with
            the record, as the actor. Wins over `default` when the record has a
            value for it. Edit forms only (a create form has no record); never
            over a value the record holds. See `AshA2ui.StartValue`.
            """
          ],
          required: [
            type: :boolean,
            doc: """
            A form treats the input as required (admin catalog 3.103) even
            though its action takes it optional: with `submit_while_empty false`
            the submit is held while it is empty, and a text input (the admin
            `TextField`) marks its label. A check box or switch always holds a
            value, so it is never held for. The action stays the rule; the server
            refuses or takes an empty value as the action says. Forms only. See
            `AshA2ui.FormSubmit`.
            """
          ],
          accept: [
            type: {:list, :string},
            doc: """
            For an `Ash.Type.File` argument (or a list of them) drawn as a
            form field: the files it takes, as file extensions (`".pdf"`)
            and MIME types (`"application/pdf"`, `"image/*"`). Every file
            when not declared. Checked in the browser as each file is
            chosen, and again by LiveView when it arrives (see
            `AshA2ui.Upload`).
            """
          ],
          max_file_size: [
            type: :pos_integer,
            doc: """
            For a file argument: the largest file it takes, in bytes.
            Defaults to 8000000 (LiveView's default).
            """
          ],
          max_files: [
            type: :pos_integer,
            doc: """
            For a list of files: how many it takes. Defaults to 10. A
            single-file argument takes one.
            """
          ]
        ]
  }

  @diagram %Spark.Dsl.Entity{
    name: :diagram,
    describe: """
    A live diagram: a mermaid diagram whose nodes carry markers (a person, a
    case, a job) that move as the host's state changes. The host's `source`
    returns the mermaid source and the markers for each render, as the
    actor; ash_a2ui has no knowledge of what the diagram shows. Markers live
    at `/diagram/<name>/markers`, keyed by node id, so a data-model refresh
    (for example a PubSub-driven one) moves them. The admin catalog renders
    the diagram with mermaid, loaded only when the diagram appears; the
    basic catalog renders a list of the nodes with their markers. See the
    Live Diagrams topic.
    """,
    examples: [
      """
      diagram :flight do
        label "Visits in flight"
        source MyApp.FlightDiagram
      end
      """,
      """
      diagram :lineage do
        source {MyApp.Lineage, :diagram, [:orders]}
      end
      """
    ],
    target: AshA2ui.Diagram,
    args: [:name],
    schema: [
      name: [
        type: :atom,
        required: true,
        doc: """
        The name of the diagram: the `<name>` of its `/diagram/<name>`
        data-model path. Unique across the surface's diagrams.
        """
      ],
      label: [
        type: :string,
        doc: "The diagram's heading. Defaults to the humanized name."
      ],
      description: [
        type: :string,
        doc: "Optional help text rendered under the heading."
      ],
      source: [
        type: {:or, [:atom, :mfa]},
        required: true,
        doc: """
        The host callback returning the diagram for a render: a module
        implementing `AshA2ui.Diagram.Source` (`diagram/1`), or
        `{module, function, args}` called as
        `apply(module, function, [context | args])`. It returns
        `{:ok, %{source: mermaid, markers: markers}}` or `{:error, reason}`;
        see `AshA2ui.Diagram` for the marker shape.
        """
      ]
    ]
  }

  @document_pane %Spark.Dsl.Entity{
    name: :document_pane,
    describe: """
    A document pane: the document a context's record was read from, drawn
    beside the surface's sections, with each value boxed where it sits on its
    page. It is bound to the `:detail` cards of its `context`: the boxes are
    the `boxes` of their fields' `review` citations (see `AshA2ui.Review`),
    in the fields' review states, and each field's page tag opens the pane at
    its box. The pane has its own show/hide switch, off by default; on is
    written to the address (`?<url_param>=shown`) by `AshA2ui.LiveRenderer`.
    With `shown_when` (catalog 3.94) it is on by default on a record whose
    boolean field is true, unless the address says `=hidden`.
    The admin catalog draws it (catalog 3.4): the document with pdf.js,
    loaded only when a document opens, with a text layer, zoom and page
    navigation. The basic catalog leaves it out. See the Document Panes
    topic and `AshA2ui.DocumentPane`.
    """,
    examples: [
      """
      document_pane :document do
        context :contract
        source :page_document
        label "Show document"
        description "Read-only, for reviewing values"
      end
      """,
      """
      document_pane :policy do
        context :policy
        source :current_version_file
        regions :signature_fields
      end
      """,
      """
      document_pane :document do
        context :agreement
        source :generated_file
        shown_when :generated?
      end
      """
    ],
    target: AshA2ui.DocumentPane,
    args: [:name],
    schema: [
      name: [
        type: :atom,
        required: true,
        doc: """
        The name of the pane: the `<name>` of its `/ui/documents/<name>`
        state and of its record key `_document_<name>`. A lowercase
        identifier, unique across the surface's panes.
        """
      ],
      context: [
        type: :atom,
        required: true,
        doc: """
        The context whose record holds the document. At least one `:detail`
        component must render it: the pane is bound to those cards.
        """
      ],
      source: [
        type: :atom,
        required: true,
        doc: """
        A public attribute, calculation or aggregate of the context's
        resource holding the document: a map with `url` (the address the
        browser fetches the PDF from, read as the reader; `href` is accepted
        too) and `name` (the file name shown above it), keys atoms or
        strings. `nil`, or a value without a `url`, means the record has no
        document: the switch is not drawn.
        """
      ],
      regions: [
        type: :atom,
        doc: """
        Optional: a public attribute, calculation or aggregate of the
        context's resource holding more regions, ones no field's review
        cites (a signature field, a table value): a list of maps with `id`,
        `page`, `x`, `y`, `width`, `height` (the box, as fractions of the
        page), `state` (`pending`, `reviewed`, `selected`,
        `reviewed_selected`, `linked`, `empty` or `placed`, admin catalog
        3.95: a value written into the document, drawn neutral) and an
        optional `label`.
        Bad regions are dropped (see `AshA2ui.DocumentPane.region/1`).
        """
      ],
      label: [
        type: :string,
        doc: """
        The switch's label, translated in the metadata domain. Defaults to
        "Show document", the library's own string.
        """
      ],
      description: [
        type: :string,
        doc: "Optional words beside the switch, translated in the metadata domain."
      ],
      url_param: [
        type: :string,
        doc: """
        The address parameter that holds the pane open (`?<url_param>=shown`).
        Defaults to the pane's name.
        """
      ],
      shown_when: [
        type: :atom,
        doc: """
        Optional (admin catalog 3.94): a public boolean attribute, calculation
        or aggregate of the context's resource. The pane opens by default on
        a record where it is `true` (one whose document is the point of the
        page) and stays closed where it is not. The address still wins:
        `?<url_param>=shown` or `?<url_param>=hidden` opens or closes it on
        any record, and the switch writes both, so back, forward and shared
        links keep the person's choice.
        """
      ]
    ]
  }

  @layout_column %Spark.Dsl.Entity{
    name: :column,
    describe: """
    One column of a work surface `layout` (see `AshA2ui.Layout`). Columns
    hold components the surface already declares — `:table`, `:detail`,
    `:report`, `:chart` (from catalog 3.13), `:tape` (from 3.52),
    `:receipt` (from 3.53), `:log_tail` (from 3.54) and `:tree` (from 3.56) by component name — and
    contexts whose picker moves into the column. Exactly one column is
    `expanded`; columns are never equal: each track is
    `minmax(<min>px, <weight>fr)`.
    """,
    examples: [
      """
      column :queue, weight: 1, min: 280, components: [:table], contexts: [:candidate]
      """,
      """
      column :record, weight: 2, expanded: true, components: [:pair]
      """,
      """
      column :history, row: 2, components: [:events]
      """
    ],
    target: AshA2ui.Layout.Column,
    args: [:name],
    schema: [
      name: [
        type: :atom,
        required: true,
        doc: """
        The column's name: the `<column>` of its anchor (`l.tab.<column>`,
        `layout_<layout>_<column>`), a lowercase identifier, unique across
        the layout's columns.
        """
      ],
      label: [
        type: :string,
        doc: """
        The column's label on the narrow-width tab strip. Defaults to the
        humanized name. Translated in the metadata domain.
        """
      ],
      row: [
        type: :pos_integer,
        default: 1,
        doc: """
        The row the column sits in: 1 or 2 (admin catalog 3.50). Each row is
        divided by its own columns' `min` and `weight`.
        """
      ],
      weight: [
        type: :pos_integer,
        default: 1,
        doc: "The column's flex weight: its track is `minmax(min, weight fr)`."
      ],
      min: [
        type: :non_neg_integer,
        default: 0,
        doc: "The column's minimum width in px: its track is `minmax(min, weight fr)`."
      ],
      expanded: [
        type: :boolean,
        default: false,
        doc: """
        The column shown wide by default. Exactly one column of a layout is
        expanded; the expanded column cannot `collapse`.
        """
      ],
      collapse: [
        type: :boolean,
        default: false,
        doc: """
        The first column hides when there is no room (two-column range)
        unless it is the active one. The expanded column cannot declare it.
        """
      ],
      components: [
        type: {:list, :atom},
        default: [],
        doc: """
        The surface's components placed in this column, by component name:
        every `:table`, `:detail`, `:report`, `:chart`, `:tape`, `:receipt`,
        `:log_tail`, `:tree`, `:diff` or `:graph` component key the encoder builds a root id for. No component sits in two columns.
        """
      ],
      contexts: [
        type: {:list, :atom},
        default: [],
        doc: """
        The surface's contexts whose pickers render in this column. A
        context with `picker false` contributes no picker but still counts
        for the split view's `activateOn` (its first named context).
        """
      ],
      world: [
        type: {:one_of, [:current, :live]},
        default: :current,
        doc: """
        `:live` is `world :live` on every component of the column: the live
        baseline beside another world (see `AshA2ui.World`).
        """
      ],
      purpose: [
        type: {:one_of, AshA2ui.Layout.purposes()},
        doc: """
        What the column is for (admin catalog 3.72): `:act`, where the reader
        decides, `:evidence`, what they decide it by, or `:watch`, what they
        keep an eye on. It sets the emphasis, through tokens whose defaults
        draw the column as one without a purpose. See "The shape of a page" in
          `AshA2ui.Layout`.
        """
      ],
      preset: [
        type: {:one_of, AshA2ui.Layout.presets()},
        doc: """
        What the column keeps (admin catalog 3.86): `:retained_inspector` —
        the column keeps its children mounted and its box reserved while the
        record it will show is read, drawing a `loading` slot instead of a
        blank, so opening a record from the list never remounts the pane.
        It names exactly one `context` and cannot `collapse`.
        """
      ]
    ]
  }

  @layout %Spark.Dsl.Entity{
    name: :layout,
    describe: """
    A work surface: two or three columns of the surface's existing
    components side by side (see `AshA2ui.Layout`), and from admin catalog
    3.50 a second row of columns below them. One column below 48rem
    of container, two from 48rem, three from 64rem — the container, not the
    viewport, decides. The admin catalog draws it as one `splitView`
    (catalog 3.13); the basic catalog leaves it out. A surface declares
    either a `layout` or a `document_pane`, never both.
    """,
    examples: [
      """
      layout :review do
        column :queue, weight: 1, min: 280, components: [:table], contexts: [:candidate]
        column :record, weight: 2, expanded: true, components: [:pair]
        column :evidence, weight: 1, min: 280, collapse: true, components: [:evidence]
      end
      """
    ],
    target: AshA2ui.Layout,
    args: [:name],
    entities: [columns: [@layout_column]],
    schema: [
      name: [
        type: :atom,
        required: true,
        doc: "The layout's name: the `<name>` of its component id `layout_<name>`. Unique."
      ]
    ]
  }

  @editable_document_record_choice %Spark.Dsl.Entity{
    name: :record_choice,
    describe: """
    A value of an editable document that is one record the person can read:
    inside `editable_document` it names one of the document's `fields`;
    inside `rows`, one of the table's `columns`. The options are a read of
    `resource` through `read_action` run as the actor (and tenant), so a
    record the actor cannot read is never offered. Each option is labelled
    by `option_label` and submitted as its `option_value` (the primary key
    by default); with `option_search` the person searches them by text. The
    server reads the chosen record again as the actor on every check and on
    the submit: a value the actor cannot read is refused at the value.
    """,
    examples: [
      """
      record_choice :site_id do
        resource MyApp.Site
        option_label :name
        option_search [:name, :city]
      end
      """
    ],
    target: AshA2ui.EditableDocument.RecordChoice,
    args: [:name],
    schema: [
      name: [
        type: :atom,
        required: true,
        doc: """
        The field (inside `editable_document`) or the column (inside `rows`)
        the choice fills. The input's own type casts the chosen value.
        """
      ],
      resource: [
        type: :atom,
        required: true,
        doc: "The Ash resource whose records are the options."
      ],
      read_action: [
        type: :atom,
        doc: """
        A read action of `resource` taking no required arguments, run as the
        actor for the options and for every re-read of a chosen value.
        Defaults to the primary read.
        """
      ],
      option_label: [
        type: :atom,
        doc: """
        The public attribute an option reads as. Defaults to the first public
        attribute of `[:name, :title, :label, :username, :email]`, else
        `option_value`.
        """
      ],
      option_value: [
        type: :atom,
        doc: """
        The public attribute submitted as the value. Defaults to the primary
        key (required explicitly when that key is composite).
        """
      ],
      option_sort: [
        type: :atom,
        doc: "The public attribute the options are sorted by. Defaults to `option_label`."
      ],
      option_limit: [
        type: :pos_integer,
        default: 100,
        doc: """
        How many options are offered at once (and per search). Declare
        `option_search` rather than raising it for a large set.
        """
      ],
      option_search: [
        type: {:list, :atom},
        default: [],
        doc: """
        Public string attributes searched (a case-insensitive contains,
        OR'd) as the person types, through the `option_search` action.
        Without it the first `option_limit` options are offered.
        """
      ]
    ]
  }

  @editable_document_rows %Spark.Dsl.Entity{
    name: :rows,
    describe: """
    A table of unsaved rows inside an editable document: the action input
    `name` (a list of maps, or of an embedded resource) drawn as a table
    whose every cell is a value edited in place, with its states. Each row
    can be removed; rows can be added when `add_label` is set (and the
    source does not turn adding off). The `total` column is summed by the
    server whenever a value is kept, before anything is saved. Rows with
    every cell empty are dropped on submit.
    """,
    examples: [
      """
      rows :lines do
        columns [:site, :service, :price]
        total :price
        total_label "Total value"
      end
      """
    ],
    target: AshA2ui.EditableDocument.Rows,
    args: [:name],
    entities: [record_choices: [@editable_document_record_choice]],
    schema: [
      name: [
        type: :atom,
        required: true,
        doc: """
        The input of the document's action the rows fill: an argument (or
        accepted attribute) of type `{:array, _}`. A source block
        `%{kind: :rows, field: name}` places the table.
        """
      ],
      label: [
        type: :string,
        doc: "The table's accessible name. Defaults to the humanized name."
      ],
      columns: [
        type: {:list, :atom},
        required: true,
        doc: """
        The keys of each row, in column order. Each column's kind comes from
        the item type: a map's `fields` constraint or an embedded resource's
        attribute; otherwise text. Column headers are labelled by the
        `column` of an `argument` entity of the rows' name, else by a `field`
        entity of the same name, else by the humanized name.
        """
      ],
      kinds: [
        type: :keyword_list,
        default: [],
        doc: """
        A kind per column overriding the inferred one, e.g.
        `kinds price: :money` (see `AshA2ui.EditableDocument.Value`).
        """
      ],
      total: [
        type: :atom,
        doc: "A number or money column the server sums under the rows."
      ],
      total_label: [
        type: :string,
        doc: ~s(The total's label. Defaults to "Total". Translated in the metadata domain.)
      ],
      total_note: [
        type: :string,
        doc: "A muted line under the total's label. Translated in the metadata domain."
      ],
      add_label: [
        type: :string,
        doc: """
        The label of a button adding an empty row. Without it rows cannot be
        added. Translated in the metadata domain.
        """
      ]
    ]
  }

  @editable_document_confirm_pending %Spark.Dsl.Entity{
    name: :confirm_pending,
    describe: """
    The confirmation a submit asks for while values still wait for review
    (admin catalog 3.30): a dialog with the host's words, whose cancel
    (with Escape and the backdrop) returns to the document with nothing
    sent, and whose confirm submits. That submit, and only that one, sets
    `argument`, a boolean argument of the document's action, to `true`; a
    plain submit leaves it unset. Nothing waiting, the submit goes at once.
    The action stays the rule: it reads the argument (and the
    `pending_argument`) and decides. It cannot be declared with
    `submit_while_pending false`, which would keep the submit from being
    pressed at all.

    `title` and `body` may hold `%{count}`, the number of values still
    waiting; `title_one` and `body_one` are the forms for one.
    """,
    examples: [
      """
      confirm_pending do
        argument :accept_unreviewed
        title "Submit with %{count} values not reviewed?"
        title_one "Submit with 1 value not reviewed?"
        body "You can still review them on the record."
        confirm_label "Submit anyway"
        cancel_label "Back to the document"
      end
      """
    ],
    target: AshA2ui.EditableDocument.ConfirmPending,
    schema: [
      argument: [
        type: :atom,
        required: true,
        doc: """
        A boolean argument of the document's action, set to `true` on the
        confirmed submit only. Not a field or rows entity of the document.
        """
      ],
      title: [type: :string, required: true, doc: "The dialog's title. Translated."],
      title_one: [type: :string, doc: "The title when one value waits. Translated."],
      body: [type: :string, doc: "The dialog's text. Translated."],
      body_one: [type: :string, doc: "The text when one value waits. Translated."],
      confirm_label: [
        type: :string,
        doc: "The choice that submits. Translated. Defaults to the document's submit label."
      ],
      cancel_label: [
        type: :string,
        doc: ~s(The choice back to the document. Translated. Defaults to the library's "Cancel".)
      ]
    ]
  }

  @editable_document_submit_working %Spark.Dsl.Entity{
    name: :submit_working,
    describe: """
    What the document shows while its submit runs (admin catalog 3.30): a
    blocking dialog, with no close, until the outcome arrives. Without it
    the submit button shows its own busy state. `body` may hold
    `%{title}`, the document's title block as the person sees it.
    """,
    examples: [
      """
      submit_working do
        title "Generating"
        body "Filling \"%{title}\"…"
      end
      """
    ],
    target: AshA2ui.EditableDocument.SubmitWorking,
    schema: [
      title: [type: :string, required: true, doc: "The dialog's title. Translated."],
      body: [type: :string, doc: "The dialog's text, with `%{title}`. Translated."]
    ]
  }

  @editable_document_submit_failed %Spark.Dsl.Entity{
    name: :submit_failed,
    describe: """
    What the document shows when its submit fails for a reason that is not
    a value's error (admin catalog 3.30): a dialog with a retry, which sends
    the same submit again, and a way back to the document. Every value is
    kept. Errors that land on values show there, without the dialog.
    Without it the failure reads only in the surface's feedback.
    """,
    examples: [
      """
      submit_failed do
        title "Couldn't generate"
        body "Nothing was saved. Try again, or come back to it later."
        retry_label "Try again"
        back_label "Back to the document"
      end
      """
    ],
    target: AshA2ui.EditableDocument.SubmitFailed,
    schema: [
      title: [type: :string, required: true, doc: "The dialog's title. Translated."],
      body: [
        type: :string,
        doc:
          "The dialog's text. Translated. A failure the server words for the person (an error with no field, written to be read: a refusal's, an invalid change's) shows its own words instead; this is the text otherwise."
      ],
      retry_label: [
        type: :string,
        doc: ~s(The retry. Translated. Defaults to the library's "Try again".)
      ],
      back_label: [
        type: :string,
        doc: ~s(The way back. Translated. Defaults to the library's "Back to the document".)
      ]
    ]
  }

  @editable_document_leave_guard %Spark.Dsl.Entity{
    name: :leave_guard,
    describe: """
    Asks before the person leaves the page with unsaved edits (admin
    catalog 3.31): once the drafts differ from what the source loaded (a
    value typed or chosen, a value reviewed, a row added or removed), a
    click on any link out of the page (a LiveView patch or navigate link,
    a live link the surface drew, a plain link) opens a dialog with the
    host's words, whose keep choice (with Escape and the backdrop) stays
    on the document and whose discard choice follows the link. Leaving
    the page by the browser (closing the tab, reloading, typing an
    address) asks with the browser's own prompt, whose words no page can
    set. A successful submit stands it down. A navigation the server
    starts (`push_navigate` from an event) is not a click and is not
    asked about.
    """,
    examples: [
      """
      leave_guard do
        title "Leave without saving?"
        body "Your changes to this document will be lost."
        keep_label "Keep editing"
        discard_label "Discard and leave"
      end
      """
    ],
    target: AshA2ui.EditableDocument.LeaveGuard,
    schema: [
      title: [type: :string, required: true, doc: "The dialog's title. Translated."],
      body: [type: :string, doc: "The dialog's text. Translated."],
      keep_label: [
        type: :string,
        doc:
          ~s(The choice that stays on the document. Translated. Defaults to the library's "Keep editing".)
      ],
      discard_label: [
        type: :string,
        doc:
          ~s(The choice that drops the edits and leaves. Translated. Defaults to the library's "Discard and leave".)
      ]
    ]
  }

  @editable_document_secondary_action %Spark.Dsl.Entity{
    name: :secondary_action,
    describe: """
    A second action in the document's bar, before the submit (admin catalog
    3.31): a link to another page, such as the previous step of a flow. It
    takes the breadcrumb step's addresses: `href`, or `page`, a value the
    host page writes at `/page/<key>`, which replaces `href` when set; and
    `live` follows it inside the LiveView. With a `leave_guard`, following
    it with unsaved edits asks first, like any link off the page.

    Admin catalog 3.36: its words can follow the host page too.
    `label_page` names a page value and `labels` the words for each of its
    values, each translated; a value with no entry (or none) keeps
    `label`. For a flow reached from different starts, whose step before
    is not always the same one.
    """,
    examples: [
      ~s(secondary_action "‹ Previous: Choose a template", href: "/agreements/new", live: :navigate),
      ~s(secondary_action "‹ Back", page: :back),
      """
      secondary_action "‹ Previous",
        page: :previous_href,
        label_page: :previous,
        labels: [template: "‹ Previous: Choose a template", order: "‹ Previous: Choose an order"],
        live: :navigate
      """
    ],
    target: AshA2ui.EditableDocument.SecondaryAction,
    args: [:label],
    schema: [
      label: [
        type: :string,
        required: true,
        doc: "The action's words, translated in the metadata domain."
      ],
      href: [type: :string, doc: "The action's address."],
      page: [
        type: :atom,
        doc: """
        A key of the host page's values (`/page/<key>`, see
        `AshA2ui.Info.build_surface/2`'s `:page`): its value, when present,
        is the address instead of `href`.
        """
      ],
      live: [
        type: {:one_of, [:navigate, :patch]},
        doc: """
        Follow it inside the LiveView: `:navigate` as `push_navigate`,
        `:patch` as `push_patch`, as a breadcrumb step's `live`.
        """
      ],
      label_page: [
        type: :atom,
        doc: """
        A key of the host page's values (`/page/<key>`) whose value picks
        the words from `labels` (admin catalog 3.36). Needs `labels`.
        """
      ],
      labels: [
        type: :keyword_list,
        default: [],
        doc: """
        The action's words per `label_page` value, e.g. `labels template:
        "‹ Previous: Choose a template"`, each translated in the metadata
        domain. A value with no entry keeps `label`. Needs `label_page`.
        """
      ]
    ]
  }

  @editable_document_next_step %Spark.Dsl.Entity{
    name: :next_step,
    describe: """
    Makes the document a step of a flow (admin catalog 3.40). The bar's
    primary button is this link, in place of the submit: it keeps the
    drafts (values, their states, rows, the check) in the browser's
    session for this tab, without running the action, and goes to the
    next page, whose `carried_document` runs the action with them. Coming
    back shows the document as it was left. Addressed as
    `secondary_action` is: `href`, or `page` (a host page value at
    `/page/<key>`), followed inside the LiveView with `live`. It is not
    leaving: a `leave_guard` does not ask.
    """,
    examples: [
      ~s(next_step "Next: Attachments", href: "/agreements/new/attachments", live: :navigate)
    ],
    target: AshA2ui.EditableDocument.NextStep,
    args: [:label],
    schema: [
      label: [
        type: :string,
        required: true,
        doc: "The button's words, translated in the metadata domain."
      ],
      href: [type: :string, doc: "The next page's address."],
      page: [
        type: :atom,
        doc: """
        A key of the host page's values (`/page/<key>`): its value, when
        present, is the address instead of `href`.
        """
      ],
      live: [
        type: {:one_of, [:navigate, :patch]},
        doc: """
        Follow it inside the LiveView: `:navigate` as `push_navigate`,
        `:patch` as `push_patch`.
        """
      ]
    ]
  }

  @carried_document %Spark.Dsl.Entity{
    name: :carried_document,
    describe: """
    A later page of a flow that runs an editable document's action with
    the drafts its `next_step` carried (admin catalog 3.40). `from` names
    the resource or UI module declaring the `editable_document` of the
    same name. The surface draws the document's bar only: its submit (in
    the document's words), the confirmation, working and failed dialogs
    and the leave guard the document declares, and this entity's own
    `secondary_action`. The submit runs the document's action exactly as
    the document's own submit does: every value parsed again, the source
    called again (`phase: :submit`, with this surface's selections) for
    its `inputs`, the values still waiting and the confirmation under
    their arguments. Nothing carried (the page opened directly), the
    submit is disabled.

    `fields` (admin catalog 3.43) names file arguments of the document's
    action (`Ash.Type.File`, or a list of them) this page takes: each is
    drawn as an upload field above the bar, with the limits of this
    module's `argument` entity of that name, and its files are sent with
    the submit (see `AshA2ui.Upload`).
    """,
    examples: [
      """
      carried_document :agreement do
        from MyApp.AgreementDetailsUi
        secondary_action "‹ Previous: Check details", href: "/agreements/new/details", live: :navigate
      end
      """,
      """
      carried_document :agreement do
        from MyApp.AgreementDetailsUi
        fields [:attachments]
      end
      """
    ],
    target: AshA2ui.EditableDocument.Carried,
    args: [:name],
    entities: [secondary_action: [@editable_document_secondary_action]],
    singleton_entity_keys: [:secondary_action],
    schema: [
      name: [
        type: :atom,
        required: true,
        doc: """
        The name of the `editable_document` in `from`: its drafts carry
        under it, and this surface's paths take it.
        """
      ],
      from: [
        type: :module,
        required: true,
        doc: "The resource or UI module that declares the `editable_document`."
      ],
      fields: [
        type: {:list, :atom},
        default: [],
        doc: """
        File arguments of the document's action (admin catalog 3.43) this
        page takes: each an upload field above the bar, its limits from
        this module's `argument` entity, its files sent with the submit.
        """
      ]
    ]
  }

  @editable_document %Spark.Dsl.Entity{
    name: :editable_document,
    describe: """
    An editable document: a template's text, returned by the host's
    `source` for each render, with the values of `fields` edited in place
    where they sit. Each value is filled (by the system, to review),
    missing (the system did not find it, to fill), reviewed, typed or empty;
    confirming a waiting value reviews it and moves to the next one. Typed values are parsed by the server by the kind of
    the action input they fill (date, number, money, choice, list, text)
    and their messages shown at the value; a `record_choice` makes a value
    one record the reader may read (catalog 3.24). Nothing is stored until the
    submit runs `action` as the actor with every value, parsed again, and
    the source's `inputs`. The admin catalog draws it (catalog 3.22); the
    basic catalog leaves it out. See `AshA2ui.EditableDocument` and the
    Editable Documents section of the documents usage rules.
    """,
    examples: [
      """
      editable_document :agreement do
        label "Service agreement"
        source {MyApp.AgreementDocument, :document, []}
        action :generate
        fields [:starts_on, :ends_on, :renewal, :client]
        submit_label "Generate"
      end
      """
    ],
    target: AshA2ui.EditableDocument,
    args: [:name],
    entities: [
      rows: [@editable_document_rows],
      record_choices: [@editable_document_record_choice],
      confirm_pending: [@editable_document_confirm_pending],
      submit_working: [@editable_document_submit_working],
      submit_failed: [@editable_document_submit_failed],
      leave_guard: [@editable_document_leave_guard],
      secondary_action: [@editable_document_secondary_action],
      next_step: [@editable_document_next_step]
    ],
    singleton_entity_keys: [
      :confirm_pending,
      :submit_working,
      :submit_failed,
      :leave_guard,
      :secondary_action,
      :next_step
    ],
    schema: [
      name: [
        type: :atom,
        required: true,
        doc: """
        The name of the document: the `<name>` of its `/document/<name>`,
        `/ui/document/<name>` and `/ui/document_check/<name>` paths. A
        lowercase identifier, unique across the surface's documents.
        """
      ],
      label: [
        type: :string,
        doc: """
        The document's name, drawn above its pages. Defaults to the
        humanized name. Translated in the metadata domain. It may hold
        `%{title}` (admin catalog 3.33), which the element fills in with the
        document's title block, as `submit_working`'s body does: a flow where
        the person picks the document can name it there (`"%{title} · Click
        any value to edit it"`). Translated as a pattern, `%{title}` kept.
        """
      ],
      hint: [
        type: :string,
        doc: """
        A line under the document saying how to edit it. Translated in the
        metadata domain.
        """
      ],
      source: [
        type: {:or, [:atom, :mfa]},
        required: true,
        doc: """
        The host callback returning the document: a module implementing
        `AshA2ui.EditableDocument.Source` (`document/1`), or
        `{module, function, args}` called as
        `apply(module, function, [context | args])`. It returns
        `{:ok, %{blocks: blocks, values: map, filled: list | map, inputs:
        map}}` or `{:error, reason}`; see `AshA2ui.EditableDocument`.
        """
      ],
      action: [
        type: :atom,
        required: true,
        doc: """
        The create or generic action of the surface's resource the submit
        runs, as the actor, with the parsed values and the source's
        `inputs`.
        """
      ],
      fields: [
        type: {:list, :atom},
        default: [],
        doc: """
        The values the document edits in place: inputs of `action` (its
        arguments, and a create action's accepted attributes). The source's
        blocks place them; only these are read from the client. Labelled
        (the empty placeholder) by an `argument` or `field` entity of the
        same name, else by the humanized name.
        """
      ],
      kinds: [
        type: :keyword_list,
        default: [],
        doc: """
        A kind per field overriding the inferred one (`:date`, `:number`,
        `:money`, `:choice`, `:list`, `:text`), e.g. `kinds fee: :money`.
        """
      ],
      submit_label: [
        type: :string,
        doc: ~s(The submit button's label. Defaults to "Submit". Translated.)
      ],
      success_message: [
        type: :string,
        doc: "The feedback after a successful submit. Translated in the metadata domain."
      ],
      validation_message: [
        type: {:or, [:string, {:literal, false}]},
        doc: """
        The feedback when the submit is refused and every error lands on a
        value, in place of the library's "Validation failed. Please review
        the field errors.". `false` shows no feedback then: the messages at
        the values say it. Translated in the metadata domain.
        """
      ],
      pending_status: [
        type: :string,
        doc: """
        The status beside the submit while values wait for review, with
        `%{count}`, e.g. `"%{count} pending review"`. Defaults to the
        library's "%{count} to review". Translated in the metadata domain.
        """
      ],
      pending_status_one: [
        type: :string,
        doc: "The status for one value waiting. Defaults to the library's."
      ],
      first_pending_label: [
        type: :string,
        doc: """
        A link beside the pending status, while values wait for review, that
        scrolls to the first value waiting in document order and focuses it
        (admin catalog 3.31), e.g. `"Go to the first value to review"`. No
        link without it. Translated in the metadata domain.
        """
      ],
      filled_help: [
        type: :string,
        doc: """
        The help on a value the system filled in, while it waits for review
        (admin catalog 3.31): its tooltip and its accessible description,
        e.g. `"Check it, edit it if needed, or mark it reviewed."`.
        Translated in the metadata domain.
        """
      ],
      missing_help: [
        type: :string,
        doc: """
        The help on a value the system could not find, while it waits (admin
        catalog 3.31), e.g. `"Type it, or mark it reviewed to leave it
        blank."`. Translated in the metadata domain.
        """
      ],
      pending_argument: [
        type: :atom,
        doc: """
        An argument of `action` (a list, e.g. `{:array, :string}`) that
        receives, on every submit, the values still waiting for review:
        a field by its name (`"starts_on"`), a rows cell as
        `"<rows>.<position>.<column>"` (`"lines.1.price"`, the row by its
        position among the rows submitted, as the action's own errors name
        it). `[]` when nothing waits. The server works the list out from
        the submitted drafts, reading only the declared fields and columns;
        the action decides what a pending value means (refuse it, say), and
        is the authority.
        """
      ],
      pending_as_one: [
        type: {:list, :atom},
        default: [],
        doc: """
        `rows` entities of the document that count as one value waiting for
        review (admin catalog 3.107): one while any of their cells waits,
        none when none does, in the pending status and in
        `confirm_pending`'s `%{count}`. For a document whose reader reviews
        a table as one value (every line of a price, say). Each cell still
        waits, is drawn and is confirmed on its own; `pending_argument`
        still names each cell, `submit_while_pending false` still waits for
        every one, and `first_pending_label` still goes to the first cell
        waiting. Each entry names a `rows` entity of the document.
        """
      ],
      submit_while_pending: [
        type: :boolean,
        default: true,
        doc: """
        Whether the submit can be pressed while values wait for review. With
        `false` the submit is disabled until none waits. A disabled button
        is not a rule: `false` requires `pending_argument`, and the action
        refuses a non-empty list. Not with `confirm_pending`.
        """
      ]
    ]
  }

  @context %Spark.Dsl.Entity{
    name: :context,
    describe: """
    A named, surface-level record selection ("pick a user") whose selected
    record scopes other sections: tables reference it via `context_filter`,
    dependent contexts via `depends_on`, and `:detail` components render the
    selected record. Selection state lives at the reserved `/context/<name>`
    data-model path, option lists at `/options/<name>`, and the client
    interacts through the `"context_search"` / `"context_select"` /
    `"context_clear"` actions — the client only ever sends a record id, and
    every selection round-trips through an authorized read (dependency
    filters included).
    """,
    examples: [
      """
      context :user do
        resource MyApp.Accounts.User
        option_label :email
        option_search [:email, :name]
      end
      """,
      """
      context :practice do
        resource MyApp.Practices.Practice
        option_label :name
        depends_on :user
        depends_on_path [:memberships, :user_id]
        auto_select_single true
      end
      """
    ],
    target: AshA2ui.Context,
    args: [:name],
    schema: [
      name: [
        type: :atom,
        required: true,
        doc: """
        The name of the context: the `<name>` segment of the reserved
        `/context/<name>` and `/options/<name>` data-model paths, and how
        `context_filter` / `depends_on` / `:detail` components reference it.
        Must be unique across the surface's contexts, relationship-select
        fields and nested-form arguments (they share the `/options`
        namespace).
        """
      ],
      resource: [
        type: {:behaviour, Ash.Resource},
        required: true,
        doc: "The Ash resource whose records this context selects."
      ],
      label: [
        type: :string,
        doc: "Heading shown above the picker. Defaults to the humanized context name."
      ],
      option_label: [
        type: :atom,
        doc: """
        The attribute shown as the option/selection label. Defaults like a
        relationship select's `option_label` (first existing public attribute
        of `[:name, :title, :label, :username, :email]`, else the primary
        key).
        """
      ],
      option_value: [
        type: :atom,
        doc: """
        The attribute submitted as the selected value. Defaults to the
        resource's primary key (required explicitly when composite).
        """
      ],
      record_name: [
        type: :atom,
        doc: """
        The public attribute, calculation or aggregate of the resource that
        says which record is chosen, where a card with `no_record_text` says
        it. It is read as the viewer, with the chosen record only: never for
        the options, nor for a search or a sort, which is why it may be a
        calculation where `option_label` may not. Without it the name is the
        `option_label`, unless that is the `option_value`. An id is never
        said: a name that is empty, that is the record's id, or that the
        viewer may not see is said not to be known ("What is chosen is
        shown.").
        """
      ],
      option_sort: [
        type: :atom,
        doc: "The attribute options are sorted by (ascending). Defaults to `option_label`."
      ],
      option_limit: [
        type: :pos_integer,
        default: 100,
        doc: "Maximum number of options loaded (and returned per `context_search`)."
      ],
      option_search: [
        type: {:list, :atom},
        default: [],
        doc: """
        Public string attributes of the resource searched (case-insensitive
        contains, OR'd) by the `"context_search"` client action. Non-empty
        adds a search input to the emitted picker.
        """
      ],
      depends_on: [
        type: :atom,
        doc: """
        The context this one depends on: its options are filtered by the
        parent's selected value (through `depends_on_path`), its options are
        empty while the parent is unselected, and its selection is cleared
        whenever the parent changes.
        """
      ],
      depends_on_path: [
        type: {:list, :atom},
        doc: """
        The relationship path on this context's resource whose terminal
        attribute must equal the parent context's selected value, e.g.
        `[:memberships, :user_id]` — every step but the last a public
        relationship, the last a public attribute of the final destination
        (to-many paths get `exists` semantics). Required with `depends_on`.
        """
      ],
      auto_select_single: [
        type: :boolean,
        default: false,
        doc: """
        Automatically select this context when a parent selection leaves it
        exactly one option (dependent contexts only).
        """
      ],
      picker: [
        type: :boolean,
        default: true,
        doc: """
        Whether to emit a picker section for this context. Set `false` for
        contexts selected only through a table's `select_context` row button
        (master/detail) — no options are loaded or rendered.
        """
      ]
    ]
  }

  @empty_state_keys [
    title: [type: :string, doc: "The empty state's heading."],
    message: [type: :string, doc: "The empty state's body text."],
    icon: [
      type: {:in, [:inbox, :search, :archive]},
      doc: "A generic icon name (`:inbox`, `:search`, `:archive`)."
    ]
  ]

  @preset %Spark.Dsl.Entity{
    name: :preset,
    describe: """
    A named, server-side composite filter the client selects by name via the
    `"preset"` query parameter — the predicates themselves never travel over
    the wire. Declare either a declarative keyword `filter` (conditions ANDed;
    `nil` means `is_nil`, a list means membership) or a dedicated
    `read_action` as an escape hatch for predicates the keyword form can't
    express.
    """,
    examples: [
      """
      preset :pending do
        filter status: :pending, deleted_at: nil
      end
      """,
      """
      preset :deleted do
        read_action :deleted
      end
      """,
      """
      preset :tomorrow do
        read_action :tomorrow
        calendar_anchor 1
      end
      """
    ],
    target: AshA2ui.Preset,
    args: [:name],
    schema: [
      name: [
        type: :atom,
        required: true,
        doc: "The name of the preset, sent by the client as the `\"preset\"` query parameter."
      ],
      filter: [
        type: :keyword_list,
        doc: """
        Keyword conditions ANDed onto the table's base query. Keys are public
        attributes or public expression calculations; `nil` values mean
        `is_nil`, list values mean membership, anything else is equality.
        """
      ],
      read_action: [
        type: :atom,
        doc: """
        A read action used instead of the table's `read_action` while this
        preset is selected — the escape hatch for predicates the keyword
        `filter` form can't express. Mutually exclusive with `filter`.
        """
      ],
      calendar_anchor: [
        type: :integer,
        doc: """
        On a `display :calendar` table: when the client switches to this
        preset, the window moves to the one holding today plus this many
        days (in the calendar time zone) and the picked day is cleared, so a
        preset such as "tomorrow" or "the next two weeks" shows its records
        wherever the user had navigated. `0` is today. Ignored on other
        tables.
        """
      ],
      empty_state: [
        type: {:keyword_list, @empty_state_keys},
        doc: """
        The empty state shown while this preset is selected and nothing
        matches, e.g. `empty_state title: "No archived orders", icon:
        :archive`. Needs the query's own `empty_state`.
        """
      ],
      hide_controls: [
        type: :boolean,
        default: false,
        doc: """
        Whether the query's controls (search and filter pickers) are hidden
        while this preset is selected, e.g. an Archived tab that lists
        without filtering. The `/query` state carries `"controlsHidden"`
        (only on queries with such a preset); renderers that honour it hide
        the controls row.
        """
      ],
      table_label: [
        type: :string,
        doc: """
        The table's name while this preset is selected, e.g. `table_label
        "Archived orders"`, translated like a label. The `/query` state
        carries it as `"tableLabel"` (only on queries whose presets declare
        one; `""` under a preset without one), and the admin grid's
        `presetLabel` (catalog 3.97) binds to it: the table's accessible name
        follows the selected preset, and a preset without a name keeps the
        table's own. The basic catalog's heading, and an admin table drawn
        with basic components (a timeline, an `editable` table, bulk actions
        off the grid), bind to it only when every preset names the table and
        the query has a `default_preset`. Not
        blank. The query must be the query of one table, and not of a
        calendar, matrix, board or sectioned table.
        """
      ]
    ]
  }

  @card %Spark.Dsl.Entity{
    name: :card,
    describe: """
    A summary card the page draws over the query's table: selecting it sets
    the filters it names and leaves the rest of the query as it was. Neither
    catalog draws it; the page draws it, marked `data-a2ui-card="<name>"`,
    and `AshA2ui.Manifest` lists it as an anchor (see `AshA2ui.Card`).
    """,
    examples: [
      """
      card :expiring_soon do
        label "Expiring soon"
        filters status: [:expiring, :notice_given]
      end
      """
    ],
    target: AshA2ui.Card,
    args: [:name],
    schema: [
      name: [type: :atom, required: true, doc: "The card's name, unique in the query."],
      label: [
        type: :string,
        doc: "The card's heading, translated like a label. Defaults to the humanized name."
      ],
      filters: [
        type: :keyword_list,
        required: true,
        doc: """
        The filter values the card selects: each key a filter of the query
        (`filters` or `path_filters`), each value one value or a list of them.
        """
      ]
    ]
  }

  @query %Spark.Dsl.Entity{
    name: :query,
    describe: """
    A named, server-enforced allowlist for search, sorting, equality filters,
    and pagination, referenced by a `:table` component via its `query` option.
    Client `"query"` actions are validated against these lists — anything not
    declared here is rejected before Ash is called.
    """,
    examples: [
      """
      query :default do
        search_fields [:subject, [:author, :email]]
        sortable [:subject, :inserted_at]
        filters [:status]
        default_sort inserted_at: :desc
        page_size 25
        max_page_size 100

        preset :pending do
          filter status: :pending
        end
      end
      """
    ],
    target: AshA2ui.Query,
    args: [:name],
    entities: [presets: [@preset], cards: [@card]],
    schema: [
      name: [
        type: :atom,
        required: true,
        doc: "The name of the query, referenced by a table component's `query` option."
      ],
      search_fields: [
        type: {:list, {:or, [:atom, {:list, :atom}]}},
        default: [],
        doc: """
        Fields searched with a case-insensitive contains, OR'd together. Each
        entry is a public string attribute (`:subject`), a string-typed public
        aggregate or expression calculation (`:supplier_name`, a `first`
        aggregate — searched in the data layer), or a relationship path
        to one (`[:author, :email]` — every step but the last a public
        relationship, the last a public string attribute of the destination).
        Empty means search is rejected.
        """
      ],
      sortable: [
        type: {:list, :atom},
        default: [],
        doc: "Public attributes the client may sort by. Anything else is rejected."
      ],
      range_filters: [
        type: {:list, :atom},
        default: [],
        doc: """
        Public attributes (or expression-backed public calculations) of
        orderable types (date/datetime/numeric) the client may range-filter
        on through `/query/ranges/<field>` (`{"from", "to"}`, each optional).
        Anything else is rejected.
        """
      ],
      filters: [
        type: {:list, :atom},
        default: [],
        doc: """
        Public attributes or public expression calculations the client may
        equality-filter on. Anything else is rejected.
        """
      ],
      hidden_filters: [
        type: {:list, :atom},
        default: [],
        doc: """
        Filters (each one also in `filters`) that get no picker in the query
        controls. Use it when the page around the surface sets the filter
        itself (links to `?q[filters][<name>]=...`): the filter still
        applies, only its picker is not emitted.
        """
      ],
      default_preset: [
        type: :atom,
        doc: "The preset applied when the client selects none. Must name a declared preset."
      ],
      preset_picker: [
        type: :boolean,
        default: true,
        doc: """
        Whether the query controls include the preset picker. Set `false` when
        the page around the surface selects the preset itself (tabs that link
        to `?q[preset]=...`): the presets still apply, only the picker is not
        emitted.
        """
      ],
      preset_display: [
        type: {:one_of, [:picker, :tabs]},
        default: :picker,
        doc: """
        How the preset picker is drawn. `:picker` is the "View" picker in
        the query controls. `:tabs` draws the presets as a row of tabs over
        the table under the admin catalog (`presetTabs`, admin catalog
        3.90), each with its count when `preset_counts` is on; choosing a
        tab sends the same `"query"` action with the chosen `preset`, at
        page 1. The basic catalog, and a table the admin catalog draws with
        basic components, keep the picker. Needs presets and the picker
        (not `preset_picker false`).
        """
      ],
      apply_on_change: [
        type: :boolean,
        default: false,
        doc: """
        Apply the query as its controls change, instead of on Apply: a picker
        applies when picked, search after a 300 ms pause in typing. The
        `/query` state then carries `autoApply` (`%{"debounceMs" => 300}`);
        a renderer that honours it hides the Apply button and sends its
        envelope on change, and one that doesn't keeps showing Apply.
        """
      ],
      sort_reset: [
        type: :boolean,
        default: false,
        doc: """
        A sortable header cycles through three steps instead of two: its
        first direction, the other, then back to the query's `default_sort`
        (the header sends a `nil` sort, which the runner reads as the
        default). The grid's `sort` binding carries `"reset": true`; a
        renderer without it keeps toggling between the two directions.
        """
      ],
      multi_select_filters: [
        type: {:list, :atom},
        default: [],
        doc: """
        Filters (entries of `filters` or `path_filters`) whose picker selects
        several values: the ChoicePicker is emitted with `"variant":
        "multipleSelection"` and no "All" option, and its value at
        `/query/filters/<name>` is a list (`[]` = inactive). The read keeps
        the records whose value is any of the selected ones.
        """
      ],
      filter_groups: [
        type: :keyword_list,
        default: [],
        doc: """
        Nested options for a filter with declared choices, per field: a
        group value and the leaf values it stands for, e.g.
        `filter_groups status: [due: [:due_today, :due_this_week]]`.
        The group is emitted as an option `{"label", "value", "group": true}`
        right before its leaves, which carry `"parent": "<group>"`. Only leaf
        values are filter values: selecting a group selects its leaves. A
        group value must not also be a leaf value. Needs the AshA2ui (merged
        or admin) catalog, whose ChoicePicker accepts the extra option keys.
        """
      ],
      group_labels: [
        type: :keyword_list,
        default: [],
        doc: """
        The label of each `filter_groups` group, per field, e.g.
        `group_labels status: [due: "Due soon"]`. Defaults to the
        field's choice label for that value, else the humanized value.
        """
      ],
      filter_labels: [
        type: :keyword_list,
        default: [],
        doc: """
        The picker label per filter (`filters` or `path_filters` name), e.g.
        `filter_labels supplier: "Supplier"`. Defaults to the field's declared
        `label`, else the humanized name.
        """
      ],
      filter_hints: [
        type: :keyword_list,
        default: [],
        doc: """
        A short hint per filter, shown with its options (the menu footer),
        e.g. `filter_hints status: "Statuses update nightly."`. Emitted as
        the ChoicePicker's `"hint"`.
        """
      ],
      facet_counts: [
        type: {:or, [:boolean, {:list, :atom}]},
        default: false,
        doc: """
        Count the records behind each filter option. `true` counts every
        picked filter (not `hidden_filters`); a list counts those filters.
        On every run the `/query` state carries
        `"facets" => %{"<filter>" => %{"<value>" => count}}` (a group: the
        sum of its leaves), each counted with search, ranges, the preset,
        the context scope and every *other* filter applied, but not the
        filter's own selection. Each faceted filter costs one aggregate
        query (a path through a relationship, one read of the related values).
        """
      ],
      preset_counts: [
        type: :boolean,
        default: false,
        doc: """
        Count the records behind each preset. On every run the `/query`
        state carries `"presetCounts" => %{"<preset>" => count}`, each
        counted under that preset (its `filter` or its `read_action`)
        instead of the selected one, with search, ranges, the context scope,
        a calendar's window and every filter applied, as the actor (a preset
        with a `calendar_anchor` in the window choosing it would show). A
        preset whose count fails, or a data layer that cannot count, leaves
        its key out. The "All" option of a query without `default_preset`
        has no count. Each preset but the selected one, whose count is the
        read's total, costs one count query. The state also carries
        `"presetLabels" => %{"<preset>" => label}`, each label with its count
        after it, or plain where there is no count ("Open (12)", "Mine"),
        which the basic catalog's picker binds. The picker (or the tabs)
        draws the count after each preset's label. Needs presets.
        """
      ],
      filter_order: [
        type: {:list, :atom},
        default: [],
        doc: """
        The order of the filter pickers in the controls row, by name (entries
        of `filters` or `path_filters`). Filters left out keep their declared
        order after the listed ones. Without it, `filters` come first, then
        the `path_filters`.
        """
      ],
      path_filters: [
        type: :keyword_list,
        default: [],
        doc: """
        Filters over a related value, by name: a relationship path ending in
        an attribute (`warehouse: [:items, :warehouse, :name]`, matching
        records with *any* related value among the selected ones), or a
        single public attribute, aggregate or expression calculation
        (`supplier: :supplier_name`, `field in values`). The client sends them
        under `/query/filters/<name>` like `filters`. Their options are the
        distinct non-nil values the actor can read through the table's read
        (same preset, tenant and context scope), sorted, written on every
        run to the `/query` state's `"options" => %{"<name>" => [...]}`; the
        picker binds them (`"dynamicOptions"`). Incoming values must cast to
        the terminal field's type. Pickers for path filters render under the
        admin catalog only.
        """
      ],
      search_placeholder: [
        type: :string,
        doc: """
        The search box's placeholder, e.g. `"Search orders or suppliers"`.
        Emitted as the search TextField's `"placeholder"`; the field keeps
        its `"label"` (an accessible name).
        """
      ],
      controls_card: [
        type: :boolean,
        default: true,
        doc: """
        Whether the query controls sit in a Card. `false` emits the controls
        Row itself as `query<sfx>_controls` (the id the page references),
        for a page that draws a bare filter bar.
        """
      ],
      empty_state: [
        type: {:keyword_list, @empty_state_keys},
        doc: """
        The admin grid's empty state when there are no records:
        `empty_state title: "No orders yet", message: "...", icon: :inbox`.
        The emptyState component then binds `title`, `message` and `icon` to
        the `/query` state's `"emptyState"`, which the runner fills with this,
        `no_results_state` or the selected preset's `empty_state`.
        """
      ],
      no_results_state: [
        type:
          {:keyword_list,
           @empty_state_keys ++
             [
               clear_action: [
                 type: :string,
                 doc: "The label of a button that clears search and filters."
               ]
             ]},
        doc: """
        The empty state while search, filters or ranges are active and nothing
        matches, e.g. `no_results_state title: "No results", icon: :search,
        clear_action: "Clear search and filters"`. With `clear_action` the
        emptyState carries `clearAction` (`{label, action}`: the query
        envelope at page 1, sent after the client clears search and
        filters), shown while `clearVisible` is true. Needs `empty_state`.
        A `message` may say `{total}`: the read's count before search and
        filters ("There are {total} orders on this account.").
        """
      ],
      page_size_options: [
        type: {:list, :pos_integer},
        default: [],
        doc: """
        Page sizes the reader may pick, e.g. `[10, 20, 50]`. The admin
        pagination carries them as `"pageSizeOptions"` with the current
        `pageSize`; the client sets `/query/pageSize` and applies, and the
        runner accepts a listed size (and no more than `max_page_size`),
        starting again at page 1. Each must be at most `max_page_size`.
        """
      ],
      default_sort: [
        type: {:list, {:tuple, [:atom, {:in, [:asc, :desc]}]}},
        default: [],
        doc:
          "The sort applied when the client requests none, e.g. `default_sort inserted_at: :desc`."
      ],
      page_size: [
        type: :pos_integer,
        default: 25,
        doc: "The page size used when the client requests none."
      ],
      max_page_size: [
        type: :pos_integer,
        default: 100,
        doc: "The hard upper bound client-requested page sizes are clamped to."
      ]
    ]
  }

  @nested_form %Spark.Dsl.Entity{
    name: :nested_form,
    describe: """
    A nested relationship form inside a `:form` component, named by the
    **action argument** a `manage_relationship` change consumes on the form's
    create/update action. The interaction mode is inferred from that change's
    options (via `Ash.Changeset.ManagedRelationshipHelpers`): lookups
    (`on_lookup`, e.g. `type: :append_and_remove`) render as **pick_existing**
    (a select adding existing records, current rows with remove buttons);
    otherwise creates (`on_no_match: :create`, e.g. `type: :direct_control`)
    render as **create_inline** (sub-form rows appended to the argument's
    array of maps).
    """,
    examples: [
      """
      nested_form :notes do
        fields [:body, :rating]
      end
      """,
      """
      nested_form :tags do
        option_search [:name]
      end
      """
    ],
    target: AshA2ui.NestedForm,
    args: [:name],
    schema: [
      name: [
        type: :atom,
        required: true,
        doc: """
        The action argument this nested form edits. Must be consumed by a
        `manage_relationship` change on every create/update action the form
        submits (verified at compile time).
        """
      ],
      label: [
        type: :string,
        doc: "Heading shown above the nested rows. Defaults to the humanized argument name."
      ],
      fields: [
        type: {:list, :atom},
        doc: """
        Destination attributes rendered as sub-form inputs (create_inline
        mode only). Omit to infer from the destination action the
        `manage_relationship` change creates through, minus the relationship's
        destination attribute.
        """
      ],
      option_label: [
        type: :atom,
        doc: """
        The destination attribute shown as the label of pick_existing options
        and rows. Defaults like the `field` entity's `option_label`.
        """
      ],
      option_value: [
        type: :atom,
        doc: """
        The destination attribute submitted as the pick_existing value.
        Defaults to the destination's primary key (required explicitly when
        composite).
        """
      ],
      option_sort: [
        type: :atom,
        doc: """
        The destination attribute pick_existing options are sorted by
        (ascending). Defaults to the resolved `option_label`.
        """
      ],
      option_limit: [
        type: :pos_integer,
        default: 100,
        doc: """
        Maximum number of pick_existing options loaded (and returned per
        `option_search` request).
        """
      ],
      option_search: [
        type: {:list, :atom},
        default: [],
        doc: """
        Public string attributes of the destination searched (case-insensitive
        contains, OR'd) by the `"option_search"` client action. Non-empty
        replaces the pick_existing ChoicePicker with a search input plus a
        result list refreshed through `/options/<argument>`.
        """
      ]
    ]
  }

  @group %Spark.Dsl.Entity{
    name: :group,
    describe: """
    A labeled section of form fields laid out in an N-column grid, declared
    inside a `:form` component. Grouped fields render inside the section (in
    the group's declaration order, chunked into rows of `columns`); ungrouped
    fields keep rendering individually. A group renders at the position of
    its first member in the form's field order.
    """,
    examples: [
      """
      group :scheduling do
        label "Scheduling"
        columns 2
        fields [:trial_days, :expires_at]
      end
      """
    ],
    target: AshA2ui.Group,
    args: [:name],
    schema: [
      name: [
        type: :atom,
        required: true,
        doc: "The name of the group. Group names must be unique within the form."
      ],
      label: [
        type: :string,
        doc: "Heading shown above the group. Defaults to the humanized group name."
      ],
      columns: [
        type: :pos_integer,
        default: 1,
        doc: """
        Number of grid columns the group's fields are laid out in. Fields are
        chunked into rows of this many equal-weight columns, in the group's
        declaration order; the last row is padded with empty spacer columns.
        """
      ],
      fields: [
        type: {:list, :atom},
        required: true,
        doc: """
        The form fields this group renders. Every entry must be one of the
        form component's fields, and no field may belong to more than one
        group (verified at compile time).
        """
      ]
    ]
  }

  @step %Spark.Dsl.Entity{
    name: :step,
    describe: """
    One step of a wizard: declared (in order) inside a `:form` component,
    splitting its fields across pages over the one form and the one Ash
    action. Next validates the current and earlier steps server-side
    without writing anything; the last step's button is the usual submit.
    A `review?` step has no fields and renders a read-only summary of the
    form. Every form field belongs to exactly one step, and a stepped form
    has at least two steps. Steps are not combined with `group` or
    `nested_form` entities on the same form. See the Wizard Steps topic.
    """,
    examples: [
      """
      step :who do
        label "Who"
        fields [:name, :email]
      end

      step :what do
        fields [:role, :team]
      end

      step :confirm do
        review? true
      end
      """
    ],
    target: AshA2ui.Step,
    args: [:name],
    schema: [
      name: [
        type: :atom,
        required: true,
        doc: "The name of the step. Step names must be unique within the form."
      ],
      label: [
        type: :string,
        doc: "Heading of the step (and its progress entry). Defaults to the humanized step name."
      ],
      description: [
        type: :string,
        doc: "Optional help text rendered under the step heading."
      ],
      fields: [
        type: {:list, :atom},
        default: [],
        doc: """
        The form fields this step renders, in order. Every entry must be one
        of the form component's fields, and every form field must belong to
        exactly one step (verified at compile time).
        """
      ],
      review?: [
        type: :boolean,
        default: false,
        doc: """
        Render a read-only summary of every form field instead of inputs.
        Only allowed on the last step, and only without `fields`.
        """
      ]
    ]
  }

  @column %Spark.Dsl.Entity{
    name: :column,
    describe: """
    How the data grid draws one of a `:table` component's fields: a second
    line under the value, a leading icon chosen per row, a status tag after
    the value, a "+N more" tag
    from a count, and a detail line under the value (under the badge, on
    the `row_layout` badge column). The fields a column reads from must be
    table fields; the grid draws them inside the column rather than as
    columns of their own. Renderers that ignore these hints draw the plain
    value, with the other fields as their own columns.
    """,
    examples: [
      """
      column :title do
        subtitle :assignee_name
        icon :priority
        icon_names high: :alert, low: :check
        icon_tones high: :danger, low: :success
        icon_labels high: "High priority", low: "Low priority"
      end
      """,
      """
      column :status do
        more :tag_count
        detail :status_detail
        detail_date :due_on
        detail_text overdue: "Overdue since {date}", due_soon: "Due {date}"
      end
      """,
      """
      column :status do
        detail :status
        detail_value :signed_summary
        detail_text sent: "{value} signed"
      end
      """,
      """
      column :title do
        tag :status
        tag_labels awarded: "Awarded", open: "Open", closed: "Closed"
        tag_tones awarded: :success, open: :info
      end
      """,
      """
      column :file_name do
        icon :file_kind
        icon_names pdf: :file_pdf, docx: :file_doc, png: :file_image, other: :file
        icon_labels pdf: "PDF", docx: "Word document", png: "Image", other: "File"
      end
      """
    ],
    target: AshA2ui.Column,
    args: [:name],
    schema: [
      name: [
        type: :atom,
        required: true,
        doc: "The table field this column draws. One column per field."
      ],
      subtitle: [
        type: :atom,
        doc: "A table field drawn as a second line under the value."
      ],
      icon: [
        type: :atom,
        doc: """
        A table field whose value picks an icon drawn before the value
        (`icon_names`). Rows carry the icon at the reserved
        `_icon_<column>` key, its tone at `_icon_tone_<column>` and its
        accessible label at `_icon_label_<column>` (`""` when the value has
        no icon).
        """
      ],
      icon_names: [
        type: :keyword_list,
        default: [],
        doc: """
        The icon per `icon` value, from `AshA2ui.Column.icons/0` (`:check`,
        `:x`, `:user_check`, `:user_x`, `:alert`, `:clock`, `:info`,
        `:refresh`, `:extend`, the file icons `:file`, `:file_pdf`,
        `:file_doc`, `:file_image`, `:chevron_right`, and `:eye`). A value
        without an entry gets no icon.
        """
      ],
      icon_tones: [
        type: :keyword_list,
        default: [],
        doc: """
        The tone per `icon` value, from the badge tone vocabulary
        (`AshA2ui.RowLayout.tones/0`). Unmatched values are `:neutral`.
        """
      ],
      icon_labels: [
        type: :keyword_list,
        default: [],
        doc: """
        The accessible label per `icon` value. Defaults to the humanized
        value.
        """
      ],
      tag: [
        type: :atom,
        doc: """
        A table field whose value is drawn as a status tag after the
        column's text ("Snow clearing · Awarded"), so a title column can
        carry its record's status. Rows carry the tag's words at the
        reserved `_tag_<column>` key (`""` when the value is `nil` or `""`:
        no tag) and its tone at `_tag_tone_<column>`.
        """
      ],
      tag_labels: [
        type: :keyword_list,
        default: [],
        doc: """
        The tag's words per `tag` value, e.g. `tag_labels awarded:
        "Awarded"`, translated in the metadata domain. Defaults to the
        humanized value.
        """
      ],
      tag_tones: [
        type: :keyword_list,
        default: [],
        doc: """
        The tag's colour per `tag` value, from the badge tone vocabulary
        (`AshA2ui.RowLayout.tones/0`: `:neutral`, `:info`, `:success`,
        `:warning`, `:danger`, `:accent`). Unmatched values are `:neutral`.
        """
      ],
      more: [
        type: :atom,
        doc: """
        A table field holding how many values the cell's field has (a
        `count` aggregate beside a `first` one): when it is 2 or more the
        grid adds a "+N more" tag, N being the count minus one. Rows carry
        the tag's text, translated and pluralized, at `_more_text_<column>`
        (the binding's `textPath`).
        """
      ],
      detail: [
        type: :atom,
        doc: """
        A table field whose value picks a detail line drawn under the value
        (`detail_text`). Rows carry the text at the reserved
        `_detail_<column>` key (`""` when the value has none).
        """
      ],
      detail_date: [
        type: :atom,
        doc: """
        A table field holding the date the renderer puts in place of
        `{date}` in the detail text, formatted in the reader's locale.
        """
      ],
      detail_value: [
        type: :atom,
        doc: """
        A table field whose value the renderer puts, as it is, in place of
        `{value}` in the detail text, as `caption_text` does with its
        caption (admin catalog 3.102), e.g. `detail_value :signed_summary`
        with `detail_text sent: "{value} signed"`. The column's detail
        carries `"valuePath"`. Needs a `{value}` in a `detail_text` entry.
        """
      ],
      detail_text: [
        type: :keyword_list,
        default: [],
        doc: """
        The detail text per `detail` value, e.g.
        `detail_text overdue: "Overdue since {date}"`. A value without an
        entry gets no detail line. `{date}` is filled from `detail_date` and
        `{value}` from `detail_value`, which a `{value}` needs.
        """
      ],
      detail_icon_names: [
        type: :keyword_list,
        default: [],
        doc: """
        The icon drawn before the detail line, per `detail` value, from
        `AshA2ui.Column.icons/0`. Decorative (the text says the same). Rows
        carry it at `_detail_icon_<column>`.
        """
      ],
      detail_icon_tones: [
        type: :keyword_list,
        default: [],
        doc: """
        The tone of that icon per `detail` value, from the badge tone
        vocabulary. Unmatched values are `:neutral`.
        """
      ],
      detail_help: [
        type: :atom,
        doc: """
        A table field whose value explains the detail line, drawn as an
        info mark with a tooltip after it. Rows carry the text at the
        reserved `_detail_help_<column>` key (`""` when there is none).
        """
      ],
      width: [
        type: :pos_integer,
        doc: "A fixed column width in pixels. The column carries `\"width\"`."
      ],
      more_values: [
        type: :atom,
        doc: """
        A table field holding all the values behind `more` (a `list`
        aggregate), so the grid can list them. Rows carry them, as strings, at
        the reserved `_more_values_<column>` key. Needs `more`.
        """
      ],
      more_noun: [
        type: :string,
        doc: """
        The plural noun for that list's caption ("3 warehouses"). The column
        carries `\"moreNoun\"`, and each row its caption, translated, at
        `_more_caption_<column>` (the binding's `captionPath`). The caption
        shows only for two values or more, so the noun is always plural.
        """
      ],
      sort_by: [
        type: :atom,
        doc: """
        The field the column's header sorts by, when it is not the column's
        own field (a module calculation shown, a stored copy sorted), e.g.
        `sort_by :status_cache`. Must be in the table query's `sortable`.
        The column carries `"sortable": true` and `"sortField"`.
        """
      ],
      sort_first: [
        type: {:one_of, [:asc, :desc]},
        doc: """
        The direction the column's header sorts in first, when it is not
        ascending — e.g. `sort_first :desc` for a date read newest first.
        The column carries `"sortFirst"`.
        """
      ],
      caption: [
        type: :atom,
        doc: """
        A table field drawn as a third line under the value and its
        `subtitle`, through `caption_text` — e.g. `caption :created_on` with
        `caption_text "Created {date}"`. Like `subtitle`, it is folded into
        the column. The column carries `"caption": {"path", "text"}`.
        """
      ],
      caption_text: [
        type: :string,
        doc: """
        The caption line's words, translated as display metadata. `{date}`
        is replaced with the `caption` field's value formatted as a date and
        `{value}` with the value as is. Without it the line is the value.
        """
      ],
      help_title: [
        type: :string,
        doc: "The title of the column's header help (see `help`)."
      ],
      help: [
        type: :string,
        doc: """
        Help for the column, opened from an info mark after the header label.
        Paragraphs are separated by blank lines; a line
        `**Term** — text` is a definition. The column carries
        `"help": {"title", "body"}`.
        """
      ]
    ]
  }

  @row_layout %Spark.Dsl.Entity{
    name: :row_layout,
    describe: """
    Card-style record layout for a `:table` component. Each record renders as
    a `Card` with a header row — the `title` field (with the row's actions
    alongside, and the `badge` field's display text when declared) — above an
    N-column grid of caption-labeled `meta` values. Without a `row_layout`,
    records keep rendering as flat rows of cells.
    """,
    examples: [
      """
      row_layout do
        title :name
        badge :is_active
        badge_text true: "Active", false: "Inactive"
        meta [:slug, :referral_type, :trial_days]
        columns 3
      end
      """
    ],
    target: AshA2ui.RowLayout,
    schema: [
      title: [
        type: :atom,
        required: true,
        doc: "The field rendered as the card's heading. Must be one of the table's fields."
      ],
      badge: [
        type: :atom,
        doc: """
        A field rendered as a status badge in the card header. Its display
        text is served per row at the reserved `_badge_<field>` row key:
        the `badge_text` mapping when the value matches, else the humanized
        value.
        """
      ],
      badge_text: [
        type: :keyword_list,
        default: [],
        doc: """
        Display text per badge value, matched against atom (including
        boolean) values — e.g. `badge_text true: "Active", false: "Inactive"`.
        Unmatched values fall back to the humanized value.
        """
      ],
      badge_tones: [
        type: :keyword_list,
        default: [],
        doc: """
        Semantic tone per badge value, matched like `badge_text` — e.g.
        `badge_tones true: :success, false: :neutral`. Tones are
        `:neutral`, `:info`, `:success`, `:warning`, `:danger` and `:accent`;
        renderers map them onto theme tokens. Unmatched values render
        `:neutral`. Served per row at the reserved `_badge_tone_<field>` key
        (the admin catalog's badge column binds it as `tonePath`).
        """
      ],
      badge_help: [
        type: :keyword_list,
        default: [],
        doc: """
        A one-line explanation per badge value, shown as the badge's tooltip,
        matched like `badge_text` — e.g.
        `badge_help active: "Account is currently active"`. Translated as
        display metadata. Served per row at the reserved
        `_badge_help_<field>` key (`""` when unmatched; the admin catalog's
        badge column binds it as `helpPath`). A `{name}` in it is filled from
        the row through `badge_help_values`.
        """
      ],
      badge_help_values: [
        type: :keyword_list,
        default: [],
        doc: """
        The row's own values in its badge's help (admin catalog 3.106), by
        name: `badge_help_values who: :decided_by, when: :decided_on_text`
        fills `{who}` and `{when}` in `badge_help signed: "Signed by {who}
        on {when}"`. Each names a public attribute, calculation or aggregate
        of the table's resource, read with the row whether or not it is one
        of the table's fields, and put in as text, as it is (format a date
        with a calculation). The words are translated first, the values are
        not. A help whose value is missing (`nil`, or a value the reader may
        not see) is left out for that row. Every name needs a `{name}` in a
        `badge_help` text, and every `{name}` a value.
        """
      ],
      meta: [
        type: {:list, :atom},
        doc: """
        The fields rendered in the card's labeled metadata grid, in order.
        Defaults to the table's fields minus `title`, `badge`, `leading`,
        `trailing`, `expand`, `group_by` and `group_subtitle`.
        """
      ],
      trailing: [
        type: {:list, :atom},
        default: [],
        doc: """
        Fields drawn at the end of the row, right-aligned: an amount over its
        unit, a due date. The admin dataGrid's columns for them carry
        `"placement": "trailing"`; the basic card shows them in its metadata
        grid.
        """
      ],
      expand: [
        type: {:list, :atom},
        default: [],
        doc: """
        Fields shown only when the row is opened: an item's notes, a
        message's full text. Declaring any makes each row a disclosure that
        opens below itself (rows start closed and open independently). The
        admin dataGrid's columns for them carry `"placement": "expand"`;
        renderers that do not draw disclosures show them as columns, and the
        basic card shows them in its metadata grid.
        """
      ],
      expand_label: [
        type: :string,
        doc: """
        The words on the disclosure that opens the `expand` fields ("Show
        notes"). The admin dataGrid carries it as `expandLabel` (admin
        catalog 1.16). Translated in the metadata domain. Only with `expand`
        fields.
        """
      ],
      leading: [
        type: :atom,
        doc: """
        A field drawn before the title as a short code: a file's type
        ("PDF"), a unit. The admin dataGrid's column for it carries
        `"placement": "leading"` (admin catalog 1.15); the basic card shows it
        in its metadata grid.
        """
      ],
      group_by: [
        type: :atom,
        doc: """
        A field whose value heads a group of rows: consecutive rows sharing
        it render under one header (a warehouse over its items). Order the
        rows so each group's rows are together (the table's read action or
        query sort). The admin dataGrid's column for it carries
        `"placement": "group"`; the basic card shows it in its metadata grid.
        """
      ],
      group_subtitle: [
        type: :atom,
        doc: """
        A field drawn under the group's header (a warehouse's address), taken
        from the group's first row. Needs `group_by`. Its admin dataGrid
        column carries `"placement": "groupSubtitle"`.
        """
      ],
      receipt: [
        type: {:or, [{:literal, true}, {:tuple, [{:literal, :calc}, :atom]}]},
        doc: """
        A receipt for the record: a button beside its `title` that opens it,
        as a field's `receipt` does. `true` reads the address from
        `<title>_receipt`, `{:calc, :name}` from `:name`. Admin catalog 3.53.
        """
      ],
      mark: [
        type: {:or, [{:one_of, AshA2ui.Mark.marks()}, {:tuple, [{:literal, :calc}, :atom]}]},
        doc: """
        The mark of the record's `title`, as a field's `mark` is the mark of
        its value (see `AshA2ui.Mark`). Admin catalog 3.62. A calculation that
        returns `:none` for a record leaves its title without one (3.77).
        """
      ],
      evidence: [
        type: {:tuple, [{:literal, :calc}, :atom]},
        doc: """
        What the evidence for the record's `title` comes to, as a field's
        `evidence` (see `AshA2ui.Evidence`). It decides the title's mark, and
        `:none` leaves it without one. Admin catalog 3.63.
        """
      ],
      assurance: [
        type: {:tuple, [{:literal, :calc}, :atom]},
        doc: """
        How many of five steps the record's `title` has passed, as a field's
        `assurance` (see `AshA2ui.Gauge`). Admin catalog 3.64.
        """
      ],
      disagreement: [
        type: {:tuple, [{:literal, :calc}, :atom]},
        doc: """
        How far the sources of the record's `title` disagree, as a field's
        `disagreement` (see `AshA2ui.Gauge`). Admin catalog 3.64.
        """
      ],
      gauges: [
        type: {:in, [:title, :foot]},
        default: :title,
        doc: """
        Where the title's `assurance` and `disagreement` are drawn: under the
        `:title`, or at the `:foot` of the row, as wide as it is, so that those of
        a list can be compared from row to row. With `display :rows` or `:cards`.
        Admin catalog 3.77.
        """
      ],
      mark_place: [
        type: {:in, [:round, :beside]},
        default: :round,
        doc: """
        Where the title's mark is drawn: `:round` the title, with its word, or
        `:beside` it, as its sign alone in its outline. The word is then its name and
        its tooltip, and is written where a mark has no sign (an admitted and an
        authorized one). For a list in which a mark is the exception. See
        `AshA2ui.Mark`. Admin catalog 3.81.
        """
      ],
      group_icon: [
        type: :string,
        doc: """
        An icon name for the group headers (`"home"`), carried as the admin
        dataGrid's `groupIcon`; renderers resolve it in their own icon set.
        Needs `group_by`.
        """
      ],
      columns: [
        type: :pos_integer,
        default: 2,
        doc: """
        Number of grid columns the metadata values are laid out in. Values
        are chunked into rows of this many equal-weight columns; the last
        row is padded with empty spacer columns.
        """
      ]
    ]
  }

  @table_sections %Spark.Dsl.Entity{
    name: :sections,
    describe: """
    Dynamic table sets: declares this `:table` component as a **template**
    expanded at runtime into one concrete table per record of a `source`
    resource. Each section's table reads the surface resource scoped by
    `scope_by == <section record's value>`, is headed by the section
    record's `label`, and follows the multi-table data-model contract under
    its runtime name `<component_key>_<sanitized value>`
    (`/records/<runtime name>`, `/query/<runtime name>`). The source read is
    actor-scoped and authorized like any other read. A surface with a
    sectioned table is always a multi-table surface, regardless of how many
    sections the source yields at runtime.

    Without a `source`, the sections are the enumerated values of `scope_by`
    — an `Ash.Type.Enum`'s values or the attribute's `one_of` constraint, in
    declaration order — and no read is issued to enumerate them. `values`
    picks a subset and an order, `labels` overrides headings (otherwise the
    enum's label or the humanized value). Combined with `display :board` on
    the table this renders a board: one lane per value, side by side (see the
    multi-section surfaces topic).

    With `from_rows? true` (and no `source`), the sections are the distinct
    values of `scope_by` among the rows the table's own read returns, as the
    actor: one group per value, in ascending order, each headed by its value
    and its row count (`/_lane_total_<runtime name>`). Use it to group a
    list by a value with no enumeration of its own, such as a task's name.

    A board may split into **swimlanes** on a second enumerated attribute
    (`swimlanes_by`): the stage columns stay side by side and every
    swimlane is a row across them, one cell per (swimlane, lane), headed by
    its label on a background coloured by its tone (`swimlane_tones`).
    """,
    examples: [
      """
      sections do
        source MyApp.Dictionary.Bucket
        scope_by :bucket_id
        label :name
      end
      """,
      """
      sections do
        scope_by :status
        values [:open, :claimed, :completed]
        labels open: "To do"
      end
      """,
      """
      sections do
        scope_by :name
        from_rows? true
      end
      """,
      """
      sections do
        scope_by :stage
        swimlanes_by :severity
        swimlane_values [:emergency, :urgent, :routine]
        swimlane_tones emergency: :danger, urgent: :warning, routine: :success
      end
      """
    ],
    target: AshA2ui.Sections,
    schema: [
      source: [
        type: {:behaviour, Ash.Resource},
        doc: """
        The Ash resource whose records enumerate the sections at render time.
        Optional: without it the sections are the enumerated values of
        `scope_by` (see `values` and `labels`).
        """
      ],
      scope_by: [
        type: :atom,
        required: true,
        doc: """
        The public attribute of the **table's** resource each section's reads
        filter on (`scope_by == <section record's value attribute>`). Without a
        `source` it must have enumerable values: an `Ash.Type.Enum` type or a
        `one_of` constraint.
        """
      ],
      values: [
        type: {:list, {:or, [:atom, :string]}},
        doc: """
        Source-less sections only: the enumerated values of `scope_by` that
        become sections, in this order (`values [:open, :claimed]`). Each
        must be one of the enumerated values. Defaults to all of them, in
        declaration order.
        """
      ],
      labels: [
        type: :keyword_list,
        default: [],
        doc: """
        Source-less sections only: heading overrides per value
        (`labels open: "To do"`). Sections without an entry are headed by
        the enum's label, else the humanized value.
        """
      ],
      swimlanes_by: [
        type: :atom,
        doc: """
        Boards only (`display :board`, sections without a `source`): the
        public attribute or calculation of the table's resource that splits
        the board into swimlanes, rows across every lane. It needs
        enumerable values like a source-less `scope_by` (an `Ash.Type.Enum`
        or a `one_of` constraint) and must differ from `scope_by`. Each
        (swimlane, lane) cell is a table of its own, named
        `<component_key>_<lane>__<swimlane>`, whose reads AND
        `scope_by == lane` and `swimlanes_by == swimlane`. Records whose
        swimlane value is nil or not listed appear in no swimlane.
        """
      ],
      swimlane_values: [
        type: {:list, {:or, [:atom, :string]}},
        doc: """
        The enumerated values of `swimlanes_by` that become swimlanes, top
        to bottom (requires `swimlanes_by`). Defaults to all of them, in
        declaration order.
        """
      ],
      swimlane_labels: [
        type: :keyword_list,
        default: [],
        doc: """
        Swimlane heading overrides per value (`swimlane_labels emergency:
        "Emergency"`; requires `swimlanes_by`). Swimlanes without an entry
        are headed by the enum's label, else the humanized value.
        """
      ],
      swimlane_tones: [
        type: :keyword_list,
        default: [],
        doc: """
        The tone per swimlane value, which colours the swimlane's background
        (`swimlane_tones emergency: :danger, routine: :success`; requires
        `swimlanes_by`). Tones are the `badge_tones` vocabulary: `:neutral`,
        `:info`, `:success`, `:warning`, `:danger` and `:accent`; unlisted
        swimlanes are `:neutral`. Served at the reserved
        `/_swimlane_tone_<component_key>__<swimlane>` path; the AshA2ui
        merged catalog maps it onto the `--a2ui-swimlane-<tone>-*` tokens.
        """
      ],
      from_rows?: [
        type: :boolean,
        default: false,
        doc: """
        Without a `source`: the sections are the distinct values of
        `scope_by` among the rows the table's `read_action` returns, read as
        the actor (no enumeration needed, so `scope_by` may be any public
        attribute). Groups are ordered by value, ascending, and each heading
        shows the value and the group's row count. Rows whose value is nil
        are in no group. List display only; not with `values`, `labels`,
        `swimlanes_by`, `context_filter` or `require_context`. `limit` caps
        the groups.
        """
      ],
      label: [
        type: :atom,
        doc: """
        The source attribute shown as each section's table heading (requires
        `source`). Defaults like an option label (first existing public attribute of `[:name,
        :title, :label, :username, :email]`, else the section value).
        """
      ],
      value: [
        type: :atom,
        doc: """
        The source attribute providing each section's scope value (matched
        against `scope_by`) and its runtime name (requires `source`). Defaults to the source's
        primary key (required explicitly when composite).
        """
      ],
      read_action: [
        type: :atom,
        doc:
          "The source read action enumerating the sections (requires `source`). Defaults to the primary read."
      ],
      sort: [
        type: :atom,
        doc: """
        The source attribute sections are ordered by (ascending; requires
        `source`). Defaults to the resolved `label`.
        """
      ],
      counts_source: [
        type: {:behaviour, AshA2ui.Board.Counts},
        doc: """
        Boards with a `query` only: a module counting every cell in one
        call, in place of one `Ash.count/2` per cell (see
        `AshA2ui.Board.Counts`). A count the module does not give is shown
        as "Not known", never as 0. The module must count only the rows the
        actor and tenant it is given may read.
        """
      ],
      limit: [
        type: :pos_integer,
        default: 50,
        doc:
          "Maximum number of sections rendered (the source read's limit). Without a source it caps the lanes, not the cards per lane, and may not be below the lane count; on a swimlaned board it caps the cells (each one a page read and a count on every render and refresh) and may not be below the cell count."
      ]
    ]
  }

  @editable_record_choice %Spark.Dsl.Entity{
    name: :record_choice,
    describe: """
    `:detail` only (admin catalog 3.96): an editable field whose value is one
    record the person picks, such as a `belongs_to` source attribute or an
    argument the update action passes to a relationship. It names one of the
    `editable` block's `fields`. The options are a read of `resource`
    through `read_action` run as the actor (and tenant), so a record the
    actor cannot read is never offered; each is labelled by `option_label`
    and stands for its `option_value` (the primary key by default); with
    `option_search` the person searches them by text. The chosen value waits
    at `/ui/edits/<card>/values/<field>` until the save bar saves it. The
    server reads the chosen record again as the actor when it is picked and
    when it is saved: a value the actor cannot read is refused at the
    field's input. The same entity as `record_choice` in `editable_document`.
    """,
    examples: [
      """
      editable do
        fields [:title, :payee_name]
        update_action :correct

        record_choice :payee_name do
          resource MyApp.Payee
          read_action :active
          option_label :name
          option_search [:name, :city]
        end
      end
      """
    ],
    target: AshA2ui.EditableDocument.RecordChoice,
    args: [:name],
    schema:
      Keyword.put(@editable_document_record_choice.schema, :name,
        type: :atom,
        required: true,
        doc: """
        The editable field the choice fills. The attribute or argument it
        edits (the field's `edit`, else the field) takes the chosen value,
        cast by its own type.
        """
      )
  }

  @editable %Spark.Dsl.Entity{
    name: :editable,
    describe: """
    Editing in place, on a `:table` or a `:detail` card.

    On a `:table`, the listed fields render as in-row inputs with a per-cell
    Save button dispatching the `"edit_cell"` client action — the server
    runs `update_action` on the identified record with just that field's
    value (cast against the action like any client input). The Save's
    outcome is the surface's `/ui/feedback`, like any other write;
    validation errors are mirrored into the failing row's reserved
    `_error_<field>` key (rendered next to the cell) alongside the standard
    `/errors/<field>` write. Not supported together with a `row_layout`
    (card rows render read-only meta values).

    On a `:detail` card (admin catalog 3.11), choosing or focusing a listed
    field's value opens it as an input in place; Enter or leaving it keeps a
    change, Escape drops it. Nothing is written yet: the change waits, with
    every other unsaved change on the surface, until the surface's
    `save_bar` saves them (the `"save_changes"` client action runs each
    card's `update_action` on its record with its changed fields, all in one
    transaction). A field's `edit` names the attribute it edits when the
    field shown is a display calculation. `visible` gates editing per
    record, on the server too, and `update_action_when` saves some records
    through another update action. A `record_choice` (admin catalog 3.96)
    makes a field's value a record the person picks from a searchable list.
    The basic catalog draws the card read-only.
    """,
    examples: [
      """
      editable do
        fields [:replacement]
        update_action :update_replacement
      end
      """,
      """
      component :detail, :facts do
        context :order
        fields [:title, :total_text]

        editable do
          fields [:title, :total_text]
          update_action :correct
          visible :correctable
        end
      end
      """
    ],
    target: AshA2ui.Editable,
    entities: [record_choices: [@editable_record_choice]],
    schema: [
      fields: [
        type: {:list, :atom},
        required: true,
        doc: """
        The fields a person edits. Each must be one of the component's
        fields, and its attribute (a detail field's `edit`, else the field)
        accepted by the resolved `update_action`.
        """
      ],
      update_action: [
        type: :atom,
        doc: """
        The update action the edits run (with only the changed fields'
        values). Defaults to the primary update of the record's resource: the
        table's, or the detail card's context's.
        """
      ],
      visible: [
        type: :atom,
        doc: """
        `:detail` only: a public attribute, calculation or aggregate of the
        card's record saying whether a person may edit it: `true` offers
        editing, anything else draws the card read-only. Enforced on the
        server too: a save naming a record that does not offer it is
        refused. Without it every record offers editing.
        """
      ],
      update_action_when: [
        type: :keyword_list,
        default: [],
        doc: """
        `:detail` only: records that save through another update action,
        as `field: action` pairs. A record on which `field` (a public
        boolean attribute, calculation or aggregate) is `true` offers
        editing whatever `visible` says, and a save of it runs `action`
        instead of `update_action`; the first pair that holds wins. Only the
        editable fields `action` accepts open as inputs on such a record,
        and a save naming another is refused. For records whose edits are
        not the same write, for instance a correction on some records and
        an ordinary update on others.
        """
      ]
    ]
  }

  @save_bar_confirm %Spark.Dsl.Entity{
    name: :confirm,
    describe: """
    The dialog a save opens while fields under review still wait (admin
    catalog 3.11): Cancel (with Escape, the close button and the backdrop)
    closes it with nothing saved; the save choice saves the changes; the
    `then` choice saves them and then runs `then_action` on the bar's
    record, in the same transaction. Nothing waiting, a save saves at once,
    without the dialog.

    `title` and `message` may hold `%{count}`, the number of fields still
    waiting; `title_one` and `message_one` are the forms for one.
    """,
    examples: [
      """
      confirm do
        title "Save with %{count} fields not reviewed?"
        title_one "Save with 1 field not reviewed?"
        message "You can come back to them later."
        save_label "Save progress"
        then_label "Save and mark reviewed"
        then_action :review
        then_visible :review_open
      end
      """
    ],
    target: AshA2ui.SaveBar.Confirm,
    schema: [
      title: [type: :string, required: true, doc: "The dialog's title. Translated."],
      title_one: [type: :string, doc: "The title when one field waits. Translated."],
      message: [type: :string, doc: "The dialog's text. Translated."],
      message_one: [type: :string, doc: "The text when one field waits. Translated."],
      cancel_label: [
        type: :string,
        doc: "The cancel button. Translated. Defaults to the library's \"Cancel\"."
      ],
      save_label: [
        type: :string,
        doc:
          "The choice that saves the changes only. Translated. Defaults to the library's \"Save\"."
      ],
      then_action: [
        type: :atom,
        doc: """
        An update action of the bar's record run after the changes are
        saved, in the same transaction, with no input (marking the record
        reviewed). Without it the dialog offers no second choice.
        """
      ],
      then_label: [
        type: :string,
        doc: "The choice that saves and runs `then_action`. Translated."
      ],
      then_visible: [
        type: :atom,
        doc: """
        A public attribute, calculation or aggregate of the bar's record
        saying whether `then_action` is offered on it: `true` offers it.
        Enforced on the server too. Without it it is always offered.
        """
      ],
      then_action_when: [
        type: :keyword_list,
        default: [],
        doc: """
        Records on which the `then` choice runs another update action, as
        `field: action` pairs (admin catalog 3.105, as an editable card's
        `update_action_when`). On a record where `field` (a public boolean
        attribute, calculation or aggregate of the bar's record) is `true`,
        the choice is offered whatever `then_visible` says, and it runs
        `action` instead of `then_action`, with no input, in the same
        transaction; the first pair that holds wins. The choice's words stay
        `then_label` and `then_saved_message`. Needs a `then_action`.
        """
      ],
      then_saved_message: [
        type: :string,
        doc: "The outcome's message after the `then` choice. Translated. Defaults to the bar's."
      ],
      then_when_clear: [
        type: :boolean,
        default: false,
        doc: """
        Whether a save with nothing waiting runs `then_action` too, without
        the dialog, while the record offers it: the last fields reviewed,
        saving finishes the review.
        """
      ]
    ]
  }

  @step_bar_previous %Spark.Dsl.Entity{
    name: :previous,
    describe: """
    The link back to the step before, at the start of the step bar
    (addressed like a breadcrumb `crumb`). The stock bar draws it with a
    leading chevron.
    """,
    examples: [~s(previous "Previous: Choose a template", href: "/records/new", live: :navigate)],
    target: AshA2ui.StepBar.Previous,
    args: [:label],
    schema: [
      label: [
        type: :string,
        required: true,
        doc: "The link's words, translated in the metadata domain."
      ],
      href: [type: :string, doc: "The address."],
      page: [
        type: :atom,
        doc: """
        A key of the host page's values (`/page/<key>`, see
        `AshA2ui.Info.build_surface/2`'s `:page`): its value, when present,
        is the address instead of `href`.
        """
      ],
      live: [
        type: {:one_of, [:navigate, :patch]},
        doc: """
        Follow the link inside the LiveView (`:navigate` or `:patch`), as a
        breadcrumb `crumb`'s `live`.
        """
      ]
    ]
  }

  @step_bar_action %Spark.Dsl.Entity{
    name: :step_action,
    describe: """
    A way on from the step, at the end of the step bar, in declaration
    order (the secondary ones, the `separator`, then the primary ones). A
    navigation (`href`, `page`, or `href_field` with a `selection`) or an
    action (`run`, with a `selection`). With `selection` it is drawn
    disabled while that table has no selected row.
    """,
    examples: [
      ~s(step_action :blank, label: "Start blank", href: "/records/new/details"),
      """
      step_action :proceed do
        label "Proceed with selected"
        variant :primary
        selection :table
        href_field :continue_href
      end
      """
    ],
    target: AshA2ui.StepBar.Action,
    args: [:name],
    schema: [
      name: [type: :atom, required: true, doc: "The action's name, unique in the bar."],
      label: [
        type: :string,
        doc:
          "The button's words, translated in the metadata domain. Defaults to the humanized name."
      ],
      variant: [
        type: {:one_of, [:primary, :secondary]},
        default: :secondary,
        doc: "The button's emphasis. The primary ones are drawn last, after the `separator`."
      ],
      tone: [
        type: {:in, [:danger]},
        doc: """
        `:danger` draws the button as one that refuses, removes or stops (an
        `action`'s `tone`, admin catalog 3.59). An action that `run`s a row
        action takes the tone its `action` entity declares.
        """
      ],
      href: [type: :string, doc: "The address."],
      page: [
        type: :atom,
        doc: """
        A key of the host page's values (`/page/<key>`, see
        `AshA2ui.Info.build_surface/2`'s `:page`): its value, when present,
        is the address instead of `href`.
        """
      ],
      live: [
        type: {:one_of, [:navigate, :patch]},
        doc: """
        Follow the link inside the LiveView (`:navigate` or `:patch`), as a
        breadcrumb `crumb`'s `live`.
        """
      ],
      selection: [
        type: :atom,
        doc: """
        A `:table` component of the surface (its name, or `as` when it has
        one) declared `select_row true`: the action waits for a row to be
        selected there, and `href_field` and `run` read that row.
        """
      ],
      href_field: [
        type: :atom,
        doc: """
        A field of the selected row (one the table loads) holding the
        address, instead of `href`. Needs `selection`.
        """
      ],
      run: [
        type: :atom,
        doc: """
        One of the `selection` table's `row_actions`, run on the selected
        row through the `"invoke"` envelope its own row button sends.
        """
      ],
      when_selected: [
        type: :keyword_list,
        keys: [
          variant: [
            type: {:one_of, [:primary, :secondary]},
            required: true,
            doc: "The button's emphasis while the table has a selected row."
          ],
          selection: [
            type: :atom,
            doc: """
            The `select_row` table to follow (its name, or `as`). Defaults
            to the action's own `selection`.
            """
          ]
        ],
        doc: """
        The variant the action takes while a row is selected in a table
        (admin catalog 3.44), e.g. `when_selected variant: :secondary,
        selection: :table`: a way on that is primary while nothing is
        picked steps back once a row is. `variant` stays the one without a
        selection.
        """
      ],
      until_selected: [
        type: {:one_of, [:disabled, :hidden]},
        default: :disabled,
        doc: """
        How an action with `selection` waits while nothing is selected:
        drawn `:disabled` (the default), or `:hidden` (admin catalog 3.44).
        """
      ]
    ]
  }

  @step_bar %Spark.Dsl.Entity{
    name: :step_bar,
    describe: """
    The bar pinned to the bottom of a page that is one step of a flow
    (admin catalog 3.37): `previous` at the start, the `step_action`s at
    the end. A primary action can wait for a row selected in the surface's
    table (`selection`, with the table's `select_row`). Drawn by the admin
    catalog's `stepBar`, which a host can swap; the basic catalog draws
    none. See `AshA2ui.StepBar`.
    """,
    examples: [
      """
      step_bar do
        separator "or"
        previous "Previous: Choose a template", href: "/records/new"

        step_action :blank, label: "Start blank", href: "/records/new/details"

        step_action :proceed do
          label "Proceed with selected"
          variant :primary
          selection :table
          href_field :continue_href
        end
      end
      """
    ],
    target: AshA2ui.StepBar,
    entities: [previous: [@step_bar_previous], actions: [@step_bar_action]],
    singleton_entity_keys: [:previous],
    schema: [
      label: [
        type: :string,
        default: "Step actions",
        doc: "The bar's accessible name, translated in the metadata domain."
      ],
      separator: [
        type: :string,
        doc: """
        Words drawn between the secondary and the primary actions, when the
        bar has both (e.g. "or"). Translated in the metadata domain.
        """
      ]
    ]
  }

  # Admin catalog 3.93: the document's leave guard (3.31), on a save bar.
  @save_bar_leave_guard %Spark.Dsl.Entity{
    @editable_document_leave_guard
    | describe: """
      Asks before the person leaves the page with changes the bar holds
      (admin catalog 3.93), as an `editable_document`'s `leave_guard` does
      (3.31): once any change waits under the bar, a click on any link out
      of the page (a LiveView patch or navigate link, a live link the
      surface drew, a plain link) and LiveView's back and forward open a
      dialog with the host's words, whose keep choice (with Escape and the
      backdrop) stays on the page and whose discard choice drops the
      changes and goes on. Leaving the page by the browser (closing the
      tab, reloading, typing an address) asks with the browser's own
      prompt. A successful save or Discard stands it down. A navigation
      the server starts (`push_navigate` from an event) is not asked about.
      """,
      examples: [
        """
        leave_guard do
          title "Leave without saving?"
          body "Your changes to this order will be lost."
          keep_label "Keep editing"
          discard_label "Discard and leave"
        end
        """
      ]
  }

  @save_bar %Spark.Dsl.Entity{
    name: :save_bar,
    describe: """
    The bar pinned to the bottom of the page while a person has unsaved
    changes to the surface's editable `:detail` cards (admin catalog 3.11):
    its message, how many fields under review still wait, Discard (drops
    every change) and Save (saves them all through the `"save_changes"`
    client action, each card's `update_action` on its record, in one
    transaction). A refused save keeps the changes and says why: each
    field's error at its input, the rest as the outcome. A `confirm` asks
    first while fields still wait. Unsaved changes survive a refresh of the
    surface's data. With `show_while_waiting` it also shows while fields
    under review wait, before anything changed (admin catalog 3.14). The
    rows of the context's tables count with its fields, as a
    `review_summary` counts them (3.16).
    With `status_reviewed` it also counts the fields reviewed so far (3.17).
    With `show_always` it stays on the record while nothing changed, reading
    `message_saved` with Save disabled (3.93); with a `leave_guard` it asks
    before the person leaves the page with changes it holds (3.93).
    With `saved_message_when` the message after a save is chosen by the
    bar's record as saved (admin catalog 3.98).
    """,
    examples: [
      """
      save_bar do
        context :order
        message "You have unsaved changes"
        status "%{count} to check"
        saved_message "Changes saved."
      end
      """,
      """
      save_bar do
        context :order
        message "You have unsaved changes"
        saved_message "Changes saved."
        saved_message_when repricing: "Changes saved. The totals are being worked out again."
      end
      """,
      """
      save_bar do
        context :order
        message "You have unsaved changes"
        message_waiting "Reviewing the order"
        status "%{count} to check"
        status_reviewed "%{count} checked"
        show_while_waiting :correctable
      end
      """,
      """
      save_bar do
        context :order
        message "You have unsaved changes"
        message_saved "All changes saved"
        show_always :drafting

        leave_guard do
          title "Leave without saving?"
          body "Your changes to this order will be lost."
        end
      end
      """
    ],
    target: AshA2ui.SaveBar,
    entities: [confirm: [@save_bar_confirm], leave_guard: [@save_bar_leave_guard]],
    singleton_entity_keys: [:confirm, :leave_guard],
    schema: [
      context: [
        type: :atom,
        required: true,
        doc: """
        The context whose record the bar reads: its fields under review (a
        `review` field on any `:detail` of the context) are the ones it
        counts, and its `confirm`'s `then_action` runs on it.
        """
      ],
      message: [
        type: :string,
        doc: "The bar's message. Translated."
      ],
      message_waiting: [
        type: :string,
        doc: "The bar's message while fields under review still wait. Translated."
      ],
      status: [
        type: :string,
        doc:
          "A tag counting the fields still waiting, with `%{count}`, shown while any wait. Translated."
      ],
      status_one: [type: :string, doc: "The tag when one field waits. Translated."],
      status_reviewed: [
        type: :string,
        doc: """
        Admin catalog 3.17: a tag counting the fields under review a person
        has reviewed, with `%{count}`, drawn after `status`. A field counts
        while its review state is `"reviewed"` (checked, or a saved
        correction) and, with `edit_reviews`, while it holds an unsaved
        change (saving it reviews it); so does each table row the bar
        counts (3.16) once nothing on it waits and a review is reviewed.
        Shown while the review is open (a field or row still waits) and at
        least one is reviewed.
        Translated.
        """
      ],
      status_reviewed_one: [
        type: :string,
        doc: "The reviewed tag when one field is reviewed. Translated."
      ],
      save_label: [
        type: :string,
        doc: "The Save button. Translated. Defaults to the library's \"Save changes\"."
      ],
      discard_label: [
        type: :string,
        doc: "The Discard button. Translated. Defaults to the library's \"Discard changes\"."
      ],
      saved_message: [
        type: :string,
        doc:
          "The outcome's message after a save. Translated. Defaults to the library's \"Changes saved.\""
      ],
      saved_message_when: [
        type: :keyword_list,
        default: [],
        doc: """
        Admin catalog 3.98: messages after a save chosen by the bar's record
        as saved, as `field: "message"` pairs. Each `field` is a public
        boolean attribute, calculation or aggregate of the bar's record
        (the record of `context`, whichever cards were saved). After the
        save commits the record is read again as the actor, and the first
        pair whose field is `true` gives the message; otherwise
        `saved_message`. A `then` choice whose `confirm` declares a
        `then_saved_message` says that instead. A record the actor can no
        longer read, or whose read fails, says `saved_message`: the save
        has committed. The fields are read with the
        bar's record, so they reach the client like any field of it.
        Translated.
        """
      ],
      edit_reviews: [
        type: :boolean,
        default: false,
        doc: """
        Whether saving an edited field reviews it (the host's update action
        records the review), so the count of fields still waiting leaves out
        the ones being edited.
        """
      ],
      show_while_waiting: [
        type: {:or, [:boolean, :atom]},
        default: false,
        doc: """
        Admin catalog 3.14: whether the bar also shows while fields under
        review still wait, before anything changed (a review the person
        works through: the bar reads `message_waiting` with its `status`,
        and Save opens the `confirm`). `true` shows it on every record; a
        public attribute, calculation or aggregate of the bar's record shows
        it where that is `true` (who may save there). Discard shows only
        while a change waits, and a save with no change sends nothing but
        the `confirm`'s `then` choice. Off by default: the bar shows only
        while a change waits.
        """
      ],
      show_always: [
        type: {:or, [:boolean, :atom]},
        default: false,
        doc: """
        Admin catalog 3.93: whether the bar stays on the record while nothing
        changed, for a record a person is still drafting. With nothing
        changed it reads `message_saved` with Save disabled and no Discard;
        a change turns it into the usual unsaved bar (`message`, Save and
        Discard), and Discard or a save turns it back. `true` keeps it on
        every record; a public attribute, calculation or aggregate of the
        bar's record keeps it where that is `true`. Where `show_while_waiting`
        also holds, fields under review waiting take precedence over the
        saved state. Off by default.
        """
      ],
      message_saved: [
        type: :string,
        doc: """
        Admin catalog 3.93: the bar's message while `show_always` keeps it
        up with nothing changed (e.g. "All changes saved"). Translated.
        Defaults to the library's "All changes saved".
        """
      ],
      id: [type: :string, doc: "A DOM id for the bar."]
    ]
  }

  @primary_action %Spark.Dsl.Entity{
    name: :primary_action,
    describe: """
    Draws a `:table`'s primary row action (the row click: the
    `select_context` selection, else View) as one button per row in a final
    column, with a label and a variant chosen per row. For a list whose last
    column reads "Review", "Approve" or "View" depending on the record, all
    opening it. The button dispatches exactly what the row click does.

    Rows carry the button's label at the reserved `_primary_label` key and
    its variant at `_primary_variant`. Without `primary_action` nothing
    changes.
    """,
    examples: [
      """
      primary_action do
        label_from :next_step
        labels review: "Review", approve: "Approve", view: "View"
        variants review: :primary, approve: :default, view: :borderless
      end
      """,
      """
      primary_action do
        label "Select"
        icon :chevron_right
        icon_position :trailing
      end
      """,
      """
      primary_action do
        label_from :choice
        labels current: "Selected"
        variants current: :primary
        icon :chevron_right
        icons current: :check
        icon_position :trailing
      end
      """
    ],
    target: AshA2ui.PrimaryAction,
    schema: [
      label_from: [
        type: :atom,
        doc: """
        A public attribute, calculation or aggregate of the table's resource
        whose value picks the row's `labels` and `variants` entries. It is
        loaded for the table; it need not be one of the table's fields.
        """
      ],
      labels: [
        type: :keyword_list,
        default: [],
        doc: """
        The button's label per `label_from` value (atom values, or string
        values by name), e.g. `labels review: "Review", view: "View"`.
        """
      ],
      variants: [
        type: :keyword_list,
        default: [],
        doc: """
        The button's variant per `label_from` value, matched like `labels`:
        `:default`, `:primary` or `:borderless` (the A2UI Button variants).
        """
      ],
      label: [
        type: :string,
        doc: """
        The label for rows whose value has no `labels` entry (and for every
        row without `label_from`). Defaults to the row click's own label.
        """
      ],
      variant: [
        type: {:in, [:default, :primary, :borderless]},
        default: :default,
        doc: "The variant for rows whose value has no `variants` entry."
      ],
      width: [
        type: :pos_integer,
        doc: "A fixed width in pixels for the button column (`rowClick.width`)."
      ],
      icon: [
        type: :atom,
        doc: """
        An icon drawn in the button beside its label (admin catalog 3.35),
        from `AshA2ui.Column.icons/0` (`:chevron_right` for a row that moves
        on to a next step). Decorative: the label stays the button's name.
        """
      ],
      icon_position: [
        type: {:in, [:leading, :trailing, :only]},
        doc: """
        Where the icon sits: `:leading` (before the label, the default) or
        `:trailing` (after it), on every row. `:only` (admin catalog 3.77)
        draws the icon in place of the label, which stays the button's name and
        is its tooltip. Needs `icon` or `icons`.
        """
      ],
      icons: [
        type: :keyword_list,
        default: [],
        doc: """
        The icon per `label_from` value (admin catalog 3.46), matched like
        `labels`: a name from `AshA2ui.Column.icons/0`, or `nil` for no
        icon on those rows, e.g. `icons selected: :check, locked: nil`.
        Values without an entry get `icon`.
        """
      ],
      shown: [
        type: {:in, [:always, :on_focus]},
        default: :always,
        doc: """
        When the button is seen (admin catalog 3.77). A press anywhere on the row
        does what the button does, so a list may leave it out of sight:
        `:on_focus` keeps it for the keyboard and for assistive technology, and
        shows it over the end of its row while it has the focus.
        """
      ]
    ]
  }

  @row_link %Spark.Dsl.Entity{
    name: :row_link,
    describe: """
    A quiet secondary link in each row of a `:table` ("Preview", with an eye
    icon), drawn by the admin data grid before the row's primary action. Its
    address comes from the row: `href` names a field of the table's
    resource whose value is the address, so each row links to its own page.
    A row whose value is `nil` or `""` has no link.

    Rows carry the address at the reserved `_row_link_href` key. Without
    `row_link` nothing changes.
    """,
    examples: [
      """
      row_link do
        label "Preview"
        icon :eye
        href :preview_url
        new_tab true
      end
      """
    ],
    target: AshA2ui.RowLink,
    schema: [
      label: [
        type: :string,
        required: true,
        doc: "The link's words, translated in the metadata domain."
      ],
      icon: [
        type: :atom,
        doc: """
        An icon drawn after the words, from `AshA2ui.Column.icons/0` (e.g.
        `:eye`). Decorative: the words name the link.
        """
      ],
      href: [
        type: :atom,
        required: true,
        doc: """
        A public attribute, calculation or aggregate of the table's resource
        whose value is the row's address (`/records/42/preview`, or an
        absolute address). It is loaded for the table; it need not be one of
        the table's fields.
        """
      ],
      new_tab: [
        type: :boolean,
        default: false,
        doc: "Open the address in a new browser tab."
      ]
    ]
  }

  @export %Spark.Dsl.Entity{
    name: :export,
    describe: """
    CSV file export for a `:table` or `:report` component: renders an
    "Export CSV" button dispatching the `"export"` client action; the server
    re-runs the component's data (a table honors its current query state and
    context scope; a report its current params) and answers with a
    `callRendererFunction` to `downloadFile` carrying a base64 `text/csv`
    data URL (see `AshA2ui.Export`). With `column_select`, per-column checkboxes bound
    under the reserved `/export/<name>/columns/<field>` paths let the user
    pick the exported columns.
    """,
    examples: [
      """
      export do
        filename "misspellings.csv"
        column_select true
      end
      """,
      """
      export do
        filename "contracts.csv"
        columns [:name, :value, :status, :currency]
      end
      """
    ],
    target: AshA2ui.Export,
    schema: [
      filename: [
        type: :string,
        doc: ~s(The downloaded file's name. Defaults to "<component name>.csv".)
      ],
      columns: [
        type: {:list, :atom},
        doc: """
        The exportable columns (header order). Defaults to all of the
        component's fields. On a `:report`, each must be one of the report's
        fields. On a `:table`, each is one of the table's fields or any
        public attribute, calculation or aggregate of the table's resource:
        a column the table does not show is loaded for the export read only
        and headed with its humanized name (or its `field` override's
        `label`).
        """
      ],
      column_select: [
        type: :boolean,
        default: false,
        doc: """
        Render one checkbox per exportable column (bound to the reserved
        `/export/<name>/columns/<field>` paths); the export includes only
        the checked columns.
        """
      ],
      limit: [
        type: :pos_integer,
        default: 10_000,
        doc: """
        Row cap of a table export (the export read's page size — a table
        export ignores the on-screen pagination but keeps search, filters
        and preset). Ignored on reports.
        """
      ]
    ]
  }

  @alert_message_link %Spark.Dsl.Entity{
    name: :message_link,
    describe: """
    A link inside an alert's message (admin catalog 3.42), in place of the
    `%{link}` placeholder of the alert's `message` text. Its words and its
    address come from the context's record, so the sentence names the
    record it links to ("Filled in from the *Spring audit* request."). The
    text is translated as a pattern, the placeholder kept, so a translation
    places the link where its language puts it.

    The stock admin alert draws it as an inline link; a host that swaps
    the alert gets the parts: the words before the link, its words, its
    address, whether it opens a new tab, and the words after it. A record
    with no address draws the link's words as plain text. An address with
    a script scheme (`javascript:`, `vbscript:`, `data:`) is never
    followed. The alert's own `link_href`/`link_label` link is separate and
    unchanged.
    """,
    examples: [
      """
      alert do
        variant :ai
        title "These values were filled in for you"
        message "Filled in from the %{link} request."

        message_link do
          label :request_title
          href :request_url
          new_tab true
        end
      end
      """
    ],
    target: AshA2ui.Alert.MessageLink,
    schema: [
      label: [
        type: :atom,
        required: true,
        doc: """
        A public attribute, calculation or aggregate of the context's record
        holding the link's words. Read with the record at
        `/detail/<context>/<field>`.
        """
      ],
      href: [
        type: :atom,
        required: true,
        doc: """
        A public attribute, calculation or aggregate of the context's record
        holding the link's address (a page, or an absolute address). No
        value, no link: the words are drawn as plain text.
        """
      ],
      new_tab: [
        type: :boolean,
        default: false,
        doc: "Open the address in a new browser tab."
      ]
    ]
  }

  @alert %Spark.Dsl.Entity{
    name: :alert,
    describe: """
    Draws a `:detail` component as an alert instead of a card (admin catalog
    3.5): a title, a message read from the context's record and an optional
    link, toned by `variant`. For a notice about the record the page shows
    ("This order is on hold"), usually declared `lead true` so it sits under
    the page header. Give the component a `visible` field to show it only
    on some records.

    The message may instead be declared text (admin catalog 3.42) with a
    link inside it: a `%{link}` placeholder that the alert's `message_link`
    fills with a link read from the record.
    """,
    examples: [
      """
      component :detail, :on_hold do
        context :order
        lead true
        visible :on_hold?

        alert do
          variant :warning
          title "This order is on hold"
          message :hold_note
          link_href :hold_href
          link_label :hold_link
        end
      end
      """
    ],
    target: AshA2ui.Alert,
    schema: [
      variant: [
        type: {:one_of, [:info, :success, :warning, :danger, :neutral, :ai]},
        default: :info,
        doc: """
        The alert's tone. `:ai` (admin catalog 3.32) marks content filled in
        for the person ("These values were filled in for you; check them"),
        so it reads apart from an ordinary notice. The stock catalogs draw it
        as `:info`; a host that swaps the alert draws its own.
        """
      ],
      layout: [
        type: {:one_of, [:inline, :section]},
        default: :inline,
        doc: """
        `:inline` sits with the content around it; `:section` spans the page
        with its link at the end, for a notice that is about the whole page.
        """
      ],
      title: [
        type: :string,
        doc: "The alert's title, translated in the metadata domain."
      ],
      message: [
        type: {:or, [:atom, :string]},
        doc: """
        The alert's text. An atom names a public attribute, calculation or
        aggregate of the context's record holding it, read with the record
        at `/detail/<context>/<field>`. A string (admin catalog 3.42) is the
        text itself, translated in the metadata domain; its `%{link}`
        placeholder is the alert's `message_link`, which it then requires.
        """
      ],
      link_href: [
        type: :atom,
        doc: """
        A field of the context's record holding the address of the alert's
        link (a page, or `#<anchor>` for a place on this page). No value, no
        link.
        """
      ],
      link_label: [
        type: :atom,
        doc: "A field of the context's record holding the link's words."
      ]
    ],
    entities: [message_link: [@alert_message_link]],
    singleton_entity_keys: [:message_link]
  }

  @review_summary %Spark.Dsl.Entity{
    name: :review_summary,
    describe: """
    Sums up, on an `alert` `:detail`, the review of the record its context
    selects (admin catalog 3.6): how many of the surface's `review` fields
    still wait for a person (`pending` or `missing`), and a link to the
    first of them in declaration order, to the section of the card holding
    it (its `section_nav` anchor, else the section's id). With nothing
    waiting the link is `fallback_href`. The alert's `message` stays the
    host's words; the count rides beside it. See `AshA2ui.ReviewSummary`.
    """,
    examples: [
      """
      component :detail, :to_review do
        context :order
        lead true
        visible :to_review?

        alert do
          variant :warning
          title "Check what was read from the document"
          message :review_note
        end

        review_summary do
          link_label "Go to the first field to check"
          fallback_href "#notes"
          fallback_label "Go to notes"
        end
      end
      """
    ],
    target: AshA2ui.ReviewSummary,
    schema: [
      link_label: [
        type: :string,
        doc: """
        The link's words while a field waits, translated in the metadata
        domain. Defaults to "Go to the first field to review".
        """
      ],
      fallback_href: [
        type: :string,
        doc: "Where the link goes once nothing waits (`#notes`). No link without it."
      ],
      fallback_label: [
        type: :string,
        doc: "The link's words once nothing waits, translated in the metadata domain."
      ]
    ]
  }

  @header_crumb %Spark.Dsl.Entity{
    name: :crumb,
    describe: """
    One step of the page header's breadcrumb, before the page's own title
    (which ends the breadcrumb). `page` names a value the host page writes
    at `/page/<key>`: when set, it replaces `href` (a list's address with the
    filters the person left it with). `live` makes the step a live link: on
    a LiveView transport a plain click navigates inside the LiveView instead
    of loading the page.
    """,
    examples: [
      ~s(crumb "Orders", href: "/orders", page: :back),
      ~s(crumb "Orders", href: "/orders", page: :back, live: :navigate)
    ],
    target: AshA2ui.PageHeader.Crumb,
    args: [:label],
    schema: [
      label: [
        type: :string,
        required: true,
        doc: "The step's words, translated in the metadata domain."
      ],
      href: [type: :string, doc: "The step's address."],
      page: [
        type: :atom,
        doc: """
        A key of the host page's values (`/page/<key>`, see
        `AshA2ui.Info.build_surface/2`'s `:page`): its value, when present,
        is the step's address instead of `href`.
        """
      ],
      live: [
        type: {:one_of, [:navigate, :patch]},
        doc: """
        Follow the step inside the LiveView: `:navigate` as `push_navigate`
        (another LiveView; LiveView loads the page when it cannot), `:patch`
        as `push_patch` (this LiveView's own address). The `AshA2ui` hook
        does it on a plain primary click of a same-origin address; a
        modified click, a renderer that does not know the key and a page
        without the hook follow `href` as a normal link.
        """
      ]
    ]
  }

  @header_item_schema [
    field: [
      type: :atom,
      required: true,
      doc: """
      A public attribute, calculation or aggregate of the header's context
      record holding the item's text. An empty value hides the item.
      """
    ],
    tone: [
      type: :atom,
      doc: """
      A field of the record holding the item's tone: `info`, `success`,
      `warning`, `danger`, `neutral`, `pending`, `accent` or `gray`.
      """
    ],
    icon: [type: :string, doc: "An icon drawn before the item's text."],
    icon_field: [
      type: :atom,
      doc: "A field of the record holding the icon's name, instead of `icon`."
    ],
    help: [
      type: :string,
      doc: "A tooltip explaining the item, translated in the metadata domain."
    ],
    help_field: [
      type: :atom,
      doc: "A field of the record holding the tooltip, instead of `help`."
    ],
    help_label: [
      type: :string,
      doc: """
      The accessible name of the tooltip's trigger, when the tooltip hangs
      off an info mark after the text rather than off the item itself.
      """
    ]
  ]

  @header_tag %Spark.Dsl.Entity{
    name: :tag,
    describe: """
    A tag in the page header's line under the title: the record's state in a
    word or two, coloured by `tone`, explained by its `help`. Tags come
    before the `meta` items.
    """,
    examples: [
      """
      tag :status_text do
        tone :status_tone
        help_field :status_help
      end
      """
    ],
    target: AshA2ui.PageHeader.Item,
    args: [:field],
    auto_set_fields: [kind: :tag],
    schema: @header_item_schema
  }

  @header_meta %Spark.Dsl.Entity{
    name: :meta,
    describe: """
    A line of text in the page header's line under the title, after its
    tags: a date, a note, a summary. `tone` colours it.
    """,
    examples: [
      """
      meta :renewal_note do
        icon_field :renewal_icon
        help_field :renewal_help
        help_label "About this renewal"
      end
      """
    ],
    target: AshA2ui.PageHeader.Item,
    args: [:field],
    auto_set_fields: [kind: :meta],
    schema: @header_item_schema
  }

  @header_action %Spark.Dsl.Entity{
    name: :header_action,
    describe: """
    A button in the page header. With `href` it is a link to the address a
    field of the record holds (no address, no button). With `run` it runs
    an update action of the record, or a generic action of its
    resource that takes the record's id as `record_id`: offered only while
    `visible` holds, the `visible_when` of its `action` entity holds on the
    record and `Ash.can?/3` says the person may run it, re-checked
    on the server when chosen (the `page_action` handler action). When that
    action's `action` entity declares `prompt_fields`, the button asks for
    them first, in the prompt a row action opens (admin catalog 3.91).

    A button that `run`s an action whose rule says something against it now
    (`AshA2ui.Refusal`) stays in its place, drawn as not available with the
    rule's reasons as its tooltip, and pressing it only shows them. A link
    that `leads_to` an action, such as one to the page where it is filled in
    and sent, is offered and refused as a button that runs it would be
    (admin catalog 3.102).
    """,
    examples: [
      """
      header_action :approve do
        run :approve
        visible :awaiting_approval?
        variant :primary
      end
      """,
      """
      header_action :invoice do
        label "Open invoice"
        href :invoice_url
      end
      """,
      """
      header_action :send do
        href :send_url
        leads_to :send_for_approval
        variant :primary
      end
      """
    ],
    target: AshA2ui.PageHeader.Action,
    args: [:name],
    schema: [
      name: [type: :atom, required: true, doc: "The button's name, unique in the header."],
      label: [
        type: :string,
        doc: """
        The button's words, translated in the metadata domain. Defaults to
        the `run` action's label (its `action` entity's, else its humanized
        name), else the humanized name.
        """
      ],
      run: [
        type: :atom,
        doc: """
        An update action of the header's context record, or a generic action
        of its resource that takes the record's id as `record_id`, run with no input
        other than its `inputs`, and the values of its prompt when its
        `action` entity declares `prompt_fields`.
        """
      ],
      inputs: [
        type: :keyword_list,
        default: [],
        doc: """
        Arguments of the `run` action, each from a public field of the record
        as the page shows it: `inputs digest: :shown_digest`. The value is the
        one the person saw when they pressed the button, not the record's
        value when the action runs, so an action can refuse a record that has
        changed since it was shown. A value the client does not send is not
        sent to the action. With a prompt, they are read when the button
        opens it, and a value of the prompt never replaces one. With `run`
        only.
        """
      ],
      href: [
        type: :atom,
        doc: "A field of the record holding the link's address."
      ],
      leads_to: [
        type: :atom,
        doc: """
        The action of the record that the link's address is the place of: an
        update action, or a generic action that takes the record's id as
        `record_id`, as for `run` (admin catalog 3.102). The link is then
        offered as a button that runs it would be: while `visible` holds, the
        `visible_when` of its `action` entity holds on the record and
        `Ash.can?/3` says the person may run it. While the action's
        `AshA2ui.Refusal` rule gives a reason, the link is drawn as not
        available with the reasons as its tooltip (without an address too),
        and is not followed. Only an update action has such a rule: a link
        to a generic action is offered by its conditions and policies and
        never drawn as refused. Its words and tone default to the action's,
        as for `run`. Following the link runs nothing: where the page at its
        address runs the action, the rule refuses it there with the same
        reasons. With `href` only.
        """
      ],
      visible: [
        type: :atom,
        doc: """
        A boolean field of the record: the button is offered only while it
        is `true`. Without it, a link shows while it has an address and an
        action while the person may run it.
        """
      ],
      variant: [
        type: {:one_of, [:primary, :secondary, :quiet]},
        default: :secondary,
        doc: "The button's emphasis."
      ],
      tone: [
        type: {:in, [:danger]},
        doc: """
        `:danger` draws the button as one that refuses, removes or stops (an
        `action`'s `tone`, admin catalog 3.59). A button that `run`s an
        action takes the tone its `action` entity declares.
        """
      ],
      title: [
        type: :string,
        doc: "A tooltip on the button, translated in the metadata domain."
      ]
    ]
  }

  @description %Spark.Dsl.Entity{
    name: :description,
    describe: """
    One short line under the page's title (admin catalog 3.34), and under
    the "Step N of M" eyebrow when the surface's `flow_progress` draws one.
    The plain heading and a declared `page_header` draw it alike. The text
    is translated in the metadata domain; each `%{name}` placeholder in it
    is filled on the client from the source `bind` gives it, and follows
    that value when it changes. A host page value can pick the text
    (`text_page` and `texts`, admin catalog 3.45). See
    `AshA2ui.Description`.
    """,
    examples: [
      ~s(description "Only the records your team can open."),
      ~s(description "Only records in %{group}'s library.", bind: [group: {:page, :group_name}]),
      ~s(description "Records of %{owner}.", bind: [owner: {:context, :account, :name}]),
      """
      description "Check the details, then continue.",
        text_page: :start,
        texts: [blank: "Fill in the details yourself, then continue."]
      """
    ],
    target: AshA2ui.Description,
    args: [:text],
    schema: [
      text: [
        type: :string,
        required: true,
        doc: """
        The line's words, translated in the metadata domain. A `%{name}`
        placeholder needs a source in `bind`.
        """
      ],
      bind: [
        type: :keyword_list,
        default: [],
        doc: """
        A source for each placeholder of `text`, by name:
        `{:page, key}`, a host page value (`/page/<key>`, see
        `AshA2ui.Info.build_surface/2`'s `:page`), or
        `{:context, context, field}`, a public attribute, calculation or
        aggregate of the record selected into a declared context. An empty
        value reads as nothing.
        """
      ],
      text_page: [
        type: :atom,
        doc: """
        A key of the host page's values (`/page/<key>`, see
        `AshA2ui.Info.build_surface/2`'s `:page`) whose value picks the text
        from `texts` (admin catalog 3.45). A missing value, or one without
        an entry, keeps `text`. Needs `texts`.
        """
      ],
      texts: [
        type: :keyword_list,
        default: [],
        doc: """
        The text per `text_page` value, e.g. `texts blank: "Fill in the
        details yourself."`. Each is translated in the metadata domain and
        may use `bind`'s placeholders. Needs `text_page`.
        """
      ]
    ]
  }

  @page_header %Spark.Dsl.Entity{
    name: :page_header,
    describe: """
    The page's header, drawn by the surface (admin catalog 3.5): a
    breadcrumb, the title, a line of tags and notes, and buttons, all read
    from the record selected into `context`. For a record page whose surface
    is the whole page. The host leaves its own header out (`header: false`
    is then unnecessary: the declared header replaces the surface's plain
    heading).
    """,
    examples: [
      """
      page_header do
        context :order
        title :name
        eyebrow "Order"
        crumb "Orders", href: "/orders", page: :back

        tag :status_text do
          tone :status_tone
        end

        meta :customer_summary

        header_action :approve do
          run :approve
          variant :primary
        end
      end
      """
    ],
    target: AshA2ui.PageHeader,
    entities: [
      crumbs: [@header_crumb],
      tags: [@header_tag],
      meta: [@header_meta],
      actions: [@header_action]
    ],
    schema: [
      context: [
        type: :atom,
        required: true,
        doc: "The declared context whose selected record the header reads."
      ],
      title: [
        type: :atom,
        required: true,
        doc: "A field of the record holding the page's title."
      ],
      eyebrow: [
        type: :string,
        doc: """
        A small word over the title, such as the kind of record the page is
        of ("Customer"). Translated in the metadata domain. Not on a surface
        whose `flow_progress` has a `step_eyebrow`, which is in that place.
        """
      ],
      breadcrumb_label: [
        type: :string,
        default: "Breadcrumb",
        doc: "The breadcrumb's accessible name, translated in the metadata domain."
      ]
    ]
  }

  # A button of the bar is a header's button in another place.
  @pinned_act %{
    @header_action
    | name: :act,
      describe: """
      A button of `pinned_acts`, as a `header_action` is one of the page
      header: a link to the address that a field of the record holds (`href`),
      or an update action of the record (`run`, or a generic action given its
      id as `record_id`), offered only while `visible`
      holds and the person may run it, and checked again on the server. An
      action whose `action` entity declares `prompt_fields` is asked for first.
      """,
      examples: [
        """
        act :approve do
          run :approve
          visible :awaiting_approval?
          variant :primary
          key "v"
        end
        """
      ],
      schema:
        @header_action.schema ++
          [
            key: [
              type: :string,
              doc: """
              A letter from a to z that presses this button of the bar (admin
              catalog 3.78). It does what the button does, and works only while that is
              shown and can be pressed, not while the person types or has a dialog open.
              The page then lists its keys under `?`, where they can be turned off. Two
              acts of a surface cannot have the same key. See `AshA2ui.Keys`.
              """
            ]
          ]
  }

  @pinned_acts %Spark.Dsl.Entity{
    name: :pinned_acts,
    describe: """
    The acts of the page that stay in view (admin catalog 3.73): a bar at the
    bottom of the page that names the record its buttons act on, and says when
    none is chosen. It never covers the control that has the focus, nor the last
    row of the page. See `AshA2ui.PinnedActs`.
    """,
    examples: [
      """
      pinned_acts do
        context :invoice
        label :number
        none "No invoice is chosen."

        act :approve do
          run :approve
          variant :primary
        end
      end
      """
    ],
    target: AshA2ui.PinnedActs,
    entities: [actions: [@pinned_act]],
    schema: [
      context: [
        type: :atom,
        required: true,
        doc: "The declared context whose selected record the acts are run on."
      ],
      label: [
        type: :atom,
        required: true,
        doc: "The field of the record that names it, for a reader."
      ],
      none: [
        type: :string,
        doc: """
        What the bar says while no record is chosen, translated in the metadata
        domain. Defaults to "Nothing is chosen.", the library's own string.
        """
      ]
    ]
  }

  @nav_item %Spark.Dsl.Entity{
    name: :nav_item,
    describe: """
    One entry of the section nav: the section a component heads, its words
    and the `#anchor` that reaches it (a link anywhere on the page to
    `#<anchor>` goes there too). The entry follows its section (admin
    catalog 3.106): while a section whose components are all
    `hide_when_empty` is left out, so is its entry.
    """,
    examples: [
      ~s(nav_item :order_lines, label: "Items", anchor: "items")
    ],
    target: AshA2ui.SectionNav.Item,
    args: [:component],
    schema: [
      component: [
        type: :atom,
        required: true,
        doc: """
        The component whose section the entry reaches: the first component
        of a `section`, or a component without one.
        """
      ],
      label: [type: :string, required: true, doc: "The entry's words."],
      anchor: [
        type: :string,
        required: true,
        doc: "The entry's `#anchor`, without the `#`, unique in the nav."
      ],
      id: [type: :string, doc: "A DOM id for the entry (for tests and links)."]
    ]
  }

  @section_nav %Spark.Dsl.Entity{
    name: :section_nav,
    describe: """
    A sticky list of the surface's sections drawn beside them (admin catalog
    3.5), for a long record page. Choosing an entry scrolls its section to
    the line the nav starts on and outlines it for three seconds; the entry
    of the section in view is marked as you read; arriving with `#<anchor>`
    in the address goes there once the section is drawn, however long that
    takes. The nav starts after the page header and any `lead` components.
    """,
    examples: [
      """
      section_nav do
        nav_item :details, label: "Overview", anchor: "overview"
        nav_item :order_lines, label: "Items", anchor: "items"
      end
      """
    ],
    target: AshA2ui.SectionNav,
    entities: [items: [@nav_item]],
    schema: [
      label: [
        type: :string,
        default: "Sections",
        doc: "The nav's accessible name, translated in the metadata domain."
      ],
      id: [type: :string, doc: "A DOM id for the nav."]
    ]
  }

  @flow_step %Spark.Dsl.Entity{
    name: :flow_step,
    describe: """
    One page of the flow, in order. `skip_when_page` skips it for this
    visit: the step is skipped while the host page value it names
    (`/page/<key>`) is set.
    """,
    examples: [
      ~s(flow_step :template, label: "Choose a template"),
      ~s(flow_step :source, label: "Choose a source", skip_when_page: :from_source)
    ],
    target: AshA2ui.FlowProgress.Step,
    args: [:name],
    schema: [
      name: [
        type: :atom,
        required: true,
        doc: "The step's name, unique in the flow."
      ],
      label: [
        type: :string,
        doc: """
        The step's words, translated in the metadata domain. Defaults to the
        humanized name.
        """
      ],
      skip_when_page: [
        type: :atom,
        doc: """
        A key of the host page's values (`build_surface(..., page: ...)`, or
        `page_fn` on `AshA2ui.LiveRenderer`). The step is skipped while that
        value is set: present, and neither empty nor `false`. Not allowed on
        the `current` step.
        """
      ]
    ]
  }

  @flow_back_link %Spark.Dsl.Entity{
    name: :back_link,
    describe: """
    The link out of the flow, drawn at the start of the top bar when the
    flow progress sits there (`placement :top_bar`): "← Back to <place>".
    `page` names a value the host page writes at `/page/<key>`: when set, it
    replaces `href`. `live` makes it a live link, as on a breadcrumb `crumb`.
    """,
    examples: [
      ~s(back_link "Back to records", href: "/records"),
      ~s(back_link "Back to records", href: "/records", page: :back, live: :navigate)
    ],
    target: AshA2ui.FlowProgress.BackLink,
    args: [:label],
    schema: [
      label: [
        type: :string,
        required: true,
        doc: """
        The link's words, translated in the metadata domain. The stock
        element draws an arrow before them.
        """
      ],
      href: [type: :string, doc: "The link's address."],
      page: [
        type: :atom,
        doc: """
        A key of the host page's values (`/page/<key>`, see
        `AshA2ui.Info.build_surface/2`'s `:page`): its value, when present,
        is the link's address instead of `href`.
        """
      ],
      live: [
        type: {:one_of, [:navigate, :patch]},
        doc: """
        Follow the link inside the LiveView: `:navigate` as `push_navigate`,
        `:patch` as `push_patch`, as on a breadcrumb `crumb`.
        """
      ]
    ]
  }

  @flow_progress %Spark.Dsl.Entity{
    name: :flow_progress,
    describe: """
    The surface's place in a flow of several pages (admin catalog 3.23):
    the flow's steps in order, the one this surface is, the ones done
    before it, and the ones skipped on this visit. Every page of the flow
    declares the same steps and names itself as `current`. Drawn first in
    the page body as a `flowProgress` component, which a host catalog can
    redraw as its own stepper; `placement :top_bar` draws it in the page's
    top bar instead (3.29), after an optional `back_link`. `step_eyebrow`
    puts "Step N of M" over the page's title, counting only the steps not
    skipped. The basic catalog draws none.

    Not a wizard: a `:form`'s `step` entities split one form over one
    action on one surface. A flow's steps are whole pages.
    """,
    examples: [
      """
      flow_progress do
        current :details
        label "Steps"

        flow_step :template, label: "Choose a template"
        flow_step :source, label: "Choose a source", skip_when_page: :from_source
        flow_step :details, label: "Check details"
      end
      """,
      """
      flow_progress do
        current :details
        placement :top_bar
        step_eyebrow true
        back_link "Back to records", href: "/records"

        flow_step :template, label: "Choose a template"
        flow_step :details, label: "Check details"
      end
      """
    ],
    target: AshA2ui.FlowProgress,
    entities: [steps: [@flow_step], back_link: [@flow_back_link]],
    singleton_entity_keys: [:back_link],
    schema: [
      current: [
        type: :atom,
        required: true,
        doc: "The `flow_step` this surface is."
      ],
      label: [
        type: :string,
        default: "Progress",
        doc: "The progress list's accessible name, translated in the metadata domain."
      ],
      placement: [
        type: {:one_of, [:body, :top_bar]},
        default: :body,
        doc: """
        Where the flow progress is drawn: `:body`, first in the page body,
        or `:top_bar`, in a bar above the page's header, after the
        `back_link` (admin catalog 3.29). A host whose layout owns the top
        bar draws it there from the entityPage's `topBar`.
        """
      ],
      step_eyebrow: [
        type: :boolean,
        default: false,
        doc: """
        Draw "Step N of M" over the page's title (admin catalog 3.29). N is
        the current step's number and M the number of steps not skipped on
        this visit. The words are the library's.
        """
      ]
    ]
  }

  @form_confirm_submit %Spark.Dsl.Entity{
    name: :confirm_submit,
    describe: """
    The question a `:form` asks before it submits (admin catalog 3.100): a
    dialog with the host's words, whose cancel (with Escape and the
    backdrop) returns to the form with nothing sent, and whose confirm
    sends the submit the button would have sent. Every press of the submit
    asks. `title` and `body` may hold `%{field}` for any field of the form,
    the field's value as it stands. See `AshA2ui.FormSubmit`.
    """,
    examples: [
      """
      confirm_submit do
        title "Send for signature?"
        body "%{vendor_signer_name} and %{pmc_signer_name} will each get an email to sign the contract."
        confirm_label "Send for signature"
        cancel_label "Cancel"
      end
      """
    ],
    target: AshA2ui.FormSubmit.Confirm,
    schema: [
      title: [
        type: :string,
        required: true,
        doc: "The dialog's title, with `%{field}`. Translated."
      ],
      body: [type: :string, doc: "The dialog's text, with `%{field}`. Translated."],
      confirm_label: [
        type: :string,
        doc: "The choice that submits. Translated. Defaults to the form's submit label."
      ],
      cancel_label: [
        type: :string,
        doc: ~s(The choice back to the form. Translated. Defaults to the library's "Cancel".)
      ]
    ]
  }

  @form_submit_working %Spark.Dsl.Entity{
    name: :submit_working,
    describe: """
    What a `:form` shows while its submit runs (admin catalog 3.100): a
    blocking dialog, with no close, until the outcome arrives. Without it
    the submit button shows its own busy state. `title` and `body` may hold
    `%{field}` for any field of the form. See `AshA2ui.FormSubmit`.
    """,
    examples: [
      """
      submit_working do
        title "Sending for signature"
        body "Sending the contract to %{vendor_signer_name} and %{pmc_signer_name}…"
      end
      """
    ],
    target: AshA2ui.FormSubmit.Working,
    schema: [
      title: [type: :string, required: true, doc: "The dialog's title. Translated."],
      body: [type: :string, doc: "The dialog's text, with `%{field}`. Translated."]
    ]
  }

  @form_submit_failed %Spark.Dsl.Entity{
    name: :submit_failed,
    describe: """
    What a `:form` shows when its submit fails for a reason that is not a
    field's error (admin catalog 3.100): a dialog with a retry, which sends
    the same submit again, and a way back to the form. Every value is kept.
    Errors that land on fields show there, without the dialog. When every
    field-less message of the failure was written for the person to read
    (a refusal, an invalid change; not a Forbidden, not an internal error),
    the dialog shows those words in place of `body`. Without it the failure
    reads only in the surface's feedback. See `AshA2ui.FormSubmit`.
    """,
    examples: [
      """
      submit_failed do
        title "Couldn't send for signature"
        body "Nothing was sent. Your signers and message are still here."
        retry_label "Try again"
        back_label "Cancel"
      end
      """
    ],
    target: AshA2ui.FormSubmit.Failed,
    schema: [
      title: [type: :string, required: true, doc: "The dialog's title. Translated."],
      body: [
        type: :string,
        doc:
          "The dialog's text, with `%{field}`. Translated. A failure the server words for the person shows its own words instead."
      ],
      retry_label: [
        type: :string,
        doc: ~s(The retry. Translated. Defaults to the library's "Try again".)
      ],
      back_label: [
        type: :string,
        doc: ~s(The way back to the form. Translated. Defaults to the library's "Cancel".)
      ]
    ]
  }

  @form_cancel_link %Spark.Dsl.Entity{
    name: :cancel_link,
    describe: """
    The way out of a `:form` (admin catalog 3.100): a link in its action
    bar, before the submit, addressed as an editable document's
    `secondary_action` is: `href`, or `page`, a value the host page writes
    at `/page/<key>`, which replaces `href` when set; `live` follows it
    inside the LiveView. On a form that is not bound to a context it
    replaces the stock Cancel button, which only closes the panel. See
    `AshA2ui.FormSubmit`.
    """,
    examples: [
      """
      cancel_link do
        label "Cancel"
        page :contract
        live :navigate
      end
      """,
      """
      cancel_link do
        href "/contracts"
      end
      """
    ],
    target: AshA2ui.FormSubmit.CancelLink,
    schema: [
      label: [
        type: :string,
        doc: ~s(The link's words. Translated. Defaults to the library's "Cancel".)
      ],
      href: [type: :string, doc: "The link's address."],
      page: [
        type: :atom,
        doc: """
        A key of the host page's values (`/page/<key>`, see
        `AshA2ui.Info.build_surface/2`'s `:page`): its value, when present,
        is the address instead of `href`.
        """
      ],
      live: [
        type: {:one_of, [:navigate, :patch]},
        doc: """
        Follow it inside the LiveView: `:navigate` as `push_navigate`,
        `:patch` as `push_patch`, as a breadcrumb step's `live`.
        """
      ]
    ]
  }

  @component %Spark.Dsl.Entity{
    name: :component,
    describe: """
    A UI component of the surface. `:table` renders records from a read action;
    `:form` renders create/update forms; `:detail` renders the record selected
    into a `context` as a read-only field grid; `:report` renders the computed
    rows of a declared generic action (aggregate/report queries — see the
    `action` and `params` options); `:chart` draws a generic action's rows as
    a line, a stacked bar, dots or a calibration (see `type`, `x`, `y`,
    `band`, `rules` and `events`); `:tape` is a timeline that moves the
    surface through time (see `source`, `window` and `live_end?`); `:receipt`
    shows where one value came from (see `AshA2ui.Receipt`); `:log_tail`
    shows the newest lines of a log, and the ones added while the page is
    open (see `AshA2ui.LogTail`); `:tree` shows entries with entries below
    them, read when they are opened (see `AshA2ui.Tree`); `:diff` compares
    the two sides of what is selected (see `AshA2ui.Diff`); `:graph` draws things
    and what connects them (see `AshA2ui.Graph`). A surface may
    declare several `:table`, `:detail`, `:report`, `:chart`, `:tape`,
    `:receipt`, `:log_tail`, `:tree`, `:diff` or `:graph` components
    (sections) by giving each one a distinguishing name via the optional second argument, e.g.
    `component :table, :new_items do ... end`.
    """,
    examples: [
      """
      component :table do
        fields [:name, :inserted_at]
        read_action :read
        row_actions [:edit]
      end
      """,
      """
      component :table, :new_items do
        fields [:name]
        read_action :new_items
        row_actions [:approve]
      end
      """,
      """
      component :form do
        context :order
        label "Attach the signed copy"
        update_action :attach_copy
        submit_label "Attach copy"
        fields [:copy, :note]
      end
      """,
      """
      component :form do
        create_action :register
        fields [:name, :email]
        success_from :outcome
        success_messages created: "Registered.", existing: "Already registered."
      end
      """
    ],
    target: AshA2ui.Component,
    args: [:name, {:optional, :as}],
    entities: [
      nested_forms: [@nested_form],
      groups: [@group],
      steps: [@step],
      row_layout: [@row_layout],
      columns: [@column],
      sections: [@table_sections],
      editable: [@editable],
      export: [@export],
      primary_action: [@primary_action],
      row_link: [@row_link],
      alert: [@alert],
      review_summary: [@review_summary],
      confirm_submit: [@form_confirm_submit],
      submit_working: [@form_submit_working],
      submit_failed: [@form_submit_failed],
      cancel_link: [@form_cancel_link]
    ],
    singleton_entity_keys: [
      :row_layout,
      :sections,
      :editable,
      :export,
      :primary_action,
      :row_link,
      :alert,
      :review_summary,
      :confirm_submit,
      :submit_working,
      :submit_failed,
      :cancel_link
    ],
    schema: [
      name: [
        type:
          {:one_of,
           [
             :table,
             :form,
             :detail,
             :report,
             :chart,
             :tape,
             :receipt,
             :log_tail,
             :tree,
             :diff,
             :graph
           ]},
        required: true,
        doc:
          "The kind of component. One of `:table`, `:form`, `:detail`, `:report`, `:chart`, `:tape`, `:receipt`, `:log_tail`, `:tree`, `:diff` or `:graph`."
      ],
      section: [
        type: :string,
        doc: """
        The page section this component belongs to: consecutive components
        (in the surface's root order) naming the same section render under
        one heading — "Overview" over its Details and Parties cards — inside
        a wrapper `Column` whose id is `section_<first component's key>`
        (an anchor a section nav can target). A component in a section with
        no `label` of its own draws no heading of its own. Translated in the
        metadata domain.
        """
      ],
      heading: [
        type: :string,
        doc: """
        The header of the table's own card ("Order lines"), drawn above its
        rows, inside the card. Unlike `label`, which names the table's
        section, it is drawn only when declared, so several tables under one
        `section` heading can each carry their own card header. Translated in
        the metadata domain. The admin dataGrid carries it as `heading`
        (catalog 1.18); the basic catalog draws it as a Text before the
        table. Tables only.
        """
      ],
      description: [
        type: :string,
        doc: """
        A one-line caption under the table's card header, above its rows
        ("Each line on this order, newest first."). Static text, translated
        in the metadata domain. The admin dataGrid carries it as
        `description` (catalog 1.18); the basic catalog draws it as a caption
        Text before the table. Tables only.
        """
      ],
      footer_note: [
        type: :atom,
        doc: """
        A field of the table's context record drawn inside the table's card,
        under its rows ("2 versions on file. Details shown come from the
        latest."): read and refreshed with that record, like `section_note`,
        from the one context the table's `context_filter` names. The admin
        dataGrid binds it as `footerNote` (catalog 1.15); a table of an admin
        surface that is no dataGrid, such as a list with `bulk_actions`, draws
        it as a Text under its rows. A board, a list in groups (`sections`) and
        the basic catalog leave it out. Tables only.
        """
      ],
      footer_link: [
        type:
          {:keyword_list,
           [href: [type: :string, required: true], label: [type: :string, required: true]]},
        doc: """
        A link drawn beside the `footer_note` (or alone) under the table's
        rows: `footer_link href: "#history", label: "All versions"`. The label
        translates in the metadata domain. The admin dataGrid carries it as
        `footerLink` (`{href, label}`, catalog 1.15), and it is drawn where the
        `footer_note` is. Tables only.
        """
      ],
      section_note: [
        type: :atom,
        doc: """
        A field of the component's context record drawn under its section's
        heading, muted ("12 items · 3 warehouses"): a `:detail`'s
        `context`, or the one context a related table's `context_filter`
        names. Read with the context's record at `/detail/<context>/<field>`;
        the section's first component that declares one supplies it. Needs
        `section`.
        """
      ],
      label: [
        type: :string,
        doc: """
        The heading this component's section is shown under: a table's
        heading on multi-table surfaces, a `:detail` or `:report` card's
        heading. Defaults to the humanized component name (`:order_total`
        reads "Order total"), which cannot say "Products & pricing".
        Translated in the metadata domain like a field's `label`. A table's
        own card header is `heading`, not this.
        """
      ],
      as: [
        type: :atom,
        doc: """
        The distinguishing name of this component on surfaces with several
        `:table` (or `:detail` / `:report`) components (e.g.
        `component :table, :new_items`). Optional — an unnamed component is
        named by its kind. Names must be unique across the surface's
        components; `:form` components cannot be named.
        """
      ],
      fields: [
        type: {:list, :atom},
        doc:
          "Fields shown by this component. Omit to infer (public attributes for tables, action accepts for forms). On `:report` components: the column allowlist, required — each entry is a key of the returned row maps, rendered in this order."
      ],
      resource: [
        type: :atom,
        doc: """
        A **related table**: the Ash resource this `:table` reads, when it is
        not the surface's own (`component :table, :messages do resource
        MyApp.Message; context_filter thread_id: :thread; require_context
        [:thread] end`). Its fields, `read_action`, `query`, `context_filter`
        keys, `source` paths and links are resolved against this resource,
        read as the surface's actor like every other table. Related tables
        are read-only: no `row_actions`, `editable` or `sections`, and a
        `select_context` must name a context over this resource. Defaults to
        the surface resource.
        """
      ],
      read_action: [
        type: :atom,
        doc: "The read action used to load records (tables). Defaults to the primary read."
      ],
      action: [
        type: :atom,
        doc: """
        The generic Ash action a `:report` component runs (actor-scoped,
        authorized like any other invocation). Must return a list of row
        maps; the declared `fields` select and order the rendered columns.
        Required on `:report` components.
        """
      ],
      params: [
        type: {:list, :atom},
        doc: """
        The arguments of a `:report` component's `action` rendered as inputs
        (bound to the reserved `/report/<name>/params/<param>` paths and
        submitted by the Run button). Defaults to all of the action's
        arguments, in declaration order. Each input is labelled by a `field`
        or `argument` override of the same name, else by the humanized name.
        """
      ],
      param_placeholders: [
        type: :keyword_list,
        doc: """
        A placeholder per `:report` param, e.g.
        `param_placeholders search: "Search suppliers", status: "Any status"`.
        Emitted as that param's TextField `"placeholder"` on the admin
        catalog (the basic TextField takes none); the field keeps its
        `"label"` as its accessible name. Keys must be among `params`.
        """
      ],
      type: [
        type: {:one_of, AshA2ui.Chart.types()},
        doc: """
        How a `:chart` draws its rows: `:line`, `:stacked_bar`, and from admin
        catalog 3.51 `:dots` (a distribution, or the samples of a simulation)
        and `:calibration` (what was predicted against what was observed).
        Required on `:chart` components. See `AshA2ui.Chart`.
        """
      ],
      x: [
        type: :atom,
        doc: "The `:chart`'s x-axis row key. Required on `:chart` components."
      ],
      y: [
        type: {:list, :atom},
        doc: """
        The `:chart`'s series, one row key each, in declared order. Required
        on `:chart` components.
        """
      ],
      band: [
        type: {:custom, AshA2ui.Chart, :band, []},
        doc: """
        An optional shaded range on a `:chart` `:line`'s y axis: two numbers
        (`band 70, 180` — a constant range) or two atoms (`band [:p10, :p90]`
        — row keys of the returned rows, a range per x: a forecast band,
        percentiles). Never one of each; `:line` only. The band is a range,
        never advice.
        """
      ],
      rules: [
        type: {:list, :atom},
        doc: """
        The thresholds of a `:calibration` `:chart`: row keys that hold a
        value on its x axis (`rules [:lambda_low, :lambda]`). Each is a line
        and is written out below the chart, with the rows' `band_source` and
        `band_age`. Admin catalog 3.51.
        """
      ],
      events: [
        type: :atom,
        doc: """
        The row key that holds what happened along a `:chart`'s x axis: a
        list of `%{at: ..., label: ..., tone: ...}` (`events :x_events`).
        Each is an upright line with its label. `:line` and `:dots` only.
        Admin catalog 3.51.
        """
      ],
      simulated: [
        type: :boolean,
        default: false,
        doc: """
        The `:chart`'s rows come from a simulation. The chart is labelled
        "Simulated" and its series are named so; no option hides it. Admin
        catalog 3.51.
        """
      ],
      synthetic: [
        type: :boolean,
        doc: """
        Whether the `:chart`'s rows were made up, for a test or a
        demonstration. With `true` a banner above the plot says "Synthetic
        set"; no option hides it. `false` states that the rows are real.
        Required on a `:calibration`, where a made-up set could be read as a
        real result; any other type may leave it out. Admin catalog 3.51.
        """
      ],
      source: [
        type: :atom,
        doc: """
        The module a `:tape` reads its moments from (`AshA2ui.Tape.Source`,
        admin catalog 3.52) or a `:receipt` its receipts
        (`AshA2ui.Receipt.Source`, 3.53), a `:log_tail` its lines
        (`AshA2ui.LogTail.Source`, 3.54), a `:tree` its entries
        (`AshA2ui.Tree.Source`, 3.56), a `:diff` its lines
        (`AshA2ui.Diff.Source`, 3.57) or a `:graph` its nodes and edges
        (`AshA2ui.Graph.Source`, 3.58), as the actor and tenant of the
        surface. Required on all of them.
        """
      ],
      limit: [
        type: :pos_integer,
        doc: """
        How many lines a `:log_tail` keeps, the newest ones: 500 without it,
        at most 5000. Admin catalog 3.54.
        """
      ],
      follow: [
        type: :boolean,
        doc: """
        Whether a `:log_tail` keeps its newest line in view, until the reader
        scrolls up: `true` without it. Admin catalog 3.54.
        """
      ],
      world: [
        type: {:one_of, [:current, :live]},
        default: :current,
        doc: """
        What the component reads when the page shows another world than the live
        one (see `AshA2ui.World`): that world, or with `:live` the live records
        as a baseline beside it, which the component then says. A `:live`
        component shows and does not act: no form, actions or editable fields.
        """
      ],
      window: [
        type: {:tuple, [{:one_of, AshA2ui.Tape.units()}, :pos_integer]},
        doc: """
        The stretch of time a `:tape` covers, up to now: `window {:hours, 24}`
        (`:minutes`, `:hours`, `:days` or `:weeks`). Without it the source's
        `window/2` says. Admin catalog 3.52.
        """
      ],
      live_end?: [
        type: :boolean,
        default: false,
        doc: """
        Whether the right-hand end of a `:tape` is the present: moving there
        returns to the live page. Without it that end is the moment the window
        ends at. Admin catalog 3.52.
        """
      ],
      create_action: [
        type: :atom,
        doc: "The create action submitted by the form."
      ],
      update_action: [
        type: :atom,
        doc: "The update action submitted by the form."
      ],
      submit_label: [
        type: :string,
        doc: """
        The words of a `:form`'s submit button, in place of "Create
        <resource>" and "Save changes" (`submit_label "Attach copy"`).
        Translated in the metadata domain like a field's `label`.
        """
      ],
      success_from: [
        type: :atom,
        doc: """
        A `:form`'s success words read from its result: a key of the
        `__metadata__` of the record its action returns (`success_from
        :outcome`), whose value picks one of `success_messages`. A value
        with no entry, or no value, keeps the stock "Created successfully."
        / "Updated successfully.". Needs `success_messages`.
        """
      ],
      success_messages: [
        type: :keyword_list,
        doc: """
        The words of a `:form`'s success, one per value of its
        `success_from` key (`success_messages applied: "The copy is
        attached.", kept: "This copy is kept with the record."`). The value
        matches the key by name (an atom or a string). Translated in the
        metadata domain like a field's `label`.
        """
      ],
      submit_while_empty: [
        type: :boolean,
        default: true,
        doc: """
        Whether a `:form`'s submit can be pressed while a field the action
        refuses empty is empty (admin catalog 3.100). `false` holds it,
        disabled, until each such field has a value: an argument with
        `allow_nil? false`, or an attribute the action requires
        (`AshA2ui.RequiredInput`). The renderer reads the form's own
        values, so the hold costs no round trip; the action is still the
        rule, and its errors land on their fields. The form must have such
        a field. See `AshA2ui.FormSubmit`.
        """
      ],
      pin_action_bar: [
        type: :boolean,
        default: false,
        doc: """
        Whether a `:form`'s action bar (its submit and its `cancel_link`)
        stays at the foot of the window while the form scrolls, above any
        pinned acts (admin catalog 3.100). See `AshA2ui.FormSubmit`.
        """
      ],
      row_actions: [
        type: {:list, :atom},
        default: [],
        doc: "Actions rendered as per-row buttons (tables)."
      ],
      bulk_actions: [
        type: {:list, :atom},
        default: [],
        doc: """
        Update, destroy or generic actions run over a row selection (tables).
        Each row gets a CheckBox bound to its reserved `_selected` key, and a
        toolbar above the list carries one button per bulk action plus
        "Select page" and "Clear". The server re-reads the selected ids
        through the table's read under its active query preset, with its
        scope, as the actor, and runs the action once per record;
        `visible_when`, `via` and `refreshes` on the action's `action` entity
        apply per record. A generic bulk action must declare a `:record_id`
        argument. No `prompt_fields`; not on related tables. See the Bulk
        Actions topic.
        """
      ],
      bulk_selection: [
        type: {:one_of, [:list, :grid]},
        default: :list,
        doc: """
        What the rows of a table with `bulk_actions` are ticked in on an admin
        surface. `:list` (default) draws them from basic components, each in a
        card with a CheckBox. `:grid` draws the dataGrid that the table would
        have without `bulk_actions`, with its columns, its cards on a narrow
        screen, its sorting, its `display` and its footer, and a checkbox at
        the start of each row (admin catalog 3.84). The buttons over the rows,
        what they send and what the server does are the same. Not with
        `sections`, `editable`, `select_row` or a `display` that is no
        dataGrid. The basic catalog draws the list.
        """
      ],
      display: [
        type: {:one_of, [:list, :rows, :cards, :compact, :board, :calendar, :timeline, :matrix]},
        default: :list,
        doc: """
        How a `:table` lays out its records. `:list` (default) renders rows
        (and stacks a sectioned table's sections). `:rows` is a list drawn
        as a stack of rows without a header — a record page's related lines
        — and requires a `row_layout`: the admin dataGrid carries
        `"layout": "rows"`, which renderers may draw as list rows (title and
        subtitle, badge, trailing values, an opening detail); renderers that
        ignore it draw the grid. `:cards` draws each record as its own card
        and also requires a `row_layout`: the layout's title and badge head
        the card, its `meta` fields are labeled rows, and its `expand` fields
        fold under a disclosure named by `expand_label`. The admin dataGrid
        carries `"layout": "cards"`; renderers that ignore it draw the grid.
        `:compact` is `:list` for a list that sits in a narrow column (a
        work surface's list beside its record): the grid stays at every
        container width — cards only when the *window* is narrower than
        48rem — and where the grid's own container is narrower than 48rem
        it draws compact: single-line rows, the leading columns that fit,
        and the first row action alone beside More actions. The admin
        dataGrid carries `"layout": "compact"`; renderers that ignore it
        draw the grid. `:board` renders a
        sectioned table's sections side by side as lanes, each with its
        heading and total, card list and pagination; it requires a
        `sections` block and a `row_layout`, and cards move between lanes
        only through row actions (transitions). `:calendar` renders the
        records on a month, week or day grid placed by `date_field` (and
        `end_date_field`): the table's `query` reads only the visible window,
        and changing the window or picking a day re-queries. It requires
        `date_field` and a `query`. See the Calendars topic. `:timeline`
        renders the rows in `date_field` order, each led by its date or
        time. `:matrix` renders a grid: one row per `row_field` value, one
        column per `column_field` value, each cell showing `cell_field`.
        Both are basic-catalog compositions, but for a matrix with a `cell_mark`
        or another option of its cells (admin catalog 3.65). See the Timelines and Matrices
        topic.
        """
      ],
      date_field: [
        type: :atom,
        doc: """
        `display :calendar` and `display :timeline` only: the public `:date`
        or datetime attribute of the table's resource that places each record
        on the calendar (its start) or on the timeline. Required with either.
        """
      ],
      row_field: [
        type: :atom,
        doc: """
        `display :matrix` only: the public attribute whose values are the
        matrix's rows, in the order the table reads them. Required with
        `display :matrix`.
        """
      ],
      column_field: [
        type: :atom,
        doc: """
        `display :matrix` only: the public attribute whose values are the
        matrix's columns: an enumerated attribute's values in declaration
        order, else the values in the order the table reads them. Required
        with `display :matrix`.
        """
      ],
      cell_field: [
        type: :atom,
        doc: """
        `display :matrix` only: the public attribute shown in each cell, from
        the record at that row and column. A cell with no record says so.
        Required with `display :matrix`.
        """
      ],
      cell_mark: [
        type: {:tuple, [{:literal, :calc}, :atom]},
        doc: """
        `display :matrix` only: the mark of each cell, as a field's `mark` is
        the mark of its value (see `AshA2ui.Mark`): `{:calc, :name}`, a public
        field of the cell's record. A cell with no record to show is
        `:unknown`. Admin catalog 3.65.
        """
      ],
      cell_evidence: [
        type: {:tuple, [{:literal, :calc}, :atom]},
        doc: """
        `display :matrix` only: what the evidence for each cell comes to, as a
        field's `evidence` (see `AshA2ui.Evidence`). It decides the cell's
        mark, so declare one of the two. Admin catalog 3.65.
        """
      ],
      cell_assurance: [
        type: {:tuple, [{:literal, :calc}, :atom]},
        doc: """
        `display :matrix` only: how many of five steps each cell has passed, as
        a field's `assurance` (see `AshA2ui.Gauge`). Admin catalog 3.65.
        """
      ],
      cell_disagreement: [
        type: {:tuple, [{:literal, :calc}, :atom]},
        doc: """
        `display :matrix` only: how far the sources of each cell disagree, as a
        field's `disagreement` (see `AshA2ui.Gauge`). Admin catalog 3.65.
        """
      ],
      cell_receipt: [
        type: {:tuple, [{:literal, :calc}, :atom]},
        doc: """
        `display :matrix` only: a button in each cell that opens its receipt, as
        a field's `receipt` does (see `AshA2ui.Receipt`): `{:calc, :name}`, the
        public field of the cell's record that holds the address. Needs a
        `:receipt` component. Admin catalog 3.65.
        """
      ],
      cell_sign: [
        type: {:one_of, [:yes_no]},
        doc: """
        `display :matrix` only: `:yes_no` draws each cell of a boolean
        `cell_field` as a tick or a cross, with "Yes" or "No" as its name and
        tooltip. It says what the value is, and goes with or without a
        `cell_mark` or a `cell_evidence`, which say how it is known. A cell with
        no value to read is `:unknown`. Admin catalog 3.68.
        """
      ],
      cell_sign_words: [
        type: :keyword_list,
        default: [],
        doc: """
        `display :matrix` only: the host's words for the yes and the no of a
        `cell_sign`, `cell_sign_words yes: "Holds", no: "Does not hold"`, in place of
        "Yes" and "No": the names and the tooltips of the signs, and the words under
        the table. Translated in the metadata domain.
        """
      ],
      end_date_field: [
        type: :atom,
        doc: """
        `display :calendar` only: an optional public `:date` or datetime
        attribute holding each record's end. A record then appears on every
        day from `date_field` to `end_date_field`, and the window read
        matches records that overlap the window. A `nil` end means the
        record covers its start day only.
        """
      ],
      granularity: [
        type: {:one_of, [:day, :week, :month]},
        doc: """
        `display :calendar` only: the size of the visible window — `:month`
        (default), `:week` (Monday to Sunday) or `:day`. Previous/Next move
        the window by one unit. With `granularities`, this is the one the
        calendar opens on (default: the first of them).
        """
      ],
      granularities: [
        type: {:list, {:one_of, [:day, :week, :month]}},
        doc: """
        `display :calendar` only: the window sizes the user may switch
        between (e.g. `[:month, :week]`). The renderer offers a switch, and
        the client names the one it wants (`"granularity"` in a `"query"`
        action); any other is rejected. Defaults to `[granularity]`: no
        switch.
        """
      ],
      query: [
        type: :atom,
        doc:
          "Name of a `query` entity providing server-enforced search/sort/filter/pagination (tables)."
      ],
      context_filter: [
        type: :keyword_list,
        default: [],
        doc: """
        Context scoping for a `:table`: keys are public attributes of the
        table's resource, values are declared context names
        (`context_filter user_id: :user`). Each context with a selected value
        ANDs `attribute == selected value` onto the table's reads; unselected
        contexts contribute nothing.
        """
      ],
      require_context: [
        type: {:list, :atom},
        default: [],
        doc: """
        Context names (a subset of this table's `context_filter` contexts) of
        which **at least one** must be selected before the table reads —
        otherwise it renders no records (and no read is executed).
        """
      ],
      context_record: [
        type: :keyword_list,
        default: [],
        doc: """
        Hands the table's reads the record a context selected, so a row
        calculation can use what is already loaded on it instead of reading
        it again. Keys are context names from this table's `context_filter`,
        values the loads the record must carry
        (`context_record order: [:totals]`). The surface fetches each
        selected record once, with these loads added to those of the
        context's `:detail` components and page header, before the table
        reads, and puts it in the read's query context; a calculation reads
        it with `AshA2ui.ContextRunner.context_record/2`. A context with
        nothing selected hands nothing. `AshA2ui.Info.build_surface/2` and
        `build_data_model/2` hand it; a read the action handler runs alone
        (a page, a sort, a search) does not, so the calculation must still
        work without it.
        """
      ],
      column_order: [
        type: {:one_of, [:layout, :fields]},
        default: :layout,
        doc: """
        The order of the admin data grid's columns on a table with a
        `row_layout`. `:layout` (the default) is the layout's title, badge,
        then meta fields; `:fields` keeps the component's `fields` order
        (the fields `column` entities read from still fold into their
        columns). The badge column keeps its `badge_text`/`badge_tones`
        wherever it sits.
        """
      ],
      select_row: [
        type: :boolean,
        default: false,
        doc: """
        `:table` components only (admin catalog 3.37): one row at a time can
        be selected, by its "Select" button or the row itself, and chosen
        again to clear it. The client keeps the selected row at
        `/ui/selected/<table>`; a `step_bar` action reads it through its
        `selection`. Not with `select_context` or `primary_action`.
        """
      ],
      select_context: [
        type: :atom,
        doc: """
        A declared context (over the same resource as this table) the table's
        per-row "Select <context>" button selects into — the master/detail
        pattern: the button sends `"context_select"` with the row's record id,
        and the detail panels and related tables bound to the context follow.
        On a board (`display :board`) every card carries the button; other
        sectioned tables do not take `select_context`.
        """
      ],
      row_opens: [
        type: :atom,
        doc: """
        The row click and its primary button follow the row's link for this
        field (the record's own page) instead of selecting a context or
        opening View (admin catalog 3.89): the click dispatches the
        `open_surface` envelope the linked cell already builds, and the
        transport navigates — no read, no selection. The field must declare a
        `link`; not with `select_context`.
        """
      ],
      hide_when_empty: [
        type: :boolean,
        default: false,
        doc: """
        On a `:table`: leave the table out of the surface while
        its read returns no rows, its own headings (`heading`,
        `description`, and the basic catalog's heading from `label`) and
        empty state included, instead of showing "No … records yet."; it
        comes back when a re-read returns rows. For optional parts of a
        page (a record's attachments, its notes). The table's root
        children sit in a zero-or-one `List` over the
        `_rows_visible<suffix>` sentinel, so every catalog and swap draws
        it. A `section` heading the table shares with components that are
        always drawn stays. Not with `display :board` or `:calendar`, a
        `sections` block, or a `query` with search, filters or presets (a
        search with no results would hide its own box).

        On a `:detail` card (admin catalog 3.106): leave the card out while
        its context has no record (nothing chosen, or a record the reader
        may not read), instead of drawing its fields empty; it comes back
        when a record is chosen. The card sits in a zero-or-one `List` over
        its record's `_record_shown`, so every catalog leaves it out. Not
        with `lead` (which has `visible`), `no_record_text` or `world
        :live`.

        A `section` whose components all declare it is left out by the
        admin page while every one of them is, its heading included, and so
        is its entry in the `section_nav` (3.106). The basic catalog keeps
        the heading.
        """
      ],
      hide_empty: [
        type: {:list, :atom},
        default: [],
        doc: """
        Fields that are left out while the record has no value for them
        (`nil`, `""` or an empty list), instead of showing a blank, a dash or
        the field's `empty_text`: "Cancelled by" on an order that was never
        cancelled. On a `:detail` card the field's row is left out
        (`fieldDisplay`'s `hideWhenEmpty`). On a `:table` (admin catalog
        3.87, the column's `hideEmpty`) a row drawn as a card or a list row
        leaves out the field and its caption, and a table's cell stays
        blank. Not the table's `row_layout` title, and not with `display`
        `:board`, `:calendar`, `:timeline` or `:matrix`. A field with a mark
        has something to say without a value, and is never left out. Admin
        catalog only; the basic catalog shows the field.
        """
      ],
      no_record_text: [
        type: {:or, [{:literal, :default}, :string]},
        doc: """
        `:detail` components only: what the card says in place of its fields
        while its context has no record ("Choose a delivery to see it here."),
        translated in the metadata domain. `:default` is the library's own
        "Nothing is chosen." The card keeps its heading, opens when a record
        is chosen, and a screen reader hears which. Without it the card draws
        every field with its empty value. A record whose fields are empty is
        drawn as before. Not with `alert` or `visible`. Admin catalog 3.85;
        the basic catalog draws the fields.
        """
      ],
      context: [
        type: :atom,
        doc: """
        The declared context a `:detail` component renders: its selected
        record's fields are written to `/detail/<context>` and displayed as a
        read-only label/value grid. Required on `:detail` components.

        On a `:receipt`, the context whose selection is the address of the
        value the receipt is of. Required there too. On a `:log_tail`, the
        context that selects whose log it is: the source is asked only while
        something is selected. On a `:tree`, the context that choosing an entry
        selects it in. Required there too. On a `:diff`, the context that selects
        what is compared. Required there too. On a `:graph`, the context that choosing
        a node selects it in. Required there too.

        On a `:form`, the context whose record the form edits (a page about
        one record): the form is open in edit mode, filled from the
        selected record, whenever the context has one, with no table row's
        Edit and no Cancel. Its submit runs `update_action` on the context's
        record, read again as the actor through the context's read, never
        on an id the client sends; after a success the form is filled again
        from the record and the context's `:detail` components read it
        again. The context must be over the surface's resource, and the form
        declares `update_action`, no `create_action` and no steps. Its
        `label` is the form's heading.
        """
      ],
      lead: [
        type: :boolean,
        default: false,
        doc: """
        `:detail` components only: draw it full width right under the page
        header, before the surface's other sections and beside none of them
        (admin catalog 3.5, the entityPage's `lead`). Lead components keep
        their declaration order. The basic catalog draws them in place.
        """
      ],
      visible: [
        type: :atom,
        doc: """
        Lead `:detail` components only: a boolean field of the context's
        record; the component is drawn only while it is `true` (a notice
        about some records, a card some records have nothing for).
        """
      ]
    ]
  }

  @prompt_options %Spark.Dsl.Entity{
    name: :prompt_options,
    describe: """
    The per-row option scope of a relationship prompt field: the prompt
    offers only the options `read_action` (a read action of the
    relationship's destination) returns for the row it is opened on, its
    `record_argument` receiving the row's primary key. Without it a
    relationship prompt lists every option the actor can read.

    Server-authoritative: the read runs as the actor, with the actor's
    tenant, for a row the actor can read through the surface's read action
    (and that passes the action's `visible_when`). The client never sends a
    filter — only the row's id, which the server re-reads. The field renders
    as an option list over `/prompt/options/<action>/<field>` (the `prompt`
    pre-fill writes the row's options there; `option_search` refreshes them
    when the field declares `option_search`), never as options inlined in
    the component tree or loaded surface-wide, and every picked value is
    re-read through the same scope by `option_select` and again by `invoke`
    before the write — a value outside the row's scope is refused as a field
    error.
    """,
    examples: [
      """
      action :delegate do
        prompt_fields [:principal_id]

        prompt_options :principal_id do
          read_action :candidates_for_task
          record_argument :task_id
        end
      end
      """
    ],
    target: AshA2ui.PromptOptions,
    args: [:field],
    schema: [
      field: [
        type: :atom,
        required: true,
        doc:
          "The prompt field this scope applies to: one of the action's `prompt_fields`, a relationship select."
      ],
      read_action: [
        type: :atom,
        required: true,
        doc: """
        A read action of the relationship's destination returning the options
        for one row. Its preparations and policies run as the actor, so it can
        read anything the row's candidates depend on.
        """
      ],
      record_argument: [
        type: :atom,
        required: true,
        doc:
          "The argument of `read_action` that receives the row's primary key. The scope read passes no other input, so any other argument the read action requires needs a default."
      ]
    ]
  }

  @action_confirmation %Spark.Dsl.Entity{
    name: :confirmation,
    describe: """
    The question a row action, or a field action's button, asks before it
    runs (admin catalog 3.106): a dialog with the host's words, whose cancel
    (with Escape and the backdrop) sends nothing, and whose confirm sends
    the call the button would have sent. `title` and `body` may hold
    `%{field}` for a public attribute, calculation or aggregate of the
    record the action runs on: the server fills it with that record's value
    as text, per row, so the dialog names the row. The words are those of
    `:form`'s `confirm_submit`. See `AshA2ui.ActionConfirmation`.
    """,
    examples: [
      """
      action :send_reminder do
        label "Send reminder now"

        confirmation do
          title "Send a reminder to %{name} now?"
          body "%{name} (%{company}) will get a reminder email now."
          confirm_label "Send reminder"
        end
      end
      """
    ],
    target: AshA2ui.FormSubmit.Confirm,
    schema: [
      title: [
        type: :string,
        required: true,
        doc: "The dialog's title, with `%{field}`. Translated."
      ],
      body: [type: :string, doc: "The dialog's text, with `%{field}`. Translated."],
      confirm_label: [
        type: :string,
        doc: "The choice that runs the action. Translated. Defaults to the action's label."
      ],
      cancel_label: [
        type: :string,
        doc: ~s(The choice that sends nothing. Translated. Defaults to the library's "Cancel".)
      ]
    ]
  }

  @action %Spark.Dsl.Entity{
    name: :action,
    describe: """
    Per-action metadata: the button label and tone, refresh targets,
    argument prompts, per-row visibility conditions, a confirmation
    (`confirm`), a preview of what it will do (`effects`), and
    host-delegated dispatch (`via`).
    """,
    examples: [
      """
      action :approve do
        refreshes [:new_items]
        visible_when status: :pending
      end
      """,
      """
      action :decline do
        prompt_fields [:notes]
        prompt_title "Decline referral"
      end
      """,
      """
      action :delegate do
        prompt_fields [:principal_id]

        # Only the task's candidates, read as the actor.
        prompt_options :principal_id do
          read_action :candidates_for_task
          record_argument :task_id
        end
      end
      """,
      """
      action :confirm_merge do
        label "Confirm match"
      end
      """,
      """
      action :deactivate do
        # Asked through the admin grid's confirmation dialog, as a destroy is.
        confirm :destructive
        visible_when lifecycle_status: :active
      end
      """,
      """
      action :release do
        # What it will do, from a calculation, and a dialog that shows it first.
        effects :release_effects
      end
      """,
      """
      action :approve do
        # V presses the button of the row that has the focus.
        key "v"
      end
      """,
      """
      action :reject do
        # A red button. It asks for nothing more: `confirm` does that.
        tone :danger
      end
      """,
      """
      action :check_in do
        # The host's engine facade completes the work (it invokes the Ash
        # action itself); the surface only renders the outcome.
        via {MyApp.Tasks, :check_in, ["board"]}
      end
      """,
      """
      action :send_reminder do
        label "Send reminder now"
        # A text link; asks first, naming the row; says whom it reached.
        style :link
        success_message "Reminder sent to %{name}."

        confirmation do
          title "Send a reminder to %{name} now?"
          confirm_label "Send reminder"
        end
      end
      """,
      """
      action :fork_world do
        # The surface's own button: a new world from the one shown (AshA2ui.World).
        label "Plan from here"
      end
      """
    ],
    target: AshA2ui.Action,
    args: [:name],
    entities: [prompt_options: [@prompt_options], confirmation: [@action_confirmation]],
    singleton_entity_keys: [:confirmation],
    schema: [
      name: [
        type: :atom,
        required: true,
        doc:
          "The Ash action this metadata applies to (a row action, or the form's create/update action; `:fork_world` is the button that makes a new world, see `AshA2ui.World`)."
      ],
      optimistic: [
        type: {:custom, AshA2ui.Action, :cast_optimistic, []},
        doc: """
        What the browser shows the moment a row action dispatches (catalog
        3.86), before the server answers: `:remove` takes the row out of its
        list; `{:set, field, from: prompt_field}` moves it to the lane whose
        section value is the typed prompt field's value (a board move), the
        row carrying `field = value`. Optimism is an overlay keyed by the
        call: the answer replaces it, and a failure restores the row and
        shows why beside it (`on_failure`). Row actions only; `confirm
        :destructive`, `tone :danger`, `prompt_fields` and `via` actions are
        never optimistic.
        """
      ],
      on_failure: [
        type: {:in, [:restore]},
        doc: """
        Required with `optimistic`: `:restore` drops the overlay when the
        call fails — the row returns — and the error is shown next to the row.
        """
      ],
      label: [
        type: :string,
        doc: """
        The text of this action's buttons — its row button, bulk toolbar
        button, admin `rowActions` entry and (unless `prompt_title` is set)
        its prompt heading — and the name in its bulk status line and its
        success status ("<label>: done."). A plain string, so a host can
        pass translated text. Defaults to the humanized action name.
        """
      ],
      icon: [
        type: :string,
        doc: """
        An icon name a renderer may draw this action's button as, its
        label becoming the button's accessible name and tooltip ("check").
        Carried by field actions (a field's `field_action`, admin catalog
        3.2); other buttons draw the label.
        """
      ],
      style: [
        type: {:in, [:button, :link]},
        doc: """
        `:link` draws this action's row button, or its field action's button,
        as a text link: its label in the link colour, no frame and no icon
        (admin catalog 3.106). A field action's link sits on its own line
        under the value. It is still a button for a screen reader and the
        keyboard, and runs as the button does. `:button` (the default) is
        the button. The basic catalog draws a button.
        """
      ],
      success_message: [
        type: :string,
        doc: """
        What the surface says once a row action or a field action has run on
        one record, in place of the library's "<label>: done." (admin catalog
        3.106): `success_message "Reminder sent to %{name}."`. `%{field}`
        names a public attribute, calculation or aggregate of the record the
        action ran on, filled with its value as text as the record was read
        before the action ran. Translated. A bulk run keeps its own count.
        """
      ],
      tone: [
        type: {:in, [:danger]},
        doc: """
        `:danger` draws this action's buttons as ones that refuse, remove or
        stop: red words, or a red face where the button is a primary one. It
        covers the row button, the prompt's button and its Confirm, the bulk
        toolbar button, a field's `field_action`, the form's submit, and the
        `header_action` or `step_action` that `run`s the action. Colour only:
        the label still has to say what the button does, and nothing is asked
        before the action runs. `confirm :destructive` is the option that
        asks; the two are independent, and an action may declare both. The
        form has one submit button for creating and editing, so it is red
        only when every action it runs declares the tone. See "Tone" in
        `usage-rules/actions.md`.
        """
      ],
      refreshes: [
        type: {:list, {:or, [:atom, {:tuple, [:atom, {:list, {:or, [:atom, :string]}}]}]}},
        doc: """
        The table components refreshed after this action succeeds, by
        component name (`refreshes [:new_items]`; the unnamed table is
        `:table`). On a table whose `sections` have no `source`, name the
        sections the action touches (`refreshes board: [:open, :claimed]`):
        only their tables are read, in every swimlane. `[]` refreshes no
        table. Omitted (and for actions without
        an `action` entity) every table is refreshed (the default).
        """
      ],
      prompt_fields: [
        type: {:list, :atom},
        default: [],
        doc: """
        Arguments/accepts of the Ash action collected from the user in a
        Modal prompt before the action is invoked: a row action's prompt is
        pre-filled from its row, a bulk action's opens empty, and a
        `header_action`'s or an `act`'s of `pinned_acts` that `run`s the
        action is pre-filled from the record of its context (admin catalog
        3.91). Clicking the button opens the Modal instead of invoking
        directly; its confirm button sends `invoke` (or the button's
        `page_action`) with a `"values"` map. A relationship prompt field
        lists every option the actor can read unless a `prompt_options`
        entity scopes it to the row.
        """
      ],
      prompt_title: [
        type: :string,
        doc: """
        Heading shown inside the prompt Modal. Defaults to the action's
        `label`, else the humanized action name.
        """
      ],
      visible_when: [
        type: :keyword_list,
        default: [],
        doc: """
        Per-record conditions gating this row action, ANDed together
        (`visible_when status: :pending`). Keys are public attributes or
        public expression calculations; `nil` values mean `is_nil`, list
        values mean membership, anything else is equality. Enforced
        server-side on every invoke; rendering hides the button per row.
        A bulk action applies the same check to each selected record and
        counts the records that fail it as skipped.
        """
      ],
      confirm: [
        type: {:in, [:destructive]},
        doc: """
        `:destructive` makes the admin catalog's grid ask for confirmation
        through its ConfirmDialog before invoking this row action, as it
        does for every destroy: the row button opens the dialog, and its
        confirm control (labelled with the action's `label`) sends the
        unchanged `invoke`. For an action whose effect is drastic without
        being a destroy (deactivating a person). Unlike a destroy's, the
        dialog does not say the action cannot be undone. Row actions only,
        and not with `prompt_fields`, whose prompt is the confirmation. The
        basic catalog has no confirmation dialog and invokes on click, as it
        does for a destroy. To colour a button without asking, declare
        `tone :danger` instead. To ask in the host's own words, naming the
        row, declare a `confirmation`; with `confirm :destructive` too, its
        confirm button is red.
        """
      ],
      effects: [
        type: :atom,
        doc: """
        A calculation of the resource that says what running this action on a
        record will do, as a list of sentences. Every row action,
        `header_action` and `act` of `pinned_acts` that runs the action then
        asks first, in the admin catalog's dialog, which shows the list. Only
        an empty list says that there is nothing more: a preview that fails,
        is hidden from the reader or is no list is said to be not known. Not
        with `prompt_fields`, whose prompt is the confirmation. See
        `AshA2ui.Effects`.
        """
      ],
      key: [
        type: :string,
        doc: """
        A letter from a to z that presses this button of the row that has the focus (admin
        catalog 3.78). It does what the button does, and works only while that is
        shown and can be pressed, not while the person types or has a dialog open.
        The page then lists its keys under `?`, where they can be turned off. Two
        acts of a surface cannot have the same key. See `AshA2ui.Keys`.
        """
      ],
      via: [
        type: :mfa,
        doc: """
        Delegate this row action to a host-provided function instead of
        running the mapped Ash action directly (`via {MyApp.Tasks, :check_in, ["board"]}`).
        The framework knows nothing about the host's engine: at click time the
        handler fetches the row's record (with any `visible_when` condition
        calculations loaded, enforced as always) and calls

            apply(module, function, [context | extra_args])

        where `context` is a map carrying the dispatch state:

          * `:record` — the row's record, loaded as the surface loads it
          * `:actor` — the actor the host passed to the handler (`nil` when none)
          * `:tenant` — the tenant the host passed to the handler
          * `:action` — the row-action name (atom)
          * `:surface_id` — the surface's id
          * `:selected` — the surface's context selections (see
            `AshA2ui.ContextRunner.selected/2`; `%{}` without contexts)

        The MFA returns the same shape the direct path does —
        `:ok` | `{:ok, term}` | `{:error, Ash.Error.t()}` (any Ash error class
        or exception; mapped exactly like a direct invocation's failure:
        `Ash.Error.Forbidden` to a not-authorized status, validation errors to
        `/errors/<field>`) — and the result renders through the standard
        success/error channels unchanged: success refreshes the tables
        (honoring `refreshes`) and reports the action's status text; errors go
        to the typed `/ui/feedback` error. The
        client is unaware `via` exists: the emitted button is the ordinary
        `invoke` row action, addressed by the same action name. The named Ash
        action must still exist (it remains the row-action allowlist entry and
        the button's label source); `via` only reroutes the dispatch.
        Mutually exclusive with `prompt_fields` (the prompt exists to collect
        values cast against the direct Ash action). Row and bulk actions
        only; a bulk action calls the MFA once per selected record.
        """
      ]
    ]
  }

  @a2ui %Spark.Dsl.Section{
    name: :a2ui,
    describe: """
    Declare an A2UI surface for this resource (or, in a standalone UI module,
    for the resource named by `for_resource`).
    """,
    examples: [
      """
      a2ui do
        surface_id "promotions_providers"

        component :table do
          fields [:name, :inserted_at]
          read_action :read
        end

        component :form do
          fields [:name]
          create_action :create
          update_action :update
        end

        field :name do
          label "Provider Name"
        end
      end
      """
    ],
    schema: [
      surface_id: [
        type: :string,
        doc:
          "Unique id of the A2UI surface. Defaults to the underscored short name of the resource."
      ],
      title: [
        type: :string,
        doc: """
        The surface's heading — what this page is a page *of*. Defaults to the
        humanized resource short name, which is singular and named after a
        module rather than after the thing: a surface over `Legacy.User` is
        headed "User" though it is a list of users from another application's
        estate. Set it to the words the host already uses in its own navigation.
        """
      ],
      component_order: [
        type: {:one_of, [:kind, :declared]},
        default: :kind,
        doc: """
        The order of the surface's sections in the admin catalog. `:kind`
        (the default) places every table before the `:detail` and `:report`
        cards; `:declared` places them in the order the components are
        declared, so a record page can interleave its detail cards and
        related tables (Overview, then the items, then the shipping details).
        The basic catalog always uses declaration order.
        """
      ],
      page_flow: [
        type: {:one_of, AshA2ui.Layout.page_flows()},
        doc: """
        How the page uses its window in the admin catalog (3.72). `:page`
        scrolls, and nothing in it has a scrollbar of its own from top to
        bottom: for a page that is read and decided on. `:fit` fills the
        window, and the columns of its `layout` scroll: for a page that is
        watched. Without it the page scrolls, and each component keeps the
        height that it has of its own. Not to be confused with
        `flow_progress`, the place of the surface in a flow of several pages.
        See "The shape of a page" in `AshA2ui.Layout`.
        """
      ],
      record_label: [
        type: :string,
        doc: """
        The singular noun for one record, used by the derived task labels —
        "Create <record_label>", "Edit <record_label>", "No <record_label>
        records yet." Defaults to the humanized resource short name. Set it
        where the module name is not the word a reader would use.
        """
      ],
      for_resource: [
        type: {:behaviour, Ash.Resource},
        doc:
          "The Ash resource this surface renders. Only used (and required) in standalone UI modules (`use AshA2ui.Standalone`)."
      ],
      add_render_action?: [
        type: :boolean,
        default: true,
        doc:
          "Whether to automatically add a generic `render_a2ui` action returning the surface's A2UI messages. Ignored in standalone UI modules."
      ]
    ],
    entities: [
      @context,
      @query,
      @diagram,
      @description,
      @page_header,
      @pinned_acts,
      @section_nav,
      @flow_progress,
      @document_pane,
      @editable_document,
      @carried_document,
      @layout,
      @save_bar,
      @step_bar,
      @component,
      @field,
      @argument,
      @action
    ]
  }

  @sections [@a2ui]

  @transformers [
    AshA2ui.Transformers.InferFields,
    AshA2ui.Transformers.AddRenderAction
  ]

  @verifiers [
    AshA2ui.Verifiers.VerifyNames,
    AshA2ui.Verifiers.VerifyComponents,
    AshA2ui.Verifiers.VerifyFormSubmit,
    AshA2ui.Verifiers.VerifyLayouts,
    AshA2ui.Verifiers.VerifyPrimaryAction,
    AshA2ui.Verifiers.VerifyRowLink,
    AshA2ui.Verifiers.VerifySteps,
    AshA2ui.Verifiers.VerifyContexts,
    AshA2ui.Verifiers.VerifyFields,
    AshA2ui.Verifiers.VerifyArguments,
    AshA2ui.Verifiers.VerifyInputs,
    AshA2ui.Verifiers.VerifyActions,
    AshA2ui.Verifiers.VerifyActionFeedback,
    AshA2ui.Verifiers.VerifyQueries,
    AshA2ui.Verifiers.VerifySections,
    AshA2ui.Verifiers.VerifyCalendar,
    AshA2ui.Verifiers.VerifyTableDisplays,
    AshA2ui.Verifiers.VerifyEditable,
    AshA2ui.Verifiers.VerifySaveBar,
    AshA2ui.Verifiers.VerifyStepBar,
    AshA2ui.Verifiers.VerifyRecalculate,
    AshA2ui.Verifiers.VerifyReports,
    AshA2ui.Verifiers.VerifyExport,
    AshA2ui.Verifiers.VerifyRelationships,
    AshA2ui.Verifiers.VerifyNestedForms,
    AshA2ui.Verifiers.VerifyBulkActions,
    AshA2ui.Verifiers.VerifyDiagrams,
    AshA2ui.Verifiers.VerifyPageLayout,
    AshA2ui.Verifiers.VerifyFlowProgress,
    AshA2ui.Verifiers.VerifyDescription,
    AshA2ui.Verifiers.VerifyDocumentPanes,
    AshA2ui.Verifiers.VerifyEditableDocuments,
    AshA2ui.Verifiers.VerifySurfaceLayout,
    AshA2ui.Verifiers.VerifyCharts,
    AshA2ui.Verifiers.VerifyTapes,
    AshA2ui.Verifiers.VerifyLogTails,
    AshA2ui.Verifiers.VerifyTrees,
    AshA2ui.Verifiers.VerifyDiffs,
    AshA2ui.Verifiers.VerifyGraphs,
    AshA2ui.Verifiers.VerifyWorlds,
    AshA2ui.Verifiers.VerifyReceipts,
    AshA2ui.Verifiers.VerifyMarks,
    AshA2ui.Verifiers.VerifyRefusals,
    AshA2ui.Verifiers.VerifyEffects,
    AshA2ui.Verifiers.VerifyActionConfirmation,
    AshA2ui.Verifiers.VerifyActKeys
  ]

  @moduledoc """
  A Spark DSL extension that declares an A2UI (Agent to UI) surface for an Ash
  resource, from which `AshA2ui.Info.build_surface/2` generates A2UI 1.0
  protocol messages.

  Use it directly on a resource:

      use Ash.Resource, extensions: [AshA2ui]

  or in a standalone UI module (see `AshA2ui.Standalone`).

  ## Delegating a row action to the host

  A row action dispatches 1:1 to the Ash action named in `row_actions`. When
  the click must instead run through a host-provided function — e.g. an
  engine facade that completes an external task and invokes the Ash action
  itself — declare `via` on the action's `action` entity:

      a2ui do
        component :table do
          fields [:name, :status]
          row_actions [:check_in]
        end

        action :check_in do
          via {MyApp.Tasks, :check_in, ["board"]}
        end
      end

  At click time the handler calls
  `apply(MyApp.Tasks, :check_in, [context, "board"])` with the record, actor,
  tenant, action name, surface id, and context selections in `context`, and
  renders the returned `:ok` / `{:ok, term}` / `{:error, Ash.Error.t()}`
  through the standard success/error channels. The client is unaware `via`
  exists — see the `via` option docs above for the full contract.
  """

  use Spark.Dsl.Extension,
    sections: @sections,
    transformers: @transformers,
    verifiers: @verifiers
end
