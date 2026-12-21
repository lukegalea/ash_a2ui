defmodule AshA2ui.PageHeader.Action do
  @moduledoc """
  Target struct for a `page_header`'s `header_action` entity: a header
  button, a link (`href`) or an action of the record (`run`): an update action, or a
  generic action given the record's id as `record_id`.
  `refusals`, `effects` and `visible_when` are not declared here: they are filled with the
  rules of that action (`AshA2ui.Refusal`), with the preview that its `action` declares
  (`AshA2ui.Effects`) and with the conditions on the record that its `action` shows under
  (`AshA2ui.Conditions`). Only an `act` of `pinned_acts` can have a `key` (`AshA2ui.Keys`).
  """

  defstruct [
    :name,
    :label,
    :run,
    :href,
    :visible,
    :title,
    :tone,
    :effects,
    :key,
    variant: :secondary,
    refusals: [],
    visible_when: [],
    inputs: [],
    __spark_metadata__: nil
  ]

  @type t :: %__MODULE__{
          name: atom,
          label: String.t() | nil,
          run: atom | nil,
          href: atom | nil,
          visible: atom | nil,
          title: String.t() | nil,
          variant: :primary | :secondary | :quiet,
          tone: :danger | nil,
          refusals: [AshA2ui.Refusal.rule()],
          visible_when: [{atom, term}],
          inputs: [{atom, atom}],
          effects: atom | nil,
          key: String.t() | nil
        }
end
