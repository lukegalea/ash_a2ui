defmodule AshA2ui.Dynamic.Recipe do
  @moduledoc """
  A module of recipes: arrangements that a person wrote, under names a spec can give.

  A spec that names one holds nothing else than what it is made with:

      {"recipe": "review", "bindings": {"resource": "Ticket", ...}}

  The host says which recipes there are. Without this there are none:

      config :ash_a2ui, :recipes, [AshA2ui.Dynamic.Recipes.Review, MyApp.Recipes]

  ## A recipe writes a spec

  `expand` is given the bindings and answers with a spec, or with `{:error, message}`
  when it cannot be made of them. The bindings are untrusted, like any part of a spec.
  What a recipe makes is too: it is resolved as if the model had written it, against the
  same allowlist, sources, bounds and verifiers. A recipe widens nothing.

      defmodule MyApp.Recipes do
        @behaviour AshA2ui.Dynamic.Recipe

        @impl true
        def recipes do
          [
            %{
              name: "ticket_list",
              description: "The tickets. Bindings: `fields`, the columns in order.",
              expand: &ticket_list/1
            }
          ]
        end

        defp ticket_list(%{"fields" => fields}) do
          %{"resource" => "Ticket", "components" => [%{"kind" => "table", "fields" => fields}]}
        end

        defp ticket_list(_bindings), do: {:error, "it needs `fields`"}
      end

  A recipe cannot name another one.

  The `description` is for the model, in `AshA2ui.Dynamic.spec_schema/2`: say what the
  recipe is for and what each binding is.
  """

  @type t :: %{
          name: String.t(),
          description: String.t(),
          expand: (bindings :: map -> spec :: map | {:error, String.t()})
        }

  @doc "The recipes of this module."
  @callback recipes() :: [t]
end
