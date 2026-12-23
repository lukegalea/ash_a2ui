defmodule AshA2ui.Dynamic.Recipes.Review do
  @moduledoc """
  The recipe `review`: a queue, the record that is chosen in it, and what speaks for it.

      {"recipe": "review",
       "bindings": {"resource": "Claim", "queue": ["number", "status"],
                    "record": ["number", "claimant", "amount", "status"],
                    "evidence": [{"kind": "graph", "name": "links", "source": "claim_links",
                                  "context": "record"}]}}

  | Binding | |
  | --- | --- |
  | `resource` | the resource of the queue |
  | `queue` | the fields of the queue, in order: it draws the first ones that fit beside the record |
  | `record` | the fields of the record, in order |
  | `evidence` | the components beside the record, as in a spec, each with a `name`. The chosen record is the context `record` |
  | `row_actions` | optional: the actions of a row |
  | `contexts` | optional: more contexts, for the evidence |
  | `title` | optional: the title of the surface |

  See `AshA2ui.Dynamic.Recipe`.
  """

  @behaviour AshA2ui.Dynamic.Recipe

  import AshA2ui.Dynamic.Recipes.Arrangement

  @required ~w(resource queue record evidence)
  @optional ~w(row_actions contexts title)

  @impl true
  def recipes do
    [
      %{
        name: "review",
        description:
          "A queue, the record chosen in it, and the evidence for it, side by side, to decide " <>
            "one case after another. Bindings: `resource`; `queue`, the fields of the queue; " <>
            "`record`, the fields of the record; `evidence`, the components beside it, as in a " <>
            "spec, each with a `name` (the chosen record is the context `record`); optional " <>
            "`row_actions`, `contexts` (more of them, for the evidence) and `title`.",
        expand: &expand/1
      }
    ]
  end

  defp expand(bindings) do
    with :ok <- takes(bindings, @required, @optional),
         {:ok, evidence} <- names(bindings["evidence"]),
         {:ok, contexts} <- contexts(bindings["contexts"]) do
      put(
        %{
          "resource" => bindings["resource"],
          "contexts" => [
            %{"name" => "record", "resource" => bindings["resource"], "picker" => false}
            | contexts
          ],
          "components" => chosen_in("queue", bindings["queue"], bindings) ++ bindings["evidence"],
          "layout" => %{
            "name" => "review",
            "columns" => [
              column("queue", ["queue"], %{"min" => 280}),
              column("record", ["record"], %{"weight" => 2, "expanded" => true}),
              column("evidence", evidence, %{"min" => 280, "collapse" => true})
            ]
          }
        },
        "title",
        bindings["title"]
      )
    end
  end

  defp contexts(nil), do: {:ok, []}
  defp contexts(contexts) when is_list(contexts), do: {:ok, contexts}
  defp contexts(_other), do: {:error, "`contexts` is an array of contexts"}

  defp names([_ | _] = components) do
    names = for %{"name" => name} <- components, is_binary(name), do: name

    if length(names) == length(components),
      do: {:ok, names},
      else: {:error, "each component of `evidence` needs a `name`"}
  end

  defp names(_other), do: {:error, "`evidence` is an array of components"}
end
