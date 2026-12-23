defmodule AshA2ui.Dynamic.Recipes.Compare do
  @moduledoc """
  The recipe `compare`: two records of one resource side by side, a baseline and a candidate.

      {"recipe": "compare",
       "bindings": {"resource": "Plan", "fields": ["name", "cost", "starts_on"]}}

  The reader chooses each of them above the two.

  | Binding | |
  | --- | --- |
  | `resource` | the resource of both |
  | `fields` | the fields that are shown of each, in order |
  | `title` | optional: the title of the surface |

  Both are read in the world the surface is shown in: a spec cannot choose one.

  See `AshA2ui.Dynamic.Recipe`.
  """

  @behaviour AshA2ui.Dynamic.Recipe

  import AshA2ui.Dynamic.Recipes.Arrangement

  @impl true
  def recipes do
    [
      %{
        name: "compare",
        description:
          "Two records of one resource side by side, a baseline and a candidate, each chosen by " <>
            "the reader. Bindings: `resource`; `fields`, what is shown of each; optional `title`.",
        expand: &expand/1
      }
    ]
  end

  defp expand(bindings) do
    with :ok <- takes(bindings, ~w(resource fields), ~w(title)) do
      put(
        %{
          "resource" => bindings["resource"],
          "contexts" =>
            for(
              side <- ~w(baseline candidate),
              do: %{"name" => side, "resource" => bindings["resource"]}
            ),
          "components" =>
            for(side <- ~w(baseline candidate), do: detail(side, bindings["fields"])),
          "layout" => %{
            "name" => "compare",
            "columns" => [
              column("baseline", ["baseline"]),
              column("candidate", ["candidate"], %{"expanded" => true})
            ]
          }
        },
        "title",
        bindings["title"]
      )
    end
  end
end
