defmodule AshA2ui.EditableDocument.Source do
  @moduledoc """
  The host side of an `editable_document` entity: returns the document's
  blocks, the values it starts with, which of them the system filled in,
  and the action's other inputs.

      defmodule MyApp.AgreementDocument do
        @behaviour AshA2ui.EditableDocument.Source

        @impl true
        def document(%{actor: actor, contexts: %{quote_request: id}}) do
          {:ok,
           %{
             blocks: [
               %{kind: :title, text: "Service agreement"},
               %{kind: :paragraph, text: "This agreement starts on {starts_on}."}
             ],
             values: %{starts_on: ~D[2026-11-15]},
             filled: %{starts_on: "From the quote request"},
             inputs: %{quote_request: id}
           }}
        end
      end

  The callback runs on every surface build and data-model refresh
  (`phase: :render`) and again on every submit (`phase: :submit`, for its
  `inputs`), as the actor. `{:error, reason}` draws the document as
  unavailable and refuses a submit. See `AshA2ui.EditableDocument` for the
  shape of the result.

  An `editable_document`'s `source` option may instead name
  `{module, function, args}`, called as
  `apply(module, function, [context | args])`.
  """

  @typedoc """
  The call: the document's name, the surface id, the actor and tenant, the
  surface's selected contexts (`%{name => value}`, `nil` when unselected)
  and the phase (`:render` or `:submit`). In a world that is not the live one
  also `:world`, for a source that is an `AshA2ui.World.Source`; another is
  not asked there.
  """
  @type context :: %{
          required(:name) => atom,
          required(:surface_id) => String.t(),
          required(:actor) => term,
          required(:tenant) => term,
          required(:contexts) => %{atom => String.t() | nil},
          required(:phase) => :render | :submit,
          optional(:world) => term
        }

  @typedoc "The callback's answer (see `AshA2ui.EditableDocument`)."
  @type result :: %{
          required(:blocks) => [map],
          optional(:values) => map,
          optional(:filled) => [atom] | %{atom => String.t() | nil},
          optional(:inputs) => map,
          optional(:currency) => String.t() | atom,
          optional(:addable) => boolean
        }

  @doc "The document for this call."
  @callback document(context) :: {:ok, result} | {:error, term}
end
