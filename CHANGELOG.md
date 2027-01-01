# Change Log

All notable changes to this project will be documented in this file.
See [Conventional Commits](https://conventionalcommits.org) for commit guidelines.
This changelog is managed by [git_ops](https://hex.pm/packages/git_ops).

<!-- changelog -->

## Unreleased

### Fixed: a prompt's confirm button reads as the act does

- A prompt's confirm button was always "Confirm", so a rejection asked under a red "Confirm". It now takes the act's
  own words: the action's `label`, else its humanized name, and for a header or pinned act the words of its button.
  Both catalogs, row, bulk, header and pinned prompts.
- On the wire: `prompt.confirmLabel` (admin) and the text of `*_confirm_text` (basic) change; no shape changes. The
  manifest's `confirm_label` of a prompt changes with them. The library string "Confirm" is gone from
  `priv/gettext/ash_a2ui.pot`: the words are the action's labels, translated as labels are.
- A browser test that clicks "Confirm" by name has to use the manifest's `confirm_label`, and to look for it inside the
  dialog, since the button that opened the dialog has the same words.

### Fixed: a graph in a flowing page, a record page with no record, and a board wider than its column

- A `:graph` in a page with `page_flow` drew no canvas: the page lifted the graph's height cap, and the drawing's
  height with it. The drawing keeps `--ash-admin-graph-height` (default 30rem) and only the graph's lists lose their
  cap.
- A `page_header` with no record to name drew an empty `<h1>` and an empty last breadcrumb step (axe `empty-heading`).
  Both now read the surface's title. A host's `renderHeader` override gets it as `model.title`.
- A board whose lanes do not fit shades each edge that has lanes past it. The token `--a2ui-board-scroll-shadow` is the
  shade's colour. Lanes still shrink to `--a2ui-board-lane-min-width` first.
- No wire or catalog change.

### Fixed: every task the package starts goes through `:task_wrapper`

- The shell palette's record lookup (`AshA2ui.Shell.Component`) and `AshA2ui.ActorPickerLive`'s roster read started
  their tasks without the host's `config :ash_a2ui, :task_wrapper`, so those reads had none of the page's trace context,
  correlation id or acting user. Both are bound now, as the renderer's tasks are. The palette's pause only sleeps and is
  not wrapped. Without the setting nothing changes.

### Added: a graph node may carry a mark (admin catalog 3.109.0)

- A `:graph` source's node may carry `mark`, how far it is settled. It is drawn with the mark's outline (hatched for
  unknown, dashed for proposed, solid for admitted, double for conflicting, dotted for stale) and its word leads what
  the node says, in the drawing and the outline. A node that could not be resolved is unknown whatever it says; a
  value that is not a mark is none. See ADR 0072.
- On the wire: graphView's node and outline entry carry an optional `mark`, sent only for a marked node. A graph
  without marks is unchanged. A renderer that ignores it draws the node as before.
- Admin catalog 3.109.0.

### Added: a receipt fact may link to its page (admin catalog 3.108.0)

- A receipt step may carry `hrefs`, a page per fact (`:activity`, `:correlation_id`, …). The fact's words are drawn
  as a link to it, followed inside the LiveView. Only a non-empty text is passed, and never for `:at`. A link gives no
  right to read: the page it opens asks again, as the reader. See ADR 0071.
- On the wire: a `fact` row's optional `href`, sent only for a fact the source links. A receipt that links nothing is
  unchanged. A renderer that ignores it draws the text as before.
- Admin catalog 3.108.0.

### Added: an editable document may count a table as one value waiting (admin catalog 3.107.0)

- `pending_as_one` on `editable_document` names `rows` entities that count as one value waiting for review: one while
  any of their cells waits, none when none does, in the pending status and in `confirm_pending`'s `%{count}`. For a
  host that reviews a table as one value, so the document's number matches the record page's. Each cell still waits,
  is drawn and is confirmed on its own; `pending_argument` still names each cell, `submit_while_pending false` still
  waits for every cell, and `first_pending_label` still goes to the first cell waiting. See ADR 0070.
- On the wire: editableDocument's optional `pendingAsOne`, the rows fields by name, sent only when declared. A renderer
  that ignores it counts every cell, as before. `pendingCount` takes the list as an optional third argument.
- The verifier refuses an entry that names a field of the document or no rows entity.
- Admin catalog 3.107.0.

### Fixed: a refusal rule that an extension wrapped is still read

- `AshA2ui.Refusal` found an action's rule only as a validation. An extension that wraps every validation of an
  action in a change that runs it (AshEvents does, for each action it tracks: a change whose options carry the
  validation as `validation:`) hid the rule from the surface: the action was still refused, but anything that offers
  it (a header button or pinned act that runs it, a link that `leads_to` it, a row action) carried no `refusal`, so it
  was drawn available. The rule is now read through such a change too, with the change's `where` and its own. The wire
  is unchanged.
- The verifier now checks such a rule as it checks one declared plainly, so a surface that offers the action may stop
  compiling for the same reasons a plain rule would (a `where`, reasons that are no calculation of the resource, or
  words another record's policy can hide).

### Added: a row's action that asks first in its record's words, a link, and parts that follow their record (admin catalog 3.106.0)

- `action` gains a `confirmation` entity (`title`, `body`, `confirm_label`, `cancel_label`) and `success_message`. Their
  `%{field}`s are any public attribute, calculation or aggregate of the record the action runs on, filled by the server
  per row (`_ask_<action>`) or per card (`/detail/<context>/_ask_<action>`), so the question can name a field the table
  does not draw. The admin grid and card open the confirm dialog with those words before a `row_actions` entry or a
  column's or card's `field_action` runs; cancel sends nothing. `success_message` replaces "<label>: done." in the
  feedback, filled from the record as read before the action ran. See `AshA2ui.ActionConfirmation` and ADR 0068.
- `style :link` on an `action` draws its row or field button as a text link (no icon; a field action's on its own line
  under the value). A host's `renderActionButton` gets `tone: "link"`.
- `badge_help_values` (on `row_layout`, and on `field` for a card's badge) fills `{name}` in `badge_help` from the
  row's fields. A help with a value missing is `""`, so it is not shown with a hole.
- `hide_when_empty true` on a `:detail` card draws it only while its context has a record, in a zero-or-one basic
  `List` over `/detail/<context>/_record_shown`. A section whose components all declare `hide_when_empty` leaves with
  them, heading included, and so does its `section_nav` entry (admin `entityPage` only). A section of tables alone
  keeps its heading as before.
- The verifier refuses these options on an action no row or field button runs, a blank confirmation title, a
  confirmation with `prompt_fields`, `effects` or `optimistic`, a `%{field}` that is no public field of the record, a
  `badge_help_values` name with no `{name}` in a help (or the other way round), a row action that asks or is a link on
  a table that draws plain buttons (`display :board`, `:calendar`, `:timeline` or `:matrix`, `sections`, `editable`),
  and a card's `hide_when_empty` with `lead`, `no_record_text` or `world :live`.
- Admin catalog 3.106.0 adds the optional `ask` and `style` to a `dataGrid` row action, a column's `action` and
  `pairAction`, and `fieldDisplay`'s `action`; `sectionGates` to `entityPage`; and `gates` to its nav items. Each is
  sent only when declared, so every other payload is unchanged.
- Admin catalog 3.106.0. It was 3.104.0 while unmerged; 3.105.0 merged first, so this takes the next number.

### Added: a field's button and a save bar's then choice run the action the record chooses (admin catalog 3.105.0)

- `field_action_when` on `field` and `then_action_when` on a save bar's `confirm`: `field: action` pairs, as an
  editable card's `update_action_when`. On a record where a pair's field is `true` (the first that is wins), the button
  or the then choice is offered whatever `field_action_visible` or `then_visible` says, and runs that pair's update
  action instead of `field_action` or `then_action`, under its own validations and policies. The field's name still
  goes as `:field` (and a pairs item as `:item`) when the chosen action declares it; the chosen action's own `action`
  entity, when declared, says what it refreshes and how its outcome reads. For records whose review of a value is not
  the same write. See ADR 0069.
- On the wire nothing changes for a renderer: a row's or a card's `_action_<field>` already says whether the record
  offers the button, and a confirm that chooses per record names the bar's record's computed `_then_offered` as its
  `thenVisible`.
- The verifier refuses a pair that names no public field or no update action of the record, a `field_action_when` on
  a `:switch` (turning it runs one action), a pairs field's chosen action without an `:item` argument, and a
  `then_action_when` without a `then_action`. Dynamic specs do not carry either option, as they do not carry
  `update_action_when`.
- Admin catalog 3.105.0. 3.104.0 is claimed by an unmerged change; this one takes the next number.

### Added: a form's inputs start with what they will send, and a form may mark a field required (admin catalog 3.103.0)

- A form's input starts with a value (`AshA2ui.StartValue`): `default_from`, a public field of the record an edit form
  edits (a calculation suggesting a value); a declared `default` on `field` or `argument`; or the default of the
  form's action argument (on a create form, of the attribute) when it is a value. A switch over an argument that
  defaults to `true` is drawn on, so an untouched submit sends what it shows. On an edit form a field whose attribute
  holds a value always keeps it; a start never replaces it. Forms only: prompts, reports and editable documents
  ignore `default`, `default_from` and `required`. The values go out in `/form`, as before; no new wire prop. A create form whose attributes
  have value defaults now starts with them (a check box defaulting to `false` starts unticked and is sent `false`, a
  status starts on its default), and so does the form after a success. The default now reaches the action as an
  explicit value, so a change that fills an attribute only while it is nil sees it set. The anchors pin, the wizard baselines and the
  probe recordings are recorded again for that; each differs only in `/form`.
- `required true` on `field` or `argument` marks a form field required though its action takes it optional: with
  `submit_while_empty false` the actionBar's `required` paths include it, and a text input's admin `TextField` gains
  the optional `required` prop (no other input declares it; a check box or switch always holds a value, so it is never
  held for) (an asterisk after the label, hidden from a screen reader, and `aria-required`). The action stays
  the rule. The manifest reports the field as required. See ADR 0067.
- Dynamic specs carry `required` and `default_from` on a field.
- Admin catalog 3.103.0. 3.102.0 is claimed by an unmerged change (header_action disabled with a reason); this one
  takes the next number.

### Fixed: a form may name any argument of its actions

- The verifier refused a `:form` field that is a plain argument of its create or update action ("references unknown
  field"); only file arguments were let through, though the form drew any argument and the action took it.

### Added: a link to an act is offered and refused as the act, and a column's detail line takes its value (admin catalog 3.102.0)

- `leads_to` on a `header_action` or an `act` of `pinned_acts` that is a link (`href`) names the action the link's page
  runs. The link is then offered as a button that runs it would be (its `visible`, the action's `visible_when` and
  `Ash.can?/3`, at `_header_action_<name>` / `_pinned_act_<name>`), so an actor who may not run the action does not see
  it. While the action's `AshA2ui.Refusal` rule gives a reason, the link is drawn as a button that is not available with
  the reasons as its tooltip (as a refused button that runs the action is, 3.74), and is not followed; with nothing
  against it, it is the link. Its words and tone default to the action's. A refused link needs no address. Only an update action has a rule, so a link
  to a generic action is never drawn refused. Following it runs nothing. A surface pinned
  to an instant leaves it out. The verifier refuses `leads_to` with `run`, without `href`, and on an action that is not
  about the record. See ADR 0066.
- `detail_value` on a `column` names the table field the renderer puts, as it is, in place of `{value}` in
  `detail_text` ("{value} approved" reads "1 of 2 approved"), as `caption_text` takes its caption's value; the same
  renderer function fills both. A row whose value is empty draws no detail line. The verifier refuses a `{value}`
  without a `detail_value`, a `detail_value` without a `{value}`, and a `detail_value` without a `detail`. Dynamic
  specs carry it.
- Admin catalog 3.102.0: a column's `detail` gains `valuePath`; a header's and a pinned act's link may carry `refusal`
  and a server-computed `visible` key. Theme tokens `--ash-admin-refused-tip-ground`, `-tip-ink`, `-tip-edge`,
  `-tip-shadow` and `-tip-label` draw a refused act's reasons as a theme's tooltips. Every other payload is unchanged.

### Added: long text with a character limit, and a boolean drawn as a switch (admin catalog 3.101.0)

- `widget :text_area` draws a form field as a multiline input (the basic `TextField`'s `longText` variant).
  `max_length` (on `field` and on `argument`) is the most characters a form's text input takes; a `:text_area`
  without one takes the attribute's or argument's `max_length` constraint. The admin `TextField` shows a counter
  ("120 / 500") and the browser takes no more; the action stays the rule. The browser counts UTF-16 code units and
  Ash counts graphemes, so an emoji can stop the typing a little early, never late. See `AshA2ui.LongText`.
- `widget :switch` draws a boolean as a switch instead of a check box. On a form it is the admin `CheckBox` with
  `variant: "switch"`. On a `:detail` card a `:switch` with a `field_action` is the action's control in place of its
  button: turning it sends `field_action` with `"value"`, the server runs the action on the record read again with the
  value as the field's input, and the card's record is sent again. It is disabled while the record does not offer the
  action, the surface is pinned to another moment, the card shows a preview, or `Ash.can?/3` refuses the actor; a
  failure is said in the feedback and the switch shows the stored value again. See `AshA2ui.Switch` and ADR 0065.
- `help` on `field` is a line of help drawn as an info mark beside the label, on a form's input and on a card. An
  argument's `help` is now its form input's too (it was drawn only for files); a card never draws it. A form input's
  help mark describes the input (`aria-describedby`).
- `argument` gains `widget` (`:text_field`, `:text_area`, `:check_box`, `:switch`) and `max_length`.
- The verifier refuses a `:switch` that is not a boolean, a switch whose action does not take its value, a switch with
  an action in a table, a `:text_area` that is not a string, `max_length` on a non-text input, and a `max_length` above
  the constraint of the attribute or of any action's argument of that name. A type built on `:string` or `:boolean`
  with `Ash.Type.NewType` counts as one, its own `max_length` included.
- Admin catalog 3.101.0 adds the optional `maxLength`, `counterLabel` and `help` to `TextField`, `variant` and `help`
  to `CheckBox`, and `switch` and `help` to `fieldDisplay`. Each is sent only when declared, so every other payload is
  unchanged. Dynamic specs carry the new widgets, `help` and `max_length`.

### Fixed: a field action's button stops being busy when its call is answered

- The admin `fieldDisplay` had no `surface`, so the busy state of its field action's button never settled after the
  first press. It reads its surface as the other elements do.

### Added: a form asks before it submits, shows it working, and offers a retry (admin catalog 3.100.0)

- A `:form` takes the editable document's submit lifecycle (ADR 0064, building on 0014), each part optional:
  `confirm_submit` (a question before the submit is sent; `title` and `body` may hold `%{field}` for any field of the
  form, filled in from its values), `submit_working` (a blocking dialog while it runs), `submit_failed` (a dialog with
  a retry of the same submit when it fails for no field's error; the failure's own words replace `body` when every
  field-less message was written for the person, as 3.99 does for a document), `cancel_link` (a link out of the form,
  `href` and/or `page`, `live`; it replaces the stock Cancel button) and `pin_action_bar true` (the bar at the foot of
  the window). `submit_while_empty false` holds the submit, disabled, while a field the action refuses empty is empty:
  the renderer reads the form's own values, the action stays the rule, and its errors still land on their fields.
  See `AshA2ui.FormSubmit`.
- The verifier refuses them on a component that is not a `:form`, and on a form with nested forms or steps (drawn
  with the basic composition); a blank dialog title; a `%{name}` that is not a field of the form; a `cancel_link`
  without an address; and `submit_while_empty false` on a form whose actions refuse none of its fields empty.
- Admin catalog 3.100.0 adds the optional `confirm`, `submitWorking`, `submitFailed`, `cancel`, `pinned` and `required`
  to `actionBar`. The dialogs take the editable document's wire shapes (`submitFailed` adds `messagePath`). A form that
  holds its submit carries `required` (the `/form` paths) in `/ui/panel`; one with `submit_failed` gets
  `/ui/panel/failed_message` on a failed submit. Sent only when declared, so every other payload is unchanged; a
  renderer that ignores them submits at once with its busy button, as before.
- The editable document and the form share the dialog helpers (`priv/js/ash_admin_submit_dialogs.js`:
  `submitOutcome`, `workingTexts`, `failedTexts`, `fillPlaceholders`), and the prompt manifest and the form share
  one rule for an input the action requires (`AshA2ui.RequiredInput`). No behaviour of either changed.
- The `submit_failed` body of an editable document documents the 3.99 failure words; they had been documented on
  `confirm_pending`'s body.

### Added: a failed submit's dialog says why (admin catalog 3.99.0)

- When an editable document's submit fails for no value's error and every field-less message
  of the failure was written for the person to read (a refusal, an invalid change, a bare
  string; not a Forbidden, not an internal error shown as "The action failed."), the server
  writes those words to the document's check as `failedMessage`, and the `submit_failed`
  dialog shows them in place of its `body`. Every other failure shows `body`, as before.
- Admin catalog 3.99.0 adds the optional `failedMessage` to the check; no component or prop
  changed. A renderer that ignores it shows `body`.

### Fixed: a Markdown list in a Text keeps its numbers and bullets

The merged catalog's Text draws in the light DOM, so a host's Tailwind
preflight (`ol, ul { list-style: none; padding: 0 }`) removed a numbered
list's numbers, as it flattened headings before. `.a2ui-text ol` and
`.a2ui-text ul` restore `decimal` and `disc` with an inline-start indent;
`--a2ui-text-ordered-list-style`, `--a2ui-text-unordered-list-style` and
`--a2ui-text-list-indent` override them. A host that relied on the reset
now sees markers.

### Added: a save bar's message chosen by the record as saved (admin catalog 3.98.0)

- `saved_message_when` on a `save_bar` takes `field: "message"` pairs, e.g.
  `saved_message_when repricing: "Changes saved. The totals are being worked out again."`. After
  the save commits, the bar's record is read again as the actor, in the read that already
  refreshes `/detail/<context>`, and the first pair whose boolean field is `true` gives the
  outcome's message; otherwise `saved_message`. A `then` choice with a `then_saved_message`
  still says it. A record the actor can no longer read, or whose read fails, says
  `saved_message`: the save has committed. The messages are
  translated, and `mix ash_a2ui.gettext.extract_metadata` extracts them.
- The verifier refuses a pair whose field is not a public boolean attribute, calculation or
  aggregate of the bar's record, a blank message, and a field named twice.
- Admin catalog 3.98.0 changes no component or prop: the version and changelog entry record the
  server-side behaviour. A bar without the option sends and says what it did.

### Added: a table named after the preset it shows (admin catalog 3.97.0)

- A preset's `table_label` names the table while the preset is selected, e.g. `table_label
  "Archived orders"`. The runner writes the selected preset's name, translated, to
  `/query/tableLabel` (`/query/<table>/tableLabel` on a surface of several tables; `""` under a
  preset without one). `mix ash_a2ui.gettext.extract_metadata` extracts the names.
- The admin catalog's `dataGrid` gains an optional `presetLabel`, a `DynamicString` bound to it.
  The renderer names the table (and a scrolling grid's frame) by it when it has words, and by
  `label`, unchanged, otherwise: a preset without a name keeps the table's own. The basic
  catalog's heading binds to it only when every preset names the table and the query has a
  `default_preset`.
- The verifier refuses a blank `table_label`, a named query that is the query of two tables, and
  one on a calendar, matrix, board or sectioned table (ADR 0063).
- A query whose presets declare no `table_label` sends what it did.

### Added: a record choice in an editable card (admin catalog 3.96.0)

- A `record_choice` inside `editable` on a `:detail` card makes a field whose value names another
  record (a `belongs_to` source attribute, or an argument the update action passes to a
  relationship) a search over the records the actor can read: the same entity and options as an
  `editable_document`'s (`resource`, `read_action`, `option_label`, `option_value`, `option_sort`,
  `option_limit`, `option_search`). The options are read through `read_action` as the actor and
  tenant into `/options/<card>.<field>`; with `option_search` typing searches them on the server
  (`"option_search"`, `"field" => "<card>.<field>"`).
- A pick waits like any other change, at `/ui/edits/<card>/values/<field>`, with its label at
  `/ui/edits/<card>/labels/<field>` for the card to show, until the save bar saves it through the
  card's update action. It sends `"option_select"` with `"component"`, `"field"` and `"value"`:
  the server reads the record again as the actor and writes a refusal to
  `/ui/edit_errors/<card>/<field>`. `"save_changes"` reads every picked record again before the
  update action runs: an id the actor cannot read is refused at the field's input and nothing is
  saved. The update action's own errors land at the field's input as for any edit.
- An argument named after a `belongs_to` relationship starts its input from the related record's
  key.
- A surface's first page of options (`/options/<name>`) is read through its source's
  `read_action` when it names one, as its search and its re-reads are.
- The compiler refuses a `record_choice` on a table, on a field that is not editable, on a field
  edited through a relationship (`edit [:rel, :attr]`) or a list, and one whose resource or
  options are unsound, as for an editable document.
- Admin catalog 3.96.0: `record` on a fieldDisplay's `edit` input, with `select`, `search` and
  `noOptionsLabel`, and the `editOptions` and `editLabel` bindings. A renderer that does not know
  the input draws it as text. The catalogId is unchanged.

### Added: a placed review state, for values written into the document (admin catalog 3.95.0)

- A field's review (`AshA2ui.Review`) may now be `placed`: a value the application wrote into the
  document (a template filled from the record) rather than read from it. It carries `page` and
  `boxes` like the other states, and its `stateLabel` is "Placed in the document", a library string.
- The stock `fieldDisplay` and `dataGrid` cell draw its state as a neutral badge beside the page
  tag, without the pending highlight, and offer no review action. With boxes, its page tag and its
  document-pane region link both ways (3.8).
- The save bar counts it in neither `status` nor `status_reviewed`, and `_review_rows` and every
  `review_summary` leave it out.
- A document pane's `regions` accept `placed` too. The viewer draws a placed region outlined in a
  neutral border with no fill (`--ash-admin-region-placed`, `--ash-admin-region-placed-border`);
  selected, it keeps that look with the focus border (`placed-selected`). Its `strings` gain
  `placed`.
- A renderer that does not know the state draws the value with no review, and the region as
  pending.

### Added: a document pane open by default on some records (admin catalog 3.94.0)

- `document_pane` takes `shown_when :field`, a public boolean attribute, calculation or aggregate of its context's
  resource. With no `?<url_param>` in the address, the pane opens on a record where the field is true (a draft whose
  values were just filled into its document, checked against it) and stays closed on any other.
- The address still wins: `?<url_param>=shown` opens the pane and `?<url_param>=hidden` closes it, on any record.
  Such a pane's switch writes both words, so once a person has used it the address decides, and back, forward and
  shared links keep their choice. A pane without `shown_when` is unchanged: closing it leaves no parameter.
- The record's document carries the record's answer as `shownByDefault` (sent only for a pane with `shown_when`), and
  the surface is built with the pane open where it is true and the address says nothing. In
  `AshA2ui.LiveRenderer`, `:ash_a2ui_document_state` and `:ash_a2ui_document_shown` report the pane as drawn, and a
  context change to a record that opens or closes it shows or hides the pane.
- `AshA2ui.DocumentPane.url_state/2` now also reports a pane the address closes (`%{"<name>" => false}`), so
  `build_surface/2` keeps it closed; `url_state/3` takes the context records and reports the panes as drawn.
  `address/2` and `shown_by_default?/2` are new.
- The compiler refuses a `shown_when` that is not a public field of the context's resource, or an attribute or
  calculation that is not a boolean. A composed surface's `document_pane` takes `shown_when` as well.
- A renderer needs no change: it draws `shown` as before.

### Added: a save bar that stays on a record, and asks before the page is left

Admin catalog 3.93.0.

- `show_always` on a `save_bar` (`true`, or a boolean field of the bar's record, as `show_while_waiting` takes)
  keeps the bar on a record a person is still drafting, so it no longer appears and disappears as they type and
  clear. With nothing changed it reads `message_saved` (default "All changes saved"), Save is disabled and Discard
  is not drawn; a change turns it into the unsaved bar, and Discard or a successful save turns it back. Where
  `show_while_waiting` holds too, values waiting for review take precedence over the saved state. The renderer's
  `saveBarState(props)` gains `saved`.
- `leave_guard` on a `save_bar`, with the options and behaviour of an `editable_document`'s (3.31): once a change
  waits under the bar, any link off the page and LiveView's back and forward ask first, closing or reloading the tab
  shows the browser's prompt, and a successful save or Discard stands it down. A swap of the bar uses the document's
  hooks: `dialog() === "leave"`, `dialogTexts()`, `discardAndLeave()` and `closeDialog()`.
- The document and the bar share one leave guard (`priv/js/ash_admin_leave_guard.js`); the document's behaviour is
  unchanged.
- The catalog's `saveBar` gains the optional `showAlways`, `messageSaved` and `leaveGuard`. A renderer that ignores
  them draws the bar as before.

### Changed: configuration reads go through scoped_env

- Every `config :ash_a2ui` read (`:catalog`, `:judge`, `:world_provider`, `:actor`, `:task_wrapper`,
  `:open_surface_url`, `:link_resolver`, `:calendar_time_zone`, `:recipes`) now goes through
  `ScopedEnv.get_env/3` from [scoped_env](https://github.com/lukegalea/scoped_env) (a new git
  dependency, tag v0.1.0). Outside a test build that is `Application.get_env/3`, so nothing
  changes at runtime. A host whose test build sets `config :scoped_env, process_overrides?: true`
  can change one of these keys for one test's process tree with `ScopedEnv.Test.put_env/3`, and
  run that test async.

### Fixed: a read that finishes after a newer one of its surface no longer overrides it

- Reads run beside each other, so the older of two can finish last. Its answer was applied after
  the newer one's, and its URL write-back put the address back to what the person had left (an
  Archived tab clicked, then All at once: the page ended on Archived). A read is now superseded
  when a newer read of its surface was already delivered, not only when one is still out.

### Fixed: a job queued behind another runs with its own inputs

- A job the scheduler held started with the inputs of the job whose delivery freed its lane. A
  write queued behind a refresh was given the refresh's inputs (`refresh_opts`, `held`, `cells`,
  `surfaces`) and `AshA2ui.ResolvedView.resolve/2` refused them (`unknown keys`), so the write
  never ran; a refresh queued behind a write read with the write's options. Every job now
  carries its own inputs from the moment it is pushed.

### Fixed: a write queued behind another is bound to the event that sent it

- `:task_wrapper` binds a scheduler job when it is pushed, not when its lane frees. A write that
  waited for the lane started from the message that freed it, whose process held nothing of the
  event that asked for it, so its spans, correlation id and actor were another's.

### Added: `config :ash_a2ui, :task_wrapper`, to carry a process's context into the renderer's tasks

- Every task the LiveView renderer starts (the surface build, a query, an action, a refresh) now
  runs the function a host's `:task_wrapper` returns for it (`{Module, :function}` or a 1-arity
  function, called in the process that starts the task). A host binds its OpenTelemetry context,
  correlation id or logger metadata there, so a read behind a surface stays a child of the event
  that asked for it. Without the setting a task runs as before.

### Fixed: a `row_opens` table's manifest names its primary button

- The manifest of a `row_opens` table that declares a `primary_action` carries that action and
  its `"<table>.primary_action"` anchor, with the click labelled "Open". It asked for the row
  click on a view without the link-openable annotation, found none, and dropped the button, so a
  journey that presses it had no anchor to name.

### Fixed: a `row_opens` table's primary button has its label

- The rows of a `row_opens` table that declares a `primary_action` carry
  `_primary_label` and `_primary_variant`, so the row's button is drawn with its
  text. The data model is encoded without the link-openable annotation, so the
  label was derived from a plain click that does not exist there and came out empty.

### Fixed: the named-table address alias on single-table surfaces

- A surface with one table now reads `?q[<table>][<param>]=<value>` as the
  table's state (ADR 0060), so a host that addresses every surface in the
  multi-table shape keeps its deep links. The flat form still works, and
  multi-table addresses are unchanged.

### Added: the responsiveness contract (admin catalog 3.89.0)

- **Scoped pending and outcomes** (ADR 0055): each call's pending entry at
  `/ui/pending/<scope>`, its settled error at `/ui/outcomes/<scope>`;
  busy buttons settle on their own call; an error is shown beside its
  row; searches answer out of order and a superseded search never writes
  its rows. Client-only paths — the server learns nothing.
- **The LiveView hands its work to tasks** (ADR 0058): writes in send
  order, reads beside them and re-run after a write, superseded searches
  dropped; `handle_async` hook delivery; refreshes and URL-context reads
  off-process; `defer_surface`/`start_surface/3`; `on_settled`; per-call
  telemetry.
- **Optimistic overlays** (ADR 0056): `optimistic :remove` or
  `{:set, field, from: prompt_field}` with `on_failure :restore` on row
  actions; the grid overlays and restores at dispatch, verified at
  compile time.
- **A retained inspector column** (ADR 0057): `preset
  :retained_inspector` keeps its pane mounted and reserved through
  empty/loading/ready, fed by the grid's `ash-a2ui:slot-open`.
- **Keyed rows and picker options** through lit/repeat; a superseded
  search settles but never writes; a built extra surface whose selection
  changed is pushed as one root write; the document pane prefetches its
  PDF module; instrumentation (`ash-a2ui:metrics`, `el._ashA2uiMetrics`).

### Fixed: a board's lanes that do not fit can be scrolled with the keyboard

When a board's lanes are wider than their frame, the frame that scrolls them is a tab stop (`tabindex="0"`, a group named "Lanes", with a focus ring), so a keyboard user can scroll to the lanes out of view. The frame is measured as the data grid's is: lanes that fit are no tab stop. Before, axe reported `scrollable-region-focusable` on a board whose cards hold nothing that takes focus.

Require ash 3.39.1 and update dependencies so `mix hex.audit` is clean: ash (EEF-CVE-2026-126333, EEF-CVE-2026-135701, EEF-CVE-2026-137159, EEF-CVE-2026-140867) and EEF-CVE-2026-126334, EEF-CVE-2026-128361, EEF-CVE-2026-129344 and EEF-CVE-2026-140436.

Requires Elixir 1.20 or later.

### Added: an act asks for what it needs first

[ADR 0062](docs/adr/0062-an-act-asks-for-what-it-needs.md). Admin catalog 3.91.0.

- A `header_action` or an `act` of `pinned_acts` whose action declares `prompt_fields` on its `action` entity asks for
  them before it runs, as a row action does: a reason to dismiss a visit, from the bar beside the list. Its button opens
  the prompt dialog of the grid, filled from the record of its context, and Confirm runs the action on that record with
  the values, as the person. A value the action refuses stays in the dialog, under its field.
- The server reads the record through the act's context as the person and refuses it unless it is readable there and
  the act is offered on it (`visible`, `Ash.can?/3`), when the dialog opens and when it is confirmed, as when the act is
  pressed today. What is confirmed is run on the record the dialog was filled from.
- The act's own envelope is unchanged: Confirm sends the prompt's `confirm`, which carries the values. A renderer that
  does not know the act's `prompt` runs the act without values, as before, which the server refuses where one is
  required.
- The prompt is the act's confirmation: an action with `prompt_fields` has no `confirm` and no `effects`. Only an act on
  a context of the surface's resource asks.
- A button of a composed surface's `page_header` (`AshA2ui.Dynamic`, `actions_from:`) asks the same way for the host's
  `prompt_fields`, which it refused before. On a context of another resource than the spec's it is still refused.
- An act that also sends what the page showed of its record (`inputs`) reads them when its button is pressed, as one
  that asks nothing does, and keeps them while its dialog is open: Confirm sends what the person saw when they opened
  it, the server checks the act with them both times, and no value of the prompt replaces one of its arguments.
- The basic catalog draws neither the header nor the bar.

### Added: an act runs a generic action of its record

- A `header_action` or an `act` of `pinned_acts` may `run` a generic action of its context's resource that takes the
  record's id as `record_id`, as a row action's generic action does, with or without `prompt_fields`. Its policies are
  asked with that id when the act is offered and when it runs, and the id is always that of the act's record. A
  generic action that takes no `record_id` does not compile there. The wire is unchanged.

### Changed: an act asks for the fields its action's row asks for

- An act on a context of the surface's resource that runs an action whose `action` entity already declared
  `prompt_fields` for a row or bulk action now opens the prompt before it runs, where it ran the action with no input.
  An act on a context of another resource runs as before.

### Fixed: an act sends an argument of another name than the field it reads

- `inputs reason_shown: :reason` sent nothing: the client sends each value under its argument's name, and the server
  looked it up under the field's. It now reads the argument's name, so an act whose `inputs` name an argument after
  something else than the field runs with what the page showed. Where the two names are the same nothing changes.

### Fixed: a pressed act of the pinned bar is free again after its outcome

- A button of `pinned_acts` stayed busy after its action's outcome, so it could be pressed once per page. It is free
  again as soon as the outcome comes, as a button of the page header is.

### Added: a query's presets as tabs, each with its count

Admin catalog 3.90 (`presetTabs`, [ADR 0061](docs/adr/0061-presets-are-tabs-with-their-counts.md)).

- `preset_counts true` on a query counts the records behind each preset, at `/query/presetCounts/<preset>`. Each
  preset is counted under its own filter or read action, not the chosen one, with the search, ranges, the context scope,
  a calendar's window and every filter, as the reader. A preset that moves a calendar's window (`calendar_anchor`) is
  counted in the window it would show. The counts are read again whenever the records are. A preset that cannot be
  counted has no count, and "All" has none. One count for each preset; the chosen one's is the read's total.
- `preset_display :tabs` draws the presets as tabs over the table, in place of the "View" picker, each with its count.
  A chosen tab reads its records at page 1, as Apply does, once also on a query that applies on change. The tabs work
  with the keyboard as tabs do: the arrow keys, Home and End move between them, and Enter or Space chooses one. The
  manifest lists each tab as an anchor, found by `data-a2ui-preset`.
- The basic catalog keeps the picker, and with `preset_counts` each label ends in its count ("Open (12)"), from
  `/query/presetLabels/<preset>`. A preset without a count keeps its plain label ("Open"). Under the admin catalog a
  picker with counts shows them after each preset.
- Both need presets, and tabs with `preset_picker false` do not compile.
- A query without them sends what it did.

### Changed: a refusal of what an act sent has no field label
- When an act's action refuses a value the act sent of its record (`inputs`), the page
  says the refusal in the action's words alone, without "<Label>: " before it. The
  person typed nothing there, and the label named no field of the page. Errors on other
  fields that the action shows no input for keep their label.

### Added: an act sends what the page showed of its record
- `inputs argument: :field` on a `header_action` or an `act` of `pinned_acts` sends arguments of its `run` action, each
  from a public field of the record as the page shows it. An action that binds what the person saw, such as an
  approval over a digest, can then refuse a record that changed since it was shown, in its own words. The button is
  offered by `Ash.can?/3` with those arguments read from the record. Only declared arguments are sent, a value the
  client leaves out is not sent, and `inputs` on a link, an argument the action does not take and a field the
  record does not have do not compile.

### Added: a field override may label a field of a context's record
- A `field` override may name a public attribute, calculation or aggregate of the resource a `context` reads, as it
  already may of a related table's. A surface whose `for_resource` is the rows it acts on (so their `row_actions`
  are dispatched against them) can then still label the `:detail` cards and page header that show the record its
  context reads. A name that no resource of the surface has is still refused.

### Added: a page's tab names its surface
- `AshA2ui.LiveRenderer` assigns `:page_title`, which a root layout's `live_title` shows, to the surface's heading in
  the reader's language, so a browser tab and its history name the page instead of repeating the application's name.
  A title the host assigned before `mount/4` is kept, and a `:ui` that is no module of the DSL gets none.
- `AshA2ui.Experience.surface_title/2` gives that heading for a resource or UI module without resolving the view.

### Fixed: Back returns to where the person was on the page
- LiveView puts back a history entry's scroll position right after the page is swapped in, before an A2UI surface has
  drawn its rows, so the page was still short and Back, Forward or a reload left the person at the top. The hook of
  the page's main surface puts the position back once its first render is on screen, trying for up to three seconds
  while the page grows, and stops as soon as the person scrolls, clicks or types. Following a link restores nothing.

### Added: a pager in the reader's language (admin catalog 3.88.0)

- The admin catalog's `pagination` drew "Previous", "Next", "Page 3", "Rows per page" and its screen-reader name
  "Results" in English whatever the reader's language. It now takes `strings`, those words translated with the
  surface's `l10n` (`page` holds `%{page}`), and the encoder sends them on every pager. A renderer that ignores
  `strings`, or a word left out, draws the English as before.

### Fixed: a table cell wraps between words, and its row's actions take only their room

- A data grid inside a split view's column split words in their letters ("Certificati" / "on"): the column lets a
  long token break anywhere, and the table read that as leave to narrow a column below its longest word. A cell now
  wraps between words, and breaks inside a word only when the word alone is wider than the column.
- The row's actions column is as wide as its buttons on one line, and no wider; "More actions" goes under them when
  the table is short of room. The data columns share the rest. The buttons, their order and the menu are unchanged.

### Added: a header button shows by its action's `visible_when`

- A `header_action` (and an `act` of `pinned_acts`) whose `action` entity declares `visible_when` is offered only
  while those conditions hold on the record, and `page_action` refuses it otherwise. The button is gated by
  `_header_action_<name>` as before, so the payload's shape is unchanged.
- The surface's verifier refused `visible_when` on an action that no table lists in `row_actions` ("visible_when only
  applies to row actions"). An action that a button of the page header or of the pinned acts runs now counts.
- So a composed surface's header button, resolved with `actions_from:`, can be shown on a record's state: its spec
  names no field of the host's, and the host's `action` entity says when the action applies, once for all places.

### Added: a composed page header takes the host's breadcrumb

- `AshA2ui.Dynamic.resolve/2` takes `crumbs:`, the breadcrumb of the spec's `page_header`: a list of what the DSL's
  `crumb` takes (`label`, and any of `href`, `page` and `live`). A spec has no key for it, since its addresses are the
  host's, so a composed page over one record had no breadcrumb and no way back to the host's own page of the record.
  The crumbs are drawn as a declared surface's are, and are not part of the spec: `to_dsl_source/2` leaves them out.
  A crumb of another shape raises an `ArgumentError`. Without the option nothing changes.

### Fixed: a timeline's card has its moment above its title

- With a `row_layout`, a `display :timeline` table put each row's moment in the card's header, beside the title and
  the badge, so on a narrow screen the title was squeezed to a word a line. The moment now heads the card's body,
  above the header, and the title keeps the card's width. A calendar's card is unchanged.

### Added: a table leaves out a value that is empty (admin catalog 3.87.0)

- `hide_empty` on a `:table` (it was `:detail` only): the fields it names are left out of a row where the record has
  no value for them (`nil`, `""` or an empty list). A card or a list row draws neither the caption nor a dash or the
  field's `empty_text`; a table's cell is blank. The dataGrid column carries `hideEmpty: true`. A reason the row
  gives for an empty value (3.82) is still drawn, and a field with a mark is never left out. Refused on the row
  layout's title, with `display :board`, `:calendar`, `:timeline` or `:matrix`, and for a field the table does not
  show. Composed surfaces take it on a table too. Every other payload is unchanged.

### Fixed: a timeline writes its moments as the page's datetime fields are

- On an admin surface, a `display :timeline` table led each row with `_timeline_when`, the calendar's ISO text
  (`2026-03-02 09:30`), and drew its datetime fields as they are sent, while the page's other datetime fields are
  written in the reader's language and time zone. The leading caption is now bound to `_timeline_at` and, with the
  row's date and datetime fields, says `format: "datetime"` in its `ash_a2ui` metadata, as a list with bulk actions
  does. The stock renderer writes them alike, and keeps the caption a caption. `_timeline_when` is still sent, and the
  basic catalog's surface is unchanged.

### Fixed: a value that is not known has one question mark

- A field with a `mark` and a `sign {:calc, name}` drew two question marks where its value was not known: the mark's
  ("Unknown") and the sign's ("Not known"). Where the mark is unknown and the sign is too, the sign is not drawn, since
  the mark says it already. A yes or a no is still drawn beside an unknown mark, and a sign that is not known is still
  drawn beside any other mark. The payload is unchanged.

### Added: how wide a heading of a matrix's column gets (admin catalog 3.86.0)

- `--ash-admin-matrix-header-width`: how wide a heading of a column gets before its words wrap. A theme that sets it
  narrower lets a matrix whose columns have long headings, such as file names, fit its place without scrolling.
- Without the token a heading gets as wide as `12rem`, as before.

### Added: the browser probes and the recorded payloads are checked in CI

- `scripts/probes.sh` runs the browser probes in `priv/js/probe` in a headless Chromium, with the Playwright and
  `@a2ui` runtime in `storybook/node_modules`; the Storybook job runs it. The probes write their import maps from the
  packages' `exports` (`import_map.mjs`), so a new `@a2ui` layout no longer stops them before they start. Probes that
  still checked an older table were brought up to it: the row actions after the first two are in the row's "More
  actions" menu, a modal draws a `role="dialog"` box, a busy action watches `/ui/feedback` alone, a diagram's markers
  start under their node.
- `scripts/recordings-check.sh` runs every recorder in `priv/js/probe` and fails when a fixture is not what the library
  writes today, naming the fixture and its recorder, or when no recorder writes it. A CI job runs it. A recorder
  writes to `$A2UI_RECORDING_DIR` when it is set.

### Added: the host's word on an action, and a page header, in composed surfaces

[ADR 0054](docs/adr/0054-the-host-has-the-word-on-an-action-of-a-composed-surface.md).

- `AshA2ui.Dynamic.resolve(spec, actions_from: MyApp.CustomerUI)` gives the actions of a composed surface what the named
  surface declares for them: `confirm`, `tone`, `effects`, `prompt_options`, `via`, the label and the rest. A spec cannot
  say any of it differently, and an action that the named surface does not offer is refused. Without the option nothing
  changes.
- A spec has a `page_header`: the record's name as the title, a small word over it, tags, meta and buttons that run an
  action. It is drawn as the DSL's. Its buttons need `actions_from:`; without it a header with `actions` is refused. The
  importer carries one, without its links.
- `eyebrow "Customer"` on the DSL's `page_header` is a small word over the title, for the kind of record.
- A page header without a `crumb` no longer has a breadcrumb that only says the title again.
- Fixed: a title with a word longer than its line, as a reference number on a phone, ran out of the page.
### Fixed: a refresh no longer takes away what a person is doing

- When somebody else wrote a record, the page read itself again and the form that a person had open closed, with what
  they had typed. A refresh now leaves out what a person holds: the form, its errors and choices, the dialogs of row
  actions, the controls of a query not yet applied. It is one `updateDataModel` for each path, never the whole data
  model at `/` (ADR 0053, `AshA2ui.Refresh`).
- The server still has its say over the record that is open: when it is gone or may no longer be read the form or
  dialog closes and says why (`/prompt/gone/<action>`), a field that may no longer be read is emptied, and a changed
  record's values are at `/ui/panel/latest`. The fields the person has not touched take them.
- A row's dialog is of the record it was opened on, also when a refresh moves the rows. The focus, the caret and what is
  typed into a cell go with their record.
- **A host that pushes refreshes itself** keeps an `AshA2ui.Refresh` beside each surface and sends what
  `AshA2ui.Refresh.messages/4` gives. Pushing the whole data model still works as before. **A test that looked for a
  refresh at `/`** looks for the paths.

### Fixed: a detail card says a choice as a table does

- A field with declared choices (an atom with `one_of`, an `Ash.Type.Enum`) was drawn as its label in a table and as its
  stored value in a `:detail` card: "Owner" beside `owner`. The card has the label, translated, as have a page header's
  tags, the View panel and a recalculated field.
- The value is at `_values/<field>` of the record, as it is of a row. **A client or a test that read a choice from
  `/detail/<context>` as its stored value reads it there.**
- A field with `badge_text` keeps its own text. What a page reads and does not show keeps its value: a tone, an icon, the
  address of a link, `visible`.

### Fixed: frames in a column, and double outlines round badges

- A grid, a chart or any other part that frames itself lost its frame, its ground and its padding in a column of a
  `layout`, whose own rules were meant for the column alone.
- In dense rows the double outlines of two contradicting badges, one over the other, met and looked like one.

### Fixed: no empty row under a table that has one page

- A table with a `query` kept a row for its pager, a row's height and a margin, also when the pager drew nothing: about
  48 px of empty space under a short list. The row now takes no room while its pager draws nothing (it carries
  `data-am-empty` then), and comes back under the table when a refresh brings a second page; the table does not move.
  The basic catalog's pager is an empty `List` then, and has no such row.

### Fixed: a part that has left the page leaves no gap

- A part that is not there (`hide_when_empty`) left the gap behind that it had, in a page and in a column of a `layout`.

### Fixed: a row of buttons does not run off a phone

- A `Row` of the basic catalog that does not fit on its line goes on in another: the buttons of a card, of a row in a list
  with bulk actions and of a board's card, and the filters over a table. They made the page wider than the screen. In both
  catalogs; the payload is the same.
- So does one in a column of a split view, where any word may break. It fitted there by breaking the words of its buttons
  ("Export CSV" in four lines). A word is broken only where it is longer than its line.
- A `Row` goes on in another line before the label of a `Button` or a `CheckBox` in it ("Claim task") takes two. A label is
  broken between its words only where it is longer than a line of its own.
- A `Row` that fits is drawn as before, as are the lanes of a board, which scroll in a frame of their own.
- A host that wrapped `ash-a2ui-row` with its own CSS can delete that.

### Fixed: the button of a row keeps the focus

- A row's button is disabled while its action runs, and a browser takes the focus from a disabled button. When the row was
  still there afterwards, the focus was on the page, and the next press of Tab began at its top. The button has it again,
  unless the reader has gone elsewhere.

### Added: a calculation can name the chosen record

[ADR 0052](docs/adr/0052-a-chosen-record-is-said-by-a-name.md).

- `record_name :display_name` on a `context` is what a card with `no_record_text` says when a record is chosen. It is a
  public attribute, calculation or aggregate, read as the viewer with the chosen record only.
- Fixed: without an `option_label`, or with an empty one, the card said the record's id. It says "What is chosen is
  shown.".
- Fixed: where several cards are of one record, each of them said it. The first that is in view does.
- Fixed: a context or a select whose option label a field policy hides could not be read at all. Its options are drawn as
  those without a label are.

### Added: a detail card says that no record is chosen

Admin catalog 3.85 (`chosenRecord`, [ADR 0051](docs/adr/0051-a-card-without-a-record-says-so.md)).

- `no_record_text "Choose a visit to see it here."` on a `:detail` component keeps the card's heading with that one line
  while its context has no record, where every label was drawn with a dash. `:default` is "Nothing is chosen.". When what
  is chosen could not be read, the line says that.
- The card opens when a record is chosen. A screen reader hears which one, and the focus stays where it was.
- Without the option, for a record whose fields are empty and in the basic catalog, nothing changes.

### Added: the shell's launcher finds records

- With `AshA2ui.Shell.Host.search_opts/1` beside `searchable/1`, `ctrl+k` lists the records that a typed reference names
  under the surfaces, each with its label, its surface and the field that matched. Choosing one gives the host
  `{:open_surface, entry, {:record, id}}`. A host without `search_opts/1` has the launcher it had.
- The read is outside the page's process and after a pause in typing. Enter before the answer opens the record, if the
  answer is one. At most 5 records of a surface and 8 in all are listed, and the launcher says when there are more.
- "No record found." and "Could not search Contracts." are different lines, read out as they come. The second has a
  button that looks again. ADR 0050.
- An entry of `AshA2ui.Shell.Search` may have a `label`, the attribute or calculation that names a record, and a `title`.
  A hit has a `label`.
- `AshA2ui.Shell.Component` takes `locale`, `gettext_backend` and `gettext_fn` for its own words: headings, hints, the
  words for no match and what it says of records. `AshA2ui.Shell.route/3`, `items/4` and `describe/2` take the translator.

### Fixed: the shell's list for a screen reader

- A shell that lists nothing is no longer an empty list of options to a screen reader, and the words beside the label of
  the highlighted row have the contrast of the label.

### Fixed: a composed spec can name a field that ends in `?`

- `AshA2ui.Dynamic` refused `"blind?"` in `fields`, `filters`, `sortable` and wherever else a spec names a field or an
  action, so that a list composed at runtime had to leave such a column out. The name is compared with the names the
  resource has, and never becomes an atom of its own. A spec cannot give its own parts such a name.
  `AshA2ui.Dynamic.spec_schema/2` and `to_dsl_source/2` know it too.

### Fixed: what a list with bulk actions leaves out on an admin surface

Such a list is drawn with basic components, and not as a `dataGrid`.

- Its `footer_note` and `footer_link` are drawn under its rows, as are those of a matrix, a timeline and an editable
  table. They were left out. A board and a list in groups still have none.
- A moment or a day reads "Mar 2, 2026, 9:30 AM", as in a `dataGrid`, and not `2026-03-02T09:30:00Z`. The payload has the
  value as before. `@metadata` on its `Text` says how to write it, so an older script draws it as it did.
- The buttons over it wrap, in both catalogs, where they ran off a narrow screen.

### Fixed: an Elixir term where its value should be

- A case-insensitive string of a record opened by its address (`AshA2ui.Info.detail_value/5`) was drawn as
  `#Ash.CiString<"…">`, and any other struct as its inspected term there, in forms, in exports and in the results of
  actions. `AshA2ui.WireValue` now says in one place what is sent for a value, for these and for rows: the text its type
  has for a reader (`String.Chars`), else its `Jason.Encoder`, else "Not shown".
- In rows a struct that has both was the JSON of its encoder and is now its text, and one that has neither, and a tuple,
  read "unsupported type: …" and now read "Not shown".
- A link whose label has no text, or may not be read, reads as one without a label.

### Fixed: what is pressed after the page was read

- A preview (`AshA2ui.Effects`) that took long held up the LiveView, so that the act could be confirmed without it but
  did not run until it came. `AshA2ui.LiveRenderer` now reads it beside the page's process.
- An act with a rule (`AshA2ui.Refusal`) that is refused when it is pressed, or whose record is gone, is answered with
  the rows and the chosen record as they are now. The button went on to look available.
- `scripts/live-tests.sh` runs tests in a Chromium, over a LiveView connection, on records in Postgres. CI runs it too.

### Added: an entry of the shell that runs an action of the host

- A `SurfaceEntry` with an `"action"` (`%{"name" => "tour", "params" => %{...}}`) is listed and named in a line as any other
  entry, and choosing it calls the host's `invoke/3` with `{:action, name, params}`. It opens no surface. A host that put
  the action in the `"id"` and took it apart again need not do that any more. An entry without the key is as it was.

### Added: why a measure is not known, and evidence that needs no mark

- `disagreement_empty_text {:calc, :why_no_split}` and `assurance_empty_text` on a `field` read from the record why it has
  no such number: "Disagreement: not known. No candidates yet". "Not known" stays in front and the drawing is hatched, so
  that no reason is taken for a number. Where the record says nothing, or the reader may not see the number or why there is
  none, it is as before.
- The calculation of an `evidence` can return `:none`, as that of a `mark` can, for a field, a title and the cells of a
  matrix. Before, it was drawn as unknown, as any word that is no state. `nil` stays unknown, and is what to return where
  there is no evidence.
- The admin catalog is as it was. ADR 0048.

### Added: the rows of a grid are ticked for its bulk actions (admin catalog 3.84.0)

- `bulk_selection :grid` on a table with `bulk_actions` draws it as the `dataGrid` that it would be without them, with a
  checkbox at the start of each row: its columns on a wide screen, its cards on a narrow one, its sorting, its `display`
  and its footer. Each checkbox is named after its row.
- The buttons over the rows are the same components, and send the same calls. A tick is kept at the row, as in the list, so
  it goes with the rows when others are read, and the server reads the ticked records again as it did.
- It is an option. Without it such a table is the list that it was, as it is on the basic catalog. ADR 0049.

### Added: a matrix without the heading in its corner (admin catalog 3.83.0)

- `hide_label true` on the `field` that is the `row_field` of a matrix leaves the heading over the headings of its rows
  undrawn. It is still the name of that column for a screen reader. Before, such a matrix drew it. It is for a matrix that
  has something beside its cells. The basic catalog, and one that has nothing beside them, draw it as before.

### Added: what a record says of a value that it does not have (admin catalog 3.82.0)

- `empty_text {:calc, :why_no_visit}` on a `field` reads the words from the record, so that a value that does not apply
  ("Does not apply") is told from one that is missing. They are drawn on cards, in rows and in the cells of a table.
  Where the record says nothing, or the reader may not see why, the value is drawn as missing. A literal `empty_text` is
  as it was.

### Fixed: a list in an export, and `a` in a compact list

- A list or a map in a cell of a CSV export is its JSON (`["gas","power"]`). It was an inspected Elixir term.
- `a` on a row of a compact list opens "More actions" where the row has two actions, one of which is in that menu. It
  did nothing, as in a wide list, where both are buttons.

### Added: a mark beside a title, and the host's words for steps and signs (admin catalog 3.81.0)

- `mark_place :beside` on a `row_layout` draws the title's mark beside it, as its sign in its outline. The word is its
  name and its tooltip, and is written where the mark has no sign. The default, `:round`, is as it was.
- `assurance_steps ["Read", "Parsed", "Property", "Proved", "Signed"]` on a `field` names the step that its value passed:
  "3 of 5: Property".
- `cell_sign_words yes: "Holds", no: "Does not hold"` gives the signs of a matrix words of the host's own.
- ADR 0047.

### Added: tokens for an icon alone, for each mark and for a matrix (admin catalog 3.80.0)

- `--ash-admin-button-icon-background`, `-icon-border`, `-icon-shadow` and `-icon-press-transform`: a button that is an
  icon alone can be flat while the other buttons are raised. Its size and its ring of focus stay.
- `--ash-admin-mark-<mark>-ink` and `-ground`: one mark, such as `stale`, also where no evidence decides it.
- `--ash-admin-matrix-line-width`, `-line-color`, `-cell-height`, `-row-width` and `-column-width`.
- Where a theme sets a no apart from a yes, the marks under a matrix have that of a no as well.
- Without a token nothing is drawn differently.

### Added: a table that could not be read (admin catalog 3.79.0)

- `read_errors: :show` on `AshA2ui.LiveRenderer`, and as an option of `AshA2ui.Info.build_surface/2`,
  `AshA2ui.Info.build_data_model/2` and `AshA2ui.ActionHandler.handle/3`: a table whose read fails, or takes too long,
  says that it could not be read, and the rest of the page stays. It has none of the records it had before, counts
  nothing and has no words for no records. A refusal and an invalid request fail the whole as they did. The default,
  `:raise`, changes nothing. See `AshA2ui.ReadErrors` and ADR 0046.

### Added: the keys of acts, and the arrows in every matrix (admin catalog 3.78.0)

- `key "v"` on an `action` that a table offers on its rows, and on an `act` of `pinned_acts`, is a letter that presses
  the button of that act, where it is shown and can be pressed. A row's works while the focus is in that row. No key
  does anything while the person types or while a dialog is open. A key that the library, the browser, the shell or
  assistive technology needs does not compile, nor do two acts of a surface with the same one. See `AshA2ui.Keys` and
  ADR 0045.
- A surface with keys has a button after its last row that lists them, as `?` does, and where a person turns them off.
- Every `matrixGrid` is a WAI-ARIA grid with one tab stop. Before, only one with receipts was, and any other was a
  region that scrolled.

### Added: quieter rows, and a value that has no mark (admin catalog 3.77.0)

- `icon_position :only` in a `primary_action` draws the button of each row as its icon. The label stays its name and is
  its tooltip. `shown :on_focus` keeps the button out of sight until it has the focus, where a press on the row does the
  same. See `AshA2ui.PrimaryAction` and ADR 0044.
- `gauges :foot` in a `row_layout` draws the title's `assurance` and `disagreement` at the foot of its row or card, as
  wide as it is.
- The calculation of a `mark` can return `:none` for a record whose value has no mark. It is then drawn without one.
  Before, `:none` was drawn as unknown, as any word that is no mark. `nil` stays unknown.
- Tokens: `--ash-admin-row-open-edge-width` (0) and `--ash-admin-row-open-edge-ink` (primary), the edge of the open row
  of a list.

### Added: the sign of a value, and a host's own words for a mark (admin catalog 3.76.0)

- `sign :yes_no` on a boolean `field` draws a tick or a cross with "Yes" or "No", in tables, on rows and on cards.
  `sign {:calc, :confirmed}` draws it before a value that tells of a yes or a no, such as who decided. What is neither
  `true` nor `false`, or may not be seen, is "Not known" and never a no. See `AshA2ui.Sign` and ADR 0043.
- `mark_words` on a `field` gives a mark, or a state of evidence, the host's own short word: `mark_words admitted: [yes:
  "Confirmed", no: "Rejected"], proposed: "Rule"`. Only an admitted or an authorized value has the word alone. Any other
  keeps the mark's in front of it ("Proposed: Rule"), and a word that is another mark's does not compile.
- Tokens: `--ash-admin-mark-no-ink` and `--ash-admin-mark-no-ground` set a no apart from a yes, also in a matrix with
  `cell_sign`. Unset, both are drawn alike, as before.
- Tokens: `--ash-admin-matrix-header-align`, `--ash-admin-matrix-cell-align` and `--ash-admin-matrix-row-font-weight`.

### Added: what an act will do, before it is confirmed (admin catalog 3.75.0)

- `effects :release_effects` on an `action`: a calculation that returns what the action does besides what its name says.
  Its row action, `header_action` and `act` of `pinned_acts` ask first, in a dialog that shows the list for that record.
- Only an empty list says that there is nothing more. A preview that fails, is not answered within ten seconds, is hidden
  from the reader or is no list is said to be not known, and that the act can have effects which are not shown. See
  `AshA2ui.Effects` and ADR 0042.
- Manifest: `confirm: :effects` and `confirm_label` on such a button. Tokens: `--ash-admin-effects-edge` and
  `--ash-admin-effects-unknown-edge`.

### Added: why an act cannot be done now (admin catalog 3.74.0)

- `AshA2ui.Refusal`, a validation for an update or destroy action: `validate {AshA2ui.Refusal, reasons:
  :approval_reasons}`. The calculation returns what speaks against the act, in words. While it returns anything but an
  empty list, the action refuses with them, whoever runs it.
- A surface that offers such an action, as a row action, a `header_action` or an `act` of `pinned_acts`, keeps its
  button and gives the same reasons. There is nothing to declare. The button is reached with the keyboard and announced
  with its reasons, and pressing it only shows them. `visible_when` and `visible` still hide an act. See ADR 0041.
- A reason can be `:withheld`, and one that depends on a field that the reader may not see is not shown to them.
- Tokens: `--ash-admin-refused-ink`, `-ground` and `-edge`. `renderActionButton` gets `unavailable` and `describedBy`.

### Added: the acts of a page that stay in view (admin catalog 3.73.0)

- `pinned_acts`, a bar at the bottom of a page with the `act`s of the record of a `context`. It names the record by its
  `label`, and says when nothing is chosen (`none`), when the name is not known, when no act is offered and when what is
  chosen could not be read. An `act` has the options of a `header_action`, and is checked on the server as one is.
- The bar covers neither the last row of the page nor the control that has the focus, and is not pinned where it would
  take more than a third of the window. A `save_bar` and a `step_bar` stand above it. See ADR 0040.
- Tokens: `--ash-admin-pinned-ground`, `-ink`, `-edge` and `-edge-color`.
- The manifest of a surface that declares them has `pinned_acts`.

### Added: how a page uses its window, and what a column is for (admin catalog 3.72.0)

- `page_flow :page | :fit` on a surface. `:page` scrolls, and nothing in it has a scrollbar of its own from top to
  bottom. `:fit` fills the window, or the box that the page scrolls in, and the columns of its `layout` scroll. In a
  window too small to be divided (`--ash-admin-fit-min-width` 48rem, `--ash-admin-fit-min-height` 24rem) it scrolls
  as `:page` does. A surface without it is drawn as before. See ADR 0039.
- `purpose :act | :evidence | :watch` on a `layout` column, with the tokens `--ash-admin-pane-<purpose>-ground`,
  `-padding`, `-edge` and `-edge-color`. Their defaults draw what was drawn.
- Token: `--ash-admin-log-height` (24rem), how high a log gets before it scrolls.

### Added: what each source says of a value they disagree about (admin catalog 3.71.0)

- `claims {:calc, :rent_claims}` on a `field`: while its `mark` or its `evidence` is `:conflicting`, the claims of
  its sources are drawn in the place of the value, each with its source and its time. The record's own value is not
  sent, in either catalog. A table says how many there are. See `AshA2ui.Claims` and ADR 0038.
- A claim that the reader may not read is `:withheld`: it is counted, and nothing else is said of it.
- A step of a receipt takes `value: {:claims, [claim]}`, and is then `:conflicting` whatever its mark is.
  `:conflicting` is a mark of a step, and the receipt says how many steps have it.

### Changed: sources that disagree have a mark of their own (admin catalog 3.70.0)

- `:conflicting` is a seventh mark, drawn as a double outline. `evidence :conflicting` decides it, where it
  decided `:unknown`, so hatching again means unknown and nothing else. See ADR 0037.
- What changes for a surface that declares `evidence`: the outline of a value whose state is `conflicting`.
  Its words, its sign and its tint are the same. An empty cell of a matrix under it is still "Not known".

### Added and fixed: what a theme can set of a mark, a measure and a matrix (admin catalog 3.69.0)

- Tokens: `--ash-admin-mark-padding-block`, `-padding-inline` and `-gap`; `--ash-admin-assurance-width`,
  `--ash-admin-disagreement-width`, `--ash-admin-gauge-height` and `-weight`;
  `--ash-admin-matrix-header-font`, `-font-size`, `-font-weight`, `-transform` and `-tracking`; and
  `--ash-admin-field-label-align`. Each default draws what was drawn.
- Fixed: the dot in the sign of an `observed` value was nearly lost at the size of text. It is filled, and
  bigger.
- Fixed: the words of a meter whose limit is not known went under its bar where there was room beside it.

### Added: a cell that is a yes or a no, and a label that is not drawn (admin catalog 3.68.0)

- `cell_sign :yes_no` on a `display :matrix` table whose `cell_field` is a boolean draws each cell as a tick
  or a cross. It says what the value is, apart from `cell_mark` and `cell_evidence`, which say how it is
  known, and goes with either or with neither. "Yes" or "No", translated, is the cell's name and tooltip, and
  is under the table. A cell with no value to read is unknown, and never a no. See ADR 0036.
- `hide_label true` on a `field` draws its value on a `:detail` card and in a record panel without its label,
  which a screen reader still gets. Its `note` is still drawn. The basic catalog draws the label.
- A surface that declares neither sends the payload it sent before.

### Added: a value against its limit (admin catalog 3.67.0)

- `meter maximum: {:calc, :budget}` on a `field` draws its number as a bar, filled as far as it goes into its
  limit, with words: "of 5,000", "over 5,000 by 1,250". `unlimited: {:calc, :name}` says which records have
  no limit, and `tone:` is the colour. See `AshA2ui.Meter` and ADR 0035.
- A value or a limit that is `nil`, or that the reader may not see, is "not known", drawn hatched. It is
  never 0, and never "no limit".
- Two tokens: `--ash-admin-meter-ink` and `--ash-admin-meter-width`.

### Fixed and added: how a mark is drawn when it is small, and what a theme can set (admin catalog 3.66.0)

- Fixed: the brackets of an `observed` value nearly met in a dense row, and read as a closed box. Two
  fifths of each side are open now.
- Fixed: the notch of an `authorized` value in a dense row was lost under a line of 2px.
- Fixed: a field in a place narrower than 30rem has its label over its value. That rule, and the one for a
  narrow log tail, had no effect where the renderer draws in the light DOM.
- Fixed: a long value in the first column of a compact grid ran over the edge of its mark. It is cut
  there, and the mark's tooltip has all of it.
- Changed: the chosen button of a set has a ground and a double edge, beside its bold words.
- Tokens: `--ash-admin-mark-span`, `-transform`, `-tracking` and `-glyph-size`,
  `--ash-admin-gauge-transform` and `-tracking`, `--ash-admin-field-label-width`, and
  `--ash-admin-button-chosen-background` and `-border`. Each default draws what was drawn.

### Added: marks and receipts in the cells of a matrix (admin catalog 3.65.0)

- `cell_mark`, `cell_evidence`, `cell_assurance`, `cell_disagreement` and `cell_receipt`, each
  `{:calc, :name}`, on a `display :matrix` table: for a cell what `mark`, `evidence`, `assurance`,
  `disagreement` and `receipt` are for a field. See `AshA2ui.Matrix` and ADR 0034.
- A cell of such a matrix that no one record fills is unknown and says so: "Not known" for no record and
  for one that is not shown, "More than one record" for two. While the query has more records than it read,
  every mark is unknown.
- A record is in the row and the column of its own values: two related records of one name have a row each,
  and one that the reader may not see is "Not known", and not "No value".
- The admin catalog draws it as a `matrixGrid`: a table with row and column headers that stay in sight,
  and the arrow keys between cells that have a receipt. The basic catalog says the words.
- A matrix without these options sends the payload it sent before.
- A mark over a value that nothing read (`%Ash.NotLoaded{}`) is unknown, on a field as well, and so is one
  over a `source` whose related record the reader may not see.
- Fixed, in every matrix: a cell or a heading of a structured value showed what `inspect/1` gives, with
  fields that its JSON encoder leaves out. It shows what the encoder gives.
- One token: `--ash-admin-matrix-height`.

### Added: how far a value was tested, and how far its sources disagree (admin catalog 3.64.0)

- `assurance {:calc, :name}` on a `field` and on a `row_layout` reads how many of five steps a value has
  passed, 0 to 5, and draws them as ticks. `disagreement {:calc, :name}` reads how far its sources
  disagree, 0.0 to 1.0, and draws a split bar. The words are beside them. See `AshA2ui.Gauge` and ADR
  0033.
- `nil`, a number out of its range, and one the reader may not see are "not known", and never 0.
- Two tokens: `--ash-admin-assurance-ink` and `--ash-admin-disagreement-ink`.

### Added: the evidence for a value (admin catalog 3.63.0)

- `evidence {:calc, :name}` on a `field` and on a `row_layout`, in place of `mark`, reads what the
  evidence for a value comes to: `:observed`, `:inferred`, `:submitted`, `:accepted`, `:established`,
  `:unverified`, `:conflicting` or `:stale`. The state decides the mark, and has a sign and words of
  its own. Anything else is `:unknown`. See `AshA2ui.Evidence` and ADR 0032.
- `evidence` and `mark` on one value do not compile.
- Two tokens for each state, `--ash-admin-evidence-<state>-ink` and `--ash-admin-evidence-<state>-ground`
  (`observed` has no ground), which are the mark's ink and ground until a theme sets them.

### Added: the mark of a value (admin catalog 3.62.0)

- `mark` on a `field` and on a `row_layout` says whether a value is a fact, a suggestion or not known:
  `:proposed`, `:observed`, `:admitted`, `:authorized`, `:unknown` or `:stale`, or `{:calc, :name}` to
  read it from each record. Tables, `:detail` cards and the form's record panel draw it round the
  value, each mark with an outline or a pattern of its own and its word; the basic catalog says the
  word. See `AshA2ui.Mark` and ADR 0031.
- A mark fails towards `:unknown`: one that is missing, is not a mark, or that its reader may not see,
  the mark of a value the reader may not see, and a mark computed from a field they may not see.
- Three tokens: `--ash-admin-mark-ink`, `--ash-admin-mark-ground` and `--ash-admin-mark-width`.
- A host that ships its own copy of the elements needs the new `priv/js/ash_admin_marks.js` too.

### Changed: a button that is words alone is underlined (admin catalog 3.61.0)

- **Existing pages look different.** A `borderless` Button and the admin catalog's quiet button (row
  actions, "Previous" and "Next", the action of a field) have a line under their words at rest, and a
  thicker one under the pointer. Until now nothing told them from plain text. To have the old look, set
  `--a2ui-button-borderless-decoration: none` and `--ash-admin-button-quiet-decoration: none`. A host
  that already sets these tokens keeps its values (ADR 0030).
- A button with an edge or a ground has no line. That includes the quiet button of a theme that sets
  `--ash-admin-button-quiet-border` or `--ash-admin-button-quiet-background`, and the items of an open
  menu.
- The size that a calendar shows ("Week", "Month") is told by an edge, where it was told by a line.

### Security: a hidden field cannot be read through a query

- A field that a field policy hides from the reader was drawn as "Hidden", but a surface that named
  it in `filters`, `range_filters`, `path_filters`, `search_fields`, `sortable`, a preset's `filter`,
  a calendar, a context's scope or an option search still compared its real value. Which rows came
  back, and in what order, gave the value away. The options and counts of a path filter listed the
  values themselves. Such a field is now empty to every query of that reader.
- A path filter or a search through a relationship no longer finds a row by a related record the
  reader may not read.
- **What changes for a host:** only readers a policy hides a field or a related record from see
  fewer rows, or another order. To find rows by a field its readers may not see, give the preset a
  `read_action` that filters. A field or relationship marked `sortable? false` is refused in a
  `sortable` calculation that reads it. The counts of a path filter through a relationship are
  tallied from one read of the related values, in place of a filtered count per option.

### Fixed: a `default_sort` that is not `sortable`

- A query with such a default loaded, and then refused the next request of the page (a preset, a
  filter, the next page): `Sort field "position" is not allowlisted`. The page only sent back the sort
  it was given. A refresh after an action dropped the reader's preset and filters for the same reason.
  The query's own default, the same field in the same direction, is now read as the default. Any other
  sort must still be in `sortable`.
- A `default_sort` of several fields keeps all of them on the next page. From the second request on
  only the first one sorted, so a page could repeat a row and leave one out.

### Added: an address that names a world is refused on a host's own pages

- `AshA2ui.World.Plug` answers `?world=` on the pages of an application that are no `AshA2ui.LiveRenderer`
  with `worlds: true`. They ignored it, and showed live records under the address of another world. It
  draws a page of the host's (`html: {Module, :function}`) with status 404 and the address of the live
  records. A world that is unknown or malformed is refused, and so is an address that names two. As an
  `on_mount` hook it covers live navigation and patches.
- `AshA2ui.LiveRenderer.worlds?/1` says whether a LiveView shows the world its address names.

### Fixed: a name that ends in `?` left the page empty

- A component's id is made of names the surface declares, and a 1.0 renderer takes only UAX #31 identifiers: one
  `:detail` field called `:complete?` and it refused the whole page. So did such a name of a context, a component,
  an action, a step or a filter. Every id of a surface is now an identifier: a character that one cannot hold is
  written as `_x<hex>_`, so that `complete?` is `complete_x3F_` and two names never share an id. An id that was an
  identifier is unchanged, and data paths keep the name as it is.
- A name that is empty, or holds `/` or `~`, is refused when the surface compiles: a data path cannot hold it as one
  step, so its value was never found.

### Fixed: a link button with no text on a row without a reference

- With `link_buttons: true`, which `AshA2ui.LiveRenderer` sets, a row with no link for a field had a button all the
  same: one without a name, or one that opened nothing. The merged catalog (`createAshA2uiCatalog`) now draws the
  value alone there, as a cell without a link does, and nothing where there is no value. The payload is unchanged.

### Added: tokens for a line under a button that is words alone (admin catalog 3.60.0)

- A `borderless` Button had no edge and no line, and the colour of the text beside it, so a reader could
  not see that it is something to press. A theme can now underline it at rest with
  `--a2ui-button-borderless-decoration`, `-decoration-thickness`, `-underline-offset` and
  `-hover-decoration-thickness`, and the admin catalog's quiet button with the same four names after
  `--ash-admin-button-quiet`. The defaults draw what was drawn. See
  [Theming](documentation/topics/theming.md).

### Added: a button that refuses, removes or stops, and tokens for how a button is drawn (admin catalog 3.59.0)

- `tone :danger` on an `action`, a `header_action` or a `step_action` draws its buttons red: red
  words, or a red face on a primary button. It asks nothing. `confirm :destructive` is still the
  option that asks, and a destroy still asks. Both renderers draw it; in a basic `Button` it travels
  in `@metadata.extensions.ash_a2ui.tone`, and a client that does not read it draws the button as
  before (ADR 0029).
- A tone that no button would draw is refused at compile time, as is one on only one of the actions
  that a form's submit runs. An `AshA2ui.Dynamic` spec cannot name a tone.
- `renderActionButton` gets `destructive: true` for such an action, also with `tone: "default"`.
- The admin catalog's buttons take their face, edge, corner, raise and press from
  `--ash-admin-button-*`, links drawn as buttons and a graph's tools included. The merged catalog has
  `--a2ui-button-quiet-box-shadow`, `--a2ui-button-quiet-press-box-shadow`,
  `--a2ui-button-quiet-press-transform` and `--a2ui-button-disabled-box-shadow`. The defaults draw
  what was drawn. See [Theming](documentation/topics/theming.md).
- `--ash-admin-destructive-text` colours red words, apart from the face of a red button. It falls
  back to `--ash-admin-destructive`.
- In the shipped theme a filled red button stays red under the pointer. It turned black in the light
  scheme.

### Added: recipes for composed surfaces, and a judge

- A spec can name a recipe and give its `bindings` instead of writing the surface. A host offers
  recipes with `config :ash_a2ui, :recipes, [Module]` (`AshA2ui.Dynamic.Recipe`); there are none by
  default. What a recipe makes is resolved like any spec, and cannot name a recipe.
  `AshA2ui.Dynamic.Recipes.Review`, `.Directory` and `.Compare` are shipped.
- `AshA2ui.Dynamic.Surface` has `recipe`, and promoted source names it in a comment.
- `AshA2ui.Dynamic.Judge`: a behaviour the host configures with `config :ash_a2ui, :judge` to say
  whether a composed surface answers what was asked. Without one, or when it fails, the verdict is
  `{:not_judged, reason}`.

### Added: layouts and sources in composed surfaces

- An `AshA2ui.Dynamic` spec takes a `layout` (with rows), a `document_pane`, and the components
  `chart`, `report`, `tree`, `graph`, `diff`, `log_tail`, `tape` and `receipt`. What they read is
  offered by the host under a name, with the new `:sources` option of `resolve/2`,
  `spec_schema/2`, `to_dsl_source/2` and `Importer.import/2`. A spec cannot name a module or an
  action, and whether rows are simulated or made up is part of the host's offer.
- **A spec that had a key nobody drew is refused.** Such keys were ignored: `label`, `section`,
  `query`, `read_action` and `row_actions` on a form; those but the first two, the form's actions,
  `select_context`, `context_filter` and `require_context` on a detail; `context`, `create_action`
  and `update_action` on a table; an unknown key in `via` or in an entry of `default_sort`. So were `diagram`, `page_header` and the other parts of a
  page by `Importer.import/2`, which now reports everything it leaves out.
- **A spec is bounded**: 12 levels, 5,000 values, 200,000 bytes of text, and each number within the
  range its schema states (it stated some before, and they were not enforced). Its text holds no
  Markdown link or picture, and a `footer_link` is an address on the same site. A name may not be
  `nil`, `true` or `false`.
- `hide_empty` in a spec was always refused. The importer lost the `option_limit` of a nested form.
  `to_dsl_source/2` wrote source that did not compile for a `primary_action` without options, for a
  `via` without `args` and for long texts.
- `AshA2ui.Web.ComposerLive` offers a yes-or-no option as a choice that can be left open. It set every
  one to `false`. It keeps a layout and a document pane, which it has no form for, and it offers no
  sources.

### Fixed: the admin data grid and the live diagram

- `display :rows` and `display :cards` drew the same table as before, and a
  `footer_note`, `footer_link`, `group_icon`, `expand_label` and a field's
  `empty_text` in those layouts drew nothing. The stock renderer draws them: a list
  of rows under their group heads, or one card per row, each with a disclosure for its
  `expand` fields ("Show more" without an `expand_label`), and the note and the link
  under the rows. The columns that sort are buttons above, as neither has a header. **A
  surface with one of these displays looks different.**
- A long first column took the width of the others. It and the headers wrap.
- A table wider than its frame could not be scrolled with the keyboard. Its frame is a
  tab stop while it does not fit.
- The first column of a compact table was cut to a letter or two beside its actions. It
  has the width the other columns leave, and the last ones go before it is short of
  10rem.
- A row with a button or a badge was up to 3px higher than one with text.
- A `liveDiagram` was drawn in Mermaid's light colours in every theme. It takes the
  theme's (`--ash-admin-diagram-*`), and is drawn again when they change.
- The name of a linked badge of a `liveDiagram` did not contain its initials, a `done`
  badge was too faint to read, and an `executing` one was for part of each second.

### Fixed: worlds, after a review

- An action taken in a world whose provider names a `:tenant` ran in the
  surface's own tenant, on the live records. It now runs in the world's, as do a
  `via` function and the checks of a page header's buttons, and sources are told
  it.
- `?world=` on a `AshA2ui.LiveRenderer` without `worlds: true` showed the live
  records. With a provider configured it now shows none and says so. A page with
  `worlds: true` and no provider refuses the parameter too, and so does
  `AshA2ui.World.open/1`.
- A filter, a search or a facet that goes through a relationship went by the live
  related records. It goes by the world's.
- A form, a cell and a card could hand an action a live record that the browser
  named. It is refused as one that is not offered.
- A provider's query with a tenant, an instant or errors, options other than
  `:tenant`, `:context` and `:as_of`, and a label with nothing to read in it refuse
  the world. The first was read in the live tenant, and errors crashed the page.
- An action that ran before its world could no longer be read was answered with
  "This world could not be read." alone. The answer now says that it is done.
- `:page_fn` is called once the socket has `ash_a2ui_world`.
- A quiet action or a link on a selected row of the admin data grid had too little
  contrast (3.63:1 in the dark theme, 3.76:1 in the light one).

### Added: things and what connects them (admin catalog 3.58.0)

`component :graph` draws nodes and edges, and choosing a node selects it in the graph's
`context`. An `AshA2ui.Graph.Source` answers with them, read as the surface's actor and
tenant.

An edge that was observed and one that is only declared are drawn apart and said in
words. A node that could not be resolved is drawn, in a group of its own that says how
many there are, and so is the end of an edge that no node describes. At most 500 nodes and
1000 connections are drawn, and the page says what is left out.

The admin catalog draws the new `graphView` component: the drawing, placed by containment
first, and beside it an outline with the same nodes and edges in words. Past 45 connections
it offers a table of which node connects to which. The basic catalog draws the outline.

To have the drawing, a host adds the npm packages `cytoscape` and `@dagrejs/dagre` and
passes `loadGraph` to `createAshAdminCatalog`. They are loaded when a graph appears. Without
them the outline is there alone.

A `treeView` may come without an `openAction`: a tree that is sent whole has nothing to
ask for. Its facts are text that wraps between words, and a long badge wraps too.

### Fixed: the object canvas

`<ash-canvas-graph>` draws through `priv/js/ash_a2ui_graph_engine.js`, the one copy of
the package's graph engine, which a host needs no new dependency for. On the way:

- Areas and their resources stood in one row. The canvas now places each depth of
  containment below the one before it, in the order of the outline.
- Under a theme whose tokens are written with `light-dark()`, `oklch()` or another
  variable, every node was grey. Colours are resolved before they are painted, and painted
  again when the page's theme changes.
- The name of an area is readable on a dark surface, and a long name without spaces
  stays in its box.

### Added: two sides of one thing, line by line (admin catalog 3.57.0)

`component :diff` compares what its `context` has selected. An `AshA2ui.Diff.Source`
answers with the lines, read as the surface's actor and tenant, and says of each
which side has it.

A line that could not be compared is drawn as one and says so in words; "There are no
differences." is said only when every line was compared. At most 2000 lines, and 2000
characters of a line, are drawn, and the page says what is missing. When the
`fingerprint` is another than when the reader opened the comparison, it says that it
changed. A line with a `receipt` has a button that opens the surface's `:receipt`.

The admin catalog draws the new `diffView` component, side by side or one below the
other. The basic catalog draws the lines of one side, then of the other.

### Added: entries with entries below them (admin catalog 3.56.0)

`component :tree` draws the entries of an `AshA2ui.Tree.Source` and, when one is
opened, those below it, read as the surface's actor and tenant. Choosing an entry
selects it in the component's `context`.

A branch that could not be read says so at its entry and can be tried again: it is
never drawn as having nothing below it. An entry that is also above itself, an id
used twice, a branch of more than 500 entries and a tree of more than 32 levels
end there and say why. The admin catalog draws the new `treeView` component, a
WAI-ARIA tree that the keyboard drives whole. The basic catalog draws lists in
lists, to six levels.

`AshA2ui.LiveRenderer` keeps what is open through a refresh. The state is at
`/tree/<name>`, and the `tree` event opens and closes.

### Added: which world a surface shows, and making one (admin catalog 3.55.0)

The admin catalog draws the line that names a surface's world with the new
`worldPicker` component, in place of a row of basic ones. A state it cannot
read is said to be unknown, never live.

`action :fork_world` on a surface adds a button that makes a new world from the
one shown. It runs the resource's generic action of that name, which gets the
reference as `from` and returns that of the new world; `AshA2ui.LiveRenderer`
with `worlds: true` then opens it. A live surface that declares it says that it
shows the live records. `/world` has one more key, `live`.

### Added: worlds

A surface can show records that are not the live ones: a simulation's, a plan's.
`?world=<ref>` names them. The host says what a reference means in one module,
an `AshA2ui.World.Provider`, set with `config :ash_a2ui, :world_provider, Mod`.
`use AshA2ui.LiveRenderer, worlds: true` reads the parameter; elsewhere
`AshA2ui.World.open/1` gives the `world:` that `AshA2ui.Info.build_surface/2`,
`AshA2ui.Info.build_data_model/2` and `AshA2ui.ActionHandler.handle/3` take.

Every read of the surface goes through the provider, and every action carries
its `action_context/2`. The surface says which world it shows and has a button
to the live records. A reference that is unknown, malformed or refused, and a
provider that fails, give a surface that says so and has no records; an action
whose context cannot be had does not run (`WORLD_REFUSED`).

The sources of tapes, receipts, log tails, diagrams, editable documents and
board counts get the world as `opts[:world]` (a diagram and a document as
`context.world`). One that does not say that it knows worlds
(`AshA2ui.World.Source`) is not asked in one, and neither is a `via` function.

`world :live` on a `component` or a layout `column` shows the live records
beside another world's, and says so. It shows and does not act.

Without a provider the parameter is ignored and every message is as before.
`AshA2ui.Component` and `AshA2ui.Layout.Column` have one more field, `world`.

### Added: the newest lines of a log (admin catalog 3.54.0)

`component :log_tail` draws the end of a log and the lines that are written
while the page is open. They come from an `AshA2ui.LogTail.Source`, read as the
surface's actor and tenant. `AshA2ui.LiveRenderer` subscribes to the source's
topic through its `pubsub:` option; `AshA2ui.LogTail.broadcast/2` says there
are newer lines. What was added is read by the LiveView, not taken from the
message, and is sent to `/log_tail/<name>` and nowhere else.

`limit` bounds the lines on the server and in the browser. `follow` keeps the
newest one in view until the reader scrolls up. A log with no lines, one that
could not be read, lines left out and a log that is not live are each said in
words. The admin catalog draws the new `logTail` component; the basic catalog
draws the lines as one block of preformatted text. A `:log_tail` can be placed
in a `layout` column.

A `LiveRenderer` whose surface has a `:log_tail` that follows, and that has no
`pubsub:`, gets a compiler warning. `AshA2ui.Component` has two more fields:
`limit` and `follow`.

### Added: a board's totals in one call, and refreshes of single cells

`counts_source` in a board's `sections` names an `AshA2ui.Board.Counts` module
that counts every cell in one call, in place of one `Ash.count/2` per cell. It
is asked as the surface's actor and tenant. A count it does not give reads "Not
known" on the cell and on the totals of its row and column; it is never drawn
as 0.

`refreshes board: [:open, :claimed]` on an `action` re-reads only those lanes.
`AshA2ui.LiveRenderer`'s `pubsub:` takes `cell_topics`, one topic per cell, and
a message on one re-reads that cell. In both cases the totals of the rows and
columns follow.

Boards that declare none of these send the same messages as before. The admin
catalog does not change.

### Added: where a value came from (admin catalog 3.53.0)

`component :receipt` draws the receipt of one value: the steps it came from,
each with how far it is settled, and what is not known at its place. `receipt
true` on a `field`, or `receipt` in a `row_layout`, puts a button beside the
value that opens it. The receipt comes from an `AshA2ui.Receipt.Source`, read
as the surface's actor and tenant; its context selects the address, so an open
receipt has a URL with `deep_link: true`.

The server decides what may be drawn, whatever the source says. A step with a
gap is unknown and says why. A hidden value, an empty one and one that was not
given are three different things in words. A receipt that was cut short says so
and gives its bounds. A source that fails, an `{:error, receipt}` and a
malformed step are drawn as failures, never as a complete receipt.

The admin catalog draws the new `receiptDrawer` component, as a pane in a
`layout` column or as a drawer, and `fieldDisplay` and the `dataGrid` columns
take an optional `receipt` and `receiptAddress`. The basic catalog writes the
steps as nested lists. `AshA2ui.Field` and `AshA2ui.RowLayout` have one more
field, `receipt`.

### Added: a timeline on a surface (admin catalog 3.52.0)

`component :tape` draws a window of time and the moments marked on it. Moving
to one shows the whole page as it was then, through the `?as_of=` address that
`time_travel: true` already reads. The moments come from an
`AshA2ui.Tape.Source`; the window is declared (`window {:hours, 24}`) or
answered by the source; `live_end? true` makes its right-hand end now. An empty
window, moments outside it and a source that fails are said in words. The admin
catalog draws the new `timeScrubber` component; the basic catalog has a date
and time field, the moments as buttons and "Return to now". A `:tape` can be
placed in a `layout` column.

A `LiveRenderer` whose surface has a `:tape` and that does not set
`time_travel: true` gets a compiler warning: a move would change nothing.
`AshA2ui.Component` has three more fields: `source`, `window` and `live_end?`.

### Changed: a change of `?as_of=` adds one entry to the browser history

A `LiveRenderer` with `time_travel: true` patched the address and then
navigated to it, which left two entries for one move. The navigation replaces
the patched entry.

### Added: calibration and dots, events, and labels for rows that are not real (admin catalog 3.51.0)

A `:chart` takes `type :calibration` (what was predicted against what was
observed, with `rules` for thresholds) and `type :dots` (one dot for each row
and series). `events` draws what happened along the x axis of a line or dots.
`simulated true` and `synthetic true` label a chart whose rows come from a
simulation or were made up; no option hides the labels. A calibration bucket
with a count of 0 is said to have no data, and a calibration with nothing to
draw has no plot. A `:calibration` states `synthetic true` or `synthetic false`, or
it does not compile: a made-up set without a label would be read as a real
result. ADR 0023.

The options do not compile on another component, and `AshA2ui.Component` has
four more fields: `rules`, `events`, `simulated` and `synthetic`.

### Fixed: what a chart said and when it was drawn

- The title was a caption inside `role="img"`, which is not allowed, and the
  empty text was hidden with it (#244). Both are outside the figure, which
  has the role only around a drawing.
- A chart was not drawn again when a second run brought other rows, and kept
  its skeleton when the first run had found none.
- A chart whose engine did not load said "No data for this range." It says
  that it could not be drawn.
- A value that is not a number, and one the actor may not see, is left out of
  the plot instead of joining an axis. The table says "Hidden" for the second.
- A word like "Week 1" on the x axis was read as a date.
- A plot in a narrow column was shrunk until its words could not be read. It
  is drawn at the width it has, and long names on its axis are cut.

### Added: a second row in a work surface (admin catalog 3.50.0)

A `layout` column takes `row: 2`, which puts it in a second row below the
first. Each row is divided by its own columns' `min` and `weight`. A layout
has at most two rows; a row has two or three columns, or one when there are
two rows; one column is `expanded` in the whole layout. On a narrow container
there is one tab strip over every column, in declared order. A layout without
`row` compiles and encodes as before: the key is on the wire only when there
are two rows.

### Fixed: the tabs of a narrow work surface

`splitView`'s tabs had the browser's own button edge instead of the theme's
line, and a strip of long labels ran out of its container. The tabs wrap.

### Added: a Storybook of the admin catalog

`storybook/` draws every admin catalog component from real A2UI messages,
in light and dark, with an accessibility check, and runs in CI. It is for
working on this package and is not in the Hex package. ADR 0022.

### Fixed: the stock theme reads in dark, and its badges in light

`ash_a2ui_theme.css` had inks made for a light page only. Muted text, links,
quiet buttons, badges and review marks now change with the scheme, and every
pair is at least 4.5:1. In dark the primary colour is a lighter indigo with
dark ink. The theme also sets `color-scheme` for `a2ui-light` and `a2ui-dark`
itself: a surface made only of admin components ignored the classes. New
tokens: `--a2ui-badge-tone-color` (the ink on the saturated tones) and
`--a2ui-badge-booked-color`. A refused inline edit's message is announced
from inside its definition-list cell, which is valid markup.

### Fixed: what the first stories showed

- `statusBanner` draws its icon. Only the space for it was there.
- `formSection` goes to one column when it is narrow.
- The links of a page's breadcrumb and of `alertBanner` take the theme's link colour.
- `editableDocument` takes its fills and its error colour from the theme. They were fixed light colours.
- An editable field's button is named by its label and its value. A screen reader heard only the label.
- The prompt `Modal` has a name: the first text inside it.
- `recordPanel` no longer wraps its fields in an invalid definition list.
- `documentViewer`'s pages can be scrolled with the keyboard, its marks stay readable in dark, and its controls wrap.
- Long labels wrap in `stepBar`, `saveBar`, `confirmDialog`, `flowProgress` and `splitView`. A check box sits on the
  first line of its label.
- `calendarView` fades only the rows while it waits, and less. Days outside the month are muted but not faded.
- `actionBar`'s quiet buttons have no shadow.

### Fixed: charts with params, and charts with a band per point

- A `chart` that declares `params` drew nothing: building the inputs raised.
- A line chart with a band given as row keys (`lowKey`, `highKey`) turned its y axis into a list of words in the
  order they appeared, so rising values could look like falling ones. The axis is a scale of numbers again, and the
  band has a line at each edge.
- The x axis shows the declared label, and the y axis no longer shows "value". The plot uses the page's font.

### Added: fonts for labels and buttons

- `--ash-admin-font-label` sets the font of column headers, field labels and badges. It inherits by default.
- `--a2ui-button-font-family` sets the font of the catalog's `Button`. A button now uses the page's font by
  default. Before, it used the browser's own, so it did not match the text around it.
- `--a2ui-button-press-transform` sets the move a `Button` makes on hover. A theme without the hard shadow can
  set it to `none`, so the button stays still.

### Added: inputs the host supplies to an action (admin catalog 3.49.0)

`AshA2ui.ActionHandler.handle/3` takes `:inputs`, `%{action => %{input =>
value}}`: inputs the person cannot edit (a user agent, a channel, an id
the page holds). The form's action gets its entry on `submit_form` and a
stepped form's Next, and an editable document's action gets its own on
`document_submit`, over the source's `inputs`. They are merged on the
server after the client's values and files, so a client that sends the
same key never sets it. `AshA2ui.LiveRenderer` takes `inputs_fn`
(`socket -> map`, like `page_fn`), called on every action call; nothing of
it reaches the browser. ADR 0021. (#236)

### Added: a form's submit result reaches the host (admin catalog 3.48.0)

`AshA2ui.LiveRenderer` takes `on_form_submit`, a `(record, action, socket)
-> socket` function called after a form's submit succeeds with the record
the form's action returned, `__metadata__` included, so the host can show
its own outcome or navigate. `AshA2ui.ActionHandler.handle/3` takes the
matching `:on_form_submit` (`(record, action) -> any`); the record never
crosses the wire. A `:form` may declare its success words from the
result: `success_from` names a key of the record's `__metadata__` and
`success_messages` gives the words for each value, translated in the
metadata domain; without them, or for a value with no entry, the stock
"Created successfully." / "Updated successfully." stay. ADR 0020. (#235)

### Added: a form bound to a context's record (admin catalog 3.47.0)

A `:form` may name a `context` (over the surface's resource): it edits the
record the context selects, the page about one record. Whenever the
context has a record the form is open in edit mode, filled from it, with no
table row's Edit and no Cancel; a `context_select` or `context_clear`
fills or closes it. Its `submit_form` runs the declared `update_action` on
the context's record, read again as the actor through the context's read,
and ignores the `recordId` the client sends. After a success the form is
filled again from the record and the context's `:detail` components read
it again. Its upload fields take files as any form's do. The form's
`label` is its heading, and any form may declare `submit_label`, the words
of its submit. The admin `recordPanel` gains `inline` (focus stays where it
is when the panel opens). The verifier refuses a context form without an
`update_action`, with a `create_action` or steps, or over a context of
another resource. ADR 0019. (#234)

### Added: a table's primary action icon per row (admin catalog 3.46.0)

`primary_action` takes `icons`, the icon per `label_from` value, matched
like `labels` and `variants`: a name from `AshA2ui.Column.icons/0`, or
`nil` for no icon on those rows. `icon` stays the one for values without
an entry, and `icon_position` places it on every row. Rows carry
`_primary_icon` and the dataGrid `rowClick` gains `iconPath`; the stock
button draws the row's icon, none for `""`. A renderer that ignores
`iconPath` draws `icon` on every row. (#233)

### Added: a surface description picked by a host page value (admin catalog 3.45.0)

`description` takes `text_page` (a key of the host page's values) and
`texts` (a text per value of it), as an editable document's
`secondary_action` picks its words with `label_page` and `labels`. The
declared text stays the one for a missing value or one without an entry.
Every text is translated in the metadata domain, collected by the
extractor and may use the description's `bind` placeholders. The
entityPage gains `descriptionPagePath` and `descriptions` (`[{value,
text}]`); the stock element draws the entry the page value picks, under
the plain heading and a declared header alike, and follows the value as
it changes. (#232)

### Added: a step action's emphasis follows the table's selection (admin catalog 3.44.0)

A `step_bar`'s `step_action` takes `when_selected` (`variant:`, and
`selection:` naming a `select_row` table, else the action's own): the
variant it takes while that table has a selected row. `variant` stays
the one without. An action with `selection` takes `until_selected
:hidden` to be left out of the bar while nothing is selected, rather
than drawn disabled. With both, "Start blank" can be the primary while
nothing is picked and step back to secondary, after the separator's
"or", once a row is. The stepBar's actions gain `whenSelected`
`{selection, variant}` and `untilSelected: "hidden"`. (#231)

### Added: a carried document's page takes files (admin catalog 3.43.0)

`carried_document` takes `fields`: file arguments (`:file`, `{:array,
:file}`) of the document's action, on the resource of `from`. The page
draws each as the admin `fileUpload` above the document's bar, its limits
from the page's `argument` entity of that name, and the document's
`document_submit` carries the files as a form's `submit_form` does: the
hook sends it after them with `_uploads`, `AshA2ui.LiveRenderer` holds it
until they arrive, and the action gets them beside the document's values.
A refused file, or the action's error on a file or one of its items, is
written to `/errors/<field>`. The verifiers refuse a name that is no file
argument of the action. ADR 0018.

### Added: a link inside an alert's message (admin catalog 3.42.0)

An `alert`'s `message` may now be the text itself, translated in the
metadata domain, instead of a field of the record. Its `%{link}`
placeholder is the alert's new `message_link` (`label`, `href`, optional
`new_tab`): a link inside the sentence whose words and address come from
the record. The text translates as one pattern with the placeholder kept,
so a translation places the link. The admin alertBanner gains
`messageLink` `{before, label, href, newTab?, after}`: the stock element
draws the link inline, plain words when the record has no address, and
never follows a `javascript:`, `vbscript:` or `data:` address. The basic
catalog draws the link's words in the sentence, unlinked. The alert's
`link_href`/`link_label` link is unchanged. (#228)

### Added: a form field that takes files (admin catalog 3.41.0)

A `:form` field whose name is an `Ash.Type.File` argument of the form's
action, one (`:file`) or a list (`{:array, :file}`), draws the new admin
`fileUpload` component: a drop zone, then the chosen files with a
file-type icon, name, type and size, a Preview that opens the file in a
drawer and a Remove that takes it off at once. The `argument` entity takes
its limits: `accept` (extensions and MIME types), `max_file_size` (bytes)
and `max_files`; its `help` is the line under the drop zone and its
`placeholder` the call to choose. Each file is checked when it is chosen,
on its own, and a refused one is listed with its own error while the
others stay. The browser keeps the files (by surface and field, so a flow's
pages reached by live navigation find them again) until `submit_form`,
which the hook sends after handing them to LiveView's upload channel.
`AshA2ui.LiveRenderer` allows one upload per field (`allow_upload/3`,
`auto_upload: true`), draws the hidden `live_file_input`s
(`upload_inputs/1`, for a page with its own `render/1`), holds the submit
until the files have arrived, and hands them to the action as `Plug.Upload`
structs through `AshA2ui.ActionHandler.handle/3`'s new `:uploads` option. A
file LiveView refuses refuses the submit at the field, naming the file. The
basic catalog draws no upload field. ADR 0017 (#206).

### Added: an editable document as a step of a flow (admin catalog 3.40.0)

`editable_document` takes `next_step` (a label and an address, like
`secondary_action`): the bar's primary button goes to the next page in
place of the submit, keeping the document, the drafts and the check in the
tab's session storage, without running the action. A later page declares
`carried_document :name` with `from` (the module declaring the document)
and its own `secondary_action`: it draws the document's bar, and its
submit runs the document's action with the carried drafts, values parsed
again, the values waiting and `confirm_pending` as on the document. Going
back restores the drafts as left. The leave guard does not ask on Next or
on the later page's way back, and treats the carried drafts as unsaved
until a successful submit. On the wire, `editableDocument`'s optional
`nextStep`, `carried` and `carryKey`; a step carries
`/document/<name>/loaded`. ADR 0016 (#207).

### Added: a table's secondary link per row (admin catalog 3.39.0)

`component :table` takes a `row_link` entity (`label`, `icon`, `href`,
`new_tab`): a quiet link in each row ("Preview"), drawn by the stock
dataGrid before the row's primary action, in table rows and cards. `href`
names a public attribute, calculation or aggregate of the table's resource
whose value is the row's address; a `nil` or `""` value draws no link on
that row. Rows carry `_row_link_href`; the dataGrid gains the optional
`rowLink` (`{label, hrefPath, icon?, newTab?}`). The cell icon vocabulary
gains `:eye`. New pure helper `rowLinkHref` (#216).

### Added: a column's status tag after its text (admin catalog 3.38.0)

A table `column` takes `tag :field`, with `tag_labels` and `tag_tones`:
the field's value is drawn as a status tag right after the column's text
("Snow clearing · Awarded"), its words per value (translated, the
humanized value by default) and its colour per value from the badge tones
(`:neutral` by default). A `nil` or `""` value draws no tag. Rows carry
`_tag_<column>` and `_tag_tone_<column>`; the admin dataGrid column gains
the optional `tag` (`{path, tonePath}`) and the stock grid draws it in rows
and cards (#215).

### Added: a step's bar, and a table that selects one row (admin catalog 3.37.0)

A surface takes `step_bar`, pinned to the bottom of the page: a `previous`
link at the start, and `step_action`s at the end (the secondary ones, an
optional `separator`, then the primary ones), each a navigation (`href`,
`page`, `live`, or `href_field` read from the selected row) or an action
(`run`, a row action of the table, sent as the row's own invoke). An
action with `selection` waits, disabled, for a row selected in that table.
A `:table` takes `select_row true`: one row at a time, by its "Select"
button or the row itself, kept by the client at `/ui/selected/<table>`.
On the wire, the new `stepBar` component and the dataGrid's `selectRow`.
New library strings "Select" and "Selected" (#213).

### Added: an editable document's secondary action takes its words from a page value (admin catalog 3.36.0)

`secondary_action` takes `label_page` (a key of the host page's values)
and `labels` (the words for each of its values, each translated in the
metadata domain); a value with no entry keeps `label`. With `page` for
the address, a flow reached from different starts names the step before
and goes to it. On the wire, `secondaryAction`'s optional `labelPagePath`
and `labels`. The element now follows the page values the action reads
as the host writes them, and a surface whose document's secondary action
reads the page carries `/page` (#214).

### Added: `hide_when_empty` leaves an empty table out of the surface

`component :table` takes `hide_when_empty true`: while the table's read
returns no rows, the table is left out, its `heading`, `description` and
empty state included, instead of showing "No … records yet."; a re-read
that returns rows brings it back. The table's root children sit in a
zero-or-one `List` over a new `_rows_visible` sentinel (suffixed per table
like `_empty_visible`), written with every records rewrite, so no catalog
changes. It does not compile on a board, a calendar, a sectioned table, or
a table whose query has search, filters or presets (#208).

### Added: an icon on a table's primary action button (admin catalog 3.35.0)

`primary_action` takes `icon`, a name from `AshA2ui.Column.icons/0`
(verified), and `icon_position`, `:leading` (default) or `:trailing`: a
trailing chevron on a "Select" that moves on to the next step. The column
icon vocabulary gains `:chevron_right`. On the wire, the dataGrid
`rowClick` gains `icon` and `iconPosition`, sent only when declared. The
stock admin button draws the icon beside its label, decorative; a host's
`renderActionButton` receives `icon` and `iconPosition` (#212).

### Added: a line under the page's title, able to read a value (admin catalog 3.34.0)

A surface takes `description`, one short line under its title and under
the "Step N of M" eyebrow, drawn by the plain heading and by a declared
`page_header` alike. Its `%{name}` placeholders are filled on the client
from `bind`: `{:page, key}`, a host page value, or `{:context, context,
field}`, a field of a context's selected record. The text is translated in
the metadata domain with its placeholders kept. On the wire, the
entityPage's existing `description`: the text, or a `formatString` call
over the values' paths; the admin catalog's entityPage now draws it under
a declared header's title too, and `headerModel()` carries it (#210).

### Added: an editable document's label can name the document (admin catalog 3.33.0)

`editable_document`'s `label` may hold `%{title}`, which the element fills
in with the document's title block as it stands, as `submit_working`'s
body does: a flow where the person picks the document names it in the
header (`label "%{title} · Click any value to edit it"`). The label is
translated as a pattern, `%{title}` kept; a document without a title block
fills in nothing. On the wire, `editableDocument.label` carries the
placeholder; the new pure helper `documentLabel` draws it (#211).

### Added: an `:ai` alert variant, for content filled in for the person (admin catalog 3.32.0)

`alert`'s `variant` takes `:ai`, for a notice about values filled in for
the person to check, so it reads apart from an ordinary notice. On the
wire, `alertBanner.variant` gains `"ai"`. The stock admin catalog draws it
as `:info` (role `status`, `data-variant="ai"`), and the basic catalog
draws an alert as a card as before; a host that swaps the alert draws its
own icon and colour (#209).

### Added: aids to an editable document's review (admin catalog 3.31)

`editable_document` takes `secondary_action` (a link drawn before the
submit, addressed like a breadcrumb step: `href`, `page`, `live`),
`first_pending_label` (a control beside the pending status, while values
wait, that scrolls to the first value waiting and focuses it), and
`filled_help` and `missing_help` (a waiting value's tooltip and accessible
description by its state). On the wire, the optional
`editableDocument.secondaryAction`, `firstPendingLabel` and `stateHelp`,
each only when declared. New pure helpers `firstPending` and
`secondaryAction`; the view's `secondaryAction`, `firstPendingLabel` and
each value's `help`; the element's `view` and `goToFirstPending` (#195).

### Added: an editable document asks before the person leaves with unsaved edits (admin catalog 3.31)

`editable_document` takes a `leave_guard` entity (`title`, `body`,
`keep_label`, `discard_label`; the last two default to the library's "Keep
editing" and "Discard and leave"). Once the drafts differ from what the
source loaded, a click on a link off the page (LiveView patch and navigate
links, live links, plain links) opens the catalog's confirm dialog before
LiveView or the hook follow it: keep stays, discard follows the link.
LiveView's `phx:before-navigate` (1.2.8 and later) asks the same for back
and forward, and `beforeunload` shows the browser's own prompt. A
successful submit stands it down until the next edit. On the wire, the
optional `editableDocument.leaveGuard` and `/document/<name>/loaded` (the
drafts as loaded), both only when declared. New pure helpers
`draftChanged`, `leaveConfirm` and `leavingLink`; the element's `dirty`
and `discardAndLeave`. Admin catalog 3.31.0 follows 3.30.0. ADR 0015
(#194).

### Added: `AshA2ui.LiveRenderer` hands the host an editable document's submit result

`use AshA2ui.LiveRenderer` takes `on_document_submit`, a 3-arity function
`(result, document_name, socket) -> socket` called after a document's
submit succeeds, with the result its outcome carries (`%{"id" => id}` for
a create action, a generic action's map). A create flow can now open the
record it made (`push_navigate`) instead of re-reading the newest one. A
refused or failed submit never calls it (#193).

### Added: host words for an editable document's submit while it runs and when it fails (admin catalog 3.30.0)

`editable_document` takes `submit_working` (a blocking dialog, with no
close, from the submit until its outcome; its `body` may hold `%{title}`,
the document's title block as it stands) and `submit_failed` (a dialog
when the submit fails for a reason that is not a value's error, with a
retry that sends the same submit again and a way back, every value kept),
and `validation_message`, the feedback when every error lands on a value
in place of "Validation failed. Please review the field errors." (`false`
writes the idle feedback, coded `VALIDATION_FAILED`, so nothing shows).
On the wire, the optional `editableDocument.submitWorking` and
`submitFailed`, sent only when declared; the admin catalog's confirm dialog
element gains `blocking`. New pure helpers `documentTitle` and
`submitOutcome`; the element's `retrySubmit`. New library strings "Try
again" and "Back to the document". `AshA2ui.L10n.kept/3` translates host
text keeping named placeholders for the client (#192).

### Added: an editable document asks before a submit while values wait (admin catalog 3.30.0)

`editable_document` takes a `confirm_pending` entity: a submit while any
value waits for review opens a dialog with the host's `title` and `body`
(`%{count}` the values waiting, `title_one` and `body_one` for one), whose
cancel returns to the document with nothing sent and whose confirm
submits. That submit, and only that one, sets the entity's `argument`, a
boolean argument of the action, to `true`; a plain submit leaves it unset,
so the action can keep refusing waiting values unless the person
confirmed. On the wire, the optional `editableDocument.confirmPending`
(sent only when declared) and `confirmed: true` in the `document_submit`
context. The element draws the dialog with the admin catalog's
`confirmDialog`; new pure helpers `pendingConfirm` and `submitSpec`, the
view's `pendingConfirm`, and the element's `dialogTexts`, `confirmSubmit`
and `closeDialog` for a host's swap. It cannot be declared with
`submit_while_pending false`. ADR 0014 (#191).

### Fixed: an editable document's pending status no longer logs a missing `%{count}` binding

`pending_status` (and the library's "%{count} to review") is now translated
with `%{count}` bound to itself, as a save bar's status is, so a Gettext
translator logs nothing and the element still fills in the count (#199).

### Added: a flow's progress in the top bar, with a back link, and a "Step N of M" eyebrow (admin catalog 3.29.0)

`flow_progress` takes `placement :top_bar`: the flow progress is drawn in a
bar above the page's header instead of first in the body, after an optional
`back_link "Back to records", href: "/records"` (`page:` and `live:` as on a
breadcrumb `crumb`). `step_eyebrow true` puts "Step N of M" over the page's
title, N the current step's number and M the steps not skipped on this
visit; the words are the library's and sit at `/flow/eyebrow`, re-sent with
`/flow` when the page values change. On the wire the entityPage gains
`topBar` (`{progress, back?}`, the flowProgress component then not among its
children) and `eyebrow` (bound to `/flow/eyebrow`). The stock element draws
the bar (`data-a2ui-top-bar`) and the eyebrow (`data-a2ui-eyebrow`) on the
plain heading and a declared header; `topBarModel()` and `headerModel().eyebrow`
give an override the same, for a host whose layout owns the top bar. A
`back_link` needs `placement :top_bar` and an address (compile-verified).
Additive under the same catalog id (#197).

### Added: `argument` names an action argument and its items' keys (admin catalog 3.28.0)

A `field` override must name a field of the resource, so an action argument
was drawn with its humanized name. An `argument` entity gives it a `label`,
`help` and `placeholder`, and `column` entities inside it do the same for
the keys of a list-of-maps argument's items:

```elixir
argument :lines do
  column :site_id, label: "Site"
  column :price, label: "Price", placeholder: "0.00"
end
```

The label applies wherever the surface draws the argument as an input: an
editable document's value and rows column headers, a form field, a prompt
field, a report or chart param, and the "field: message" line of an error
not shown at an input. An editable document's field and column meta carry
`help` (the value's and the header's tooltip) and `placeholder` (instead of
the label in brackets) when declared (admin catalog 3.28.0); a form's text
field carries the `placeholder`. All three are translated in the metadata
domain and extracted by `mix ash_a2ui.gettext.extract_metadata`. The
verifiers check that each names an argument of the resource's actions, once,
that no name is both a `field` and an `argument`, and that each `column` is
a key of the argument's items (#196).

### Added: file icons for table columns (admin catalog 3.27.0)

`AshA2ui.Column.icons/0` gains `:file`, `:file_pdf`, `:file_doc` (a
word-processing document) and `:file_image`, and the stock data grid draws
them. A column already picks its icon per row from a field's value, so a
list of files marks each one by its kind:

```elixir
column :file_name do
  icon :file_kind
  icon_names pdf: :file_pdf, docx: :file_doc, png: :file_image, other: :file
end
```

Unknown names still fail to compile. Admin catalog 3.27.0 lists the new
names in the dataGrid column icon vocabulary (#198).

### Added: `EditableDocument.pending_error_at/2` decodes a pending key

The inverse of the `pending_argument` keys: `pending_error_at("lines.1.price",
action)` is `[field: :price, path: [:lines, 1]]`, and a field's key is
`[field: :starts_on]`. Names are matched against the action's inputs and a
rows argument's item fields, so nothing sent becomes an atom; a name that is
none of them stays a string. An action refusing while values wait uses it
instead of parsing the format itself (#188).

### Added: an editable document tells its action which values still wait for review (admin catalog 3.25.0)

`editable_document` takes `pending_argument :pending`: on every submit the
named list argument of the action receives the values the submitted drafts
still hold as filled or missing, a field by name (`"starts_on"`) and a rows
cell as `"lines.1.price"` (the row by its position among the rows
submitted, the path the action's own errors use). Only declared fields and
columns are read; a value the source filled stays pending when the draft
leaves it out or gives no known state. The action is the authority: it
refuses a non-empty list, at each value. `submit_while_pending false`
disables the submit while any value waits (`submitWhilePending: false`
on `editableDocument`, admin catalog 3.25.0, sent only when declared) and
requires `pending_argument`. New pure helper `submitBlocked`, and the view's
`submitDisabled`, for a host's swap. ADR 0013.

### Added: an editable document value can be a choice of records (admin catalog 3.24.0)

A `record_choice` entity, inside `editable_document` for a field or inside
`rows` for a column, makes a value one record the person picks: the options
are a read of `resource` through `read_action` (the primary read by
default) run as the actor and tenant, labelled by `option_label` and
submitted as `option_value` (the primary key by default). With
`option_search` the person searches them by text: the `option_search`
action, with `"document"` in its context, writes the options to
`/document/<name>/choices/<key>`. A picked value is drafted with its
`value` beside its label, and `document_check` and `document_submit` read
it again as the actor: a record the actor cannot read is never offered and
is refused at the value on submit. A starting value the actor cannot read
starts as no value. A document without record choices carries none of the
new keys. The option reads behind searchable selects, scoped prompt fields
and record choices are now one module (`AshA2ui.OptionReads`).

### Added: `flow_progress`, a surface's place in a flow of pages (admin catalog 3.23.0)

A flow whose steps are whole pages, each its own surface, can show where a
page sits. `flow_progress` declares the steps in order (`flow_step`, with a
label translated in the metadata domain) and the one this surface is
(`current`). Steps before it are done and steps after it are todo. A step
with `skip_when_page` is skipped while the host page value it names
(`/page/<key>`) is set, so one visit can leave out a step another needs.

The data model carries `/flow/steps`: `{name, label, state, stateLabel,
number?}` per step, `state` one of `done`, `current`, `todo` or `skipped`,
`number` counting the steps not skipped. `AshA2ui.LiveRenderer` re-sends
`/flow` with `/page` when the page values change. The admin catalog's new
`flowProgress` component, first in the entityPage body, binds it; the stock
element draws a nav over an ordered list with the current step marked
`aria-current="step"`, and a host catalog can redraw it as its own stepper.
The basic catalog draws none. Additive under the same catalog id.

### Added: `update_action_when`, a detail card's records saved through different update actions

`editable` on a `:detail` card takes `update_action_when`, pairs of a
boolean field of the record and an update action. On a record where a
pair's field holds (the first that does), the card offers editing whatever
`visible` says and `save_changes` runs that pair's action, casting the
values against it. Only the editable fields that action accepts open as
inputs on that record (`_editable_<card>_<field>`); a save naming another
is refused and nothing is written. The verifier refuses it on a table, a
field the resource does not have, an action that is not an update, and an
action that accepts none of the editable fields.

### Added: `editable_document`, a template's values edited in place (admin catalog 3.22.0)

A template's text with the values of an action's inputs edited where they
sit, before anything is saved. The host's `source` returns the blocks (a
title, headings, paragraphs whose `{field}` placeholders name the declared
`fields`, a rows table, page breaks), the values to start from, which of
them it filled in and from where, and the action's other `inputs`. Each
value is filled (to review), missing (to fill: the system did not find it),
reviewed, typed or empty; confirming a waiting value reviews it and moves
focus to the next one. A `rows` entity is a table
of unsaved rows filling an `{:array, _}` input, removable (and addable with
`add_label`), with a `total` the server works out.

Drafts live at `/ui/document/<name>` (kept across a whole-model refresh).
The browser never parses: a kept value sends `document_check` (quiet), and
the server parses every text by its kind (date, number, money, choice, list,
text, from the input's Ash type or `kinds`) and writes the messages and
totals to `/ui/document_check/<name>`. `document_submit` parses again, adds
the source's `inputs` and runs the create or generic action as the actor;
its errors land on their values. The admin catalog's `editableDocument`
draws it, with pure helpers exported for a host's swap. ADR 0012.

### Fixed: a grouped list's labels are extracted

`AshA2ui.Sections.expand_static/1` expands a set grouped by its own rows
(`from_rows? true`) to one group with no value, so
`mix ash_a2ui.gettext.extract_metadata` walks the table's columns, actions
and prompts again; it expanded to no table, and a host's catalog lost them.

### Added: lists grouped by their own rows (`sections ... from_rows? true`)

A source-less `sections` block with `from_rows? true` groups a list by the
distinct non-nil values of `scope_by` (a public attribute) among the rows
the table's `read_action` returns as the actor: one expanded table per
value, ascending, each headed by a Row of its heading and its total
(`/_lane_total_<group>`, rewritten on every refresh). Values that sanitize
alike get `_2`, `_3`, ... A Select page or bulk run naming a group whose
rows are all gone empties it on the page instead of failing as an unknown
table. It takes `select_context` and `bulk_actions` (per group); `context_filter`, `require_context`, `display :board`, `values`,
`labels`, swimlanes and a source's options are refused at compile time. No
dynamic-spec vocabulary (the importer rejects it).

### Added: a bulk action may prompt once for the whole run

A bulk action whose `action` entity declares `prompt_fields` is a Modal on
the toolbar instead of a plain button: its trigger sends `prompt` with
`"bulk": true` (the fields open empty), its Confirm sends `bulk_invoke`
with `"values"`, and every selected record's call gets the same cast
values. A field scoped per row (`prompt_options`) is refused on a bulk
action. The catalogs' prompt Modal settles on `bulk_invoke` as it does on
`invoke`.

### Changed: a record a bulk run's policies forbid counts as refused

A record whose action returns `Ash.Error.Forbidden` during a bulk run now
counts in `refused` (it counted in `failed`) and is still listed in
`errors` with its message, so a refusal is reported, not only counted.

### Changed: `hooks.js` no longer lists `AshA2uiTour`

A bundler resolves every literal `import()` in `priv/js/hooks.js` at build
time, lazy or not, so the `AshA2uiTour` entry made Driver.js, an optional
peer dependency, a build requirement of every host that imports `hooks.js`.
The entry is gone; a host that plays tours imports `AshA2uiTour` from
`priv/js/ash_a2ui_tour.js` and registers it. `test/js_hooks_test.exs` now
fails when a `hooks.js` entry loads an optional peer dependency.

### Added: `query_in_url`, a table's query state in the address

`use AshA2ui.LiveRenderer, query_in_url: true` writes a table's `/query`
state to the URL's `q` params whenever a query changes it: the preset,
filters, ranges, search, sort and page, with blank values and the derived
keys (`pageSize`, `totalCount`, `hasMore`, the visibility keys) left out.
The patch replaces the current history entry, so Back still leaves the
page, and going back to it mounts it with the query it was left with (the
mount already read `?q[...]`). Off by default: a LiveView that does not set
it keeps its address as before.

### Added: the manifest's `anchors`, and a query's `card`

`AshA2ui.Manifest` lists, under a new `anchors` key, what a person can do to
a table besides its row actions, forms and search: its row's primary action,
a "+N more" tag that reveals its values, a sortable header, the pager, a
preset tab, a declared card, and browser history over its query. Each has an
id unique on the surface (`"<table>.<kind>[.<name>]"`), a `kind`
(`Manifest.anchor_kinds/0`), who draws it (`:catalog`, `:host`, `:browser`),
the selector that finds it, and the data-model path it changes. Additive
within version 3: the version, every other manifest key and every surface's
payload are unchanged (`test/ash_a2ui/manifest_anchors_test.exs` pins them
for every test surface and both catalogs).

The admin catalog marks what the anchors find: `data-a2ui-sort` on a
sortable header's button, `data-a2ui-pager` on the pager and
`data-a2ui-page` on its Previous and Next controls (a `display: contents`
wrapper), and `data-a2ui-reveal` on a "+N more" tag whose column lists its
values (`more_values`). That tag is now a button: a click, or Enter or
Space, shows the values in a list under the line (`data-a2ui-revealed`) and
hides it again, without selecting the row. Nothing changes on screen until
it is clicked.

A query may declare `card` entities (`AshA2ui.Card`): a summary card the
page draws over the table, naming the filter values it selects. Neither
catalog draws one (the page does, marked `data-a2ui-card`), and the encoder
emits nothing for it. Presets of a query whose page selects them itself
(`preset_picker false`) are tab anchors the page marks `data-a2ui-tab`.

### Fixed: the numbers of a `helpArticle`'s steps

A step was a flex container, which is no list item, and a host's list reset
(Tailwind's preflight) reaches the light-DOM article, so the steps drew no
numbers. The list is `list-style: decimal` and a step `display: list-item`. The
catalog and its version are unchanged.

### Added: a tour player on manifest anchors (Driver.js)

`priv/js/ash_a2ui_tour.js` plays a tour of one surface with Driver.js (MIT,
pinned at 1.4.0, a peer dependency the host installs). It resolves each step's
anchor (a manifest locator selector, its `shadow` flag, optionally on a table
row) to an element, including inside nested shadow roots, and gives Driver.js
the element. An anchor that matches nothing or several elements stops the
tour with a visible message marked `data-a2ui-tour-error`; no step is
skipped. Driver.js options pass through. A host imports the `AshA2uiTour`
hook from `ash_a2ui_tour.js`, registers it and pushes `"a2ui:tour"`; see the
README, Tours.
Additive and lazy: nothing existing imports the module, and the catalogs and
their version are unchanged.

### Added: `helpArticle` in the admin catalog (3.21.0)

A help article: the steps of one task, in order. Its props are `title`, an
optional `goal`, `steps` (each with a `number`, an optional `actor`, its
`text` as paragraphs of runs, a run `strong` where it names a control, its
`figures` with `src`, `alt`, `width`, `height` and an optional `caption`,
and its `notes` of kind `info`, `tip` or `warning` with their `text` and an
optional `label`), an optional `outcome`, an optional `proof` line and an
optional `showMe` (`{label, action}`). The definition refuses a figure
without alt text, a step without a number and a note of another kind.

The Lit renderer draws an article over an ordered list (each item keeps its
number), each figure as a `figure` with its `figcaption`, and each note as
an aside marked with its kind. It draws no words of its own: every word is
the server's, in the reader's language. `showMe` draws a button that carries
`data-a2ui-action=<action name>`; a click sends its action as the ash_a2ui
catalog's `ashAction` and does nothing else.

The encoder does not emit it. Additive under the same catalog id: no
existing component, prop or function changes.

### Added: a table search names the control that applies it (admin catalog 3.20.0)

Typing in a query's search box applies nothing by itself: the query's Apply
button applies it, or, on an `apply_on_change` query, a pause in typing.
`AshA2ui.Manifest` now says which: a table's `search` gains
`apply_selector`, `~s([data-a2ui-apply="<query path>"])`, or `nil` on an
`apply_on_change` query. `locators` gains `apply`.

Additive in the catalogs, under the same catalog id: both mark a query's
Apply button with `data-a2ui-apply`, its value the query's data-model path.
A host that draws its own query controls adds the same attribute.

### Added: the shell's `here` group (`AshA2ui.Shell`)

A host's `entries/1` may return `here: %{title: String.t(), surfaces: [...]}`
beside `commands` and `surfaces`: surfaces it offers for where the person
is, under a heading it names and translates. The palette lists them first
(after the launcher row when the input is empty), as one group, and typed
text filters them with the rest. The launcher and slash lines do not change.
With no `here`, or none in it, there is no group, not an empty one.
`AshA2ui.Shell.Component` gives the group's heading the DOM id `<id>-here`
and `data-shell-section="here"`. Additive: a host that returns only
`commands` and `surfaces` gets the same rows as before. No catalog or wire
change.

### Added: a report deep link (`?report[<report>][<param>]=<value>`)

`AshA2ui.LiveRenderer` reads `?report[<report>][<param>]=<value>` on the
connected mount. Once the main surface is built, each report the surface
declares that the URL names has those of its declared params filled in
(`/report/<report>/params/<param>`) and is run through the action handler,
as a Run click with those values: the same param allowlist, the same cast
against the action's arguments, as the actor. Unknown reports and params
and blank values are dropped. A URL without `report` params builds the same
surface as before. No catalog or wire change.

### Changed: `AshA2ui.Manifest` format 3 names forms, steps, the page header, sections, search and primary actions (admin catalog 3.19.0)

The manifest's `version` is now 3. Format 3 adds keys and changes none of
format 2's: a reader that checks `version == 2` must accept 3, and a reader
that ignores unknown keys needs nothing else.

- `forms`: the surface's create and edit forms, each with its action, the
  label and selector of the control that opens it and of its submit
  control, its fields (label, type, widget, required, options, selector)
  and, for a stepped form, its `steps` (title, fields, and the labels and
  selectors of Next and Back).
- `page_header` (title field, actions with their label, action or link and
  selector, and the primary one) and `sections` (one per `section_nav`
  entry: label, selector and the fields it shows), on the admin catalog.
- A table's `search` (fields, label, selector) and `primary_action`
  (label, `label_from`, `labels`, `select_context`, selector; admin
  catalog).
- A prompt field's `selector`.
- `locators`: every attribute the catalog draws, with `shadow` saying
  whether its elements sit in a shadow root (neither catalog does).

Additive in the catalogs, under the same catalog id: both mark form,
prompt and search inputs with `data-a2ui-field` (the path they bind),
wizard steps and their Next and Back buttons with `data-a2ui-step`, and the
create, View, Edit and submit controls with `data-a2ui-action`; the admin
grid marks its inline primary action with `data-a2ui-primary-action`, and
the record page marks each section with `data-a2ui-section`. Existing
attributes keep their names and placement. A host that draws its own grid,
page or inputs adds the same attributes.

### Added: the grid's English chrome in the reader's language (admin catalog 3.18.0)

Additive, under the same catalog id.

- The data grid's confirmation dialog and prompt dialog drew an English
  "Cancel" whatever the locale, beside a translated title and confirm
  button. A destructive `rowActions` entry now carries `confirmCancelLabel`
  and a prompt carries `cancelLabel`, both translated; a renderer that
  ignores them says "Cancel", as in 3.17.
- The row actions column's accessible name was an English "Actions" for
  every reader. A `dataGrid` with row actions now carries `actionsLabel`,
  translated; without it the renderer says "Actions".

### Fixed: two cards of one record save under an optimistic lock

- `save_changes` saves the cards of one record one after another, each from
  the row the save before it left. Every card's record was read before the
  first write, so an update action carrying `optimistic_lock` refused the
  second card's save of the same record as stale, and the whole save rolled
  back.

### Added: a save bar that counts the fields reviewed (admin catalog 3.17.0)

Additive, under the same catalog id.

- `save_bar`'s `status_reviewed` and `status_reviewed_one` (translated, with
  `%{count}`): a second tag, after `status`, counting the fields under
  review a person reviewed. A field counts while its review state is
  `"reviewed"` and, with `edit_reviews`, while a waiting field holds an
  unsaved change (saving it reviews it). The table rows the bar counts
  (3.16) count too, once nothing on them waits and a review is reviewed:
  the record's `_review_rows` gains `"reviewed"`. The tag shows while the
  review is open (a field on the bar's record, or a row, still waits) and
  at least one is reviewed.
- The admin catalog's `saveBar` gains the optional `statusReviewed` and
  `statusReviewedOne`. The JS module exports `reviewCounts` (waiting,
  reviewed, and whether the review is open), and `saveBarState` also
  returns `reviewed` and `statusReviewed`, for a host's swap. The stock bar
  draws the tag in the success tone. A renderer that ignores it draws the
  bar as in 3.16.

### Added: a save bar counts the table rows still waiting (admin catalog 3.16.0)

Additive, under the same catalog id.

- A `save_bar` counted only its context's `:detail` review fields, so a
  table's rows still waiting for review (a `review` column, 3.3; a row's
  ✓, 3.9; `pairs` items, 3.10) never kept it up: checking every field made
  the bar go while a `review_summary` still counted lines. The bar now
  counts them too, the rows a `review_summary` counts (tables filtered by
  the context alone), each once.
- The server counts them in the same walk and the same read as the review
  summary (`AshA2ui.ReviewSummary.data/4`) and puts them on the bar's
  record at `_review_rows` (`AshA2ui.SaveBar.rows_key/0`),
  `%{"waiting" => n}`, refreshed with the record, so a row's ✓ counts down.
- In the browser, `waitingReviews` adds them (`rowsWaiting`): the bar
  shows while they wait (`show_while_waiting`), its `status` counts them,
  Save opens the `confirm`, and `then_when_clear` waits for them.

### Fixed: a blank body child holds no gap in the record page

Renderer only; the wire is unchanged.

- The stock `entityPage` draws only the body children that have something
  to show (`shownChildren/1`). A blank child is not drawn: a `Column` with
  no children, or one whose `Text`s are all empty, such as the
  `action_result_panel` until a generic action returns text. Drawn, it was
  a zero-height item that still held a gap (`--am-space-xl`) in the page's
  column, after the last section. It is drawn as soon as one of its Texts
  has words, and goes again when they empty: the page watches the paths
  those Texts are bound to.
- A host swap that draws the body itself filters through
  `shownChildren(props)` to get the same.

### Fixed: a document viewer's fit follows its scroll area

- `documentViewer` fits the widest page to its scroll area's usable width
  (`clientWidth` less its padding) and re-fits when that width changes. It
  watches the scroll area, not its own box, so a vertical scrollbar
  appearing as the pages draw (scrollbars always shown) re-fits, and the
  pages never reach under it with a sideways scrollbar. A scrollbar the
  wider fit would bring back keeps the narrower fit.
- A fitted page is drawn in whole CSS pixels, 1px short of the usable
  width (`fittedWidth(usable)`), because `clientWidth` is rounded and the
  area's real width on a 2x screen can be a fraction below it. At the fit
  zoom the scroll area takes `overflow-x: hidden`, so a rounding difference
  never draws a sideways scrollbar; a zoom the person chose scrolls both
  ways.
- Only the fit zoom follows the width: a zoom the person chose keeps its
  scale on a resize until they zoom again.
- `usableWidth(area)` and `fittedWidth(usable)` are exported for tests and swaps.

### Added: values recalculated from unsaved changes (admin catalog 3.15.0)

Additive, under the same catalog id.

- A field's `recalculate true`: on `:detail` cards whose context has an
  editable card, the value follows a person's unsaved changes before Save.
  The new `preview_changes` action (quiet) runs each card's
  `update_action` with the changes, as `save_changes` would, reads the
  recalculated fields with the record, and rolls the transaction back:
  nothing is written, no notification is sent. The result goes to
  `/ui/preview/<context>/<field>` (`{value, steps?}`); no change, a record
  that does not offer editing or a refused update writes an empty preview.
  A save clears it. The verifier requires a context with an editable card,
  a field that is not itself editable, and a data layer with transactions.
- The admin catalog's `fieldDisplay` gains the optional `preview` binding
  and the `saveBar` the optional `preview` envelope, sent whenever
  `/ui/edits` changes (to empty too). Discard clears `/ui/preview`; a
  whole-model refresh keeps it while it keeps `/ui/edits`. The JS module
  exports `previewedProps` (a fieldDisplay's props as it draws them),
  `previewEntry`, `previewSpec`, `editsKey` and `PREVIEW_PATH`, for a host's
  swap; the stock saveBar's `sendPreview` runs from its `updated`.
- See [ADR 0011](docs/adr/0011-values-recalculated-from-unsaved-changes.md).

### Added: a save bar shown for the whole review (admin catalog 3.14.0)

Additive, under the same catalog id.

- `save_bar`'s `show_while_waiting` (`true`, or a field of the bar's record
  that must be `true`): the bar also shows while fields under review still
  wait, before anything changed, with `message_waiting`, the `status` tag
  and Save. Discard shows only while a change waits. The record's field is
  read with the bar's record and verified at compile time.
- With no change, Save opens the `confirm` while fields wait. Its save
  choice sends nothing and closes the dialog; its `then` choice runs the
  `then_action` alone. Once nothing waits and nothing changed, the bar goes.
- The admin catalog's `saveBar` gains the optional `showWhileWaiting`. The
  JS module exports `saveBarState` (what the bar draws: shown, counts,
  message, status, whether it offers Discard), `showsWhileWaiting` and
  `choiceSends`, for a host's swap. `saveDecision` answers `"none"` when
  there is no change and no dialog to open.

### Added: whether a document pane is drawn, for the page around it

- `AshA2ui.LiveRenderer` assigns `:ash_a2ui_document_shown`
  (`%{"<pane>" => true}`): the panes open in the address *with a document to
  draw*. `:ash_a2ui_document_state` still follows the address alone, so an
  old or shared link holds a pane open on a record with no document; a page
  whose layout follows the pane reads the new assign. It follows the address
  until the surface has built, then drops a pane whose record arrives with
  `_document_<name>` nil (the bootstrap, a refresh, a context change, an
  action that re-sends the record).

### Added: seams for browser tests and static pages

All additive.

- The hook container carries `data-a2ui-pending="true"` while an `ashAction`
  call is unanswered (cleared on success, error and timeout).
- The admin grid's cells carry `data-a2ui-column="<field>"`, and
  `AshA2ui.Manifest` declares the attribute (`attributes.column`) and gives
  each list table a `row_frame` naming the element that frames a row and
  whether only the visible one counts.
- `AshA2ui.LiveRenderer` takes a page with no Spark `:ui`: with a
  `:surface_fn`, `:ui` may be omitted or any value that is not a Spark
  module.
- A message the browser cannot apply shows a `role="alert"` element with
  `data-a2ui-error` in the hook container instead of leaving a blank
  surface.

### Added: find a record by a business reference

`AshA2ui.Shell.Search.find(term, entries, read_opts)` looks a typed term up
across the surfaces a person may search: the term is cast to each listed
field's type, each surface is one authorized read as the actor, and a
surface whose read failed is reported in `failed` rather than as no match.
Hosts list the entries in the new optional `AshA2ui.Shell.Host.searchable/1`
callback. Existing hosts need no change.

### Breaking: A2UI 1.0 only

ash_a2ui now speaks A2UI protocol 1.0 and nothing else. Support for v0.9.1,
the per-surface version switch and every layer that adapted between the two
are removed. There is no deprecation path. Surfaces keep their DSL; what
changes is the wire format and the way a host wires the renderer.

**Removed**

- The `spec_version` DSL option, `spec_version:` on `AshA2ui.Dynamic.resolve/2`,
  `AshA2ui.Info.build_surface/2` and `AshA2ui.ActionHandler.handle/3`, and
  `AshA2ui.Info.encoder`. There is one encoder, `AshA2ui.Encoder`;
  `AshA2ui.Encoder.V0_9_1` and `AshA2ui.Encoder.V1_0` are gone, as is the
  `AshA2ui.Encoder` behaviour.
- The AG-UI transport: `AshA2ui.AgUi`, `usage-rules/ag-ui.md` and the
  CopilotKit wiring documentation. A2UI over AG-UI/CopilotKit carried v0.9
  payloads only.
- The v0.9.1 vendored schemas (`priv/a2ui/v0_9_1/`), the JS adapter
  `priv/js/ash_a2ui_messages.js`, `AshA2ui.Encoder.V1_0.call_function/3`
  (use `AshA2ui.Encoder.call_renderer_function/4`) and
  `AshA2ui.LiveRenderer.handle_function_response` (use the
  `:on_function_response` option).
- `actionResponse`, `wantResponse`, `actionId`, the `callFunction` and
  `functionResponse` messages, `surfaceProperties` and `theme` (and the
  `surface_properties:` build option). 1.0 removed them.
- The reserved data-model paths `/ui/response`, `/ui/action_result` and
  `/ui/action_result_text`.
- `ex_json_schema` (test only). The suite validates with JSV, a JSON Schema
  draft 2020-12 validator.

**Changed on the wire**

- The version string is `"1.0"` on every message (`"v0.9.1"` and `"v1.0"`
  are invalid).
- A surface is one inline `createSurface` carrying `components` and
  `dataModel`; `AshA2ui.Info.build_surface/2` returns a one-element list.
  `updateDataModel` always carries `value` (`null` deletes).
- Bindings are `{"@path": ...}`, function calls `{"@call": ..., "args": ...}`,
  and the component envelope keys are `@accessibility`, `@checks`,
  `@catalogId` and `@metadata`. Headings are Markdown `Text`.
- Every server-handled control is an `ashAction` function call against the
  ash_a2ui catalog. The renderer sends a `callAgentFunction`; the handler
  answers with an `agentFunctionResponse` (last in the reply) carrying the
  same `functionCallId`. A plain `action` event is refused: nothing runs,
  and `/ui/feedback` gets an `UNKNOWN_FUNCTION` error. The encoder never
  emitted one, and the hook no longer sends one (`actionMessage` is gone
  from `ash_a2ui_protocol.js`; `actionSpec`/`dispatchActionSpec` read and
  send `ashAction` calls only).
- Outcomes live in one map at `/ui/feedback`:
  `{kind, message, code, functionCallId, result, resultText}`, always written
  whole. `kind` is `""` when idle (it was `null`).
- The shipped hook writes a pending `/ui/feedback` the moment an `ashAction`
  call goes out, except for the quiet actions
  (`AshA2ui.ActionHandler.quiet_actions/0`: reads, searches, picker and
  panel steps), which the handler also leaves untouched unless they fail
  and answers with an empty `value`. A call unanswered after
  `actionTimeoutMs` shows a slow notice that stays pending
  (`code: "TIMEOUT"`), so busy controls stay busy until the real outcome.
  The pending and slow words come from `/ui/feedback_text`, which the
  server writes in the surface's language (new msgids "Working…" and
  "This is taking longer than usual. Still working…").
- The CSV export is a `callRendererFunction` calling `downloadFile`; the
  renderer answers with a `rendererFunctionResponse`.
- The ash_a2ui catalog is a 1.0 catalog definition (`@call` keys,
  `allowedCallers`, `protocolVersion`); the admin catalog is declared the
  same way, and its surfaces mix basic components in with `@catalogId`.
- The catalog ids move to the package's home:
  `https://github.com/lukegalea/ash_a2ui/catalogs/ash_a2ui/v1` and
  `https://github.com/lukegalea/ash_a2ui/catalogs/admin/v2`. A catalog id
  names its contract's major version.
- The admin catalog contract is 2.0.0
  (`AshA2ui.Experience.admin_catalog_version/0`) and includes 1.13 (plain
  links), 1.14 (grouped list rows and section notes), 1.15 (document rows
  and table footers), 1.16 (card rows), 1.17 (step fields) and 1.18 (table
  card headers), all below.
  Its version and changelog live under `metadata.extensions.ash_a2ui`, the
  prefixed extension key the 1.0 spec asks for. It declares `filterPicker`,
  the query filter picker admin surfaces emit, and the `more` tag's
  `textPath`, `captionPath` and `labelPath`; it includes everything 1.12 and
  earlier added.
- Component ids that could collide are renamed: a table cell's own `Row` is
  `table_cell_<field>_row` (its caption and value keep
  `table_cell_<field>_label` and `_value`), and a calendar's granularity
  switch Buttons are `calendar_granularity_<size>_button`. Every surface's
  ids are unique, which the 1.0 renderer enforces.
- The vendored specification is now upstream `a2ui-project/a2ui` at a pinned
  commit (`priv/a2ui/v1_0/NOTES.md`), under `priv/a2ui/v1_0/json/` with the
  basic catalog at `catalogs/basic/v1/catalog.json`.

**Migrating a host app**

1. Delete every `spec_version "..."` line from your `a2ui` blocks and every
   `spec_version:` option from your calls. Nothing replaces them.
2. If you pattern-match on messages, expect one `createSurface` instead of
   three messages, `"version" => "1.0"`, and `{"@path": ...}` bindings.
3. If you read `/ui/response`, `/ui/action_result` or
   `/ui/action_result_text`, read `/ui/feedback` (`message`, `result`,
   `resultText`).
4. In a hand-written LiveView or controller, hand every renderer message to
   `AshA2ui.ActionHandler.handle/3` and push all the returned messages back,
   for `{:ok, _}` and `{:error, _}` alike. Replace the `"a2ui:action"` and
   `"a2ui:function_response"` LiveView events with the single
   `"a2ui:message"` event. `AshA2ui.LiveRenderer` already does this.
5. In `assets/js/app.js`, import from the `@a2ui/lit` and `@a2ui/web_core`
   root entry points (`import "@a2ui/lit"`,
   `import {Catalog, MessageProcessor} from "@a2ui/web_core"`,
   `import {basicCatalog} from "@a2ui/web_core/catalogs/basic/v1"`), drop the
   `/v0_9` imports, and pass `Catalog` to `configureAshA2ui`. The
   `"ash-a2ui:action-response"` DOM event's `actionId` field is now
   `functionCallId`. Host-registered renderer functions move into a catalog
   of their own.
6. Use an `@a2ui/lit` / `@a2ui/web_core` release that implements the pinned
   specification text (the `@`-prefixed envelope keys, required
   `TextField.value`, agent-function routing). Published 0.15.0 predates
   them and drops a surface that carries an `@`-prefixed key. See
   [The A2UI 1.0 wire contract](documentation/topics/a2ui-1-0.md).
7. If you used the AG-UI transport, serve surfaces over your own endpoint
   with `AshA2ui.Info.build_surface/2` and `AshA2ui.ActionHandler.handle/3`
   (see Rendering Clients).

### Breaking: admin catalog 3.0.0

**An admin surface's inputs are the admin catalog's accessible ones.** The
admin catalog renders TextField, CheckBox, ChoicePicker and DateTimeInput
itself (a real `<label>`, the field's error beside the control, the aria
wiring) and the Modal that closes a prompt on its outcome. Admin catalog
2.0.0 did not declare them, and the encoder gave them the basic catalog's
`@catalogId`, so a renderer that honours `@catalogId` drew the basic
elements and the admin ones were unreachable.

- The admin catalog declares those five kinds, with the basic catalog's
  definitions unchanged (`AshA2ui.Experience.admin_basic_kinds/0`,
  `ADMIN_BASIC_KINDS` in `ash_admin_catalog.js`). On an admin surface they
  carry no `@catalogId` and resolve from the admin catalog. Every other
  basic kind (Text, Button, Row, Column, Card, List, ...) still carries the
  basic catalog's id and renders from the basic catalog.
- A function call names the catalog of its function when that is not the
  surface's: a basic function inside an admin-owned input still carries the
  basic catalog's `catalogId` (`AshA2ui.Encoder.with_catalog/2`).
- A renderer of 2.0.0 does not have those kinds in the admin catalog, so
  the contract is 3.0.0 and the id moves to
  `https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3`. There is no
  alias for the 2.0.0 id. A renderer that lists only the 2.0.0 id in
  `supportedCatalogIds` gets basic surfaces from
  `AshA2ui.Experience.catalog_for/1`.
- `openSurface` states `allowedCallers: "rendererOnly"` (the default).

**Migrating a host app**: a catalog built with `createAshAdminCatalog`
carries the new id and registers the five kinds by itself; update the
dependency. Replace the 2.0.0 id wherever the host writes it out
(`supportedCatalogIds`, stored payloads, test fixtures), or read it from
`AshA2ui.Experience.admin_catalog_id/0` and `catalog.id`.

### Features

- **Editing a related record's values in place.** A detail field's `edit`
  may name `[relationship, attribute]`: an attribute of the record a
  `belongs_to` or `has_one` leads to (a contract's renewal term). Its input
  starts from, and is typed by, the related attribute; a save sends it to
  the card's update action as the relationship's argument, a map holding
  the related record's primary key, so `manage_relationship` updates the
  related record through its own action. The related record's errors are
  shown at the field's input. The verifier checks the relationship, the
  attribute and the argument. Nothing changes on the wire.
- **A row action can ask for confirmation** (admin catalog 3.13.0). An
  `action` entity's `confirm :destructive` makes the admin grid confirm a
  row action through its ConfirmDialog before invoking it, as it does for
  a destroy, so an update with a drastic effect (deactivating a person)
  is asked about first. The manifest reports it as `confirm:
  :destructive` with the action's label as `confirm_label`. The dialog's
  heading and body now come from the server, translated, as the entry's
  `confirmTitle` and `confirmBody`, instead of the renderer's own English;
  only a destroy says "This action cannot be undone." Row actions only,
  and refused with `prompt_fields`, whose prompt is the confirmation.
  Additive: an existing surface's payload gains `confirmTitle` and
  `confirmBody` on its destroy entries and nothing else.

- **Editing a record in place, saved by a save bar** (admin catalog 3.11.0,
  ADR 0010). `editable` now goes on a `:detail` card too, with `visible`
  gating it per record; a field's new `edit` option names the attribute
  behind a display calculation. Choosing or focusing an editable value opens
  its input (text, number, date or a choice, from the attribute's type);
  Enter or leaving it keeps a change, Escape drops it. Changes wait on the
  client at `/ui/edits` (kept across a refresh of the whole data model)
  until the new `save_bar` entity's Save sends `save_changes`: each card's
  update action runs on its record, re-read as the actor, with only its
  changed fields, all in one transaction. A refusal saves nothing, keeps the
  changes and writes each field's message to `/ui/edit_errors`. The bar
  counts the context's `review` fields still waiting; its `confirm` asks
  before a save while any wait, and its second choice runs a declared
  `then_action` on the bar's record in the same transaction. The catalog
  adds `edit`, `editValue`, `editVisible`, `editDraft` and `editError` to
  `fieldDisplay` and a `saveBar` component; the JS module exports the draft
  and count helpers (`writeDraft`, `discardEdits`, `editCount`,
  `waitingReviews`, `confirmTexts`, `saveDecision`) for host swaps.
  Additive: the catalogId is unchanged, and a renderer that ignores `edit`
  draws the card read-only.

- **Hidden fields: a forbidden value renders masked, never empty**
  (admin catalog 3.12.0). A field the actor's field policies forbid
  (`%Ash.ForbiddenField{}`) used to serialize as `null`, which read as
  "known and empty". Table rows, `:detail` cards and the view panel now
  draw `AshA2ui.Masked.text/1` ("Hidden", translated) and carry the
  reason at the reserved `_masked/<field>` key; nothing from the struct
  (never `original_value`) reaches the wire. A `source` field is masked
  when any step of its walk is forbidden. The `/form` edit buffer keeps
  `null` (submitting unchanged must not write the masked word into the
  column) and CSV exports keep the empty cell. Secondary text (badges,
  detail help, canvas record labels, diagram markers — initials `"?"`)
  draws the masked word too. The admin catalog's `fieldDisplay` and each
  dataGrid column gain an optional `masked` binding to the reason, the
  stock renderer marks the drawn value `data-a2ui-masked` with the reason
  as its title and accessible description (and does not offer it for
  editing in place), and the binding is emitted
  only for fields a field policy covers, so surfaces over resources
  without field policies are byte-for-byte unchanged.

- **Pair reviews: a review and a button per item of a `pairs` field**
  (admin catalog 3.10.0). An item of a `pairs` field may carry its own
  `review` (`AshA2ui.Review`'s shape), a `key` (its address in the record)
  and `action` (whether it offers the field's action). Each row carries
  the normalized items at `_pairs_<field>` (`AshA2ui.Pairs`), bound by the
  dataGrid column's `items`. A `field_action` on a `pairs` field is a
  button per item (the column's `pairAction`, shaped like 3.9's `action`):
  the renderer adds the item's key to the context as `item`, and the
  server re-reads the row through the table's scoped read, refuses it
  unless the record (`field_action_visible`) and the item both offer the
  action, and runs it with the key as its `:item` argument. A pairs
  field's action must declare `:item` and is drawn in tables only; both
  are checked at compile time. A `review_summary` counts each waiting item
  of such a column in a table it counts. The stock dataGrid draws the
  items with their reviews and buttons; a host swap reads `pairItems(row,
  column)`, `pairActionOffered(column, item)` and sends
  `pairActionEntry(column, item)`. Additive over 3.9.0: the catalogId is
  unchanged, and a renderer that ignores `items` draws the pairs as before.

- **Row field actions, and rows in review summaries** (admin catalog
  3.9.0). A field's `field_action` may sit on a field a table draws: each
  row then carries a button beside the value (the dataGrid column's
  `action`, the same entry shape as a detail card's, and `actionVisible`,
  a row-relative `_action_<field>` gate). The `field_action` ashAction
  names the table and the field; the server re-reads the row through the
  table's own read and context filters, refuses it unless the row offers
  the action, runs the update as the actor, refreshes the tables the
  action's `refreshes` names and re-sends the records of the contexts the
  table is filtered by. An action declaring no `:field` argument (one that
  marks the whole record) now compiles and runs without the field's name,
  on a detail card too. A `review_summary` also counts each row of a table
  filtered by its context alone that still has a review field waiting,
  once, in declaration order with the cards' fields, linking to the
  table's section. The stock dataGrid draws the button after the cell's
  review; a host swap reads `cellActionOffered(row, column)` and sends
  with `onCellAction(entry, index)`. Additive over 3.8.0: the catalogId is
  unchanged.

- **A value and its document region, linked both ways** (admin catalog
  3.8.0). While a `document_pane` is shown beside the sections, pointing
  at a value that cites a region, or focusing inside it, shows the region
  linked and scrolls the viewer (never the page) to it; nothing is
  written, sent or focused, and leaving clears it. Activating a region
  scrolls the page to the value citing it and flashes it for 3 seconds,
  and from the keyboard moves focus to it. The stock `fieldDisplay` and
  `dataGrid` (each row, all its cells' regions) mark what they draw with
  `data-a2ui-region`, the review hrefs already on the wire; a swap puts
  `REGION_ATTRIBUTE` on its own elements with `regionAddresses` and
  `rowReviews`. New seams: the viewer's `linkedState(region)` (`linked` by
  default), the pane's `flashSource(element, on)` and `sideBySide()`.
  Stacked or hidden, nothing links. Additive over 3.7.0: the catalogId and
  the wire are unchanged.

- **Live links** (admin catalog 3.7.0). A page header `crumb` may declare
  `live: :navigate` (or `:patch`): on a LiveView, a plain click on it
  navigates inside the LiveView (`push_navigate` / `push_patch` semantics)
  instead of loading the page. The step carries `live` on the wire, the
  renderer puts `data-a2ui-live` on the link it draws, and the `AshA2ui`
  hook follows it through the click's composed path, so a link inside the
  surface's shadow DOM works where LiveView's `data-phx-link` cannot see
  it. A modified or middle click, another origin, a renderer that ignores
  `live` and a page without the hook follow `href` as before. A host
  `renderHeader` override reads `crumb.live` from the header model and
  puts the attribute (`LIVE_LINK_ATTRIBUTE`) on its link. Additive over
  3.6.0: the catalogId is unchanged.

- **Review summaries** (admin catalog 3.6.0). An `alert` `:detail` may
  declare `review_summary`: it counts the surface's `review` fields still
  waiting on its record (`pending` or `missing`) and links to the first one
  in declaration order, to its card's section (the `section_nav` anchor
  when listed, else the section's id), or to `fallback_href` once nothing
  waits. The record carries it at `_review_summary_<component>` (count,
  field, href, label), refreshed with every write of `/detail/<context>`
  (a field action included); the `alertBanner` binds its new `count` and
  its link to it. Additive over 3.5.0: the catalogId is unchanged.

- **Record pages the surface draws whole** (admin catalog 3.5.0). A
  surface can now declare the page around its sections:
  - `page_header`: a breadcrumb (`crumb`, whose address a host page value
    at `/page/<key>` may replace), the title, `tag` and `meta` items (text,
    tone, icon and tooltip read from a context's record) and
    `header_action` buttons: a link (`href`) or an update action of the
    record (`run`), offered while its `visible` field holds and
    `Ash.can?/3` lets the person run it. The new `page_action` ashAction
    runs it; the header's declaration is the allowlist, and the server
    re-checks the gate. The entityPage carries it as `header`.
  - `section_nav`: a sticky nav of the sections beside them, which
    scrolls a section to its line and outlines it, marks the one in view
    and goes to an `#anchor` (a link anywhere on the page, or the address
    on arrival) once the section is drawn, however long that takes. The
    entityPage carries it as `nav`.
  - `lead true` on a `:detail` draws it full width under the header, and
    `visible` gates it per record (entityPage `lead` and `leadVisible`).
  - `alert` on a `:detail` draws it as the new `alertBanner`: a title, a
    message and a link read from the record.
  - `AshA2ui.Info.build_surface/2` takes `:page` (written to `/page`) and
    `AshA2ui.LiveRenderer` a `:page_fn`, pushing a change once built.

  A field action now re-sends every detail of its card's context (its
  section notes and the page header included), not only the cards.
  Additive: the catalogId is unchanged, and renderers that ignore the new
  props draw the plain heading and the children. It is additive over 3.4.0
  (the document pane, #122).
- **Document panes: the source document beside a record** (admin catalog
  3.4.0, ADR 0002). A `document_pane` entity is bound to a context's
  `:detail` cards: its `source` names the record's document (`%{url,
  name}`), and its regions are the `boxes` of the cards' fields' `review`
  citations (fractions of the page; reviews now carry `boxes`), in their
  review states, plus any its `regions` source adds. The admin catalog
  gains `documentPane` (the surface's sections beside the document, one
  part to two, stacked when narrow, with a show/hide switch off by
  default) and `documentViewer` (the PDF drawn with pdf.js, a text layer
  per page that assistive technology reads, zoom, page navigation, and
  regions in the states pending, reviewed, selected, reviewed-selected,
  linked and empty). A review's page tag opens the pane at its region.
  Activating a region sends the new `document_region` action, the switch
  `document_pane`; both are quiet. `AshA2ui.LiveRenderer` keeps the pane
  open in the address (`?<url_param>=shown`). pdf.js is the host's
  dependency, loaded through `createAshAdminCatalog`'s new `loadPdf` only
  when a document opens (`priv/js/ash_a2ui_pdf.js` and its worker module);
  serve `pdfjs-dist/wasm/` as its `wasmUrl` to draw scanned documents.
  Additive: the catalogId is unchanged. The basic catalog leaves the pane
  out.
- **Review fields in tables** (admin catalog 3.3.0). A review field a
  table draws carries each row's review at `_review_<field>` (the same
  normalized `{state, stateLabel, page?, pageLabel?, href?, quote?}` a
  detail record carries), on the first render and on every refresh. The
  admin `dataGrid` column binds it as `review` (`{path: "_review_<field>"}`)
  and a column's subtitle as `reviewPath`; row layout fields are columns,
  so list rows and cards carry it too. The stock renderer draws it in the
  cell as on a detail card: a pending value highlighted, the state in
  words beside the page tag, a link when there is an `href`. Additive: the
  catalogId is unchanged and renderers that ignore it draw the value. The
  basic catalog is unchanged. A review field drawn in a table whose
  resource lacks the named review field no longer compiles.

- **Field actions: a button beside a detail value** (admin catalog
  3.2.0). A field's `field_action` names an update action of the record a
  `:detail` card shows; the action receives the field's name as its
  `:field` argument. `field_action_visible` names a boolean field gating it
  per record, and the `action` entity gives it its `label`, a new `icon`
  and the tables it `refreshes`. The admin `fieldDisplay` carries the
  button as `action` (a rowActions-shaped entry) and its gate as
  `actionVisible` (`/detail/<context>/_action_<field>`); the stock renderer
  draws a quiet button and sends the new `field_action` ashAction. The
  server finds the Ash action in the field's declaration (the client names
  only the card and the field), re-reads the record through the card's
  context as the actor, enforces the gate, runs the update and re-sends
  the card's record. Additive: the catalogId is unchanged, and renderers
  that ignore it draw no button. The basic catalog and tables are
  unchanged. Dynamic specs carry both options and the action's `icon`.

- **Review fields: how a detail value was filled in** (admin catalog
  3.1.0). A field's `review` names a public attribute or calculation of the
  same resource holding a map: `state` (`pending`, `reviewed` or `missing`)
  and an optional citation (`page`, `href`, `quote`). The detail record
  carries it normalized at `_review_<field>` (`AshA2ui.Review`), with the
  state in words and the page tag translated, and the admin `fieldDisplay`
  binds it as `review`: the stock renderer highlights a pending value and
  writes its state beside a page tag linking to the source. Additive: the
  catalogId is unchanged, and renderers that ignore it draw the value. The
  basic catalog and tables are unchanged. Dynamic specs carry the option.

- **An admin table with an `export` block stays a `dataGrid`** (#114). On
  an admin surface, declaring `export` used to drop the table to the basic
  composition: a `List`, a `## Table` heading and the export Row. The table
  now keeps its `dataGrid` (or `calendarView`), and the export controls the
  basic surface draws follow it in the page, byte-equal: the
  `export<sfx>_controls` Row, the translated Export CSV Button dispatching
  the same `"export"` action (query state, active contexts and the
  `/export/<name>/columns` selection) and, under `column_select`, a
  CheckBox per column. The admin catalog's contract is unchanged (Row,
  Button and Text are basic kinds; CheckBox is admin-owned since 3.0.0). A
  host that swaps `Button` or `CheckBox` in its catalog draws the controls
  with its own elements. Sections, inline editing, bulk actions, timelines
  and matrices still keep a table basic-composed.
- **`activateLink` is exported from `ash_admin_catalog.js`.** A host that
  swaps a catalog element and draws a `_links` entry with its own link
  element can now open a record in place as the stock link does: a plain
  click becomes an openSurface request (the host's `openSurface` callback,
  or the `"a2ui:open_surface"` LiveView event through the hook), and a
  modified or middle click, or a plain `link_url` link, is left to the
  browser. The stock link uses it too, so the rule lives in one place.
- **A table export can carry columns the table does not show.** An
  `export` block's `columns` on a `:table` may name any public attribute,
  calculation or aggregate of the table's resource, not only the table's
  `fields` (#109). The export read loads them and keeps the table's search,
  filters, preset, sort, actor, tenant and authorization; the table's own
  query and the rows the surface sends are unchanged. The header is the
  humanized name, translated in the metadata domain (and extracted by
  `mix ash_a2ui.gettext.extract_metadata`), or a `field` override's
  `label`. An unknown name or a relationship still fails at compile time.
  A report's `columns` must still be among its `fields`.
- A report input or column can take a declared label: a `field` override
  naming a `:report` component's param or row key (`field :from do label
  "From date" end`) labels the param input, the row cell caption, the export
  column and the CSV header. Contributed by @suedoh in #80, ported onto the
  A2UI 1.0 encoder.
- **A server can run an action nobody clicked.**
  `AshA2ui.ActionHandler.ash_action_call/3` builds the `callAgentFunction`
  a renderer would send for an `ashAction` (`name`, `context`) on a
  surface's own `surfaceId`, under a `functionCallId` of the form
  `"server-<name>-<n>"`. Hand it to `AshA2ui.ActionHandler.handle/3` like
  any renderer message: a LiveView replaying the table query its URL names,
  a page running its reports on arrival, an agent transport running the
  call a client asked for. `AshA2ui.ActionHandler.agent_function_response?/1`
  picks out the `agentFunctionResponse` that settles it, to drop when no
  renderer call is waiting on it.

### Performance

- **A table can reuse what its context's record already loaded
  (`context_record`).** A table scoped by a context gave its read only the
  selected id, so a row calculation that needed something already loaded
  on the selected record (the record behind a `:detail` or the page
  header) had to read it again. `context_record order: [:totals]` on a
  table names contexts from its `context_filter` and the loads it needs;
  `build_surface/2` and `build_data_model/2` now fetch each selected
  record once, with those loads added to the details', before the tables
  read, and hand it to the table's read in its query context. A
  calculation reads it with `AshA2ui.ContextRunner.context_record/2`
  (from its `Ash.Resource.Calculation.Context`, an `Ash.Query` or a
  context map) and must still work without it: a read the action handler
  runs alone (a page, a sort, a search) hands nothing. Additive: nothing
  on the wire changes, and a surface without `context_record` reads what
  it read before, details before tables.
- **A review summary reads a table's rows with the record handed too.**
  A `review_summary` counting the rows of a table that names its context
  in `context_record` read those rows without the record, so a row review
  calculation built on it read the record's values again on every build.
  The summary's read now carries the record it summarizes, as the table's
  own read does.
- **A facet over a field writes the field into SQL once.** `facet_counts`
  counted every faceted filter with one filtered `count` per option, so a
  filter over a calculation repeated the calculation's expression once per
  option: a 12-option filter over an 18 KB calculation made one 177 KB
  statement. A filter on a field of the resource (and a path filter naming
  one field) is now one `list` aggregate of the field's values, tallied per
  option; the counts are unchanged. A to-many path filter, an array field and
  case-insensitive text keep one filtered count per option, the only way to
  count them as the filter compares.

### Bug Fixes:

- **The Text skin reaches what the 1.0 renderer draws.** Three rules had
  been written for the shadow-DOM renderers and stopped selecting anything:
  the caption tier correction keyed on `.a2ui-text.caption` (the renderer
  names it `a2ui-text-caption` since `@a2ui/web_core` 0.14), so captions and
  lane counts came back as grey italics; the section chip tone was only
  chosen for a Text of variant `h2`/`h3`, but the encoder writes headings as
  Markdown (`### Booked`, variant `body`), so every chip lost its fill; and
  a host's Tailwind preflight (`h1..h6 { font-weight: inherit }`) now
  reaches light-DOM headings, flattening them to body weight. Captions are
  upright and black again, the chip tone hashes a level-2 or level-3
  heading's own words, and headings take `--a2ui-heading-font-weight`
  (default `bold`).
- **A prompt keeps what the person typed before its pre-fill arrived.** A
  row action's prompt dialog opens at once and its `prompt` reply arrives
  later, so a field typed into before then was overwritten by the pre-fill
  (often a blank), and Confirm sent that instead of what was typed. The
  LiveView hook now keeps the values the dialog showed when the `prompt`
  call went out: a field changed since then keeps the person's value (and
  its `/prompt/select` label state) and the pre-fill fills only the
  untouched fields. A whole data-model refresh while the call is pending
  resets the comparison. No wire or catalog change.
- **A field the actor's field policies forbid serializes as empty.** A
  rendered value, a refreshed row or a CSV cell holding an `Ash.ForbiddenField`
  came out as its inspected struct (`#Ash.ForbiddenField<...>`); it is now
  `null` on the wire and an empty CSV cell.
- **A dataGrid's sort marks follow the sort the server writes.** The stock
  admin dataGrid reads its header marks from the data model at `sort.path`,
  a path in a static prop that its controller does not subscribe to. The
  data model notifies only the subscribers of a path that changed, so when
  the server's sort reply left the bound rows as they were (one row, or rows
  already in that order) the grid never rendered again and kept the old
  marks. The grid now subscribes to its sort path, and drops the
  subscription when it leaves the page.
- **A traced page's controls work.** A browser telemetry client adds keys
  such as `_traceparent` to the params of every LiveView event, and
  `AshA2ui.ActionHandler.handle/3` refused any message with an extra
  top-level key, so every control on the page stopped working. Top-level
  keys that start with `_` are now dropped before the message is validated
  (`AshA2ui.ActionHandler.drop_transport_keys/1`), by the handler and by
  `AshA2ui.LiveRenderer` before it routes the event or calls a custom
  `:action_fn`. Every other undeclared key, and an `_` key anywhere below
  the top level, is still refused.
- **The admin dialogs keep focus in light DOM.** The upstream @a2ui/lit
  after 0.15.0 renders custom-catalog elements into light DOM, where an
  element has no shadow root of its own. The ConfirmDialog's focus trap
  read `renderRoot.activeElement` and the DataGrid's prompt dialog read
  `shadowRoot?.activeElement`, so in light DOM Tab left the open dialog and
  the prompt lost the control to restore focus to. Both now read the
  focused element from the element's own shadow root when it has one and
  from the root it sits in otherwise. The ConfirmDialog trap also brings
  focus back from its heading (Shift+Tab from the heading went outside the
  dialog in either DOM mode), and focus returns to the row button that
  opened the dialog on cancel: the grid removed the dialog before its
  close update ran, so it never restored.

- **A host passing its own assigns to `surface_container/1` renders.** A
  LiveView with an unrelated `@surface` (a record), `@id` or `@primary`
  rendered `surface_container(assigns)` with those values, and a
  struct-valued `surface` raised `Protocol.UndefinedError`. Only a string
  `id` or `surface` and a literal `true` `primary` count now; anything else
  renders the defaults.

- **Dynamic specs with list rows, plain links, groups or a section note
  resolve.** The parser passed `trailing`, `expand`, `link_url`, `group_by`,
  `group_subtitle` and `section_note` through as strings, so a surface that
  declares them imported to a spec that `AshA2ui.Dynamic.resolve/2` rejected
  ("expected atom"). They now convert to names like the other field options.

- **A basic TextField's input is named by its label.** The basic catalog draws
  the label beside the `<input>` with no association, so the input had no
  accessible name (a screen reader read "edit text", and a prompt's inputs
  could not be found by label). The input now carries `aria-label` from the
  label, unless something already names it.
- **The destructive-action confirm dialog renders, and its focus trap holds.**
  `<ash-admin-confirm-dialog>` has no controller (the DataGrid mounts it by
  hand), and `A2uiLitElement` renders nothing without one, so confirming a
  destructive row action showed nothing. It now renders through `LitElement`.
  Its Tab trap compared `document.activeElement` (the dialog host, from outside
  its shadow root) with the buttons, so Tab left the dialog; it now uses the
  dialog's own root.

- **Live diagram: labels and badges no longer overlap.** Mermaid placed two edge
  labels in the same spot when a state had several transitions, and the marker
  badges sat on the node's top edge, over the state box. Edge labels are now
  moved the shortest distance that clears each other, every node and the badges,
  and each node's badges form a group placed beside it, off every node
  (`priv/js/ash_a2ui_diagram_layout.js`, unit-tested).

### Features:

- **More than one surface on a page.** `AshA2ui.LiveRenderer.surface_container/1`
  takes optional `id` (default `"ash-a2ui-surface"`), `surface` (rendered as
  `data-a2ui-surface`) and `primary` (`data-a2ui-primary`) attrs; the
  defaults render the same markup as before. The JS hook reads them: a
  container with a `surface` takes only that surface's messages and binds
  only that surface, an `agentFunctionResponse` goes to the hook that sent
  the `callAgentFunction` with its `functionCallId`, and messages that name
  no surface (a `callRendererFunction` without a `surfaceId`) go to the
  primary container. Before, every hook on a page took every
  `"a2ui:messages"` push, so two hooks drew the same surface. A page with
  no `surface` and no `primary` routes as before.

- **`AshA2ui.LiveRenderer` hosts more than one surface.** A new `:surfaces`
  option (`surfaces: [order_summary: [ui: OrderSummaryUI, context:
  &summary_context/2]]`) lists surfaces the LiveView builds, pushes, answers
  and refreshes beside the main one. Each is built in its own async task as
  the same actor, tenant, `as_of` and locale, with `header: false`, its
  context selection from the optional `(params, socket)` function and
  rebuilt when `handle_params` changes it. `"a2ui:message"` calls are
  routed by their `surfaceId` to the surface's UI, whose query and context state
  are tracked apart from the main surface's. A PubSub refresh rebuilds
  every surface. The host writes only the containers and the context
  function, and no `handle_event` of its own. Without `:surfaces`, nothing
  changes. See "Additional surfaces" in the moduledoc and the LiveView
  usage rules.

- **`param_placeholders` on a `:report` component.** A placeholder per report
  param (`param_placeholders search: "Search vendors"`), emitted as the param
  TextField's `"placeholder"` under the admin catalog, as `search_placeholder`
  is for a query's search box. Keys must be among the component's `params`.
- **`/ui/loading` and `AshA2ui.Loading`.** A reserved flag that says a surface's
  rows are still being fetched, with `AshA2ui.Loading.messages/3` to set it. A
  `:report` component now carries a loading row (`report_<name>_loading`,
  templated over `/ui/loading_visible`), so an empty report no longer reads as
  "no rows" while its rows are on the way. The hook sets the flag while a
  `query` or `report` call it sent is unanswered; a host that runs a report's rows
  on arrival brackets the fetch with the same messages.

- **Admin catalog 1.18: table card headers.** A table's `heading` is the
  header of its own card ("Order lines") and its `description` a one-line
  caption under it, above the rows ("Each line on this order, newest
  first."). Both are static text translated in the metadata domain. The
  admin dataGrid carries them as `heading` and `description`, present only
  when declared: `label` still names the table's section and always rides
  on the grid (it falls back to the resource or component name), so a
  renderer could not tell a declared card header from that default. Several
  tables under one `section` heading can each carry their own. The stock
  renderer draws the grid as one card with the header on top, in every
  layout and above the empty state; the basic catalog draws them as a
  level-3 Markdown heading Text and a caption Text just before the table. Verified: tables only, and not
  on a board. The `Component` struct gains `heading` and `description`.

- **Admin catalog 1.17: step fields.** A field's `steps true` marks a value
  that is a list of steps (`label`, optional `text` and `note`, and a
  `state`: `complete`, `current`, `upcoming` or `overdue`), drawn on
  `:detail` cards as a numbered stepper: an order's fulfilment, Placed →
  Packed → Shipped → Delivered. The detail data carries the normalized steps
  at `_steps_<field>` (`number`, `label`, `text`, `note`, `state`,
  `stateLabel` — the state in words, translated — and `line`, the whole
  step as one line), and the admin `fieldDisplay` binds them as `steps`. The
  stock renderer draws an ordered list with each step's state written out;
  the basic catalog draws one Text row per step. A step without a label is
  left out and the rest are numbered 1..n; a missing or unknown state reads
  as `upcoming`. Verified: `steps` does not combine with `pairs`, a badge or
  a link. The `Field` struct gains `steps`; the library catalog gains
  "Complete", "Current", "Upcoming" and "Overdue".

- **Admin catalog 1.16: card rows.** `display :cards` on a table draws one
  card per row: the `row_layout`'s title and badge head it, its `meta`
  fields are labeled rows and its `expand` fields fold under a disclosure
  whose words are the layout's `expand_label` (translated). A field's
  `pairs true` marks a value that is a list of `{term, value}` maps, drawn
  as one labeled row each. The dataGrid carries `"layout": "cards"` and
  `expandLabel`, and the column `"pairs": true`. A row layout's badge that
  is a string already in words (it has a space or a capital) is now shown
  as written instead of humanized ("AI review" no longer becomes "Ai
  review"); identifier-like strings are still humanized. Verified:
  `display :cards` needs a `row_layout`, `expand_label` needs `expand`
  fields. The `RowLayout` struct gains `expand_label`, the `Field` struct
  `pairs`.

- **Admin catalog 1.15: document rows and table footers.** A `row_layout`'s
  `leading :field` draws a short code before the row's title (a file's type);
  its dataGrid column carries `"placement": "leading"`, and the basic card
  keeps it in its metadata grid. A `field`'s `download true` (only with
  `link_url`) marks its plain link as a file to download: the link entry
  carries `"download": true` and the stock renderer draws `<a download>`. A
  table's `footer_note :field` (a field of its context record, read and
  refreshed like a `section_note`) and `footer_link href: ..., label: ...`
  draw under its rows, in its card: the dataGrid carries `footerNote` (a
  binding, `{"@path": "/detail/<context>/<field>"}`) and `footerLink` (`{href, label}`,
  the label translated). The basic catalog leaves the footer out. Verified:
  `download` only with `link_url`; footers only on tables; a footer note
  from one context whose resource has it. The `RowLayout` struct gains
  `leading`, the `Field` struct `download`, the `Component` struct
  `footer_note` and `footer_link`, and `ResolvedView` reads both kinds of
  note through one `notes` list (it was `section_notes`).

- **Admin catalog 1.14: grouped list rows and section notes.** A
  `row_layout`'s `group_by :field` heads each run of consecutive rows sharing
  that value with one header (a warehouse over an order's items), with
  `group_subtitle :field` under it (taken from the group's first row) and
  `group_icon "home"` for the headers. The admin dataGrid's columns carry
  `"placement": "group" | "groupSubtitle"` and the grid `groupIcon`; the basic
  card shows the group's fields in its metadata grid. Order the rows so each
  group is together. A field's `empty_text` now rides on its dataGrid column
  too (`emptyText`), for a list row's empty value. A component's `section_note :field` draws a field of its
  context's record (a `:detail`'s context, or the one context a related
  table's `context_filter` names) under its section's heading
  (`section_<key>_note`, a caption Text bound to `{"@path": "/detail/<context>/<field>"}`),
  read and refreshed with that record. Verified: the group options only with
  a `group_by` among the table's fields; a note only with a `section` and a
  context whose resource has it. The `RowLayout` struct gains `group_by`,
  `group_subtitle` and `group_icon`, the `Component` struct `section_note`.

- **Admin catalog 1.13: plain links.** A `field`'s `link_url :field` links
  its value to a page or address held by another field of the same
  resource (a path or an absolute URL), not to a surface's record. Rows carry
  `_links/<field>` as `{href, label}` with no `surface`; `linkEntries` keeps
  such entries and the stock catalog draws them as ordinary links. Verified:
  a public field of the resource, and never alongside `link`, `links` or
  `source`. The `Field` struct gains `link_url`.

- **Admin catalog 1.12: record pages.** A page about one record (a
  pickerless context, its detail cards and related tables) can now be laid
  out and worded like one:
  - a component's `label` heads its section (multi-table and lone tables,
    detail and report cards), translated as metadata;
  - a component's `section` groups consecutive components under one h2
    heading in a `section_<key>` wrapper (a card with no label of its own
    then draws no heading);
  - `component_order :declared` lays the admin catalog's sections out in
    declaration order, so detail cards and related tables interleave;
  - a `field` declaring `badge_text`, `badge_tones` or `badge_help` draws as a
    badge with a tooltip on detail cards (`fieldDisplay`'s `badge`,
    `badgeTone`, `badgeHelp`);
  - a `field`'s `note` sits beside its label on detail cards ("Calculated");
  - a `field`'s `empty_text` replaces an empty detail value with muted words,
    and a detail's `hide_empty` leaves rows out while empty (`emptyText`,
    `hideWhenEmpty`);
  - `display :rows` draws a table as list rows, with a row layout's
    `trailing` fields at the row's end and its `expand` fields behind a
    disclosure (the dataGrid's `layout` and its columns' `placement`).

  All additive: surfaces that declare none of them encode exactly as before.
  The `Component`, `Field` and `RowLayout` structs gain the new keys.

- **Admin catalog 1.11: a badge explains itself, a column has a third line,
  and a header can return to the default order.** All opt-in and additive;
  a table without them emits exactly what it did.
  - `badge_help` on a `row_layout` (matched like `badge_text`): a one-line
    explanation per badge value, translated as display metadata. Rows carry
    it at `_badge_help_<field>` (`""` unmatched); the badge column binds it
    as `helpPath`, and the stock grid draws it as the pill's tooltip.
  - `caption :field` + `caption_text "Created {date}"` on a `column`: a third
    line under the value and its subtitle. `{date}` is the field's value
    formatted as a date, `{value}` the value as is. The field is folded
    like `subtitle`; the column carries `"caption": {"path", "text"}`.
  - `sort_first :desc` on a `column`: the header's first click sorts
    descending (`"sortFirst": "desc"`).
  - `sort_reset true` on a `query`: a sortable header cycles first
    direction, the other, then back to `default_sort` (it sends a `nil`
    sort, which the runner already reads as the default). The grid's
    `sort` carries `"reset": true`; renderers without it keep toggling.
  - `badge_help` round-trips through dynamic specs like `badge_text`; the
    verifier rejects `badge_help` without a `badge`, a non-string
    `badge_help` value, and `caption_text` without a `caption`.
- **`priv/js/hooks.js` exports the LiveView hooks with the events they
  handle.** Each entry maps the hook's registered name to `{events, load}`:
  every event name the hook passes to `handleEvent` (so a host that loads
  the hook lazily subscribes before the code arrives) and a loader that
  resolves to the hook object (`AshCanvas` today, importing
  `ash_canvas_hook.js` and the `<ash-canvas-graph>` module together;
  `AshA2ui` and `AshA2uiShell` stay out — hosts import them directly, after
  `configureAshA2ui`). The file has no top-level imports, and
  `test/js_hooks_test.exs` parses the JS and fails when `events` drifts
  from the hook sources, so hosts no longer keep a hand-written copy.
- **`AshA2ui.Manifest`: what a surface's tables and row actions are, as
  plain data.** `for_surface/2` (and `for_surfaces/2`, keyed by surface id,
  over `surfaces/1`, an application's surface modules) describes each table
  (resource, read action, columns, query, presets with their filters and
  read actions, context scoping) and each row action (a stable id, the
  rendered button label, the Ash action and resource, `visible_when` as
  conditions, `prompt_fields` with label, type, widget, required and options,
  and the confirm control's label), with a `version`. It reads no records and
  is built from the resolved view with the encoder's own label functions, so
  it states what renders, translated with the same options. `visible?/2` and
  `filter_input/1` evaluate a row action's conditions against a row or turn
  them, or a preset's filter, into Ash filter input. For browser test
  generators, accessibility audits and coverage ledgers.
- **Rows and row actions carry selection attributes.** The admin grid's rows
  (`<tr>` and the narrow layout's cards) and the basic composition's record
  rows carry `data-a2ui-row-id` (the record's id), and the element holding a
  table's rows carries `data-a2ui-id` (its component id); each row action
  control carries `data-a2ui-action` (the action's name; in the admin grid on
  a `display: contents` wrapper, so a host-drawn button is covered too). The
  basic composition's rows are Cards with no row role, and the admin grid's
  narrow layout is a card list, so a role or text alone could not find a
  record's row.

- **A host can draw the catalog's action buttons.** Every button the admin
  catalog draws for an action (row actions and the inline primary action, the
  form's primary button, the prompt and confirm dialogs' Cancel and Confirm,
  the pager, the calendar's tools, the clear-filters button) now goes through
  an optional `renderActionButton(opts)` dep of `createAshAdminCatalog`. It
  receives the label, tone, size, destructive, busy, disabled and pressed
  state and the click handler, and returns a Lit template or `undefined` to
  keep the stock `<button class="am-btn">`. Without the dep nothing changes
  apart from a `data-am-button` attribute on each button, which the dialogs'
  focus traps now look for as well as `button`.
- **The canvas ships its client half.** `priv/js/ash_canvas_hook.js` (the
  `AshCanvas` hook) and `priv/js/ash_canvas_graph.js` (the
  `<ash-canvas-graph>` element) were copied byte for byte into each host.
  Import them from the package, on the same arrangement as the A2UI hook: the
  host owns the `cytoscape` and `lit` dependencies and the bundle.
- **The canvas hook is a plain hook.** `AshCanvas`
  (`priv/js/ash_canvas_hook.js`) is down to its contract: create the
  `<ash-canvas-graph>` element (the LiveView renders the container empty —
  the server never renders the element), hydrate it from the `canvas:graph`
  event, and forward the element's `ash-canvas:select` selection events as
  `canvas:select` pushes. Same `AshCanvas` export, same event names and
  payloads; the find-or-create branch and the reference-nulling teardown
  are gone.
- **The surface hook's message adaptation has its own tested module.** The
  pure half of `priv/js/ash_a2ui_hook.js` — mapping the server->client
  messages onto what the v0_9 renderer takes (`adaptMessage`, the v1.0
  `createSurface` expansion, panel-state extraction, `/ui/response`
  settlement) — moved to `priv/js/ash_a2ui_messages.js` with no DOM or
  LiveView access. Tests run on plain `node --test` (`mix js.test`), no npm
  dependencies. Event names, payloads and exports are unchanged, and the
  `globalThis.__ASH_A2UI_DEPS__` fallback stays: it is documented in
  `documentation/topics/rendering-clients.md` and `usage-rules/liveview.md`
  as the alternative wiring for separately bundled hooks.

- **A surface can be built for the catalog a client supports.**
  `AshA2ui.Experience.catalog_for/1` reads a client's A2UI client
  capabilities (`supportedCatalogIds`, the v1.0 or v0.9 shape) and returns
  `{:ok, :admin_v1}`, `{:ok, :basic}` (the fallback for a client without the
  admin catalog) or `{:error, :no_common_catalog}`. The new `:catalog` option
  of `AshA2ui.Info.build_surface/2`, `build_data_model/2`,
  `AshA2ui.Dynamic.build_surface/2` and `AshA2ui.ActionHandler.handle/3`
  builds with that catalog instead of the configured one. Without the option
  the configured catalog is used, so nothing changes for a host that does
  not pass it.

- **A canvas registry can state what running an action does.** The
  optional `AshA2ui.Canvas.Registry.consequence` callback receives the
  resource, the action name and the consequence the library derived from
  the action's type, and returns `:read`, `:mutation` or `:destructive`
  (which makes the capability's `confirmation` `:required`). It applies to
  resource and record capabilities alike. `nil`, an answer outside those
  three, or no callback keeps the derived consequence, so nothing changes
  for a registry that does not implement it.

- **Timelines and matrices.** A `:table` can declare `display :timeline`
  (with a `date_field`: read oldest first unless a sort is declared or
  requested, each row led by `_timeline_when`) or `display :matrix` (with
  `row_field`, `column_field` and `cell_field`: a grid the server serves at
  `/_matrix_<table>`, where a cell with no value is `"recorded": false` and
  reads "Not recorded"). Both render basic-catalog compositions under every
  catalog, so a client that advertises only the basic catalog shows them in
  full. Composed surfaces take the same displays. Additive: surfaces that
  declare neither are unchanged.

- **A column's "+N more" tag is written by the server.** A column with
  `more` adds `_more_text_<column>` to each row ("+2 more", a plural
  message); with `more_values`, `_more_caption_<column>` ("3 properties",
  from `more_noun`, or "3 items") and `_more_label_<column>` ("+2 more,
  show all 3 properties", for the tag's accessible name). The column's
  `more` binding carries `textPath`, and with `more_values` `captionPath`
  and `labelPath`. Renderers draw these instead of assembling English; the
  bundled admin catalog does. `moreNoun` is still sent.

- **Display text has an owner.** Library strings are looked up in the
  `ash_a2ui` domain; the host's display metadata in `:metadata_domain`
  (default `"a2ui_metadata"`), written by `mix ash_a2ui.gettext.extract_metadata`.
  A `:gettext_fn` of arity 4 receives `meta` with `:domain` and, for a
  `msgctxt`, `:context`. Text an agent wrote into a `AshA2ui.Dynamic` spec is
  shown as written, `Dynamic.spec_schema/2` takes `locale:` and
  `Dynamic.locale_instruction/1` tells the agent the locale. A spec resolved
  with `imported?: true` shows nothing as written.

- **Assembled messages are catalog templates.** The bulk status line's
  `; ` and `, ` joins, a context's "Select <context>" row label (now a host
  display message, not a lower-cased label) and the per-record bulk failure
  line are templates. Ash error messages are translated in the errors domain
  (`:errors_domain`, default `"errors"`) by their own msgid with the error's
  vars. A section's CSV filename uses the untranslated lane heading. `.pot`
  references carry line numbers. English output is unchanged.

- **Count strings are plural messages.** `AshA2ui.Gettext.msg_plural/2` marks
  a singular/plural pair and `AshA2ui.L10n.tn/5` translates it (`dngettext`
  for `:gettext_backend`). A `:gettext_fn` of arity 4 gets the singular msgid
  with `:plural` and `:count` in `meta`; arity 2 and 3 get the English form
  picked by count. Report, export, bulk status and selection, and presence
  overflow counts use it, and `ash_a2ui.pot` carries their `msgid_plural`.
  English output is unchanged.

- **More host display text is translated, in the metadata domain.** Column
  help, `more_noun`, step and diagram descriptions, search placeholders,
  empty and no-results states, prompt titles, group, icon, detail, badge and
  primary action labels, board lane headings, enum and `one_of` choice
  labels (an enum's under the msgctxt `enum:<module>`) and canvas registry
  labels go through the translator, once, and
  `mix ash_a2ui.gettext.extract_metadata` collects them. The presence bar's
  text is library text. Without a translator the output is unchanged.
- **Fix:** review findings. The errors domain stays `"errors"`, where
  `mix ash.gen.gettext --domain errors` merges Ash's catalog. A required field's error is Ash's
  `"is required"`. A row badge no longer translates a record's own value, and
  an enumerated value's badge, picker option and lane heading share one label
  under a `msgctxt` (`one_of:<field>` for a `one_of` value). Admin filter
  hints are translated and extracted; so is the field name of the inline-edit
  confirmation. Agent-written `badge_text` is shown as written.
- **Fix:** the empty state of a sectioned table names its records ("No Task
  records yet."), no longer the runtime table name ("No By status archived
  records yet.").

- **`filter_order` on a query.** The filter pickers follow the listed
  names (entries of `filters` or `path_filters`); unlisted filters keep
  their declared order after them. Unset, `filters` come first, then the
  `path_filters`, as before.
- **The pager stays with `page_size_options`.** A query that offers page
  sizes keeps its pagination whenever there are rows, even on a single
  page, so the size select stays reachable.
- **`hide_controls true` on a preset.** The `/query` state carries
  `"controlsHidden"` while that preset is selected, so a renderer can hide
  the search and filter pickers (an Archived tab that only lists).
- **`{total}` in an empty-state message.** It is replaced by the read's
  count before search and filters, counted only when the message uses it.
- **A hub page's filter bar and table header (admin catalog 1.10).** All
  opt-in; queries and tables that declare none of it emit byte-identical
  output. On a `query`:
  - `multi_select_filters` — `multipleSelection` pickers with no "All";
    the filter state is a list (`[]` = inactive).
  - `filter_groups` (+ `group_labels`) — nested options: a group option
    (`"group": true`) before its leaves (`"parent"`); only leaf values are
    ever filter values.
  - `facet_counts` — `/query/facets/<filter>/<value>` counts on every run,
    each with search, ranges, preset, scope and every other filter (not its
    own) under the actor's policies; one aggregate call per filter. Pickers
    bind them as `"counts"`.
  - `filter_hints` (`"hint"`) and `filter_labels`; a filter picker without
    one now takes the field's declared `label` (unchanged where none is
    declared).
  - `path_filters` — filters over a relationship path (any related value)
    or one attribute/aggregate/calculation, options read for the actor into
    `/query/options/<name>` and bound as `"dynamicOptions"`.
  - `search_placeholder` (`"placeholder"`), `controls_card false` (the
    controls Row without the Card, same id) and `page_size_options`
    (pagination `pageSizeOptions` + `pageSizeAction`; a size change starts
    at page 1, also when sent with `pageDelta: 0`).
  - `empty_state`, `no_results_state` (`clear_action`) and a preset's
    `empty_state` — the emptyState binds `title`/`message`/`icon` to
    `/query/emptyState`, with `clearAction` and `clearVisible`.
  - `search_fields` may name a string aggregate or expression calculation.
  On a `column`: `help_title`/`help` (`"help"`), `detail_help`
  (`_detail_help_<column>`, `detail.helpPath`), `sort_by` (`"sortField"`),
  `width`, `more_values` (`_more_values_<column>`, `more.valuesPath`) and
  `more_noun`; `primary_action` takes `width`. A table takes
  `column_order :fields`. Badge and icon tones gain `:pending` and `:gray`.
  Under the basic catalog groups flatten to leaves and the non-spec keys
  (hint, counts, placeholder, path-filter pickers) are left out. Dynamic
  specs do not carry these options yet.
- **Admin catalog 1.10.** The stock elements draw the new wire: grouped
  multi-select pickers with counts and a hint, path-filter options, the
  search placeholder, a rows-per-page select, the new tones, column help, a
  detail line's help mark, fixed widths, the more-values list, declared
  empty states with their clear action, and headers sorted by `sortField`.
  ChoicePicker and TextField validate against extended schemas (the basic
  ones are strict). An empty status banner now takes no layout space, so
  the page body's gap no longer opens above the controls.

- **`column` entities on tables.** A table can say how the admin data grid
  draws a field's cell: a second line under the value (`subtitle`), a
  leading icon picked per row (`icon`, `icon_names`, `icon_tones`,
  `icon_labels`), a "+N more" tag from a count (`more`) and a detail line
  under the value with a date and an optional icon (`detail`,
  `detail_date`, `detail_text`, `detail_icon_names`, `detail_icon_tones`).
  The fields a column reads from ride in the row and are not columns of
  their own. Admin catalog 1.8.0 adds the optional `subtitle`, `icon`,
  `more` and `detail` column properties; rows gain the reserved
  `_icon_<column>`, `_icon_tone_<column>`, `_icon_label_<column>`,
  `_detail_<column>`, `_detail_icon_<column>` and
  `_detail_icon_tone_<column>` keys. Tables without columns are unchanged. Dynamic
  specs carry them as `"columns": [...]`.
- **`apply_on_change true` on a query.** The controls apply as they
  change: a picker at once, search after a 300 ms pause in typing. The
  `/query` state carries `"autoApply": {"debounceMs": 300}`; the merged
  catalog's Button (`createAshA2uiCatalog`) then hides Apply and sends its
  envelope itself. A renderer without it keeps showing Apply. Defaults to
  `false`; dynamic specs carry it as `"apply_on_change": true`.
- **No controls card for a query with nothing to pick.** A query with no
  search, presets, filters or range filters (sort and page size only) no
  longer gets a controls card holding only Apply; its pagination stays.
  Board lanes already did this.
- **Sortable headers in the admin dataGrid (catalog 1.7.0).** Columns whose
  field is in the table query's `sortable` list carry `sortable: true`, and
  the grid a `sort` binding: the current sort (`/query/sort`) and the
  `query` envelope a header click sends with the new sort and page 1. The
  stock grid draws those headers as buttons with a sort mark and
  `aria-sort`. Renderers that ignore the new keys draw plain headers, as
  before.
- **Rows carry the value of a labelled choice.** A field with declared
  choices (`one_of` atoms, `Ash.Type.Enum`) still shows its label in the
  row, and the row now also has the value at the reserved
  `_values/<field>` key, so a client that keys its own words by value can
  read it. Rows without such fields are unchanged.
- **`hidden_filters` on a query.** For a filter the page sets itself
  (links to `?q[filters][<name>]=...`): the query controls draw no picker
  for it, and it still applies. Each entry must be in `filters`. The
  output is unchanged without it. Dynamic specs carry it as
  `"hidden_filters": [...]`.
- **`preset_picker false` on a query.** For a page that selects the preset
  itself (tabs linking to `?q[preset]=...`): the query controls leave the
  "View" picker out, and the presets still apply. Defaults to `true`; the
  output is unchanged without it. Dynamic specs carry it as
  `"preset_picker": false`.
- **`header: false` leaves a surface's own heading out.** For a host page
  that already renders the `<h1>` (a second one is a duplicate and an
  outline error). `AshA2ui.Info.build_surface/2` and `AshA2ui.LiveRenderer`
  (`use AshA2ui.LiveRenderer, header: false`) take it. Basic catalog: the
  `surface_title` Text is not emitted. Admin catalog **1.6.0** (additive):
  `entityPage` gains an optional `headerVisible` boolean, and the renderer
  skips the page header (title and description) when it is `false`. The
  default output is unchanged.
- **`primary_action` on a table.** The row click (the `select_context`
  selection, else View) drawn as one button per row in a final column,
  its label and Button variant picked per row by a field's value (e.g. a
  `next_step` calculation: "Review" as primary, "View" as borderless). The
  admin catalog goes to 1.9.0: `rowClick` gains optional `labelPath`,
  `variantPath` and `inline`; rows carry `_primary_label` and
  `_primary_variant`. The row action the button stands for (View, or the
  `select_context` entry) leaves the row's actions, so it shows once.
  Tables without it are unchanged. Dynamic specs carry
  it as `"primary_action"`.

- **The shell (AST-174).** A command palette (`ctrl+p`), a surface
  launcher (`ctrl+k`) and `/open <surface> [id | n]`, generic over any
  host:
  - `AshA2ui.Shell` is the pure half: the key table (`keys/0`), the slash
    grammar (`route/2`: a plain line is a prompt, `/open`, `/home`, a
    command's name, a surface named directly), surface lookup by id, title
    or unique prefix (`find_surface/2`), and the rows a mode lists
    (`items/3`).
  - The host supplies its lists in the ACP wire shapes
    (`AvailableCommand`, `SurfaceEntry`) and what an invocation does,
    through `AshA2ui.Shell.Host`.
  - `AshA2ui.Shell.Component` draws it in a page; mount it in the layout.
    `priv/js/ash_a2ui_shell_hook.js` (`AshA2uiShell`) turns the keys into
    the component's events. `AshA2ui.Shell.Component.open/1` opens it from
    a button.
  - New usage rule: `ash_a2ui:shell`.

- **Time travel (AST-175).** A surface can be read as of an instant over
  Ash temporal resources:
  - `AshA2ui.Info.build_surface/2`, `build_data_model/2` and
    `AshA2ui.ActionHandler.handle/3` take `:as_of`. Every table, option
    list, context, detail and section read runs at that instant, and a
    diagram source receives it as `context.as_of`.
  - A surface pinned to an instant is view-only. Its row actions, bulk
    actions and action metadata are stripped (`AshA2ui.Info.view_only/1`),
    and the action handler refuses writes with `READ_ONLY_AS_OF`.
  - `AshA2ui.AsOf` is the `?as_of=` grammar: `parse/1`, `to_param/1`,
    `from_params/1`, `put_param/2` and `read_opt/1`.
  - `AshA2ui.LiveRenderer` takes `time_travel: true`: it reads `?as_of=`,
    assigns `:ash_a2ui_as_of`, and rebuilds the surface when the instant
    changes.
  - `AshA2ui.TimeScrubber.scrubber/1` is a timeline control: a range input
    over a span, marks that are links to their exact instants (dragging
    snaps to them), "Return to now", and a status readout. Positions are
    resolved server-side with `AshA2ui.TimeScrubber.instant/4`.

  Extracted from clinic-demo's board and revenue time travel, which
  threaded `as_of` through a copy of the surface builder.
  See the `ash_a2ui:time-travel` usage rules.

- **Per-row prompt options (`prompt_options`).** A relationship prompt
  listed every option the actor could read. For example, clinic-demo's
  delegate prompt listed every principal, not only the task's candidates.
  A `prompt_options :field` entity on an `action` now scopes the field to
  the row. Its `read_action` (a read action of the relationship's
  destination) runs as the actor, with the row's primary key as its
  `record_argument`. The scope is server-authoritative:
  - the client sends only the row's id, never a filter;
  - the server re-reads the row through the surface's read action, with
    `visible_when` enforced;
  - the options reach the client only through the `prompt` pre-fill, at
    `/prompt/options/<action>/<field>` (with the row at
    `/prompt/record/<action>`). They are never inlined in the component
    tree or loaded at `/options/<field>`;
  - `option_select`, `option_search` (scoped to the row) and `invoke`
    re-read every picked value through the scope. A value outside it fails
    on `/errors/<field>`.

  The field renders as the option-list composite, with search controls
  when the field declares `option_search`, in both compositions. The
  field, the read action and its argument are checked at compile time,
  and the read action may require no other argument without a default
  (the scope read passes only `record_argument`).

- **A prompt pre-fills a relationship value only when it can be picked.**
  A searchable or scoped prompt select pre-filled the row's stored value
  even when the actor could not pick it (unreadable, or outside the row's
  scope), with an empty label. Confirming without re-picking then failed
  with "is not one of the available options" on a field that showed no
  selection. Such a value is now pre-filled as `""`.

- **Boards in composed surfaces.** The dynamic spec carries
  `"display": "board"` with a `row_layout` and source-less `"sections"`
  (`scope_by`, `values`, `labels`, `swimlanes_by`, `swimlane_values`,
  `swimlane_labels`, `swimlane_tones`). The board rules are the shared
  verifiers' (`VerifySections`, `VerifyLayouts`, `VerifyComponents`,
  `VerifyActions`), so #25's runtime-name and empty-list rules apply to
  composed boards. Composed boards also follow these rules:
  - a board with a `source` is refused;
  - attribute names and label/tone keys are existing-atom lookups;
  - labels are plain text of 1 to 60 characters;
  - tones come from the badge tone set;
  - a board may expand to at most 12 cells
    (`AshA2ui.Dynamic.max_composed_cells/0`), counted by the new
    `AshA2ui.Board.cell_count/2`, which the declared `limit` check now uses
    too.

  Bulk actions stay outside the spec. The importer exports declared boards
  (including swimlanes) instead of rejecting them, and board specs promote
  and serialize back. The importer also exports a sourced sections block's
  non-default `limit`, which it used to drop.

- **Calendars in composed surfaces.** The dynamic spec carries
  `"display": "calendar"` with `"date_field"`, `"end_date_field"` and
  `"granularity"` (`day|week|month`) on a table, plus its required
  `"query"`, so an agent can compose a calendar. The rules are shared with
  the DSL: they moved into `AshA2ui.Calendar.validate/2`, which
  `VerifyCalendar` calls and `AshA2ui.Dynamic` runs on every spec. A
  composed spec is rejected for:
  - a non-date or unknown date field (rejections list the resource's date
    and datetime attributes);
  - the same field twice;
  - a granularity outside the set;
  - a missing query;
  - `sections` or bulk actions on a calendar.

  Date fields are looked up as existing atoms only; `display` and
  `granularity` come from closed vocabularies; `"board"` is not offered.
  `spec_schema/1` describes the new keys. The importer exports declared
  calendars instead of rejecting them, and calendar specs promote to DSL
  source and serialize losslessly.

- **Calendars: `display :calendar` on `:table`.** Declare a `date_field`
  (and optionally `end_date_field` and `granularity :day | :week |
  :month`) and the table's `query` reads only the visible window: the
  table's read, preset, context scope, filters, search, actor and
  pagination apply as for a list, with the window ANDed on (records
  overlapping it when an end field is declared; UTC days). The window
  state lives at `/query/<table>/window` (`anchor`, `from`, `to`,
  `selected`, `label`, `scopeLabel`, and `marks`, the window's days that
  hold records). Moving the window and picking a day are the standard
  `"query"` action with `anchor`, `windowDelta` or `date` in the context;
  the client sends dates only, and malformed ones are rejected before any
  read. A picked day narrows the read; the marks still cover the window.
  Rows carry `_calendar_start`, `_calendar_end` and `_calendar_when`. The
  basic composition is an agenda: Previous/Next/Today, one Button per
  marked day and "All days" above the table's own list. The admin catalog
  (1.3.0, additive) emits a `calendarView` wrapping the table's
  `dataGrid`, rendered with `nb-calendar`, which gains a week view
  (`view="week"`, `nb-week-change`). The calendar moves at once and sends
  the absolute date it shows; replies to earlier requests do not move it
  back. Compile-time checks cover the field types, the closed granularity
  set, the required `query`, and `sections`/`bulk_actions`, which a
  calendar does not take. See the Calendars topic.
- **Live diagrams: the `diagram` entity.** A surface can declare
  `diagram :flight do source MyApp.FlightDiagram end`, where the source
  (an `AshA2ui.Diagram.Source` module or `{module, function, args}`)
  returns a mermaid source and markers for each render, as the actor.
  ash_a2ui has no knowledge of what the diagram shows. Markers (`node_id`,
  `label`, `status` `active|executing|waiting|failed|done`, optional
  `initials`, `tone`, `link`) live at `/diagram/<name>/markers`, keyed by
  node id, with a `nodes` list for fallbacks. Marker links are resolved on
  the server through the `AshA2ui.LinkResolver` and `:open_surface_url`;
  the basic composition's marker link Buttons (`link_buttons: true`)
  dispatch `"open_surface"` with the diagram name, accepted only for a
  surface the diagram's markers link to for the actor. Every build and
  full data-model refresh calls the source again, so a PubSub-driven
  refresh moves the markers; `AshA2ui.Diagram.refresh_messages/2` builds
  just the `/diagram/<name>` writes. The admin catalog (1.4.0, additive)
  renders a `liveDiagram`, which draws the source with mermaid at
  `securityLevel: "strict"`, places markers on their nodes and moves them
  without redrawing. Mermaid loads only when a diagram appears, through
  the new `loadMermaid` dependency and `priv/js/ash_a2ui_mermaid.js`,
  bundled apart from app.js. The basic composition is a List of nodes
  with their markers. `VerifyDiagrams` checks unique names and that the
  source exports its callback. See the Live Diagrams topic, which includes
  an `AshBpmn.FlightView` adapter written as host code.

- **Board swimlanes.** `swimlanes_by` in a board's source-less `sections`
  block splits the board into rows by a second enumerated attribute: the
  stage columns stay side by side under a header row, and every swimlane
  is a row across them, headed by its label and total. `swimlane_values`
  picks a subset and an order, `swimlane_labels` overrides headings and
  `swimlane_tones` gives each swimlane a tone from the `badge_tones`
  vocabulary. Each (swimlane, lane) cell is an expanded table,
  `<key>_<lane>__<swimlane>`, scoped by both attributes (a client filter on
  either cannot widen it), with its own pagination and total; swimlane and
  stage totals are the sums of their cells'. `refreshes` on the template
  key still covers every cell. The tone is data
  (`/_swimlane_tone_<key>__<swimlane>`); the merged catalog paints each
  row from the new `--a2ui-swimlane-<tone>-background` / `-color` tokens
  (AA contrast in light and dark, defaults in `ash_a2ui_theme.css`), and
  the admin catalog's basic board fallback gets the same rows. A board
  without `swimlanes_by` is byte-identical to before. Verified at compile
  time; `priv/js/probe/swimlanes_probe.mjs` is the browser check. On a
  swimlaned board `limit` caps the cells (each one a page read and a
  count on every render and refresh), and the verifier rejects a `limit`
  below the cell count.

- **`label` on the action entity.** `action :confirm_merge do label
  "Confirm match" end` names the action's row button and bulk toolbar
  button in both compositions, its admin `rowActions` entry, its prompt
  heading (unless `prompt_title` is set), its bulk status line and its
  success status ("Confirm match: done."; an action without a label keeps
  `Action "confirm_merge" completed.`). No
  wrapper action is needed just to get a readable button. The dynamic spec
  carries it too (`"label"` on an action; parser, `spec_schema/1`,
  Importer and promotion).
- **Prompt fields get form widgets.** A prompt field over a `belongs_to`
  source attribute (or a `field` with `relationship`) is a ChoicePicker over
  the actor's options, loaded at `/options/<field>` like a form select's; an
  enumerated argument or attribute is a ChoicePicker over its values;
  booleans and dates get CheckBox and DateTimeInput. A relationship field
  with `option_search` renders the searchable-select composite
  (`row_action_<action>_prompt_select_<field>`, state at
  `/prompt/select/<action>/<field>`); its `option_select` carries
  `"prompt"` and writes the picked value to `/prompt/values/<action>/<field>`
  after an authorized re-read. Values are cast and validated server-side as
  before, and a relationship prompt value is re-read as the actor before
  the write: one the picker would not have offered (a spoofed or stale id)
  fails on `/errors/<field>` with "is not one of the available options".
  The merged catalog's combobox upgrades these composites too.
- **`select_context` on boards.** A `display :board` table may declare
  `select_context`: every card gets the "Select <context>" control, so a
  board can fill a `:detail` instead of deep-linking away. List-mode
  sectioned tables still refuse it.

- **Reference links can render in the basic catalog (opt-in).** Rows and
  detail records carried `_links`, but only the admin catalog drew them.
  With the new `link_buttons: true` option to
  `AshA2ui.Info.build_surface/2`, a to-one link (`link :relationship` or
  `link {surface, id_path}`) in the basic composition wraps its value Text
  (same id, same binding) in a borderless `Button`, `<value id>_link`, in
  flat table cells, card-row titles and meta values, and detail values.
  The Button dispatches the new `"open_surface"` action with the field
  name and the bound `_links/<field>` surface and record id.
  `AshA2ui.ActionHandler` accepts it only when the field is a to-one link
  of the surface whose resolved surface, for this actor, is the one sent,
  and returns no messages. It does not check the record id: the opened
  surface authorizes its own read, as for any typed URL.
  `AshA2ui.LiveRenderer` then navigates exactly as for
  `"a2ui:open_surface"` (the `:open_surface` callback, else the
  `:open_surface_url` template), and sets `link_buttons: true` itself when
  it has either. Without the option nothing changes: link values stay
  plain Text, so hosts whose transport does not navigate (a plain
  `ActionHandler.handle/3` call) never show a control that does nothing.
  Only fields the `AshA2ui.LinkResolver` resolves in that render get a
  Button, so a vetoed field keeps its plain value. The Button is in the
  row template, so a row with no link for that field (a nil reference, an
  unreadable target) still gets one; clicking it is acknowledged and
  opens nothing. `links` (to-many) fields stay plain text, and row data is
  unchanged. Built from basic-catalog components only, on v0.9.1 and v1.0
  (the v0.9.1 `openUrl` takes only a literal URL, so it cannot open a
  per-row target). Hosts with their own transport pass `link_buttons:
  true` only once they navigate on an accepted `"open_surface"`.
- **The dynamic spec carries related tables and reference links.** A table
  component takes `"resource"` (an allowlisted name) to read another
  resource, and fields take `"link"` (a relationship name or `{"surface",
  "path"}`), `"links"` and `"link_label"`. `row_layout` takes
  `"badge_tones"`. Parser, `spec_schema/1`, Importer and promotion
  (`to_dsl_source/2`) all handle them, and the related-table and link rules
  are the DSL verifiers'. Link surface keys stay strings; resources only
  come from the allowlist.
- The composer's preview lists a table's `resource` and a field's `link` /
  `links`.

### Bug Fixes:

- **The catalogs run on `@a2ui/lit` / `@a2ui/web_core` 0.12.** From 0.12
  the renderer defines a basic component's element on first render, under
  its catalog entry's `tagName`, instead of on import, and `Catalog` takes
  the protocol version as its second argument. The overrides (ChoicePicker,
  Column, Text, Button, Row, Modal and the admin inputs) now take the
  upstream element from the entry's `element` and carry their own `element`
  with their tag, which kept the stock one and collided with it on first
  render; and both catalogs are built the way the catalog they extend was.
  0.10 and 0.11 keep working. The probes map the new `@a2ui/web_core`
  subpaths and `validate-color`, and run against 0.11 and 0.12.
- **A table's query controls sit on one baseline.** The controls row
  (`query_controls_body`, or `query_<table>_controls_body`) is sent with
  `align: "end"`, so labelled inputs and the label-less Apply button line up
  at the bottom instead of the top, and the merged catalog's Row
  (`<ash-a2ui-row>`) lets that row wrap, so a filter bar with several pickers
  or longer labels stays inside a narrow screen. The board and wizard goldens
  gain only the `align` property.
- **A date-only value shows its own day west of Greenwich.** The admin
  catalog's `formatDisplayValue` built `"2026-12-31"` at UTC midnight and
  formatted it in local time, so it read Dec 30 in Toronto, Vancouver or
  Honolulu. It is now built at local midnight. `priv/js/probe/dates_probe.mjs`
  checks it across six time zones.

- **A `{surface, id_path}` link whose path is a single calculation now
  links.** `link {:record, :subject_ref}`, with `:subject_ref` a
  calculation (or aggregate) of the resource, was never loaded: a
  one-step path was assumed to be an attribute. The id read as nil and
  the field was silently missing from the row's `"_links"`. A one-step
  path now loads its terminal when it is a calculation or aggregate.
  Attribute paths still load nothing.

- **View then Cancel no longer leaves the View button spinning (admin
  catalog).** Row-action and action-bar buttons settled only when
  `/ui/feedback/message` changed value. `view_record` and
  `cancel_record_task` write the already-clear feedback, so a View button
  stayed disabled with a spinner until another action reported. The
  renderer now subscribes to the `/ui/feedback` and `/ui/response` objects,
  so every outcome write settles the button, including one that leaves the
  value unchanged. A write that replaces the whole data model (a PubSub
  refresh, a URL-state change) is not an outcome and does not settle it.

- **Prompt dialogs on boards close after a successful confirm.** Board
  cards (and every basic-composed prompt) render their prompt as the basic
  `Modal`, which closed only through its × button. After a successful
  Complete or Delegate the dialog stayed open with its fields cleared. The
  merged basic catalog and the admin catalog now register
  `<ash-a2ui-modal>`, a subclass of the stock element. It closes when an
  `invoke` dispatched from inside it reports `kind == "success"`. Otherwise
  it stays open, showing the field errors and, below the content, the
  outcome's `/ui/feedback` message (so a Forbidden or stale-row error is
  visible inside the dialog), as the admin table dialog already did. A
  whole-model refresh arriving before the outcome does not end the wait. A
  stock basic renderer is unchanged.

- **A swimlaned board's cell-limit check cannot crash.** `VerifySections`
  matched `{:ok, cells}` from `AshA2ui.Board.cell_count/2`. It now handles
  `:error` (no enumerable values) with a diagnostic, so reordering the
  checks cannot turn it into a `MatchError`. Composed specs are pinned by a
  test: a sections `limit` below a board's lanes or cells is refused with
  the DSL's own message, because the shared verifier runs on every spec.

- **Boards reject runtime names that would collide.** A board's lane (or
  cell, swimlane or stage) runtime name that extends another at an
  underscore (`:high` and `:high_total` both built `lane_board_high_total`),
  or that equals another table's key (sharing its `/records/<name>`), is
  now a compile error, as is an empty `values` or `swimlane_values` list,
  which rendered no board at all. A board whose values did this compiled
  before and now fails to compile.

- **Following a basic-catalog link no longer throws "unsubscribe is not a
  function".** The merged catalog's status banner (`status_text`) called
  its data-model subscription as a function when it left the DOM (a link
  navigation, a LiveView patch). `DataModel.subscribe` returns
  `{value, unsubscribe()}` in @a2ui/web_core 0.10.x and 0.11.x; the banner
  now calls `unsubscribe()`. The admin catalog's action-busy settle
  subscriptions had the same mistake (swallowed by a `try`), so they were
  never released and kept firing on every later feedback change; fixed
  the same way.
- **Basic-catalog reference links look like links.** The merged catalog
  draws a `<value id>_link` borderless Button (`link_buttons: true`) in the
  surrounding text's font (it used the browser's button font), in the ink
  colour with a primary-coloured underline, with no padding, border or
  shadow, and with a focus ring on keyboard focus. The text stays ink
  because hosts often use primary as a fill colour, which can fall below
  4.5:1 contrast as text. New tokens: `--a2ui-link-color`,
  `--a2ui-link-hover-color`, `--a2ui-link-decoration`,
  `--a2ui-link-hover-decoration`, `--a2ui-link-decoration-color`,
  `--a2ui-link-decoration-thickness`,
  `--a2ui-link-hover-decoration-thickness`, `--a2ui-link-underline-offset`,
  `--a2ui-focus-ring-color`, `--a2ui-focus-ring-width`. The payload is
  unchanged. Checked on @a2ui/lit 0.10.x (shadow DOM) and 0.11.0 (light
  DOM) by `priv/js/probe/link_buttons_probe.mjs`, which also checks that
  removing the surface after following a link logs no console error.
- **Security: every read carries the surface's actor, tenant and
  `authorize?`.** A `:table` without a `query`, the option lists of
  relationship selects and a `sections` source were read with
  `Ash.Query.for_read/2` without them (passed only to `Ash.read`), so the
  read action's preparations ran with no actor or tenant: clinic-demo's
  worklist preparation saw nobody and had to declare a query to work
  around it. The opts now go to `for_read/4`. Audited: every other read in
  `AshA2ui.Info`, `AshA2ui.Sections`, `AshA2ui.ContextRunner`,
  `AshA2ui.QueryRunner`, `AshA2ui.Bulk` and `AshA2ui.ActionHandler` already
  built its query with them, and `AshA2ui.LiveRenderer` passes the mounted
  actor and tenant to every build and action call.
- **Admin catalog (1.2.0, additive): prompts, per-row visibility, the View
  panel.** Prompt row actions dispatched `invoke` with empty values and
  failed with "Validation failed": the dataGrid's entry now carries a
  `prompt` (a grid child holding the inputs, the heading and the pre-fill
  envelope) and the grid collects the values in a dialog. Entries of
  `visible_when` actions carry `visiblePath` (`_visible_<action>`), so the
  grid offers them only on the rows they apply to. The read-only View panel
  shows the action bar's Cancel, which closes it. Row action buttons wrap
  inside their cell. The prompt dialog keeps Tab and Shift+Tab inside it.
  See the contract note's 1.2 addendum.
- **Board lanes no longer size to their cards.** Lanes were a horizontal
  `List`, whose items shrink-wrap their content (a three-lane board rendered
  2266px wide on a 1280px viewport). They are now a `Row` of lane Columns at
  `weight` 1, sharing the board's width on any renderer; the merged catalog
  scrolls them inside the board below `--a2ui-board-lane-min-width`
  (default 18rem). The `board_<template>_lanes` component is a `Row` (was a
  `List` with `direction: "horizontal"`).
- **Readable error feedback.** Errors without a field rendered as "Request
  failed: …" (an Ash error class's first message line, often blank) or a
  bare "Validation failed…". `/ui/feedback` now carries the error's own
  message for field-less errors (an invalid change, a `via` function's
  string refusal), "You are not authorized to perform this action." for any
  Forbidden class, and names field errors the action shows no input for
  ("Status: must equal :claimed.") — an invoke's non-prompt fields and a
  submitted form's fields without an input. Field errors stay on
  `/errors/<field>`. Only messages someone wrote for the user are shown: a
  bare string, an UnknownError carrying one, an Invalid-class error. Any
  other error — a raw exception Splode wrapped (its text is the
  `Exception.format/2` output), a data-layer error, a Framework-class
  error — can carry row values or PII, so it reads "The action failed." and
  its text goes to `Logger.error/1`.

- **Importing a master/detail surface dropped its related tables and
  links.** The Importer silently dropped a table's `resource`, every
  `link` / `links` / `link_label` field option and `badge_tones`, so an
  imported master/detail surface (contexts plus related tables) no longer
  resolved. They now import as spec vocabulary, and the imported spec
  renders exactly like the declared surface (tested on initial render, a
  context selection, v1.0, serialization and promotion).
- **Tests now pin the related-table fixes of #18** on a surface with
  create and update actions, two related tables and a related query: no
  View/Edit row controls and no second create button on related tables
  (basic and admin_v1), the "Select <context>" label in both compositions,
  and identical related-table rows on the initial render, a deep-linked
  mount, back/forward, a `context_select` refresh and a related query
  refresh.

### Breaking Changes:

- **Removed experience v1 and the version switch.** The experience layer
  (`AshA2ui.Experience`: task panel, View/Edit row controls, create button,
  conditional pagination, empty states, typed feedback, h1 title, carded
  form) is now the only composition. Removed outright, with no shim and no
  deprecation path:
  - the `:experience_version` setting and `AshA2ui.Experience.version`,
    `v2?/0` and `effective_admin?/0` (use `admin?/0`; the admin catalog is
    active exactly when `catalog: :admin_v1` is selected). A leftover
    `experience_version` in host config is ignored.
  - the pre-experience composition it pinned: the always-visible form with
    a "Save" button, the per-row "Select" button (`row_select_button`) and
    the always-present pagination row.
  - the `"select_row"` client action (dispatch, AG-UI decoding and docs).
    It is now an unknown action. Send `"start_edit"` to load a record into
    the form, or `"view_record"` to show it read-only.
  - the `/ui/status` path, on both wire versions. Every outcome is the
    typed `/ui/feedback` value (`%{"kind" => "success" | "warning" |
    "error", "message" => text}`); the status Text binds
    `/ui/feedback/message`. v1.0 surfaces keep `/ui/response` and the
    `actionResponse` handshake, and write `/ui/feedback` alongside every
    `/ui/response` outcome (report runs and CSV exports included).
  - `/ui/wizard/nav/submit_visible` (the panel's
    `/ui/panel/submit_visible` gates the stepped form's submit).

  Migration: drop `config :ash_a2ui, :experience_version, ...`; move
  anything bound to `/ui/status` to `/ui/feedback/message` (or the whole
  `/ui/feedback` value); replace `select_row` with `start_edit` /
  `view_record`.

### Bug Fixes:

- **Rejections on v0.9.1 surfaces reached no visible path.** Many
  rejections (a forbidden `start_edit`, a malformed envelope, a query
  allowlist refusal, context, prompt, inline-edit and report errors) wrote
  only `/ui/status`, which no component bound once the status Text read
  `/ui/feedback/message`. Every error path now writes a typed
  `/ui/feedback` error (on v1.0 alongside `/ui/response`).
- **v1.0 report and export successes left the status line stale.** A
  report run or CSV export on a v1.0 surface wrote only `/ui/response`, so
  the status Text (bound to `/ui/feedback/message`) kept the previous
  outcome. Its "ok" message is now mirrored into a `"success"`
  `/ui/feedback`.
- **The v1.0 capped-selection notice answered as an error.** A
  `bulk_select` capped at the bulk limit succeeds, but on v1.0 its notice
  wrote an `"error"`/`INVALID_ACTION` `/ui/response`, so the
  `actionResponse` read as a failure. It now writes an `"ok"` response
  carrying the text, beside the `"warning"` `/ui/feedback`.
- **A context selection could leave an admin row action spinning.**
  `context_select` and `context_clear` wrote no outcome, so the admin
  dataGrid's "Select <context>" button stayed busy until some later action.
  A settled selection now clears `/ui/feedback` (as opening or cancelling a
  task does), which also removes a stale error.
- **Related tables offered controls that could not work.** A related table
  (a `:table` with its own `resource`) got View/Edit row controls that
  failed with "Request failed" and a second "Create <surface resource>"
  button under it. Related tables are read-only views and now render
  neither, in the basic and admin compositions.
- **The `select_context` row button read "View <context>"** right next to
  the task panel's "View". It now reads "Select <context>", in the basic
  and admin compositions.
- **Refreshed rows read differently from the initial render.** After a
  context selection, query or action refresh, table rows showed raw enum
  values (`scheduled`) where the initial render showed labels
  (`Scheduled`). The handler's refresh now uses the encoder's own row
  serializer, so both emit identical rows.

### Features:

- **Bulk actions** (A2UI-104) — `bulk_actions [:approve, :reject]` on a
  `:table` runs update, destroy or generic actions over a row selection.
  Rows carry the reserved `_selected` key (bound by a row CheckBox), a
  toolbar adds one button per bulk action plus Select page / Clear, and
  `/bulk/<table>/result` reports `ok`/`failed`/`refused`/`skipped` and
  per-record errors. The new `bulk_invoke` action checks the
  `bulk_actions` allowlist, re-reads the selected ids through the table's
  read under its active query preset (a `read_action` preset swaps the
  read, a `filter` preset ANDs on) and context/section scope as the actor
  (ids it does not return are refused), skips records failing
  `visible_when`, and runs each remaining record through the same dispatch
  as `invoke` with no shared transaction; `bulk_select` rewrites the
  page's selection from an authorized re-read, marking at most the bulk
  cap on a table without a query. Typed feedback gains `"warning"` for
  partial success (the admin catalog's `statusBanner` documents it).
  Compile-time checks reject read/create actions, generic actions without
  a `:record_id` argument, `prompt_fields` and related tables. Basic-composed on both spec versions and under the
  admin catalog. Prior art: PyroManiac's bulk actions. Surfaces without
  bulk actions serialize unchanged. See the Bulk Actions topic.
- **Boards** — `sections` no longer requires a `source`: without one, the
  sections are the enumerated values of `scope_by` (an `Ash.Type.Enum` or a
  `one_of` constraint), narrowed and ordered by the new `values` option and
  headed per the new `labels` option, with no read to enumerate them. The
  new `:table` option `display :board` renders such a set as lanes side by
  side (a horizontal `List` of lane `Column`s, each with its heading, a
  total at the reserved `/_lane_total_<lane>` path, its card list and its
  pagination), on v0.9.1 and v1.0. Cards move through transition row
  actions (`visible_when` + `refreshes` on the template key); there is no
  drag-and-drop. The lane scope is ANDed onto every read, so a client
  filter cannot widen it. Compile-time rules cover enumerability,
  `values`/`labels` membership, lanes that would share a runtime name
  (a repeated value, or values that sanitize alike), a `limit` below the
  lane count (on a board `limit` caps lanes, not cards per lane),
  source-only options and the board's `sections` + `row_layout`
  requirement. ChoicePicker options, choice text in rows and lane headings
  share one labelling rule (`AshA2ui.TypeMapper.choices/2`). `display :list` (the default)
  output is unchanged. The kanban vocabulary comes from PyroManiac
  (frankdugan3/pyro_maniac); see
  `notes/2026-10-15-pyro-maniac-borrowings.md`.
- **Wizard steps on forms** (A2UI-106) — `step` entities on a `:form`
  component (`name`, `label`, `description`, `fields`, `review?`) split it
  into pages over the one form and the one Ash action. New client actions
  `"wizard_next"` (builds the full changeset over the carried `/form`
  without submitting it and keeps only errors on fields of reached steps)
  and `"wizard_back"` (no validation). Next and the final `submit_form`
  build the changeset through one shared path, so on a stepped form both
  drop `/form` keys outside the form's fields. A failed `submit_form`
  jumps to the earliest step owning an erroring field; task open/cancel,
  a successful submit and (under experience v1) a row select or any other
  success reset to step 0. The review step shows a searchable select's
  label. New reserved path `/ui/wizard`
  (`index`, `steps`, `<step>_visible`, `nav`). Composed from basic
  components on v0.9.1 and v1.0; under experience v2 the panel primary
  label reads "Next" until the last step; the admin catalog falls back to
  the basic composition. Compile-time checks in `VerifySteps`; the dynamic
  importer rejects steps visibly. The step vocabulary is borrowed from
  PyroManiac. Forms without steps serialize unchanged.
- **Related tables** — a `:table` component may name its own `resource`
  (`component :table, :messages do resource MyApp.Message; context_filter
  thread_id: :thread; require_context [:thread] end`): fields, read action,
  query, context filters, `source` paths and links resolve against that
  resource, and reads run as the surface's actor in its domain. Read-only
  (no row actions, editable or sections). Surfaces without `resource`
  serialize unchanged.
- **Reference links** — `field` gains `link :relationship` (to-one),
  `link {surface_key, id_path}` (bare-id/polymorphic) and `links
  :relationship` (to-many), plus `link_label`. Rows, `/detail/<context>`
  and `/ui/panel/record` carry the reserved `"_links"` key
  (`%{field => %{"surface", "recordId", "label"[, "href"]} | [..]}`),
  pruned per actor by the authorized relationship load and the host's
  `AshA2ui.LinkResolver` (`config :ash_a2ui, :link_resolver`);
  `config :ash_a2ui, :open_surface_url` adds server-built hrefs. Link-free
  surfaces serialize unchanged.
- **`source` may end in a calculation/aggregate** of the final destination
  (loaded through the path) — e.g. a decrypted display name.
- **Admin catalog 1.1 (additive)** — DataGrid columns gain
  `format`/`align`/`mono`/`badge`/`link` hints and the grid a `rowClick`
  envelope; FieldDisplay gains `link`; a new `openSurface` client function.
  Renderer: sticky header in a token-driven scroll frame (no hardcoded
  1px/uppercase header), numbers end-aligned with tabular figures, ids in
  mono, toned badge pills (`row_layout badge_tones`, served per row at
  `_badge_tone_<field>`; fixes `badge_text` being lost under admin_v1),
  whole-row click, windowed pagination, link anchors (modifier-clicks keep
  open-in-new-tab), list-aware FieldDisplay values. Admin `:detail`
  components render FieldDisplays.
- **Deep links** — `AshA2ui.Info.context_state_for/3` validates carried
  context ids through authorized reads; `AshA2ui.LiveRenderer` seeds the
  bootstrap from `?ctx[...]`/`?q[...]`, and with `deep_link: true`
  push_patches context changes and re-applies them on back/forward.
- **`"a2ui:open_surface"`** — the hook forwards reference-link
  activations; `AshA2ui.LiveRenderer` navigates to `:open_surface_url` by
  default (or calls the `:open_surface` callback).
- Details may render declared `source`/`link`/`links` fields when their
  context selects the surface's own resource.

### Bug Fixes:

- **Sectioned tables under the admin catalog** — with `catalog: :admin_v1`,
  any surface with a `sections` block raised `KeyError` (key `:sections`
  not found) while encoding, because the expanded section tables no longer
  carry the template's `sections` key. They now fall back to the basic
  composition, as the admin catalog contract describes.

- The admin Pagination now reads the encoder's `previousAction` envelope
  (it only declared `prevAction`, falling back to a reconstructed envelope).

- **Master/detail on admin grids** — under `catalog: :admin_v1` a table's
  `select_context` row button was dropped: the admin `dataGrid` carried
  View/Edit and the declared row actions but no `context_select` entry, so a
  pickerless context (and every `:detail` bound to it) could never be filled
  on an admin surface. The grid now carries a `View <context>` row action
  dispatching the same `context_select` envelope the basic composition's
  per-row button sends (context name, the row's id, the table's `component`,
  plus the query/context bindings), so the handler contract is unchanged.

### Features:

- **Dynamic-spec vocabulary for nested forms, sections, and `via`** — the
  composer's Import now carries the common declared features losslessly
  instead of rejecting them. Components gain a `nested_forms` key (mirroring
  the `nested_form` entity: the managed action argument, sub-form `fields`,
  and the pick-existing `option_*` vocabulary — resource checks stay with
  `VerifyNestedForms`, which resolves run unchanged), a `sections` key (the
  dynamic-section config verbatim, the `source` resolved through the
  allowlist so a spec can only enumerate sections of offered resources), and
  actions gain a `via` key (`"Mod.fun/arity"` + args, arity = 1 + length of
  args since the dispatch context is prepended). `via` runs host code, so it
  is guarded twice: the parser validates the delegate exists at resolve time
  (module loaded, function exported at the applied arity — nothing is ever
  called), and `AshA2ui.Dynamic.resolve/2` gains `:via_allowlist` (default:
  none) — host configuration with the same discipline as the resource
  allowlist; existence alone is not authorization. Import rejections for
  these features are gone (rejections shrink to the truly unrepresentable:
  editable, export, section options; an `action` entity reachable only
  through a rejected `editable` block is rejected with it, since otherwise
  the spec would not resolve). `to_dsl_source` emits all three back,
  `spec_schema/1` documents them (composer editor rows follow
  automatically), and spec diffs cover nested forms (named sub-entities) and
  section options (flattened like `row_layout`).

- **Admin catalog v1** (`config :ash_a2ui, :catalog, :admin_v1`) — a
  semantic admin component vocabulary for experience v2 surfaces, selected
  app-wide (requires `experience_version 2`; an `:admin_v1` selection under
  v1 is ignored, keeping output byte-identical — see the precedence rules
  in `notes/2026-09-07-admin-catalog-contract.md`). The encoder upgrades
  the core subtree — root → `entityPage`, each core table → `dataGrid`
  (columns derived from the resolved field order, rowAction envelopes
  reusing the existing `view_record`/`start_edit`/`invoke` contexts with
  `destructive: true` on destroys) with `emptyState` + `pagination`
  children, the form → `recordPanel` (`fieldDisplay` children for view
  mode, `formSection` + `actionBar` for create/edit), and the status Text
  → `statusBanner` bound to `/ui/feedback/kind`/`message`. Query states
  additionally carry plain booleans `paginationVisible`/`previousVisible`/
  `nextVisible` for the semantic Pagination (the v2 sentinels remain for
  basic renderers); prev/next dispatch the existing `query` envelope with
  `pageDelta`. Surfaces using sections, reports, export, editable fields,
  or nested forms keep those subtrees byte-equal to the basic-v2
  composition — only the core upgrades. The catalog definition ships at
  `priv/a2ui/admin_v1/catalog.json` (catalog id
  `https://github.com/lukegalea/ash_a2ui/catalogs/admin/v2` since 2.0); the Lit renderer registration
  ships separately as `priv/js/ash_admin_catalog.js`
  (`createAshAdminCatalog(deps)`). The action handler learns nothing new —
  zero new action names or dispatch clauses.

- **Experience v2** (`AshA2ui.Experience`) — an opt-in UX layer behind
  `config :ash_a2ui, :experience_version, 2` (default `1` is byte-identical
  to the previous release). Surfaces gain explicit task modes: rows offer
  semantic **View**/`view_record` and (when the view has an update action)
  **Edit**/`start_edit` controls instead of **Select**, a
  **Create <Resource>**/`start_create` affordance appears near the query
  controls, and the form renders inside a task panel — gated behind the
  `/ui/panel/visible` sentinel, headed by `/ui/panel/title`, with the
  submit label bound to `/ui/panel/primary_label` and hidden in view mode
  via `/ui/panel/submit_visible`. `cancel_record_task` returns to browse
  and resets the form. Pagination becomes conditional (sentinels on the
  `/query` state hide the row when there is nothing to page; the page
  number becomes a result-range text, `"1–5 of 42"` or `"Showing 1–5"`),
  tables gain a data-driven empty state ("No <Resource> records yet."),
  and action outcomes carry typed feedback at `/ui/feedback`
  (`{"kind": "success" | "error", "message": ...}` — a successful task
  submission closes the panel; validation failures retain the open task,
  its values, and its mode). Forged task events run the same authorized
  actions as before (`start_edit` pre-flights the update authorization).
  The v1.0 encoder passes the new `/ui/*` state through its
  `/ui/response` collapse unchanged.

- **Canvas graph & objects** (`AshA2ui.Canvas.*`) — the naked-objects
  foundation, purely additive and gated behind a host-implemented registry:
  `AshA2ui.Canvas.Registry` (`domains/0`, optional `label/1`) defines the
  entire discovery surface — what it does not list does not exist. The
  canonical graph (`Canvas.build_graph/1`) introspects Ash metadata directly
  (`Ash.Domain.Info`, `Ash.Resource.Info`, `Ash.Policy.Info`, and
  `AshStateMachine.Info` when the optional `ash_state_machine` dependency is
  present) into an application → domain → resource containment tree with
  named relationship edges between registered resources; behavioral layers
  (actions, policies, state machines) ride as addressable typed
  sub-entities in node metadata (`resource:x#action:create`,
  `#policy:0`, `#state_machine`), and the revision is a deterministic
  sha256 over the canonicalized semantic content — registration and
  definition order cannot move it. `Graph.Diff.diff/2` reports exact
  deltas, with sub-entity changes surfacing as `changed_nodes`. Object
  resolution (`Canvas.resolve/2`) turns opaque refs
  (`application:`, `domain:`, `resource:`, `record:`) into labeled
  Objects with provenance, presence-derived resource capabilities,
  `Ash.can?`-derived record capabilities (actor/tenant-scoped), and
  declared projections — no records are ever materialized as graph nodes
  and structural resolution performs zero record reads. Client input is
  never converted to atoms or modules, and every failure mode collapses to
  `{:error, :unknown_object}`.

### Bug Fixes:

- The merged catalog asset (`priv/js/ash_a2ui_catalog.js`) bundles against
  every published `@a2ui` release again. Its Text/Button anatomy overrides
  statically imported `A2uiBasicTextElement` and `A2uiBasicButtonElement`
  from `@a2ui/web_core/v0_9/basic_catalog`, which only 0.11.0 exports; on
  0.10.x and 0.12.0 the host's esbuild failed outright. The classes are now
  resolved at runtime from the custom-element registry under the basic
  catalog's own tag names (`customElements.get(basicCatalog.components.get("Text").tagName)`),
  and an override is skipped with a warning if its upstream element is not
  registered.

- Formless surfaces no longer render a per-row **Select** button.
  `select_row`'s only effect is populating `/form` for editing, so on
  surfaces without a `:form` component the button succeeded silently with
  no visible result (found on a formless v1.0 master/detail screen where
  it sat next to the context-select button and read as broken). Row
  selection on such surfaces is the `select_context` button; the
  `select_row` handler itself is unchanged.

### Features:

- **AG-UI transport** (`AshA2ui.AgUi`) — surfaces are now consumable by
  AG-UI clients (CopilotKit chat UIs and anything else speaking the
  protocol) from any HTTP host, joining the AG-UI/A2UI interoperability
  stack. The module is framework-free (Jason only; compiled under
  `NO_PHOENIX`): AG-UI event builders (run lifecycle, streamed text, tool
  calls, custom), the `a2ui-surface` `ACTIVITY_SNAPSHOT` binding carrying
  A2UI message lists under `a2ui_operations`, SSE frame encoding,
  `RunAgentInput` decoding, and `decode_action/1` converting AG-UI client
  actions into the spec-valid v0.9.1 envelopes
  `AshA2ui.ActionHandler`/`AshA2ui.Dynamic` consume. The new
  [External Transports](documentation/topics/external-transports.md) topic
  documents the endpoint contract, event mapping, the CopilotKit
  `selfManagedAgents` client wiring (no Node middleman), the
  authentication/actor contract, and the **designed** (deferred) A2A
  binding (`DataPart` + `application/a2ui+json`).
- **Per-resolve `spec_version:` override** —
  `AshA2ui.Info.build_surface/2`, `build_data_model/2`, and
  `AshA2ui.ActionHandler.handle/3` now accept `spec_version: "0.9.1" |
  "1.0"`, overriding the surface's declared version for that call.
  Transports pin the wire version to what their renderer actually speaks
  (CopilotKit's shipped A2UI renderer processes v0.9 messages only)
  without touching surface DSLs.
- **Dynamic table sets** — a `sections` block on a `:table` component turns
  it into a template expanded at render time into one concrete table per
  record of a `source` resource (`scope_by` filters each section's reads,
  `label` heads it). Runtime tables follow the frozen multi-table contract
  under `<template_key>_<sanitized value>` names (`/records/<name>`,
  `/query/<name>`, `"component"` action contexts, per-section
  search/pagination); a sectioned surface is always multi-table so path
  shapes never change between renders; `refreshes` naming the template key
  fans out to the whole set. Source reads are actor-scoped and authorized;
  `AshA2ui.Verifiers.VerifySections` checks the block at compile time. See
  the multi-section-surfaces topic.
- **Inline cell editing** — an `editable` block on a `:table` component
  renders allowlisted fields as in-row TextField + Save cells committing
  per cell through the new `"edit_cell"` client action (context: `recordId`,
  `component`, `field`, `value`); the server runs the declared
  `update_action` with just that field's value. Validation errors keep the
  submitted value in the row and mirror the message into the failing row's
  reserved `_error_<field>` key (the only template-relative place a per-row
  error Text can bind) alongside the standard `/errors/<field>` write; on
  v1.0 surfaces the actionResponse handshake drives per-cell
  pending→settled feedback. `AshA2ui.Verifiers.VerifyEditable` checks the
  block at compile time (table-only, no `row_layout`, fields accepted by
  the action).
- **Aggregate/report surfaces** — the new `:report` component kind renders
  the computed rows of a declared generic (`:action`-type) Ash action:
  param TextFields bound under the reserved `/report/<name>/params` paths,
  a Run button dispatching the new `"report"` client action, and a result
  list templated over `/report/<name>/rows`. Params are filtered to the
  declared allowlist and cast against the action's arguments; the action
  runs actor-scoped/authorized; returned row maps are trimmed to the
  declared `fields` column allowlist. `AshA2ui.Verifiers.VerifyReports`
  checks reports at compile time (generic action, argument params, explicit
  fields, no table/form options). See the new reports-and-exports topic and
  the `ash_a2ui:reports` usage rules.
- **CSV file export (v1.0-only)** — an `export` block on a `:table` or
  `:report` component renders an Export CSV button; the server re-runs the
  component's data (tables honor search/filters/preset + context scope but
  ignore pagination, up to `limit`; reports re-run with the carried params)
  and answers with the frozen **`downloadFile`** callFunction contract
  (`{"filename", "mimeType", "dataUrl"}`, `url` variant for signed-URL
  hosts) — the first shipped use of the v1.0 server→client RPC channel.
  `column_select true` adds per-column checkboxes bound under the reserved
  `/export/<name>/columns` paths. The shipped hook implements
  `downloadFile` as a built-in; the new AshA2ui extension catalog
  (`priv/a2ui/v1_0/catalogs/ash_a2ui/catalog.json`) declares it for
  validating renderers; `AshA2ui.Csv` does RFC-4180 encoding.
  Declaring `export` on a 0.9.1 surface is a compile-time error
  (`AshA2ui.Verifiers.VerifyExport`) — 0.9.1 has no RPC channel to carry a
  download.

- **A2UI v1.0 (RC) support** — to our knowledge the first framework
  shipping a v1.0 conformance suite. `spec_version "1.0"` (DSL) /
  `spec_version: "1.0"` (`AshA2ui.Dynamic.resolve/2`) opts a surface into
  the v1.0 wire contract; v0.9.1 stays the default and its output is
  byte-identical. See the new [A2UI 1.0](documentation/topics/a2ui-1-0.md)
  topic for the full contract and UX rationale.
  - `AshA2ui.Encoder.V1_0`: single inline `createSurface` (components +
    initial data model in one message — no create-then-update flash, one
    payload for HTTP/agent-tool transports), `wantResponse: true` on every
    action event, v1.0 catalog/envelope, `surface_properties` option
    (v1.0's rename of `theme`; `primaryColor` is gone and was never our
    seam), automatic Markdown headings (the v1.0 basic catalog dropped the
    `h1`–`h5` Text variants; literal headings become `"## …"`, data-bound
    ones interpolate via `formatString`), wire `returnType`/`callableFrom`
    stripped from function calls, and `call_function/3` for judicious
    server→client RPC.
  - `AshA2ui.ActionHandler`: the v1.0 **actionResponse contract** — actions
    carrying an `actionId` are answered first with an `actionResponse`
    echoing the id (`{"value": …}` / `{"error": {code, message}}` with
    stable codes: `VALIDATION_FAILED`, `UNAUTHORIZED`, `INVALID_ACTION`,
    `ACTION_FAILED`); the v0.9.1 status trio (`/ui/status`,
    `/ui/action_result`, `/ui/action_result_text`) collapses into one
    structured `/ui/response` object mirrored by the response.
  - The shipped JS hook is the v1.0-capable client layer (no published
    `@a2ui/lit`/`@a2ui/web_core` release ships a v1.0 runtime yet): it
    expands inline `createSurface` for the v0_9 renderer, generates the
    `actionId` handshake with **0-RTT optimistic pending state** on
    `/ui/response` plus a timeout watchdog, dispatches
    `"ash-a2ui:action-response"` DOM events, and executes `callFunction`
    against a host-registered function table (`openUrl` built in;
    responses return via the `"a2ui:function_response"` LiveView event).
  - The executable spec: vendored v1.0 schemas/catalog/conformance cases
    (pinned commit in `priv/a2ui/v1_0/NOTES.md`), the upstream schema
    suites running in `test/v1_0_conformance_test.exs` (draft-7-invisible
    `unevaluatedProperties` cases pinned explicitly), and encoder/handler
    conformance suites asserting the semantic rules schemas can't express
    (explicit `value` on every `updateDataModel` — v1.0 deletes on omitted
    value; UAX #31 identifier rules on all generated names; actionId echo).

- Agent-composed surfaces: `AshA2ui.Dynamic` resolves a runtime,
  JSON-serializable surface spec — a declarative mirror of the DSL
  vocabulary an LLM can emit as structured tool output, never raw A2UI —
  into a served surface with the same rigor as the compile-time DSL. Specs
  are gated by a host-configured resource allowlist
  (`AshA2ui.Dynamic.allowlist/1`, `extension_resources/1`), built through
  Spark's own entity schemas, field-inferred by the existing transformer,
  and validated by the *same* verifier modules the DSL compiles with (run
  at runtime over a synthetic DSL state — same checks, same messages).
  `spec_schema/1` ships a JSON Schema for LLM tool parameters,
  `describe_resources/1` a prompt-ready resource vocabulary, and validation
  failures return structured `AshA2ui.Dynamic.Error`s that reuse the
  verifier texts so an agent loop can self-correct. Serving is
  stateless-but-tamper-proof: hosts hold the resolved
  `AshA2ui.Dynamic.Surface` server-side and route envelopes through
  `handle_action/3` on the server-held struct — the row-action allowlist,
  query allowlists, `visible_when` enforcement, and actor-based
  `authorize?: true` authorization apply exactly as on declared surfaces.
  See the new `agent-composed-surfaces` topic and the `ash_a2ui:dynamic`
  usage rules.
- The spec-as-artifact lifecycle: agent-composed specs are now first-class,
  persistable, reviewable artifacts.
  - `AshA2ui.Dynamic.serialize/1` / `deserialize/2` — a canonical stored
    form (versioned `{"spec": ..., "spec_format": 1}` envelope, object keys
    sorted at every level, so identical specs serialize byte-identically)
    plus `fingerprint/1` (`"sha256:..."`) as the content identity. Loading
    **re-validates against the current resource state** through
    `resolve/2`: fields/actions/resources removed since a spec was saved
    surface as the same structured `AshA2ui.Dynamic.Error` list a fresh
    spec would produce — drift becomes reviewable errors, not a crash.
  - `AshA2ui.Dynamic.diff/2` — the change summary a ratifying human reads:
    computed at the spec vocabulary level (components, queries and their
    presets, fields, actions, contexts matched by name; option-level
    changes with old and new values; `row_layout` flattened to dotted
    options), never a raw JSON diff. `AshA2ui.Dynamic.Diff.summary/1`
    renders per-change review lines; changes are Jason-encodable for
    review UIs.
  - `AshA2ui.Dynamic.to_dsl_source/2` — promote a validated spec into the
    source of a checked-in `AshA2ui.Standalone` module: formatted with the
    DSL's own `locals_without_parens`, compile-ready, provenance-commented
    with the spec fingerprint. Resolving the promoted module is equivalent
    to resolving the spec directly (held as a round-trip property in the
    test suite).
- Section card chrome: context picker sections, `:detail` panels, and query
  controls now emit as a basic-catalog `Card` over a `_body` container
  (`context_<name>` > `context_<name>_body`, `detail_<name>` >
  `detail_<name>_body`, `query<sfx>_controls` > `query<sfx>_controls_body`)
  — the same shape as form groups and card-style table rows, so every
  renderer gets consistent section chrome via the `--a2ui-card-*` theme
  variables. Root children ids are unchanged.
- Typeahead comboboxes for search pickers: the merged catalog
  (`priv/js/ash_a2ui_catalog.js`) now also overrides `Column` (opt-in by
  passing `ColumnApi` in the deps). The override renders exactly like the
  basic Column unless the component is an AshA2ui picker composite —
  detected via the frozen id contract (`context_<name>_body`,
  `form_select_<field>`) plus structural verification of the live
  component tree. Searchable composites become a real combobox: debounced
  search-as-you-type dispatching the existing `context_search` /
  `option_search` wire actions, results in an anchored overlay with
  keyboard navigation (arrows/Enter/Escape), a "Type to search…" hint
  instead of the pre-search option dump, and the selection collapsed to a
  chip with Clear. Non-searchable context pickers render their option page
  as a chip group with the selection highlighted. The wire format is
  unchanged (plain basic catalog) — renderers without the merged catalog
  fall back to the flat composite. New theme knobs: `--a2ui-combobox-*`
  and `--a2ui-chip-*`.

- Surface contexts: the new `context` DSL entity declares a named,
  server-validated record selection over any Ash resource that scopes the
  rest of the surface. Picker contexts emit a searchable surface-level
  picker (state at `/context/<name>`, options at `/options/<name>`) driven
  by the new `"context_search"` / `"context_select"` / `"context_clear"`
  client actions — every selection round-trips through an **authorized
  read**. `depends_on` + `depends_on_path` make dependent option sources
  (a parent's selection filters the child's options; changes cascade —
  dependents clear, re-derive, and `auto_select_single` re-selects sole
  options). Tables scope to selections with `context_filter` (equality
  ANDed onto every read) and `require_context` (no selection → no read,
  empty table); `select_context` adds a per-row button selecting a
  (typically pickerless) context — the master half of master/detail. All
  compile-verified by the new `AshA2ui.Verifiers.VerifyContexts`;
  context-less surfaces are byte-for-byte unchanged.
- `:detail` components: render a context's selected record as a
  field-by-field card bound to `/detail/<context>` (fields default to the
  context resource's public attributes; calculations/aggregates load like
  table fields) — the detail half of master/detail.
- Client-driven range filters: the `query` entity gains `range_filters`
  (public attributes only). The `/query` state gains a per-field
  `"ranges"` map (`{"from": "", "to": ""}`, inclusive bounds cast to the
  attribute's type before any read; plain `YYYY-MM-DD` bounds on datetime
  fields expand to day start/end), and the encoder emits from/to
  TextFields at `/query/ranges/<field>/from|to`.
- The LiveView transport tracks the last pushed `/context` state and
  passes it to PubSub refreshes as `:context_state` (like `:query_state`),
  so live refreshes preserve the user's selections;
  `AshA2ui.Info.build_surface/2` / `build_data_model/2` accept
  `:context_state` for custom transports.
- Form field groups: the new `group` DSL entity inside `:form` components
  (`group :scheduling do label "Scheduling"; columns 2; fields [...] end`)
  renders a labeled section — a Card wrapping a heading Text (h3) over the
  group's fields laid out in rows of `columns` equal-weight Columns (the
  last row padded with empty spacers; single-column groups skip the grid
  wrappers). Inputs, bindings, and submit semantics are unchanged — groups
  only re-arrange containers. Ordering contract: ungrouped fields render in
  place and a group renders whole at the position of its first member in
  the form's field order. Compile-verified (group fields ⊆ form fields,
  unique group names, no field in two groups) by the new
  `AshA2ui.Verifiers.VerifyLayouts`; group-less forms emit byte-identical
  payloads.
- Card-style table rows: the new singleton `row_layout` entity inside
  `:table` components (`row_layout do title :name; badge :is_active;
  badge_text true: "Active"; meta [...]; columns 3 end`) turns the templated
  record row into a Card — a header Row of the title Text (h4, weight 1)
  and a right-hand Row of the badge Text plus the row's actions/select
  button, over an N-column grid of caption-labeled meta values (honoring
  field `format`). The badge binds the new computed `_badge_<field>` row
  key (the `badge_text` entry matching the value, else the humanized value)
  serialized identically on initial render and every handler refresh; the
  raw field value stays untouched. `title`/`badge`/`meta` references are
  compile-verified against the table's fields (each at most once);
  layout-less tables keep the flat labeled-cell rows.
- Theming toolkit for `@a2ui/lit`-rendered surfaces (see the new
  [Theming](documentation/topics/theming.md) topic):
  - `priv/js/ash_a2ui_theme.css` — a neutral, dependency-free CSS-variable
    theme for the basic catalog (`--a2ui-*` tokens; shadow DOM makes CSS
    custom properties the only styling seam), designed to be imported and
    then overridden with the host app's design tokens.
  - `priv/js/ash_a2ui_catalog.js` — `createAshA2uiCatalog(deps)` builds a
    merged catalog registered under the basic catalog id whose
    ChoicePicker renders a native, token-themed `<select>` for
    `mutuallyExclusive` pickers (checkbox list for `multipleSelection`);
    the basic catalog has no dropdown display style through spec v1.0.
  - `configureAshA2ui` accepts an optional
    `markdown: {ContextProvider, context, render}` entry; the hook mounts
    a Lit context provider on its container so Text headings render as
    real headings instead of literal `## ...` markdown
    (upstream renders raw markdown without an injected renderer —
    google/A2UI#1226).
- Encoder: each table record now renders as a `Card` (`record_row`)
  wrapping `record_row_content` (the `Row` of cells), and every cell is a
  labeled pair — `table_cell_<field>` is a `Row` of a caption `Text`
  (`table_cell_<field>_label`, humanized field name) and the value `Text`
  (`table_cell_<field>_value`) — giving themed surfaces card chrome and
  readable "Label: value" rows with no DSL changes.
- Searchable relationship selects: the `field` entity gains `option_search`
  (a list of public string-typed destination attributes, compile-verified).
  Non-empty `option_search` swaps the static ChoicePicker for a composite —
  a selection-label Text (`/select/<field>/label`), a search TextField
  (`/select/<field>/search`) with a Search button dispatching the new
  `"option_search"` client action (case-insensitive contains OR'd across
  the allowlisted fields, actor/tenant-scoped destination read, clamped to
  `option_limit`, answered with one `updateDataModel` at
  `/options/<field>`), and an option List templated over `/options/<field>`
  whose per-option Buttons dispatch the new `"option_select"` action — the
  server re-fetches the picked record (policies apply), writes the value to
  `/form/<field>` and the canonical label to `/select/<field>`.
  Non-searchable selects are unchanged.
- Nested relationship forms: the new `nested_form` DSL entity inside `:form`
  components, named by the **action argument** a `manage_relationship`
  change consumes (compile-verified on every action the form submits by the
  new `AshA2ui.Verifiers.VerifyNestedForms`). The interaction mode is
  inferred from the change's options via
  `Ash.Changeset.ManagedRelationshipHelpers` — lookups (e.g.
  `type: :append_and_remove`) render as **pick_existing** (a picker adding
  existing records — searchable via `option_search` — and current rows with
  remove buttons), creates (e.g. `type: :direct_control`) as
  **create_inline** (sub-form rows; `fields` defaults to the destination
  create action's accepts minus the relationship's destination attribute).
  `/form/<argument>` is an always-present array of row maps mutated through
  the new server-mediated `"nested_add"`/`"nested_remove"` client actions
  (rows carry server-stamped `"_row"` identity keys); `select_row`
  populates the rows from the record's related records, `submit_form`
  strips underscore keys / reduces pick rows to ids before the argument
  cast, and nested validation errors map to
  `/errors/<argument>/<index>/<field>` plus `"_error_<field>"` in-row
  mirrors. Surfaces using these features carry a new `/select/<name>` state
  path. Deferred: many_to_many join-resource fields, recursive nesting,
  in-picker pagination.
- Row-action prompts: `action` entities gain `prompt_fields` (arguments/
  accepts of the Ash action, compile-verified) and `prompt_title`. Prompt
  actions render as a basic-catalog `Modal` (`row_action_<action>_modal`
  wrapping the trigger button and a content Column of TextFields bound to
  the new reserved `/prompt/values/<action>/<field>` paths). The trigger
  dispatches the new `"prompt"` client action (allowlist + `visible_when`
  enforced; pre-fills `/prompt/values/<action>` from the record and clears
  `/errors`); the Modal's Confirm sends `"invoke"` whose context now may
  carry a `"values"` map — filtered to the declared prompt fields, cast
  against the action's arguments/accepts, and passed as the action params
  (ignored entirely on prompt-less actions). Successful prompt invokes
  clear `/prompt/values/<action>`; validation errors land on
  `/errors/<field>` as usual. `refreshes` on `action` entities is now
  optional (omitted = refresh every table).
- Relationship-path search: `search_fields` entries may be relationship
  paths to public string attributes (`[:referrer, :email]`) — every step but
  the last a public relationship, verified at compile time; matched with the
  same case-insensitive contains through the path (`exists` semantics on
  to-many paths).
- Calculation filters: query `filters` may name expression-backed public
  calculations (equality on the calc value, cast against the calculation's
  type/constraints); module-based calculations are rejected at compile time,
  mirroring the sorting rule.
- Named filter presets: `preset` entities inside `query` declare server-side
  composite predicates the client selects by name only —
  `preset :pending do filter status: :pending, deleted_at: nil end`
  (keyword conditions ANDed; `nil` = `is_nil`, list = membership) or
  `preset :deleted do read_action :deleted end` (the escape hatch for
  predicates the keyword form can't express). `default_preset` applies when
  the client selects none and closes the preset set. `/query` state gains a
  `"preset"` key (only on preset-declaring queries) and the encoder emits a
  `query_preset_picker` ChoicePicker.
- Conditional row-action visibility: `action` entities gain `visible_when`
  (keyword equality/is_nil/membership conditions on public attributes or
  expression calculations, compile-verified castable). The handler enforces
  the conditions on every `invoke`/`prompt` (fetching the record with any
  condition calculations loaded; non-visible actions rejected via
  `/ui/status`). Rendering is best-effort: rows of affected tables gain
  `"_actions"` (visible action names) and `"_visible_<action>"`
  (`[{"id": ...}]`/`[]`) keys, and conditional actions render inside a
  `List` slot templated over the row-relative `_visible_<action>` path —
  the v0.9.1 basic catalog has no visibility property, so renderers without
  nested-template support fall back to `"_actions"`.
- Multi-key calculation sorting verified: `default_sort` and client sorts
  compose expression calculations with attributes
  (`default_sort status_priority: :asc, code: :asc`); no new machinery,
  pinned by test.

- `Ash.Type.Enum` attributes render as ChoicePickers: the TypeMapper now
  detects `Ash.Type.Enum` implementations (previously they fell back to
  TextField because their values live in the module, not in a `one_of`
  constraint), and form inputs and query filter pickers source their options
  from the enum's `values/0`, labeled via `label/1` when declared and
  humanized otherwise.

- Calculation & aggregate columns: table (and display) fields may name
  public calculations and aggregates. They are `Ash.Query.load`ed on every
  read path (initial render, post-action refreshes, `query` reads) and
  serialized through the JSON-safe serializer like attributes. Query
  `sortable`/`default_sort` allowlists accept public aggregates and
  expression-based calculations (anything `Ash.Resource.Info.sortable?/3`
  approves); module-based calculations and any calculation/aggregate in
  `search_fields`/`filters` are rejected at compile time with tailored
  messages, as are calculations/aggregates in form components (not
  writable).
- Multiple named table components: `component :table, :new_items do ... end`
  declares additional, independently configured table sections (own
  `fields`/`read_action`/`row_actions`/`query` each); the unnamed
  `component :table` keeps working (implicit name `:table`). Multi-table
  surfaces scope the data model per table (`/records/<component_name>`,
  `/query/<component_name>`), infix component ids with the table name, and
  render humanized section headings; single-table surfaces are entirely
  unchanged. `invoke`/`select_row` contexts additively carry
  `"component"`; `query` contexts require it on multi-table surfaces. New
  `AshA2ui.Verifiers.VerifyComponents` enforces unique component names,
  table-only naming, and a single `:form`.
- `refreshes` action metadata: `action :approve do refreshes [:new_items] end`
  limits which table components a successful action rewrites (default stays
  refresh-everything); targets and action reachability are compile-time
  verified. `/form`/`/errors`/`/ui/*` follow-up semantics are unchanged.

### Bug Fixes:

- `invoke` on an update-type action in `row_actions` now calls that action
  argument-less on the identified record. Previously it silently routed to
  the form's `update_action` with empty params — a no-op unless the invoked
  action happened to be the form's update action.

- Relationship rendering, part 1 — `belongs_to` form selects: a form field
  whose name matches a `belongs_to` relationship's `source_attribute` renders
  as a `ChoicePicker` automatically (options loaded from the destination's
  primary read action with the surface's `actor:`/`tenant:`/`authorize?:`
  opts). New `field` entity options `relationship` (explicit override),
  `option_label` (default: first existing public attribute of
  `[:name, :title, :label, :username, :email]`, else the destination PK),
  `option_value` (default: destination PK; composite PKs require it
  explicitly), `option_sort` (default: the resolved label, ascending) and
  `option_limit` (default: 100). Options are emitted inline in the picker and
  mirrored at the new reserved `/options/<field>` data-model path;
  single-select string-list submissions are unwrapped before casting.
  Compile-time verification via `AshA2ui.Verifiers.VerifyRelationships`.
- Relationship rendering, part 2 — `source` table columns: the new `source`
  field option (e.g. `source [:user, :email]`) renders a column read through
  the loaded relationship path. Record loading gains the needed
  `Ash.Query.load` statements on every read path; serialization walks the
  path nil-safely (nil/unloaded relationship -> `""`). Source columns are
  table-only and rejected in `ui_query` allowlists at compile time.
- Generic action results are now visible: `AshA2ui.ActionHandler` serializes
  map results to display text at the new reserved `/ui/action_result_text`
  path (one "Humanized key: value" line per key; the raw map stays at
  `/ui/action_result`), the encoder emits an always-present
  `action_result_panel` (Column wrapping a Text bound to it), and both paths
  are cleared on every subsequent successful action.

- Ship [`usage_rules`](https://hexdocs.pm/usage_rules)-compatible LLM usage
  rules: `usage-rules.md` plus `usage-rules/actions.md` and
  `usage-rules/liveview.md` sub-rules, included in the hex package so
  consumers can sync them with `mix usage_rules.sync`.
- `query` DSL entity: named, server-enforced allowlists for search
  (case-insensitive contains OR'd across `search_fields`), sorting
  (`sortable`), equality filters (`filters`), and pagination
  (`page_size`/`max_page_size`, limit/offset with a look-ahead `hasMore`).
  Tables reference a query via the new `query` component option; the encoder
  emits search/filter/pagination controls wired to the new `"query"` client
  action; `AshA2ui.ActionHandler` validates every request against the
  allowlist and rejects anything undeclared via `/ui/status`. The reserved
  `/query` data-model path carries the authoritative query state, and
  `submit_form`/`invoke` success refreshes respect the client's active query.
  Compile-time verification via `AshA2ui.Verifiers.VerifyQueries`.
- PubSub live refreshes preserve the user's query: `AshA2ui.LiveRenderer`
  tracks the last `/query` state pushed to the client and passes it to
  `AshA2ui.Info.build_data_model/2` via the new `:query_state` option
  (validated against the query allowlist; invalid state falls back to the
  declared defaults), so a refresh re-runs the current
  search/filters/sort/page instead of resetting the surface.

### Bug Fixes:

- A `multipleSelection` ChoicePicker reset to its "All" option submits
  `[""]`, which was cast to `field in []` (matching nothing) — empty-string
  list filter values are now treated as inactive, like `""` and `nil`.
