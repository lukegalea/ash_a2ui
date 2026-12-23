defmodule AshA2ui.Manifest do
  @moduledoc """
  A per-surface description of what a surface's tables, row actions, forms,
  page header and sections are, as plain data, for tools that exercise a
  surface without knowing its domain: a browser test generator, an
  accessibility audit, a coverage ledger.

      AshA2ui.Manifest.for_surface(MyApp.Tickets.Ticket, catalog: :admin_v1)
      #=> %{version: 3, surface_id: "tickets", tables: [...], row_actions: [...],
      #     forms: [...], page_header: nil, sections: [], locators: %{...}, ...}

  The manifest is derived from the same resolved view the encoder renders
  from (`AshA2ui.ResolvedView.resolve/2`), with the same label functions, so
  it never drifts from the payload: a row action's `label` is the text of
  its rendered button, translated with the same options, and a prompt's
  `confirm_label` is the text of its rendered confirm control. Building a
  manifest reads no records and needs no actor.

  ## Options

  The options of `AshA2ui.Info.build_surface/2` that change what renders:
  `:catalog` (`:basic` or `:admin_v1`, defaulting to the configured catalog),
  `:locale`, `:gettext_backend`, `:gettext_fn`,
  `:metadata_domain`. Pass the ones the transport passes, so the labels are
  the ones the reader sees. Other options are accepted and ignored.

  ## Shape

  Version 3 (`version/0`). Version 3 adds `forms`, `page_header`,
  `sections` and `locators`, a table's `primary_action` and `search`, and a
  prompt field's `selector`, and changes nothing version 2 had. (Version 1
  also carried the surface's A2UI protocol version, which is now always
  1.0.) Names of Ash things (actions, attributes, arguments, presets) are
  atoms; ids, labels and selectors are strings.

      %{
        version: 3,
        surface_id: "referrals",
        module: MyApp.Referral,           # the resource or standalone UI module
        resource: MyApp.Referral,
        title: "Referral",                # the surface heading
        catalog: :admin_v1,
        tables: [table],
        row_actions: [row_action],
        forms: [form],
        page_header: page_header | nil,
        sections: [section],
        attributes: %{row_id: "data-a2ui-row-id", action: "data-a2ui-action",
                      component: "data-a2ui-id", column: "data-a2ui-column"},
        locators: %{field: %{attribute: "data-a2ui-field", shadow: false}, ...}
      }

  A **table** (one per `:table` component, in declaration order):

      %{
        id: "table",                      # the component name; "table" when unnamed
        label: "Referral",                # the grid's accessible name (admin catalog)
        resource: MyApp.Referral,         # the resource the table reads
        read_action: :read,               # the read without a preset
        display: :list,                   # :list | :rows | :cards | :compact | :board | :calendar | :timeline | :matrix
        sectioned: false,                 # true: one rendered table per section record
        component_id: "data_grid",        # the element carrying the rows (see Selectors)
        row_frame: %{selector: "[data-a2ui-row-id]", visible_only: true} | nil,
        records_path: "/records",
        columns: [%{name: :code, label: "Code"}],
        query: %{name: :default, default_preset: :active, preset_picker_label: "View",
                 page_size: 5, default_sort: [%{field: :code, direction: :asc}]} | nil,
        presets: [%{name: :active, label: "Active", read_action: :read,
                    filter: [%{field: :deleted_at, op: :is_nil, value: nil}]}],
        context_filter: [%{field: :user_id, context: :user}],
        require_context: [:user],
        row_actions: ["table.approve"],   # ids of this table's row actions
        search: %{fields: [:code], label: "Search",
                  selector: ~s([data-a2ui-field="/query/search"]),
                  apply_selector: ~s([data-a2ui-apply="/query"])} | nil,
        primary_action: %{label: "View", label_from: :status,
                          labels: [%{value: "pending", label: "Review"}],
                          select_context: nil,
                          selector: "[data-a2ui-primary-action]"} | nil
      }

  A table's `search` is its query's search box (`nil` without
  `search_fields`, or on a sectioned table); `label` is the box's label.
  Typing in the box applies nothing by itself: `apply_selector` finds the
  control that applies the query (its Apply button), and is `nil` when the
  query is `apply_on_change`, which applies the search itself after a pause
  in typing.
  Its `primary_action` is the inline row-click button the admin grid draws
  on every row (`nil` on the basic catalog, which draws the row click as
  its View or Select button, and without a declared `primary_action`): a
  row's button is named by the `labels` entry whose `value` is the row's
  `label_from` field, and by `label` when none is; `select_context` names
  the context a click selects, if any.

  A table's rows are the records `read_action` returns for the actor (as
  `preset.read_action` with `preset.filter` ANDed on when a preset is
  selected, the query's `default_preset` when none is), scoped by any
  selected `context_filter` contexts; a table with `require_context` reads
  nothing until one of them is selected. `filter_input/1` turns a preset's
  `filter` into Ash filter input.

  A **row action** (one per declared row action per table, in order):

      %{
        id: "table.decline",              # "<table id>.<action>": stable across label changes
        table: "table",
        label: "Decline",                 # the rendered button's text and accessible name
        resource: MyApp.Referral,
        ash_action: :decline,
        action_type: :update,             # :create | :read | :update | :destroy | :action
        via: false,                       # true: dispatched through a host function (`via`)
        visible_when: [%{field: :status, op: :in, value: [:pending, :approved]}],
        prompt_title: "Decline referral", # nil without prompt_fields
        prompt_fields: [%{name: :notes, label: "Notes", type: Ash.Type.String,
                          widget: :text_field, required: true, options: nil}],
        confirm: :prompt,                 # :prompt | :destructive | nil
        confirm_label: "Confirm",         # the confirm control's text, nil without one
        selector: ~s([data-a2ui-action="decline"])
      }

  `visible_when` lists the action's conditions, ANDed: `op` is `:eq`,
  `:in` (`value` is a list) or `:is_nil`. `visible?/2` evaluates them
  against a record or a row map; `filter_input/1` turns them into Ash
  filter input selecting the rows the action is offered on. An action
  whose conditions match no row renders no button anywhere.

  A **prompt field**'s `widget` is the input the prompt renders
  (`:text_field`, `:text_area`, `:choice_picker`, `:check_box`, `:switch`,
  `:date_time_input`, or `:select` for a relationship); `options` lists `%{value:, label:}` for a
  `:choice_picker` and is `nil` otherwise (a `:select` loads its options
  for the actor at runtime, from `relationship`). `required` is true when
  the action refuses an empty value.

  A prompt field's `selector` finds its input (`nil` for a select scoped
  by another field, whose path is known only at runtime).

  `confirm` says what happens after the row button is clicked: `:prompt`
  opens the prompt, whose `confirm_label` control invokes the action;
  `:destructive` (the admin catalog, a destroy action without a prompt, or
  an action declaring `confirm :destructive`) opens a confirmation dialog
  whose `confirm_label` control does; `:effects` (the admin catalog, an
  action declaring `effects`) opens one that shows what it will do, with the
  same control; `nil` invokes the action on click. A button of the page
  header or of the pinned acts has the two keys only for `:prompt` (its
  action declares `prompt_fields`; it then also has `prompt_title` and
  `prompt_fields`) and `:effects`.

  A **form** (one per mode of the surface's `:form` component, create
  then update, for the actions the view declares):

      %{
        id: "form.create",                # "form.create" | "form.update"
        mode: :create,                    # :create | :update
        resource: MyApp.Referral,
        ash_action: :create,
        table: "table",                   # the table drawing the opening control
        open_label: "Create Referral",    # that control's text, nil when none is drawn
        open_selector: ~s([data-a2ui-action="start_create"]),
        submit_label: "Create Referral",  # the submit control's text
        submit_selector: ~s([data-a2ui-action="submit_form"]),
        fields: [%{name: :code, label: "Code", type: Ash.Type.String,
                   widget: :text_field, required: true, options: nil,
                   relationship: nil,
                   selector: ~s([data-a2ui-field="/form/code"])}],
        steps: [step]                     # [] unless the form declares steps
      }

  The create form opens from the create button; the edit form from the
  Edit control on each row of `table` (`start_edit`). `submit_label` is
  the submit control's text once the form is open on its last step (a
  stepped form's earlier steps show Next instead). A field's `widget`,
  `options`, `relationship` and `required` read as a prompt field's do
  (`:file_upload` is a field that takes files, see `AshA2ui.Upload`);
  its `type` is `nil` for a calculation, which the form shows read-only, and
  a list argument's items' type.

  A **step** (one per `step` of a stepped form, in order):

      %{
        id: "who",
        title: "Who",                     # the step's heading
        fields: [:name, :email],
        review: false,                    # true: the step shows the values entered
        selector: ~s([data-a2ui-step="who"]),
        next_label: "Next",               # nil on the last step (its forward control submits)
        next_selector: ~s([data-a2ui-step="who.next"]),
        back_label: nil,                  # nil on the first step
        back_selector: nil
      }

  Only the current step renders. Next sends `wizard_next`, Back
  `wizard_back`; the server's reply moves the form to the next step.

  The **page header** (the admin catalog's record page; `nil` on the basic
  catalog, which does not draw it, and without `page_header`):

      %{
        context: :dossier,                # the context whose record the page shows
        title_field: :name,
        primary_action: :close,           # the first action with variant :primary
        actions: [%{name: :close, label: "Close", ash_action: :close,
                    href_field: nil, variant: :primary,
                    selector: ~s([data-a2ui-page-header] [data-a2ui-action="close"])}],
        selector: "[data-a2ui-page-header]"
      }

  A header action either runs `ash_action` or is a link to the record's
  `href_field`. One whose `visible` field is false for the record is not
  drawn. `pinned_acts`, the acts that stay in view at the bottom of the page,
  has the same shape, with `label_field` (the field that names the record) in
  place of `title_field`, and its buttons inside `[data-a2ui-pinned-acts]`.
  The key is there only where the surface declares them and the admin catalog
  draws them.

  A **section** (one per `section_nav` entry, admin catalog only):

      %{
        id: "facts",                      # the entry's anchor
        component: :facts,
        label: "Facts",                   # the nav entry's text
        selector: ~s([data-a2ui-section="facts"]),
        fields: [%{name: :owner, label: "Owner"}]
      }

  `fields` are those of the components under the same `section` heading as
  the component the entry names.

  ## Anchors

  `anchors` (added within version 3: a manifest built before it has no such
  key, and no other key changed with it) lists what a person can do to a
  table besides its row actions, forms and search, each with an `id` unique
  on the surface, `"<table>.<kind>[.<name>]"`, and a `kind`
  (`anchor_kinds/0`):

      %{
        id: "contracts.sort.name",
        kind: :sort,                      # see below
        table: "contracts",               # the table's id
        label: "Name",                    # what the control reads, nil when it reads nothing fixed
        drawn_by: :catalog,               # :catalog | :host | :browser
        row: false,                       # true: the selector is found inside one row's frame
        selector: ~s([data-a2ui-id="data_grid"] [data-a2ui-sort="name"]),
        state: "/query/sort"              # the data-model path the anchor changes, or nil
      }

  The kinds, and what each adds:

    * `:primary_action` (`"<table>.primary_action"`): the admin grid's
      inline primary action on each row (the table's `primary_action`);
      `select_context` names the context a click selects, if any.
    * `:reveal` (`"<table>.reveal.<column>"`): the admin grid's "+N more"
      tag on a column that lists its values (`more` with `more_values`).
      Clicking it shows them in the row: `revealed_selector` finds the
      list, and `values_key` is the row's data-model key holding them.
      `column` is the column's field.
    * `:sort` (`"<table>.sort.<column>"`): a sortable header of the admin
      grid. `sort_field` is the field `/query/sort` names when it sorts
      (`sort_by`, else the column's), and `first` the direction of its
      first click.
    * `:page` (`"<table>.page"`): the admin catalog's pager, its
      `previous_selector` and `next_selector` controls; `state` is the
      query's page number.
    * `:tab` (`"<table>.tab.<preset>"`): one of the query's presets drawn as
      a tab. On a query whose page selects them itself (`preset_picker
      false`) the page draws it (`drawn_by: :host`), marked
      `data-a2ui-tab="<preset>"`. Under `preset_display :tabs` the admin
      catalog draws it (`drawn_by: :catalog`, `presetTabs`): a tab marked
      `data-a2ui-preset="<preset>"` inside the tablist marked
      `data-a2ui-preset-tabs="<component id>"`, and the query has no
      picker (`preset_picker_label` is `nil`). `preset` names it.
    * `:card` (`"<table>.card.<card>"`): one of the query's declared cards
      (`AshA2ui.Card`). The page draws it, marked `data-a2ui-card="<card>"`;
      `filters` are the values it selects, by filter, as strings.
    * `:history` (`"<table>.history"`): the browser's history over a table
      with a query: going back restores the query state at `state` (its
      preset, filters, search, sort and page) where the page keeps that
      state in its address. Nothing is drawn (`selector` is `nil`).

  A table that is sectioned, or not drawn as a list, has none. An anchor
  `drawn_by: :host` is in the manifest because the surface declares it; the
  catalog does not draw it, and a page that does not draw it has nothing
  there to find.

  ## Selectors

  The AshA2ui catalogs mark what a test needs to find without relying on
  text. `locators` names every attribute the surface's catalog draws, each
  with `shadow`: whether the elements carrying it sit inside a shadow root.
  Both catalogs render into the light DOM (`shadow: false` throughout);
  Playwright's CSS crosses open shadow roots either way, a plain
  `document.querySelector` does not. `attributes` keeps the four of
  version 2.

    * `data-a2ui-id="<component id>"` on the element carrying a table's
      rows: the admin catalog's `dataGrid` element, or the basic catalog's
      record row content (a `Row`), or the card body of a table with a
      `row_layout` (a `Column`). A table's
      `component_id` names it; it is `nil` where the id is not static
      (sectioned tables) or the display is not a list.
    * `data-a2ui-row-id="<record id>"` on each rendered row: the admin
      grid's `<tr>` and its narrow-layout card `<li>`, or the basic record
      row content element (which carries `data-a2ui-id` too).
    * `data-a2ui-column="<field>"` on each cell of the admin grid's table
      rows and card fields: the field of the table's `columns` the cell
      shows, so a cell is found by what it shows and not by its position.
    * `data-a2ui-action="<action>"` on each row action control: a wrapper
      around the admin grid's button (so a host-drawn button is covered),
      or the basic catalog's button element. A row action's `selector`
      matches it. The form controls carry it too, named by the event they
      send: `start_create` (the create button), `start_edit` (Edit),
      `view_record` (View) and `submit_form` (the submit control: the
      basic button, or a wrapper around the admin action bar's primary
      button). Header actions carry their name, inside the page header.
    * `data-a2ui-field="<path>"` on each form and prompt input (text field,
      choice picker, check box, date input, both catalogs), set to the
      absolute data-model path the input is bound to: `/form/<field>` on a
      form, `/prompt/values/<action>/<field>` in a prompt,
      `<query path>/search` on a search box, and `/select/<field>/search`
      (or `/prompt/select/<action>/<field>/search`) on a searchable
      select's search box.
    * `data-a2ui-apply="<query path>"` on the button that applies a table's
      query (its Apply button, both catalogs), hidden but still marked on
      an `apply_on_change` query.
    * `data-a2ui-step="<step>"` on a stepped form's page, and
      `data-a2ui-step="<step>.next"` / `"<step>.back"` on its Next and Back
      buttons, following the current step.
    * `data-a2ui-primary-action="<event>"` on a wrapper around the admin
      grid's inline primary action button on each row (the event is the
      row click's, `view_record` or a select).
    * `data-a2ui-pinned-acts` on the bar of a page's pinned acts;
      `data-a2ui-page-header` on the admin record page's header, and
      `data-a2ui-section="<anchor>"` on each section a `section_nav` entry
      scrolls to.
    * `data-a2ui-sort="<field>"` on each sortable header's button of the
      admin grid; `data-a2ui-pager="<component id>"` on the admin pager and
      `data-a2ui-page="previous"` / `"next"` on its two turn controls (a
      wrapper, so a host-drawn button is covered); `data-a2ui-reveal="<field>"`
      on a "+N more" tag that lists its values, and
      `data-a2ui-revealed="<field>"` on the list it reveals. A page that draws
      a query's tabs or cards marks them `data-a2ui-tab="<preset>"` and
      `data-a2ui-card="<card>"`. The admin catalog's preset tabs
      (`preset_display :tabs`) mark their tablist
      `data-a2ui-preset-tabs="<component id>"` and each tab
      `data-a2ui-preset="<preset>"` (`locators` names it on a surface that
      draws them).

  A table's `row_frame` says which element frames one of its rows:
  `selector` matches it (with `data-a2ui-row-id` set to the record id), and
  `visible_only: true` says the grid draws each row twice, a `<tr>` and a
  narrow-layout card, of which only the visible one is the frame (Playwright:
  `selector >> visible=true`). It is `nil` where `component_id` is.

  The admin grid draws its rows inside a `<table>` named by the table's
  `label`: `tr` and `[role=row]` find them there, but not on the basic
  catalog, whose rows are Cards with no row semantics, nor on the admin
  grid's narrow (card) layout.

  A host that draws its own components in place of the catalog's (an
  overridden element, or its own grid) draws the same attributes on them,
  or the manifest's selectors find nothing there: its grid's primary
  action needs `data-a2ui-primary-action`, a section it draws needs
  `data-a2ui-section`, and its inputs need `data-a2ui-field`.
  """

  import AshA2ui.Gettext, only: [msg: 1]

  alias Ash.Resource.Info, as: ResourceInfo
  alias AshA2ui.{ComponentId, Encoder}
  alias AshA2ui.Experience
  alias AshA2ui.Gettext.Metadata
  alias AshA2ui.L10n
  alias AshA2ui.Label
  alias AshA2ui.ResolvedView

  @version 3

  @anchor_kinds [:primary_action, :reveal, :sort, :page, :tab, :card, :history]

  @attributes %{
    row_id: "data-a2ui-row-id",
    action: "data-a2ui-action",
    component: "data-a2ui-id",
    column: "data-a2ui-column"
  }

  # Every anchor each catalog draws. Both catalogs' elements render into the
  # light DOM (@a2ui/lit's A2uiLitElement after 0.15.0), so none is inside a
  # shadow root; priv/js/probe/manifest_probe.mjs checks where each is found.
  @basic_locators [:component, :row_id, :action, :field, :step, :apply]
  @admin_locators @basic_locators ++
                    [:column, :primary_action, :section, :page_header]

  @locator_attributes Map.merge(@attributes, %{
                        field: "data-a2ui-field",
                        step: "data-a2ui-step",
                        apply: "data-a2ui-apply",
                        primary_action: "data-a2ui-primary-action",
                        section: "data-a2ui-section",
                        page_header: "data-a2ui-page-header",
                        preset: "data-a2ui-preset"
                      })

  @resolve_opts [
    :catalog,
    :locale,
    :gettext_backend,
    :gettext_fn,
    :metadata_domain
  ]

  @type condition :: %{field: atom, op: :eq | :in | :is_nil, value: term}

  @type prompt_field :: %{
          name: atom,
          label: String.t(),
          type: module,
          widget:
            :text_field
            | :text_area
            | :choice_picker
            | :check_box
            | :switch
            | :date_time_input
            | :select,
          required: boolean,
          options: [%{value: String.t(), label: String.t()}] | nil,
          relationship: %{destination: module, option_value: atom, option_label: atom} | nil,
          selector: String.t() | nil
        }

  @type row_action :: %{
          id: String.t(),
          table: String.t(),
          label: String.t(),
          resource: module,
          ash_action: atom,
          action_type: :create | :read | :update | :destroy | :action,
          via: boolean,
          visible_when: [condition],
          prompt_title: String.t() | nil,
          prompt_fields: [prompt_field],
          confirm: :prompt | :destructive | :effects | nil,
          confirm_label: String.t() | nil,
          selector: String.t()
        }

  @type preset :: %{
          name: atom,
          label: String.t(),
          read_action: atom,
          filter: [condition]
        }

  @type table :: %{
          id: String.t(),
          label: String.t(),
          resource: module,
          read_action: atom,
          display: atom,
          sectioned: boolean,
          component_id: String.t() | nil,
          row_frame: %{selector: String.t(), visible_only: boolean} | nil,
          records_path: String.t(),
          columns: [%{name: atom, label: String.t()}],
          query: map | nil,
          presets: [preset],
          context_filter: [%{field: atom, context: atom}],
          require_context: [atom],
          row_actions: [String.t()],
          primary_action: primary_action | nil,
          search:
            %{
              fields: [atom | [atom]],
              label: String.t(),
              selector: String.t(),
              apply_selector: String.t() | nil
            }
            | nil
        }

  @type primary_action :: %{
          label: String.t(),
          label_from: atom | nil,
          labels: [%{value: String.t(), label: String.t()}],
          select_context: atom | nil,
          selector: String.t()
        }

  @type form_field :: %{
          name: atom,
          label: String.t(),
          type: module | nil,
          widget:
            :text_field
            | :text_area
            | :choice_picker
            | :check_box
            | :switch
            | :date_time_input
            | :file_upload
            | :select,
          required: boolean,
          options: [%{value: String.t(), label: String.t()}] | nil,
          relationship: %{destination: module, option_value: atom, option_label: atom} | nil,
          selector: String.t() | nil
        }

  @type step :: %{
          id: String.t(),
          title: String.t(),
          fields: [atom],
          review: boolean,
          selector: String.t(),
          next_label: String.t() | nil,
          next_selector: String.t() | nil,
          back_label: String.t() | nil,
          back_selector: String.t() | nil
        }

  @type form :: %{
          id: String.t(),
          mode: :create | :update,
          resource: module,
          ash_action: atom,
          table: String.t() | nil,
          open_label: String.t() | nil,
          open_selector: String.t() | nil,
          submit_label: String.t(),
          submit_selector: String.t(),
          fields: [form_field],
          steps: [step]
        }

  @type header_action :: %{
          optional(:confirm) => :prompt | :effects,
          optional(:confirm_label) => String.t(),
          optional(:prompt_title) => String.t(),
          optional(:prompt_fields) => [prompt_field],
          name: atom,
          label: String.t(),
          ash_action: atom | nil,
          href_field: atom | nil,
          variant: :primary | :secondary | :quiet,
          selector: String.t()
        }

  @type page_header :: %{
          context: atom,
          title_field: atom,
          primary_action: atom | nil,
          actions: [header_action],
          selector: String.t()
        }

  @type pinned_acts :: %{
          context: atom,
          label_field: atom,
          primary_action: atom | nil,
          actions: [header_action],
          selector: String.t()
        }

  @type section :: %{
          id: String.t(),
          component: atom,
          label: String.t(),
          selector: String.t(),
          fields: [%{name: atom, label: String.t()}]
        }

  @type locator :: %{attribute: String.t(), shadow: boolean}

  @type t :: %{
          optional(:pinned_acts) => pinned_acts,
          version: pos_integer,
          surface_id: String.t(),
          module: module,
          resource: module,
          title: String.t(),
          catalog: :basic | :admin_v1,
          tables: [table],
          row_actions: [row_action],
          attributes: %{
            row_id: String.t(),
            action: String.t(),
            component: String.t(),
            column: String.t()
          },
          forms: [form],
          page_header: page_header | nil,
          sections: [section],
          locators: %{atom => locator},
          anchors: [anchor]
        }

  @type anchor_kind :: :primary_action | :reveal | :sort | :page | :tab | :card | :history

  @type anchor :: %{
          required(:id) => String.t(),
          required(:kind) => anchor_kind,
          required(:table) => String.t(),
          required(:label) => String.t() | nil,
          required(:drawn_by) => :catalog | :host | :browser,
          required(:row) => boolean,
          required(:selector) => String.t() | nil,
          required(:state) => String.t() | nil,
          optional(atom) => term
        }

  @doc "The manifest format version, bumped on any incompatible change."
  @spec version() :: pos_integer
  def version, do: @version

  @doc """
  The manifest of one surface: a resource using the `AshA2ui` extension or
  an `AshA2ui.Standalone` UI module. See the moduledoc for the shape and
  the options.
  """
  @spec for_surface(module, keyword) :: t()
  def for_surface(resource_or_ui_module, opts \\ []) do
    view = ResolvedView.resolve(resource_or_ui_module, Keyword.take(opts, @resolve_opts))
    tables = Enum.map(view.tables, &table(view, &1))
    anchors = view.tables |> Enum.zip(tables) |> Enum.flat_map(&anchors(view, &1))

    %{
      version: @version,
      surface_id: view.surface_id,
      module: resource_or_ui_module,
      resource: view.resource,
      title: Experience.surface_title(view),
      catalog: if(Experience.admin?(view), do: :admin_v1, else: :basic),
      tables: tables,
      row_actions: Enum.flat_map(view.tables, &row_actions(view, &1)),
      attributes: @attributes,
      forms: forms(view),
      page_header: page_header(view),
      sections: sections(view),
      locators: locators(view),
      anchors: anchors ++ layout_anchors(view)
    }
    |> put_pinned_acts(view)
  end

  # A work surface's columns, one tab anchor per column (`l.tab.<column>`):
  # a journey step or a tour can name a column as it names a table's preset
  # tab. The split element draws each column's tab with
  # `data-a2ui-tab="<column>"` when the container is below the wide
  # breakpoint, and hides the strip above it.
  defp layout_anchors(%{layout: nil}), do: []

  defp layout_anchors(view) do
    for column <- view.layout.columns do
      name = to_string(column.name)

      %{
        id: "l.tab.#{name}",
        kind: :tab,
        table: nil,
        preset: column.name,
        label: AshA2ui.Layout.label(column, view.l10n),
        drawn_by: :catalog,
        row: false,
        selector: ~s([data-a2ui-tab="#{name}"]),
        state: nil
      }
    end
  end

  @doc """
  The manifests of several surfaces, keyed by surface id. Raises when two
  of them declare the same surface id.
  """
  @spec for_surfaces([module], keyword) :: %{String.t() => t()}
  def for_surfaces(modules, opts \\ []) do
    Enum.reduce(modules, %{}, fn module, acc ->
      manifest = for_surface(module, opts)

      if existing = acc[manifest.surface_id] do
        raise ArgumentError,
              "#{inspect(module)} and #{inspect(existing.module)} both declare the surface " <>
                "id #{inspect(manifest.surface_id)}"
      end

      Map.put(acc, manifest.surface_id, manifest)
    end)
  end

  @doc """
  Every module of `otp_app` that declares an A2UI surface: resources using
  the `AshA2ui` extension and `AshA2ui.Standalone` UI modules, sorted by
  module name. Pass the result to `for_surfaces/2`.
  """
  @spec surfaces(atom) :: [module]
  def surfaces(otp_app) do
    # The surfaces the metadata extractor walks, less the canvas registries
    # (which declare no `a2ui` section).
    otp_app
    |> Metadata.surfaces()
    |> Enum.filter(&function_exported?(&1, :spark_dsl_config, 0))
  end

  @doc """
  Whether `row` satisfies `conditions` (or a row action's `visible_when`):
  `row` is an Ash record, or a map with atom or string keys such as a row of
  the surface's data model. An empty list always matches.

  Values compare as the encoder writes them, so `:pending`, `"pending"` and
  a matching enum all match `:pending`; a data-model row's raw value under
  `"_values"` is used over its display label. Given a row action and a
  data-model row that carries the server's own verdict
  (`"_visible_<action>"`), that verdict is the answer. A data-model row
  holds only the rendered fields: a condition on a field it lacks sees
  `nil`, so prefer a record when the conditions name unrendered fields.
  """
  @spec visible?(row_action | %{visible_when: [condition]} | [condition], map) :: boolean
  def visible?(%{ash_action: name, visible_when: conditions}, row) when not is_struct(row) do
    case Map.fetch(row, "_visible_#{name}") do
      {:ok, slot} when is_list(slot) -> slot != []
      _no_verdict -> visible?(conditions, row)
    end
  end

  def visible?(%{visible_when: conditions}, row), do: visible?(conditions, row)

  def visible?(conditions, row) when is_list(conditions) do
    Enum.all?(conditions, &condition_matches?(&1, row))
  end

  @doc """
  Ash filter input (for `Ash.Query.filter_input/2`) selecting the records
  that satisfy `conditions` (or a row action's `visible_when`, or a
  preset's `filter`). An empty list gives `%{}`, matching every record.

      iex> AshA2ui.Manifest.filter_input([
      ...>   %{field: :status, op: :in, value: [:pending, :approved]},
      ...>   %{field: :deleted_at, op: :is_nil, value: nil}
      ...> ])
      %{"and" => [%{"status" => %{"in" => [:pending, :approved]}}, %{"deleted_at" => %{"is_nil" => true}}]}
  """
  @spec filter_input(%{visible_when: [condition]} | %{filter: [condition]} | [condition]) :: map
  def filter_input(%{visible_when: conditions}), do: filter_input(conditions)
  def filter_input(%{filter: conditions}), do: filter_input(conditions)
  def filter_input([]), do: %{}

  def filter_input(conditions) when is_list(conditions) do
    %{"and" => Enum.map(conditions, &condition_input/1)}
  end

  # --- tables -----------------------------------------------------------------

  defp table(view, table) do
    %{
      id: to_string(table.name),
      label: Experience.collection_label(view, table),
      resource: table.resource,
      read_action: table.read_action,
      display: table.component.display,
      sectioned: not is_nil(table.sections),
      component_id: component_id(view, table),
      row_frame: row_frame(view, table),
      records_path: table.records_path,
      columns: columns(view, table),
      query: query_controls(view, table),
      presets: presets(view, table),
      context_filter:
        Enum.map(table.context_filter, fn {field, context} ->
          %{field: field, context: context}
        end),
      require_context: table.require_context,
      row_actions: Enum.map(table.row_actions, &row_action_id(table, &1)),
      primary_action: primary_action(view, table),
      search: search(view, table)
    }
  end

  # Drawn by the admin grid only: the basic composition draws the row click
  # as its View or Select button.
  defp primary_action(
         view,
         %{component: %{primary_action: %AshA2ui.PrimaryAction{} = action}} = table
       ) do
    case Experience.admin?(view) && row_click_label(view, table) do
      default_label when is_binary(default_label) ->
        %{
          label: (action.label && Label.translate(view.l10n, action.label)) || default_label,
          label_from: action.label_from,
          labels:
            Enum.map(action.labels, fn {value, label} ->
              %{value: to_string(value), label: Label.translate(view.l10n, label)}
            end),
          select_context: table.select_context,
          selector: "[data-a2ui-primary-action]"
        }

      _not_drawn ->
        nil
    end
  end

  defp primary_action(_view, _table), do: nil

  # A `row_opens` table's click is "Open", openable or not: the manifest is built from the view
  # without the link-openable annotation (as the data model is), where `Encoder.row_click/2`
  # would fall back to the plain click, find none, and leave the table without its button.
  defp row_click_label(view, %{component: %{row_opens: field}}) when not is_nil(field),
    do: L10n.t(view.l10n, msg("Open"))

  defp row_click_label(view, table) do
    case Encoder.row_click(view, table) do
      %{"label" => label} -> label
      _no_click -> nil
    end
  end

  # The query's search box (both catalogs draw the query controls basic); a
  # sectioned table's query paths are known only at runtime.
  defp search(view, %{query: %{search_fields: [_ | _] = fields}, sections: nil} = table) do
    %{
      fields: fields,
      label: L10n.t(view.l10n, msg("Search")),
      selector: field_selector("#{table.query_path}/search"),
      apply_selector:
        if(table.query.apply_on_change,
          do: nil,
          else: ~s([data-a2ui-apply="#{table.query_path}"])
        )
    }
  end

  defp search(_view, _table), do: nil

  defp field_selector(path), do: ~s([data-a2ui-field="#{path}"])

  # --- forms --------------------------------------------------------------------

  defp forms(view) do
    case Enum.find(view.components, &(&1.name == :form)) do
      nil ->
        []

      form ->
        for {mode, ash_action} <- [create: view.create_action, update: view.update_action],
            ash_action,
            do: form(view, form, mode, ash_action)
    end
  end

  defp form(view, form, mode, name) do
    ash_action = ResourceInfo.action(view.resource, name)
    {table, open_label, open_selector} = form_opener(view, mode)

    %{
      id: "form.#{mode}",
      mode: mode,
      resource: view.resource,
      ash_action: name,
      table: table,
      open_label: open_label,
      open_selector: open_selector,
      submit_label: Experience.submit_label(view, if(mode == :create, do: :create, else: :edit)),
      submit_selector: ~s([data-a2ui-action="submit_form"]),
      fields: Enum.map(form.fields, &form_field(view, ash_action, &1)),
      steps: steps(view, form.steps)
    }
  end

  # The control that opens the form: the create button some table draws,
  # or the Edit button on the rows of the first table that offers it.
  defp form_opener(view, :create) do
    case Enum.find(view.tables, &Encoder.create_affordance?(view, &1)) do
      nil ->
        {nil, nil, nil}

      table ->
        {to_string(table.name), Experience.create_label(view),
         ~s([data-a2ui-action="start_create"])}
    end
  end

  defp form_opener(view, :update) do
    case Enum.find(view.tables, &Encoder.record_controls?(view, &1)) do
      nil ->
        {nil, nil, nil}

      table ->
        {to_string(table.name), L10n.t(view.l10n, msg("Edit")),
         ~s([data-a2ui-action="start_edit"])}
    end
  end

  defp form_field(view, ash_action, name) do
    field = view.fields[name]
    select = view.selects[name]
    {type, required} = form_input_type(view.resource, ash_action, name)

    %{
      name: name,
      label: field.label,
      type: type,
      widget: if(select, do: :select, else: field.widget),
      required: required,
      options:
        if(field.widget == :choice_picker and is_nil(select),
          do: choices(AshA2ui.TypeMapper.choices(view.resource, name, view.l10n))
        ),
      relationship: select && relationship(%{widget: :select, select: select}),
      selector:
        if(Encoder.searchable_select?(view, name),
          do: field_selector("/select/#{name}/search"),
          else: field_selector("/form/#{name}")
        )
    }
  end

  # A form shows calculations too, which no action accepts.
  defp form_input_type(resource, ash_action, name) do
    if Enum.any?(ash_action.arguments, &(&1.name == name)) or
         ResourceInfo.attribute(resource, name) do
      input_type(resource, ash_action, name)
    else
      {nil, false}
    end
  end

  defp choices(pairs),
    do: Enum.map(pairs, fn {value, label} -> %{value: to_string(value), label: label} end)

  # A stepped form's pages, in order: each but the last moves on with Next,
  # each but the first goes back with Back; the last one's forward control
  # is the form's submit.
  defp steps(_view, []), do: []

  defp steps(view, steps) do
    last = length(steps) - 1

    steps
    |> Enum.with_index()
    |> Enum.map(fn {step, index} ->
      id = to_string(step.name)

      %{
        id: id,
        title: step.label,
        fields: step.fields,
        review: step.review?,
        selector: ~s([data-a2ui-step="#{id}"]),
        next_label: if(index < last, do: AshA2ui.Wizard.next_label(view.l10n)),
        next_selector: if(index < last, do: ~s([data-a2ui-step="#{id}.next"])),
        back_label: if(index > 0, do: L10n.t(view.l10n, msg("Back"))),
        back_selector: if(index > 0, do: ~s([data-a2ui-step="#{id}.back"]))
      }
    end)
  end

  # --- page header and sections (the admin catalog's entityPage) ----------------

  defp page_header(%{page_header: %AshA2ui.PageHeader{} = header} = view) do
    if Experience.admin?(view) do
      header
      |> header_actions("[data-a2ui-page-header]", view)
      |> Map.put(:title_field, header.title)
    end
  end

  defp page_header(_view), do: nil

  defp put_pinned_acts(manifest, %{pinned_acts: %AshA2ui.PinnedActs{} = bar} = view) do
    if Experience.admin?(view) do
      acts =
        bar |> header_actions("[data-a2ui-pinned-acts]", view) |> Map.put(:label_field, bar.label)

      Map.put(manifest, :pinned_acts, acts)
    else
      manifest
    end
  end

  defp put_pinned_acts(manifest, _view), do: manifest

  # What a header and the pinned acts have in common: the context whose record
  # they read, and the buttons that act on it.
  defp header_actions(header, selector, view) do
    %{
      context: header.context,
      primary_action: Enum.find_value(header.actions, &(&1.variant == :primary && &1.name)),
      actions:
        Enum.map(header.actions, fn action ->
          %{
            name: action.name,
            label: action.label,
            ash_action: action.run,
            href_field: action.href,
            variant: action.variant,
            selector: ~s(#{selector} [data-a2ui-action="#{action.name}"])
          }
          |> Map.merge(asks_first(view, header, action))
        end),
      selector: selector
    }
  end

  # Only where a prompt or a preview is declared, so that every other button is
  # as it was. A prompt is a row action's: its fields, and its Confirm.
  defp asks_first(view, header, %{run: run} = action) do
    case AshA2ui.PageHeader.prompt(view, header, action) do
      nil ->
        previewed(action)

      setting ->
        %{
          confirm: :prompt,
          confirm_label: L10n.t(view.l10n, msg("Confirm")),
          prompt_title: prompt_title(view, run, setting),
          prompt_fields: prompt_fields(view, ResourceInfo.action(view.resource, run), run)
        }
    end
  end

  defp previewed(%{effects: nil}), do: %{}
  defp previewed(action), do: %{confirm: :effects, confirm_label: action.label}

  defp sections(%{section_nav: %AshA2ui.SectionNav{items: items}} = view) do
    if Experience.admin?(view) do
      Enum.map(items, fn item ->
        %{
          id: item.anchor,
          component: item.component,
          label: item.label,
          selector: ~s([data-a2ui-section="#{item.anchor}"]),
          fields: section_fields(view, item.component)
        }
      end)
    else
      []
    end
  end

  defp sections(_view), do: []

  # The fields the section's components show: those sharing the `section`
  # heading of the component the entry names.
  defp section_fields(view, name) do
    heading =
      Enum.find_value(view.components, fn component ->
        AshA2ui.Component.key(component) == name && Map.get(component, :section)
      end)

    view.components
    |> Enum.filter(&(heading && Map.get(&1, :section) == heading))
    |> Enum.flat_map(&(&1.fields || []))
    |> Enum.uniq()
    |> Enum.map(&%{name: &1, label: view.fields[&1].label})
  end

  # --- anchors ------------------------------------------------------------------

  @doc "The anchor kinds a manifest's `anchors` may hold, in the order they are listed."
  @spec anchor_kinds() :: [anchor_kind]
  def anchor_kinds, do: @anchor_kinds

  # A table's anchors: what a person does to it, beyond its row actions and
  # forms. Only a table whose rows and query live at static paths has them (a
  # sectioned table's are known only at runtime).
  defp anchors(view, {table, %{id: id} = described}) do
    if table.sections || table.component.display not in [:list, :rows, :cards, :compact] do
      []
    else
      primary_action_anchor(id, described) ++
        reveal_anchors(view, table, id) ++
        actions_reveal_anchor(view, table, id) ++
        sort_anchors(view, table, id) ++
        page_anchor(view, table, id) ++
        tab_anchors(view, table, id) ++
        card_anchors(view, table, id) ++
        history_anchor(table, id)
    end
  end

  defp primary_action_anchor(_id, %{primary_action: nil}), do: []

  defp primary_action_anchor(id, %{primary_action: action}) do
    [
      %{
        id: "#{id}.primary_action",
        kind: :primary_action,
        table: id,
        label: action.label,
        drawn_by: :catalog,
        row: true,
        selector: action.selector,
        select_context: action.select_context,
        state: nil
      }
    ]
  end

  # The admin grid's "+N more" tag on a column that lists its values
  # (`more_values`): clicking it reveals them in the row.
  defp reveal_anchors(view, table, id) do
    if Experience.admin?(view) do
      shown = Encoder.grid_column_fields(table)

      for %{more: more, more_values: values} = column <- table.component.columns,
          more && values,
          column.name in shown do
        name = to_string(column.name)

        %{
          id: "#{id}.reveal.#{name}",
          kind: :reveal,
          table: id,
          column: column.name,
          label: view.fields[column.name].label,
          drawn_by: :catalog,
          row: true,
          selector: ~s([data-a2ui-column="#{name}"] [data-a2ui-reveal="#{name}"]),
          revealed_selector: ~s([data-a2ui-column="#{name}"] [data-a2ui-revealed="#{name}"]),
          values_key: "_more_values_#{name}",
          state: nil
        }
      end
    else
      []
    end
  end

  # The row's "More actions" menu (the table contract): a table with more
  # than two row actions draws the overflow button every third-and-later
  # action sits behind. `revealed_selector` finds the open menu, the way a
  # column's reveal anchor finds the revealed list. A journey step or a
  # tour names it `<table>.reveal.actions`.
  defp actions_reveal_anchor(view, table, id) do
    if Experience.admin?(view) and length(table.row_actions) > 2 do
      [
        %{
          id: "#{id}.reveal.actions",
          kind: :reveal,
          table: id,
          label: L10n.t(view.l10n, msg("More actions")),
          drawn_by: :catalog,
          row: true,
          selector: ~s([data-a2ui-reveal="actions"]),
          revealed_selector: ~s([data-a2ui-menu="actions"]),
          state: nil
        }
      ]
    else
      []
    end
  end

  # The admin grid's sortable headers: a column the query lets sort, by its
  # own field or its `sort_by`.
  defp sort_anchors(view, %{query: %{sortable: [_ | _] = sortable}} = table, id) do
    if Experience.admin?(view) do
      columns = Map.new(table.component.columns, &{&1.name, &1})

      for field <- Encoder.grid_column_fields(table),
          sort_field = sort_field(columns[field], field),
          sort_field in sortable do
        name = to_string(field)

        %{
          id: "#{id}.sort.#{name}",
          kind: :sort,
          table: id,
          column: field,
          sort_field: sort_field,
          first: first_direction(columns[field]),
          label: view.fields[field].label,
          drawn_by: :catalog,
          row: false,
          selector: ~s([data-a2ui-id="#{component_id(view, table)}"] [data-a2ui-sort="#{name}"]),
          state: "#{table.query_path}/sort"
        }
      end
    else
      []
    end
  end

  defp sort_anchors(_view, _table, _id), do: []

  defp sort_field(%{sort_by: sort_by}, _field) when not is_nil(sort_by), do: sort_by
  defp sort_field(_column, field), do: field

  defp first_direction(%{sort_first: :desc}), do: :desc
  defp first_direction(_column), do: :asc

  # The admin catalog's pager: its Previous and Next controls.
  defp page_anchor(view, %{query: %{}} = table, id) do
    if Experience.admin?(view) do
      pager_id = ComponentId.encode("pagination#{table_suffix(view, table)}")
      pager = ~s([data-a2ui-pager="#{pager_id}"])

      [
        %{
          id: "#{id}.page",
          kind: :page,
          table: id,
          label: nil,
          drawn_by: :catalog,
          row: false,
          selector: pager,
          previous_selector: ~s(#{pager} [data-a2ui-page="previous"]),
          next_selector: ~s(#{pager} [data-a2ui-page="next"]),
          state: "#{table.query_path}/page"
        }
      ]
    else
      []
    end
  end

  defp page_anchor(_view, _table, _id), do: []

  # A query whose page selects its presets itself (`preset_picker false`):
  # each preset is a tab the page draws, marked `data-a2ui-tab`.
  defp tab_anchors(view, %{query: %{presets: [_ | _], preset_picker: false}} = table, id) do
    for preset <- table.query.presets do
      name = to_string(preset.name)

      %{
        id: "#{id}.tab.#{name}",
        kind: :tab,
        table: id,
        preset: preset.name,
        label: Label.resolve(view.l10n, nil, preset.name),
        drawn_by: :host,
        row: false,
        selector: ~s([data-a2ui-tab="#{name}"]),
        state: "#{table.query_path}/preset"
      }
    end
  end

  # `preset_display :tabs` under the admin catalog: each preset is a tab the
  # catalog draws (`presetTabs`), marked `data-a2ui-preset` inside its tablist.
  defp tab_anchors(view, %{query: %{presets: [_ | _] = presets}} = table, id) do
    if Encoder.preset_tabs?(view, table) do
      tabs = ComponentId.encode("query#{table_suffix(view, table)}_preset_tabs")

      for preset <- presets do
        name = to_string(preset.name)

        %{
          id: "#{id}.tab.#{name}",
          kind: :tab,
          table: id,
          preset: preset.name,
          label: Label.resolve(view.l10n, nil, preset.name),
          drawn_by: :catalog,
          row: false,
          selector: ~s([data-a2ui-preset-tabs="#{tabs}"] [data-a2ui-preset="#{name}"]),
          state: "#{table.query_path}/preset"
        }
      end
    else
      []
    end
  end

  defp tab_anchors(_view, _table, _id), do: []

  # The query's declared cards (`AshA2ui.Card`), which the page draws.
  defp card_anchors(view, %{query: %{cards: [_ | _] = cards}} = table, id) do
    for card <- cards do
      name = to_string(card.name)

      %{
        id: "#{id}.card.#{name}",
        kind: :card,
        table: id,
        card: card.name,
        filters:
          Map.new(card.filters, fn {field, value} ->
            {field, value |> List.wrap() |> Enum.map(&to_string/1)}
          end),
        label: Label.resolve(view.l10n, card.label, card.name),
        drawn_by: :host,
        row: false,
        selector: ~s([data-a2ui-card="#{name}"]),
        state: "#{table.query_path}/filters"
      }
    end
  end

  defp card_anchors(_view, _table, _id), do: []

  # Browser history: the table's query state, which the page keeps in its
  # address when it keeps it at all.
  defp history_anchor(%{query: %{}} = table, id) do
    [
      %{
        id: "#{id}.history",
        kind: :history,
        table: id,
        label: nil,
        drawn_by: :browser,
        row: false,
        selector: nil,
        state: table.query_path
      }
    ]
  end

  defp history_anchor(_table, _id), do: []

  # A surface whose admin catalog draws preset tabs also names their mark.
  defp locators(view) do
    names =
      cond do
        not Experience.admin?(view) -> @basic_locators
        Enum.any?(view.tables, &Encoder.preset_tabs?(view, &1)) -> @admin_locators ++ [:preset]
        true -> @admin_locators
      end

    Map.new(names, &{&1, %{attribute: Map.fetch!(@locator_attributes, &1), shadow: false}})
  end

  # The element the catalog marks with `data-a2ui-id` for this table: only
  # on list tables whose component ids are static (a sectioned table gets a
  # runtime suffix per section).
  defp component_id(view, table) do
    cond do
      table.sections || table.component.display not in [:list, :rows, :cards, :compact] ->
        nil

      Experience.admin?(view) ->
        ComponentId.encode("data_grid#{table_suffix(view, table)}")

      table.component.row_layout ->
        ComponentId.encode("record_row#{table_suffix(view, table)}_body")

      true ->
        ComponentId.encode("record_row#{table_suffix(view, table)}_content")
    end
  end

  # Only the admin grid draws each row twice (table row and narrow card).
  defp row_frame(view, table) do
    if component_id(view, table),
      do: %{selector: "[data-a2ui-row-id]", visible_only: Experience.admin?(view)}
  end

  defp table_suffix(view, table) do
    if ResolvedView.multi_table?(view), do: "_#{table.name}", else: ""
  end

  defp columns(view, table) do
    fields =
      if Experience.admin?(view),
        do: Encoder.grid_column_fields(table),
        else: table.component.fields

    Enum.map(fields, &%{name: &1, label: view.fields[&1].label})
  end

  defp query_controls(_view, %{query: nil}), do: nil

  # Presets the admin catalog draws as tabs have no picker, so no label.
  defp query_controls(view, %{query: query} = table) do
    %{
      name: query.name,
      default_preset: query.default_preset,
      preset_picker_label:
        if(
          query.presets != [] and query.preset_picker != false and
            not Encoder.preset_tabs?(view, table),
          do: L10n.t(view.l10n, msg("View"))
        ),
      page_size: query.page_size,
      default_sort:
        Enum.map(query.default_sort, fn {field, direction} ->
          %{field: field, direction: direction}
        end)
    }
  end

  defp presets(_view, %{query: nil}), do: []

  defp presets(view, table) do
    Enum.map(table.query.presets, fn preset ->
      %{
        name: preset.name,
        label: Label.resolve(view.l10n, nil, preset.name),
        read_action: preset.read_action || table.read_action,
        filter: conditions(preset.filter || [])
      }
    end)
  end

  # --- row actions --------------------------------------------------------------

  defp row_actions(view, table) do
    Enum.map(table.row_actions, &row_action(view, table, &1))
  end

  defp row_action(view, table, name) do
    setting = Map.get(view.actions, name)
    ash_action = ResourceInfo.action(table.resource, name)
    prompt? = match?(%{prompt_fields: [_ | _]}, setting)
    {confirm, confirm_label} = confirm(view, ash_action, setting, prompt?, name)

    %{
      id: row_action_id(table, name),
      table: to_string(table.name),
      label: ResolvedView.action_label(view, name),
      resource: table.resource,
      ash_action: name,
      action_type: ash_action.type,
      via: match?(%{via: via} when not is_nil(via), setting),
      visible_when: conditions((setting && setting.visible_when) || []),
      prompt_title: if(prompt?, do: prompt_title(view, name, setting)),
      prompt_fields: prompt_fields(view, ash_action, name),
      confirm: confirm,
      confirm_label: confirm_label,
      selector: ~s([data-a2ui-action="#{name}"])
    }
  end

  defp row_action_id(table, name), do: "#{table.name}.#{name}"

  # The prompt's confirm button (both catalogs, the encoder's "Confirm"); the
  # admin grid's destructive ConfirmDialog, for a destroy or an action
  # declaring `confirm :destructive`, whose confirm button reads the action's
  # label (ash_admin_catalog.js syncConfirmDialog); else none.
  defp confirm(view, _ash_action, _setting, true, _name),
    do: {:prompt, L10n.t(view.l10n, msg("Confirm"))}

  defp confirm(view, ash_action, setting, false, name) do
    destructive? =
      match?(%Ash.Resource.Actions.Destroy{}, ash_action) or
        match?(%{confirm: :destructive}, setting)

    cond do
      not Experience.admin?(view) ->
        {nil, nil}

      destructive? ->
        {:destructive, ResolvedView.action_label(view, name)}

      match?(%{effects: effects} when not is_nil(effects), setting) ->
        {:effects, ResolvedView.action_label(view, name)}

      true ->
        {nil, nil}
    end
  end

  defp prompt_title(view, name, setting) do
    case setting.prompt_title do
      nil -> ResolvedView.action_label(view, name)
      title -> Label.translate(view.l10n, title)
    end
  end

  defp prompt_fields(view, ash_action, name) do
    view.prompts
    |> Map.get(name, [])
    |> Enum.map(fn field ->
      {type, required} = input_type(view.resource, ash_action, field.name)

      %{
        name: field.name,
        label: field.label,
        type: type,
        widget: field.widget,
        required: required,
        options: options(field),
        relationship: relationship(field),
        selector: prompt_field_selector(name, field)
      }
    end)
  end

  # A searchable select is found by its search box; a per-row scoped select
  # without one has no input of its own to name.
  defp prompt_field_selector(
         action,
         %{widget: :select, select: %{search_fields: [_ | _]}} = field
       ),
       do: field_selector("/prompt/select/#{action}/#{field.name}/search")

  defp prompt_field_selector(_action, %{widget: :select, select: %{scope: %{}}}), do: nil

  defp prompt_field_selector(action, field),
    do: field_selector("/prompt/values/#{action}/#{field.name}")

  defp options(%{widget: :choice_picker, choices: choices}) do
    Enum.map(choices, fn {value, label} -> %{value: to_string(value), label: label} end)
  end

  defp options(_field), do: nil

  defp relationship(%{widget: :select, select: %{} = select}) do
    %{
      destination: select.destination,
      option_value: select.option_value,
      option_label: select.option_label
    }
  end

  defp relationship(_field), do: nil

  # The Ash type of a prompt field, and whether the action refuses it empty:
  # an argument with `allow_nil? false`, or an accepted attribute the action
  # requires (`require_attributes`, or a non-nil attribute without a default
  # on a create).
  defp input_type(resource, ash_action, name) do
    case Enum.find(ash_action.arguments, &(&1.name == name)) do
      %{type: type, allow_nil?: allow_nil?} ->
        {item_type(Ash.Type.get_type(type)), not allow_nil?}

      nil ->
        attribute = ResourceInfo.attribute(resource, name)
        {Ash.Type.get_type(attribute.type), attribute_required?(ash_action, attribute)}
    end
  end

  # A list argument (`{:array, :file}`) reads as its items' type: the
  # manifest is plain data, and a tuple is not.
  defp item_type({:array, type}), do: item_type(Ash.Type.get_type(type))
  defp item_type(type), do: type

  defp attribute_required?(ash_action, attribute) do
    allow_nil_input = Map.get(ash_action, :allow_nil_input, [])

    attribute.name in Map.get(ash_action, :require_attributes, []) or
      (ash_action.type == :create and not attribute.allow_nil? and is_nil(attribute.default) and
         attribute.name not in allow_nil_input)
  end

  # --- conditions ---------------------------------------------------------------

  defp conditions(keyword) do
    Enum.map(keyword, fn
      {field, nil} -> %{field: field, op: :is_nil, value: nil}
      {field, values} when is_list(values) -> %{field: field, op: :in, value: values}
      {field, value} -> %{field: field, op: :eq, value: value}
    end)
  end

  defp condition_input(%{field: field, op: :is_nil}),
    do: %{to_string(field) => %{"is_nil" => true}}

  defp condition_input(%{field: field, op: :in, value: values}),
    do: %{to_string(field) => %{"in" => values}}

  defp condition_input(%{field: field, op: :eq, value: value}),
    do: %{to_string(field) => %{"eq" => value}}

  defp condition_matches?(%{field: field, op: op, value: expected}, row) do
    actual = row_value(row, field)

    case op do
      :is_nil -> is_nil(actual)
      :in -> Enum.any?(expected, &same?(&1, actual))
      :eq -> same?(expected, actual)
    end
  end

  defp row_value(row, field) when is_struct(row) do
    value = Map.get(row, field)
    if is_struct(value, Ash.NotLoaded), do: nil, else: value
  end

  # A data-model row: a field with declared choices renders as its label,
  # its value kept under "_values".
  defp row_value(row, field) do
    key = to_string(field)

    case row do
      %{"_values" => %{^key => value}} -> value
      %{^field => value} -> value
      %{^key => value} -> value
      _missing -> nil
    end
  end

  defp same?(expected, actual) when is_nil(expected) or is_nil(actual), do: expected == actual

  defp same?(expected, actual),
    do: expected == actual or comparable(expected) == comparable(actual)

  defp comparable(value) when is_atom(value) or is_number(value), do: to_string(value)
  defp comparable(value) when is_binary(value), do: value
  defp comparable(%Ash.CiString{} = value), do: Ash.CiString.value(value)
  defp comparable(value), do: if(String.Chars.impl_for(value), do: to_string(value), else: value)
end
