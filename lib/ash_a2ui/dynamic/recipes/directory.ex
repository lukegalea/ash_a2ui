defmodule AshA2ui.Dynamic.Recipes.Directory do
  @moduledoc """
  The recipe `directory`: a list, and the record that is chosen in it.

      {"recipe": "directory",
       "bindings": {"resource": "Person", "list": ["name", "team"],
                    "record": ["name", "team", "email", "phone"]}}

  | Binding | |
  | --- | --- |
  | `resource` | the resource that is listed |
  | `list` | the fields of the list, in order: it draws the first ones that fit beside the record |
  | `record` | the fields of the record, in order |
  | `row_actions` | optional: the actions of a row |
  | `title` | optional: the title of the surface |

  See `AshA2ui.Dynamic.Recipe`.
  """

  @behaviour AshA2ui.Dynamic.Recipe

  import AshA2ui.Dynamic.Recipes.Arrangement

  @impl true
  def recipes do
    [
      %{
        name: "directory",
        description:
          "A list beside the record chosen in it, to look things up. Bindings: `resource`; " <>
            "`list`, the fields of the list; `record`, the fields of the record; optional " <>
            "`row_actions` and `title`.",
        expand: &expand/1
      }
    ]
  end

  defp expand(bindings) do
    with :ok <- takes(bindings, ~w(resource list record), ~w(row_actions title)) do
      put(
        %{
          "resource" => bindings["resource"],
          "contexts" => [
            %{"name" => "record", "resource" => bindings["resource"], "picker" => false}
          ],
          "components" => chosen_in("list", bindings["list"], bindings),
          "layout" => %{
            "name" => "directory",
            "columns" => [
              column("list", ["list"], %{"min" => 280}),
              column("record", ["record"], %{"weight" => 2, "expanded" => true})
            ]
          }
        },
        "title",
        bindings["title"]
      )
    end
  end
end
