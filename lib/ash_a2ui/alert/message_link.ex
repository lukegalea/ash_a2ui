defmodule AshA2ui.Alert.MessageLink do
  @moduledoc """
  Target struct for an `alert`'s `message_link` DSL entity (admin catalog
  3.42): a link drawn inside the alert's message, in place of its `%{link}`
  placeholder ("Filled in from the %{link} request.").

  `label` and `href` name public attributes, calculations or aggregates of
  the context's record: the link's words and its address. `new_tab` opens
  the address in a new browser tab.
  """

  defstruct [:label, :href, new_tab: false, __spark_metadata__: nil]

  @type t :: %__MODULE__{label: atom, href: atom, new_tab: boolean}

  @doc "The placeholder a message names the link with."
  @spec placeholder() :: String.t()
  def placeholder, do: "%{link}"
end
