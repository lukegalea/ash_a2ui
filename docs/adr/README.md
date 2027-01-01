# Architecture decision records

Each file records one decision: the context, the decision, and what follows from it.
Number files in order. A status is `proposed`, `accepted`, or `superseded`.
Which extensions keep ADRs, and why ADRs rather than a `DESIGN.md`, is [0003](0003-adr-baseline-for-ash-extensions.md).
A record is `proposed` until a human merges the pull request that adds it.

| ADR | Title | Status |
|---|---|---|
| [0001](0001-custom-component-catalogs.md) | Custom component catalogs under A2UI 1.0 | proposed |
| [0002](0002-document-viewer-engine-and-contract.md) | The document viewer: pdf.js, and the pane's contract | proposed |
| [0003](0003-adr-baseline-for-ash-extensions.md) | The ADR baseline for Ash extensions: a threshold rule, and ADRs over DESIGN.md | proposed |
| [0004](0004-catalog-version-copies-are-pinned-by-tests.md) | The admin catalog's version lives in three copies pinned by tests; the renderer negotiates catalogs by id | proposed |
| [0005](0005-the-surface-protocol-is-a2ui-1-0-only-with-one-call-and-one-outcome-path.md) | The surface protocol: A2UI 1.0 only, one inline surface, one call path, one outcome map | proposed |
| [0006](0006-the-js-elixir-boundary.md) | The JS/Elixir boundary: the server decides meaning, the browser draws, shared constants are pinned by tests | proposed |
| [0007](0007-authorization-has-no-side-channel.md) | Authorization has no side channel: Ash policies decide, and the host supplies the actor through hooks | proposed |
| [0008](0008-the-dsl-compiles-to-one-resolved-view-and-the-verifiers-are-the-validator.md) | The DSL resolves to one plain struct, and the compile-time verifiers are the only validator | proposed |
| [0009](0009-untrusted-input-names-things-and-the-server-resolves-them.md) | Agent and client input only names things; the server resolves them through an allowlist it holds | proposed |
| [0010](0010-editing-a-record-in-place.md) | Editing a record in place: drafts on the client, one save through declared actions | proposed |
| [0011](0011-values-recalculated-from-unsaved-changes.md) | Values recalculated from unsaved changes: the save's own actions, rolled back | proposed |
| [0012](0012-editable-documents.md) | Editable documents: a template's values edited in place, parsed and submitted on the server | proposed |
| [0013](0013-values-pending-review-reach-the-action.md) | Values still waiting for review reach the action; the action is the rule | proposed |
| [0014](0014-the-submit-lifecycle-of-an-editable-document.md) | An editable document's submit: a confirmation the action hears, host words for its states, its result to the host | proposed |
| [0015](0015-leaving-an-editable-document-with-unsaved-edits.md) | Leaving an editable document with unsaved edits asks first | proposed |
| [0016](0016-an-editable-document-as-a-step-of-a-flow.md) | An editable document as a step of a flow: its drafts carried in the browser, its action run from a later page | proposed |
| [0017](0017-form-fields-that-take-files.md) | Form fields that take files: the browser keeps them, LiveView's uploads carry them with the submit | proposed |
| [0018](0018-a-carried-document-page-that-takes-files.md) | A carried document's page that takes files: its upload fields go with the document's submit | proposed |
| [0019](0019-a-form-bound-to-a-context-record.md) | A form bound to a context's record: open on it, its submit re-reads it, the client names no record | proposed |
| [0020](0020-a-form-submit-result-reaches-the-host.md) | A form's submit result reaches the host, and its success words can follow it | proposed |
| [0021](0021-inputs-the-host-supplies-to-an-action.md) | Inputs the host supplies to an action: passed per call on the server, merged last | proposed |
| [0022](0022-components-are-developed-and-tested-in-storybook.md) | Components are developed and tested in Storybook, from the messages the server sends | proposed |
| [0023](0023-a-chart-says-what-its-rows-are.md) | A chart says what its rows are, and an empty calibration is not a good one | proposed |
| [0024](0024-a-receipt-says-what-it-does-not-know.md) | A receipt is data the drawer draws, gaps included | proposed |
| [0025](0025-a-world-is-part-of-the-address.md) | A world is part of the address, and one that cannot be read is refused | proposed |
| [0026](0026-a-graph-is-drawn-and-written.md) | A graph is drawn and written from one answer, by one engine | proposed |
| [0027](0027-a-spec-names-its-sources.md) | A composed surface names its sources, and says nothing the host decides | proposed |
| [0028](0028-a-recipe-writes-a-spec.md) | A recipe writes a spec, and a judge is the host's | proposed |
| [0029](0029-a-tone-is-drawn-and-asks-nothing.md) | An action's tone is drawn, and asks nothing | proposed |
| [0030](0030-a-button-of-words-alone-is-underlined.md) | A button that is words alone is underlined | proposed |
| [0031](0031-a-mark-fails-towards-unknown.md) | A mark fails towards unknown | proposed |
| [0032](0032-evidence-decides-the-mark.md) | Evidence decides the mark | proposed |
| [0033](0033-an-unmeasured-value-is-not-zero.md) | How far a value was tested, and how far its sources disagree | proposed |
| [0034](0034-a-cell-without-one-record-is-unknown.md) | A cell without one record to show is unknown | proposed |
| [0035](0035-a-limit-nobody-set-is-not-no-limit.md) | A limit that nobody set is not "no limit" | proposed |
| [0036](0036-a-sign-says-what-a-value-is.md) | A sign says what a value is, and a mark how it is known | proposed |
| [0037](0037-sources-that-disagree-are-not-unknown.md) | Sources that disagree are not unknown | proposed |
| [0038](0038-a-page-does-not-pick-a-claim.md) | A page does not pick one of the claims | proposed |
| [0039](0039-a-page-scrolls-or-it-fits.md) | A page scrolls, or it fits its window | proposed |
| [0040](0040-acts-that-stay-in-view-name-their-record.md) | Acts that stay in view name their record | proposed |
| [0041](0041-the-rule-that-refuses-an-act-says-why.md) | The rule that refuses an act says why | proposed |
| [0042](0042-an-act-says-what-it-will-do.md) | An act says what it will do, or that this is not known | proposed |
| [0043](0043-a-host-names-a-mark-and-a-mark-keeps-its-meaning.md) | A host names a mark, and a mark keeps its meaning | proposed |
| [0044](0044-a-list-says-once-what-every-row-does.md) | A list says once what every row does, and a row says that it has no mark | proposed |
| [0045](0045-a-key-presses-the-button-of-its-act.md) | A key presses the button of its act | proposed |
| [0046](0046-a-table-that-could-not-be-read-says-so.md) | A table that could not be read says so | proposed |
| [0047](0047-a-mark-may-stand-beside-a-title.md) | A mark may stand beside a title, and keeps its word | proposed |
| [0048](0048-a-record-says-why-a-measure-is-not-known.md) | A record says why a measure is not known, and that its evidence needs no mark | proposed |
| [0049](0049-a-grids-rows-are-ticked-at-the-row.md) | A grid's rows are ticked at the row, and its buttons stay over it | proposed |
| [0050](0050-a-search-that-failed-found-nothing-out.md) | A search that could not be done has not found nothing | proposed |
| [0051](0051-a-card-without-a-record-says-so.md) | A card without a record says so, and one that opens says what it shows | proposed |
| [0052](0052-a-chosen-record-is-said-by-a-name.md) | A chosen record is said by a name, never by its id | proposed |
| [0053](0053-a-refresh-does-not-write-what-a-person-holds.md) | A refresh does not write what a person holds | proposed |
| [0054](0054-the-host-has-the-word-on-an-action-of-a-composed-surface.md) | The host has the word on an action of a composed surface | proposed |
| [0055](0055-feedback-belongs-to-the-call-that-asked-for-it.md) | Feedback belongs to the call that asked for it | proposed |
| [0056](0056-optimism-is-an-overlay-the-answer-replaces.md) | Optimism is an overlay the answer replaces | proposed |
| [0057](0057-a-column-may-be-a-retained-inspector.md) | A column may be a retained inspector | proposed |
| [0058](0058-the-liveview-hands-its-work-to-tasks-and-keeps-the-order.md) | The LiveView hands its work to tasks and keeps the order | proposed |
| [0059](0059-a-row-may-open-its-own-page-through-a-link-with-no-read.md) | A row may open its own page through a link, with no read | proposed |
| [0060](0060-an-address-naming-a-single-table-may-wrap-its-query-in-the-tables-name.md) | An address naming a single table may wrap its query in the table's name | proposed |
| [0061](0061-presets-are-tabs-with-their-counts.md) | A query's presets are tabs, each with its count | proposed |
| [0062](0062-an-act-asks-for-what-it-needs.md) | An act asks for what it needs before it is run | proposed |
| [0063](0063-a-table-is-named-after-its-preset.md) | A table is named after the preset it shows | proposed |
| [0064](0064-a-form-submits-as-a-document-does.md) | A form submits as a document does: it may ask first, show it working, and offer a retry | proposed |
| [0065](0065-a-switch-acts-when-it-is-turned.md) | A switch on a card acts when it is turned; a form's text input may say its limit | proposed |
| [0066](0066-a-link-to-an-act-is-refused-as-the-act.md) | A link to an act is offered and refused as the act; a detail line takes its value | proposed |
| [0067](0067-a-form-input-starts-with-what-it-will-send.md) | A form's input starts with what it will send, and a form may mark a field required | proposed |
| [0068](0068-an-action-asks-in-its-records-words.md) | A row's action asks first in its record's words; a card, a section and its nav entry follow their record | proposed |
| [0069](0069-a-button-runs-the-action-its-record-chooses.md) | A field's button and a save bar's then choice run the action their record chooses | proposed |
| [0070](0070-a-table-counts-as-one-value-waiting.md) | An editable document may count a table as one value waiting | proposed |
| [0071](0071-a-receipt-fact-may-be-a-link.md) | A receipt fact may be a link to its page | proposed |
| [0072](0072-a-graph-node-carries-a-mark.md) | A graph node carries a mark | proposed |
