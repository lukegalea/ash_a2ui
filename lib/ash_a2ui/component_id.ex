defmodule AshA2ui.ComponentId do
  @moduledoc false

  # A component's id is made of the names a surface declares, and A2UI 1.0 takes
  # only a UAX #31 identifier: a renderer refuses the whole message for one id
  # that is not (`detail_run_field_complete?`).
  #
  # `encode/1` writes each character an identifier cannot hold as `_x<hex>_`
  # (`complete?` is `complete_x3F_`), and leaves every other id as it is. Two ids
  # that differ still do: an underscore that would read as the start of such a
  # mark is written as one (`complete_x3F_` is `complete_x5F_x3F_`). So the
  # encoder builds ids from names as they are, and `put/1` encodes a finished
  # component list, ids and references alike. Data paths keep the name.
  #
  # ash_a2ui_catalog.js reads a name back out of an id with the inverse.

  @outside ~r/_(?=x[0-9A-F])|[^\p{L}\p{Nl}\p{Mn}\p{Mc}\p{Nd}\p{Pc}]/u

  @spec encode(String.t()) :: String.t()
  def encode(id) when is_binary(id) do
    Regex.replace(@outside, id, fn <<char::utf8>> -> "_x#{Integer.to_string(char, 16)}_" end)
  end

  @spec put([map]) :: [map]
  def put(components) do
    changed =
      for %{"id" => id} <- components, encoded = encode(id), encoded != id, into: %{} do
        {id, encoded}
      end

    Enum.map(components, &rewrite(&1, changed))
  end

  # A component is named by its own `id`, and by every property that refers to it
  # (`child`, `children`, a prompt's `content`, a section entry's `target`, ...).
  # A binding is a data path, never an id.
  defp rewrite(%{"@path" => _path} = binding, _changed), do: binding

  defp rewrite(%{} = map, changed) do
    Map.new(map, fn
      {"sourceComponentId", id} when is_binary(id) -> {"sourceComponentId", encode(id)}
      {key, value} -> {key, rewrite(value, changed)}
    end)
  end

  defp rewrite(list, changed) when is_list(list), do: Enum.map(list, &rewrite(&1, changed))
  defp rewrite(value, changed) when is_binary(value), do: Map.get(changed, value, value)
  defp rewrite(value, _changed), do: value
end
