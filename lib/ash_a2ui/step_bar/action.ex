defmodule AshA2ui.StepBar.Action do
  @moduledoc """
  Target struct for a `step_bar`'s `step_action` entity: a way on from the
  step, a navigation (`href`, `page`, `href_field`) or an action (`run`),
  that may need a selected row (`selection`), whose variant may follow a
  table's selection (`when_selected`) and which may be hidden while it
  waits (`until_selected`). See `AshA2ui.StepBar`.
  """

  defstruct [
    :name,
    :label,
    :href,
    :page,
    :live,
    :href_field,
    :run,
    :selection,
    :tone,
    variant: :secondary,
    when_selected: nil,
    until_selected: :disabled,
    __spark_metadata__: nil
  ]

  @type t :: %__MODULE__{
          name: atom,
          label: String.t() | nil,
          href: String.t() | nil,
          page: atom | nil,
          live: :navigate | :patch | nil,
          href_field: atom | nil,
          run: atom | nil,
          selection: atom | nil,
          variant: :primary | :secondary,
          tone: :danger | nil,
          when_selected: [variant: :primary | :secondary, selection: atom] | nil,
          until_selected: :disabled | :hidden
        }

  @doc """
  The table whose selection `when_selected` follows: its own `selection`,
  else the action's. `nil` without `when_selected`.
  """
  @spec variant_selection(t()) :: atom | nil
  def variant_selection(%__MODULE__{when_selected: nil}), do: nil

  def variant_selection(%__MODULE__{when_selected: when_selected, selection: selection}),
    do: Keyword.get(when_selected, :selection) || selection
end
