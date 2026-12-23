defmodule AshA2ui.Dynamic.Recipes do
  @moduledoc false
  # The recipes the host configured (`AshA2ui.Dynamic.Recipe`), and the spec that one of them
  # makes of its bindings.

  alias AshA2ui.Dynamic.{Bounds, Error, HostCall, Serializer}

  @keys ~w(recipe bindings)
  @name ~r/\A[a-z][a-z0-9_]{0,63}\z/

  @doc "The configured recipes, by name. Raises on one that is wrong: it is the host's."
  @spec all() :: %{String.t() => AshA2ui.Dynamic.Recipe.t()}
  def all do
    recipes =
      :ash_a2ui
      |> ScopedEnv.get_env(:recipes, [])
      |> Enum.flat_map(fn module -> Enum.map(module.recipes(), &valid!(&1, module)) end)

    names = Enum.map(recipes, & &1.name)

    if names != Enum.uniq(names),
      do:
        raise(
          ArgumentError,
          "two recipes are named #{Enum.join(names -- Enum.uniq(names), ", ")}"
        )

    Map.new(recipes, &{&1.name, &1})
  end

  defp valid!(%{name: name, description: text, expand: expand} = recipe, module)
       when is_binary(name) and is_binary(text) and is_function(expand, 1) do
    unless name =~ @name,
      do:
        raise(
          ArgumentError,
          "recipe name #{inspect(name)} of #{inspect(module)} must match #{@name.source}"
        )

    recipe
  end

  defp valid!(other, module) do
    raise ArgumentError,
          "a recipe of #{inspect(module)} must have a name, a description and expand/1, got: " <>
            inspect(other)
  end

  @doc """
  The spec to resolve: the one given, or what the recipe it names makes of its bindings, with
  `"<name>@<fingerprint of the request>"`.
  """
  @spec expand(term) :: {:ok, term, String.t() | nil} | {:error, [Error.t()]}
  def expand(%{"recipe" => name} = spec) do
    with {:ok, recipe} <- named(name),
         :ok <- alone(spec),
         {:ok, bindings} <- bindings(spec),
         {:ok, made} <- make(recipe, bindings),
         do: {:ok, made, "#{name}@#{Serializer.fingerprint(spec)}"}
  end

  def expand(spec), do: {:ok, spec, nil}

  defp named(name) do
    recipes = all()

    case is_binary(name) && recipes[name] do
      %{} = recipe ->
        {:ok, recipe}

      _none when recipes == %{} ->
        refuse("recipe", "the host offers no recipe")

      _none ->
        refuse(
          "recipe",
          "#{inspect(name, printable_limit: 64, limit: 5)} is not a recipe: use one of: #{names(recipes)}"
        )
    end
  end

  defp names(recipes), do: recipes |> Map.keys() |> Enum.sort() |> Enum.join(", ")

  defp alone(spec) do
    case spec |> Map.drop(@keys) |> Map.keys() |> Enum.sort() do
      [] ->
        :ok

      keys ->
        {:error,
         Enum.map(keys, &Error.new(&1, "a spec that names a recipe holds only its bindings"))}
    end
  end

  defp bindings(spec) do
    case Map.get(spec, "bindings", %{}) do
      bindings when is_map(bindings) -> {:ok, bindings}
      _other -> refuse("bindings", "bindings must be a JSON object")
    end
  end

  defp make(%{name: name, expand: expand}, bindings) do
    case HostCall.run("recipe #{name}", fn -> expand.(bindings) end) do
      {:ok, {:error, message}} when is_binary(message) ->
        refuse("bindings", "recipe #{name}: #{message}")

      {:ok, %{} = made} when not is_struct(made) ->
        made(name, made)

      {:ok, _nonsense} ->
        refuse("recipe", "recipe #{name} made no spec of these bindings")

      :failed ->
        refuse("recipe", "recipe #{name} failed on these bindings")
    end
  end

  # Bounded like the spec of a model, and once: what a recipe makes names no recipe.
  defp made(name, spec) do
    if Enum.any?(@keys, &is_map_key(spec, &1)) do
      refuse("recipe", "recipe #{name} names a recipe itself, and a recipe cannot")
    else
      case Bounds.check(spec) do
        :ok -> {:ok, spec}
        {:error, errors} -> {:error, within(errors, name)}
      end
    end
  end

  @doc "Errors about the spec a recipe made, whose paths are not in what the model wrote."
  def within(errors, nil), do: errors

  def within(errors, made_by) do
    [name | _fingerprint] = String.split(made_by, "@")
    Enum.map(errors, &%{&1 | message: "#{&1.message} (in the spec that recipe #{name} made)"})
  end

  defp refuse(path, message), do: {:error, [Error.new(path, message)]}
end
