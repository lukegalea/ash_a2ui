defmodule AshA2ui.Test.AgreementDocument do
  @moduledoc """
  The source of the agreement fixture's editable document: a title, two
  paragraphs naming the values, a page break and the pricing rows. The
  start date, client and rows are filled in from "the quote request"; the
  renewal was to be filled from it but is not there (missing); the end date
  is the host's own value (typed); the notice period and sites start empty. `origin` is an input the client never sees. An actor
  `%{unavailable: true}` gets `{:error, _}`.
  """

  @behaviour AshA2ui.EditableDocument.Source

  @impl true
  def document(%{actor: %{unavailable: true}}), do: {:error, :unavailable}

  def document(context) do
    send(self(), {:document_source, context.phase})

    {:ok,
     %{
       blocks: [
         %{kind: :title, text: "Service agreement"},
         %{
           kind: :paragraph,
           text: "This agreement is made on {starts_on} with {client} until {ends_on}."
         },
         %{
           kind: :paragraph,
           runs: [
             "It renews by ",
             %{field: :renewal},
             " with ",
             %{field: :notice_days},
             " days' notice, at {sites}, for a fee of ",
             %{field: :fee},
             ". {not_a_field} stays text."
           ]
         },
         %{kind: :page_break},
         %{kind: :heading, text: "Schedule A"},
         %{kind: :rows, field: :lines}
       ],
       values: %{
         starts_on: ~D[2026-11-15],
         ends_on: ~D[2027-04-15],
         client: "Northern Services",
         lines: [
           %{site: "Riverside", service: "Snow removal", price: Decimal.new("5000")},
           %{site: "Plaza", service: "Salt", price: Decimal.new("850.50")}
         ]
       },
       filled: %{
         starts_on: "From the quote request",
         client: "From the quote request",
         renewal: "From the quote request",
         lines: "From the quote"
       },
       inputs: %{origin: "quote-request-7"},
       currency: "CAD",
       addable: Map.get(context.contexts, :mode) != "fixed"
     }}
  end

  @doc "A quote's document: the client and start date in one sentence."
  def quote_document(_context) do
    {:ok,
     %{
       blocks: [%{kind: :paragraph, text: "Quote for {client} from {starts_on}."}],
       values: %{client: "Acme"},
       filled: [:client]
     }}
  end
end

defmodule AshA2ui.Test.AgreementDocumentUI do
  @moduledoc """
  Standalone UI fixture for an editable document (admin catalog 3.22): the
  agreement's values checked in place and generated through `:generate`.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Agreement
    surface_id "agreement_document"

    editable_document :agreement do
      label "Service agreement"
      hint "Click any highlighted or underlined value to edit it."
      source AshA2ui.Test.AgreementDocument
      action :generate
      fields [:starts_on, :ends_on, :client, :renewal, :notice_days, :sites, :fee]
      kinds fee: :money
      submit_label "Generate"
      success_message "Agreement generated."
      pending_status "%{count} pending review"
      pending_status_one "1 pending review"

      rows :lines do
        columns [:site, :service, :price]
        total :price
        total_label "Total contract value"
        add_label "Add line"
      end
    end

    field :starts_on do
      label "Start date"
    end

    field :notice_days do
      label "Notice period"
    end
  end
end

defmodule AshA2ui.Test.AgreementQuoteUI do
  @moduledoc "An editable document submitted through a generic action (`:quote`)."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Agreement
    surface_id "agreement_quote"

    editable_document :quote do
      source {AshA2ui.Test.AgreementDocument, :quote_document, []}
      action :quote
      fields [:client, :starts_on]
    end
  end
end

defmodule AshA2ui.Test.AgreementReviewedUI do
  @moduledoc """
  The agreement's document with nothing generated while a value waits for
  review (admin catalog 3.25): the submit is disabled while any does, and
  `:generate` receives the waiting values in `pending` and refuses them.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Agreement
    surface_id "agreement_reviewed"

    editable_document :agreement do
      source AshA2ui.Test.AgreementDocument
      action :generate
      fields [:starts_on, :ends_on, :client, :renewal, :notice_days, :sites, :fee]
      kinds fee: :money
      pending_argument :pending
      submit_while_pending false

      rows :lines do
        columns [:site, :service, :price]
      end
    end
  end
end

defmodule AshA2ui.Test.AgreementConfirmedUI do
  @moduledoc """
  The agreement's document submitted with values waiting only once the
  person confirms (admin catalog 3.30): `:generate` refuses the waiting
  values in `pending` unless `accept_unreviewed`, which the confirmed
  submit sets.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Agreement
    surface_id "agreement_confirmed"

    editable_document :agreement do
      source AshA2ui.Test.AgreementDocument
      action :generate
      fields [:starts_on, :ends_on, :client, :renewal, :notice_days, :sites, :fee]
      kinds fee: :money
      submit_label "Generate"
      pending_argument :pending

      confirm_pending do
        argument :accept_unreviewed
        title "Generate with %{count} values not reviewed?"
        title_one "Generate with 1 value not reviewed?"
        body "%{count} values still wait for review."
        confirm_label "Generate anyway"
      end

      rows :lines do
        columns [:site, :service, :price]
      end
    end
  end
end

defmodule AshA2ui.Test.AgreementCountedUI do
  @moduledoc """
  The confirmed agreement's document whose pricing rows count as one value
  waiting (admin catalog 3.107, `pending_as_one`).
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Agreement
    surface_id "agreement_counted"

    editable_document :agreement do
      source AshA2ui.Test.AgreementDocument
      action :generate
      fields [:starts_on, :ends_on, :client, :renewal, :notice_days, :sites, :fee]
      kinds fee: :money
      submit_label "Generate"
      pending_argument :pending
      pending_as_one [:lines]

      confirm_pending do
        argument :accept_unreviewed
        title "Generate with %{count} values not reviewed?"
        title_one "Generate with 1 value not reviewed?"
      end

      rows :lines do
        columns [:site, :service, :price]
      end
    end
  end
end

defmodule AshA2ui.Test.AgreementStatesUI do
  @moduledoc """
  The agreement's document with the host's words for its submit (admin
  catalog 3.30): a blocking dialog while it runs, a dialog when it fails
  for a reason that is no value's, and its own feedback when every error
  lands on a value.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Agreement
    surface_id "agreement_states"

    editable_document :agreement do
      source AshA2ui.Test.AgreementDocument
      action :generate
      fields [:starts_on, :ends_on, :client, :renewal, :notice_days, :sites, :fee]
      kinds fee: :money
      validation_message "Check the highlighted values."

      submit_working do
        title "Generating"
        body "Filling \"%{title}\"…"
      end

      submit_failed do
        title "Couldn't generate"
        body "Nothing was saved."
      end

      rows :lines do
        columns [:site, :service, :price]
      end
    end
  end
end

defmodule AshA2ui.Test.AgreementQuietUI do
  @moduledoc "The agreement's document with no feedback when every error lands on a value."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Agreement
    surface_id "agreement_quiet"

    editable_document :agreement do
      source AshA2ui.Test.AgreementDocument
      action :generate
      fields [:starts_on, :ends_on, :client, :renewal, :notice_days, :sites, :fee]
      kinds fee: :money
      validation_message false

      rows :lines do
        columns [:site, :service, :price]
      end
    end
  end
end

defmodule AshA2ui.Test.AgreementScheduleDocument do
  @moduledoc "The source of a schedule's document: its start and its priced items."

  @behaviour AshA2ui.EditableDocument.Source

  @impl true
  def document(_context) do
    {:ok,
     %{
       blocks: [
         %{kind: :paragraph, text: "Prices apply from {effective_on}."},
         %{kind: :rows, field: :items}
       ],
       values: %{items: [%{item_id: "A-1", unit_price: Decimal.new("12.50")}]},
       filled: %{}
     }}
  end
end

defmodule AshA2ui.Test.AgreementScheduleUI do
  @moduledoc """
  An editable document over a generic action's arguments, named by
  `argument` entities: a value and the columns of a rows argument carry
  their own label, help and placeholder.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Agreement
    surface_id "agreement_schedule"

    editable_document :schedule do
      source AshA2ui.Test.AgreementScheduleDocument
      action :schedule
      fields [:effective_on]

      rows :items do
        columns [:item_id, :unit_price]
      end
    end

    argument :effective_on do
      label "Effective from"
      help "The first day the prices apply."
      placeholder "Choose a day"
    end

    argument :items do
      column :item_id, label: "Item", help: "The item being priced."
      column :unit_price, label: "Price each", placeholder: "0.00"
    end
  end
end

defmodule AshA2ui.Test.AgreementDraftUI do
  @moduledoc "A form drawing an action argument named by an `argument` entity."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Agreement
    surface_id "agreement_draft"

    component :form do
      create_action :draft
      fields [:client, :origin]
    end

    argument :origin do
      label "Their reference"
      placeholder "As on their order"
    end
  end
end

defmodule AshA2ui.Test.AgreementGuardedUI do
  @moduledoc """
  The agreement's document asking before the person leaves the page with
  unsaved edits (admin catalog 3.31), with the library's words for its two
  choices.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Agreement
    surface_id "agreement_guarded"

    editable_document :agreement do
      source AshA2ui.Test.AgreementDocument
      action :generate
      fields [:starts_on, :ends_on, :client, :renewal, :notice_days, :sites, :fee]
      kinds fee: :money

      leave_guard do
        title "Leave without saving?"
        body "Your changes to this document will be lost."
      end

      rows :lines do
        columns [:site, :service, :price]
      end
    end
  end
end

defmodule AshA2ui.Test.AgreementAidedUI do
  @moduledoc """
  The agreement's document with aids to its review (admin catalog 3.31): a
  way back to the previous step beside the submit, a jump to the first
  value waiting, and help on a waiting value by its state.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Agreement
    surface_id "agreement_aided"

    editable_document :agreement do
      source AshA2ui.Test.AgreementDocument
      action :generate
      fields [:starts_on, :ends_on, :client, :renewal, :notice_days, :sites, :fee]
      kinds fee: :money
      first_pending_label "Go to the first value to review"
      filled_help "Check it, edit it if needed, or mark it reviewed."
      missing_help "Type it, or mark it reviewed to leave it blank."

      secondary_action "‹ Previous: Choose a template",
        href: "/agreements/new",
        page: :back,
        live: :navigate

      rows :lines do
        columns [:site, :service, :price]
      end
    end
  end
end

defmodule AshA2ui.Test.AgreementTitledUI do
  @moduledoc """
  The agreement's document named in its header (admin catalog 3.33): the
  label holds `%{title}`, which the element fills in with the title block.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Agreement
    surface_id "agreement_titled"

    editable_document :agreement do
      label "%{title} · Click any value to edit it"
      source AshA2ui.Test.AgreementDocument
      action :generate
      fields [:starts_on, :ends_on, :client, :renewal, :notice_days, :sites, :fee]
      kinds fee: :money

      rows :lines do
        columns [:site, :service, :price]
      end
    end
  end
end

defmodule AshA2ui.Test.AgreementFromStartUI do
  @moduledoc """
  The agreement's document reached from different starts (admin catalog
  3.36): the way back names the step before, picked by the host page's
  value at `/page/start`, and goes to the address at `/page/previous`.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Agreement
    surface_id "agreement_from_start"

    editable_document :agreement do
      source AshA2ui.Test.AgreementDocument
      action :generate
      fields [:starts_on, :ends_on, :client, :renewal, :notice_days, :sites, :fee]
      kinds fee: :money

      secondary_action "‹ Previous",
        page: :previous,
        label_page: :start,
        labels: [template: "‹ Previous: Choose a template", quote: "‹ Previous: Choose a quote"],
        live: :navigate

      rows :lines do
        columns [:site, :service, :price]
      end
    end
  end
end

defmodule AshA2ui.Test.AgreementStepUI do
  @moduledoc """
  The agreement's document as a step of a flow (admin catalog 3.40): its
  Next carries the drafts to a later page, `AshA2ui.Test.AgreementCarriedUI`,
  whose submit runs `:generate`, confirmed while values wait. Its rows count
  as one value waiting (3.107).
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Agreement
    surface_id "agreement_step"

    editable_document :agreement do
      source AshA2ui.Test.AgreementDocument
      action :generate
      fields [:starts_on, :ends_on, :client, :renewal, :notice_days, :sites, :fee]
      kinds fee: :money
      submit_label "Generate"
      pending_argument :pending
      # 3.107: a carried page counts as its document declares.
      pending_as_one [:lines]

      confirm_pending do
        argument :accept_unreviewed
        title "Generate with %{count} values not reviewed?"
      end

      leave_guard do
        title "Leave without generating?"
      end

      next_step "Next: Attachments",
        href: "/agreements/new/attachments",
        page: :next,
        live: :navigate

      rows :lines do
        columns [:site, :service, :price]
      end
    end
  end
end

defmodule AshA2ui.Test.AgreementCarriedUI do
  @moduledoc """
  A later page of the agreement's flow (admin catalog 3.40), over another
  resource: it draws the step's bar and runs its action with the drafts
  the step carried.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Lease
    surface_id "agreement_attachments"

    carried_document :agreement do
      from AshA2ui.Test.AgreementStepUI

      secondary_action "‹ Previous: Check details",
        href: "/agreements/new/details",
        live: :navigate
    end
  end
end

defmodule AshA2ui.Test.AgreementCarriedFilesUI do
  @moduledoc """
  A later page of the agreement's flow that takes files (admin catalog
  3.43): its `attachments` upload field sits above the carried bar, and
  the files go to `:generate` with the submit.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Lease
    surface_id "agreement_files"

    carried_document :agreement do
      from AshA2ui.Test.AgreementStepUI
      fields [:attachments]

      secondary_action "‹ Previous: Check details",
        href: "/agreements/new/details",
        live: :navigate
    end

    argument :attachments do
      label "Attachments"
      help "PDF, up to 1 KB each"
      placeholder "Click to upload files"
      accept [".pdf"]
      max_file_size 1000
      max_files 3
    end
  end
end
