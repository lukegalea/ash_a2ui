defmodule AshA2ui.Dynamic.Recipes.Arrangement do
  @moduledoc false
  # What the recipes of this package share: they put parts that the bindings describe in the
  # columns of a layout. What the parts hold is checked where every spec is.

  @doc "Whether the bindings are the ones a recipe takes."
  def takes(bindings, required, optional) do
    missing = required -- Map.keys(bindings)
    unknown = Enum.sort(Map.keys(bindings) -- (required ++ optional))

    cond do
      unknown != [] ->
        {:error,
         "it has no binding #{Enum.join(unknown, ", ")} — it takes: " <>
           Enum.join(required ++ optional, ", ")}

      missing != [] ->
        {:error, "it needs #{Enum.join(missing, ", ")}"}

      true ->
        :ok
    end
  end

  @doc "The table that a record is chosen in, and the detail that shows it."
  def chosen_in(table, fields, bindings) do
    [
      put(
        %{
          "kind" => "table",
          "name" => table,
          "fields" => fields,
          "display" => "compact",
          "select_context" => "record"
        },
        "row_actions",
        bindings["row_actions"]
      ),
      detail("record", bindings["record"])
    ]
  end

  @doc "The detail of the context of the same name."
  def detail(name, fields),
    do: %{"kind" => "detail", "name" => name, "context" => name, "fields" => fields}

  @doc "A column that holds `components`."
  def column(name, components, more \\ %{}),
    do: Map.merge(%{"name" => name, "components" => components}, more)

  def put(entry, _key, nil), do: entry
  def put(entry, key, value), do: Map.put(entry, key, value)
end
