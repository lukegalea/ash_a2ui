defmodule AshA2ui.Refusal.Refused do
  @moduledoc """
  The error of an action that `AshA2ui.Refusal` refused, with its `reasons`. A
  surface says them in the reader's language; `Exception.message/1` is English.
  """

  use Splode.Error, fields: [:reasons], class: :invalid

  @impl true
  def message(%{reasons: reasons}),
    do: reasons |> AshA2ui.Refusal.words(nil) |> Enum.join(" ")
end
