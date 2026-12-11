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
