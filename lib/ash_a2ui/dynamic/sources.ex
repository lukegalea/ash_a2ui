defmodule AshA2ui.Dynamic.Sources do
  @moduledoc false
  # What the `"source"` of a spec's component may name (the `:sources` option of
  # `AshA2ui.Dynamic.resolve/2`). The host gives each a name. A spec gives the name back,
  # which is compared as text: it never becomes a module, an action or an atom.

  alias Ash.Resource.Info
  alias AshA2ui.Dynamic.Error

  # The callbacks that make a module a source for a kind of component.
  @callbacks [
    tree: [roots: 1, children: 2],
    graph: [graph: 2],
    diff: [load: 2],
    log_tail: [tail: 2, topic: 2],
    tape: [marks: 2],
    receipt: [explain: 2]
  ]
  # The kinds that draw the rows of a generic action.
  @row_kinds [:chart, :report]
  @kinds @row_kinds ++ Keyword.keys(@callbacks)

  @type grant :: %{
          required(:kinds) => [atom],
          optional(:module) => module,
          optional(:resource) => module,
          optional(:action) => Ash.Resource.Actions.Action.t(),
          optional(:fields) => [atom],
          optional(:simulated) => boolean,
          optional(:synthetic) => boolean | nil
        }

  @doc "The kinds of component that have a source."
  def kinds, do: @kinds

  @doc "The grants by name. Raises on one that is wrong: they are host configuration."
  @spec new!(%{String.t() => module | {module, atom, keyword}}) :: %{String.t() => grant}
  def new!(sources) do
    Map.new(sources, fn {name, source} ->
      unless is_binary(name) and name =~ ~r/\A[a-zA-Z][a-zA-Z0-9_]{0,63}\z/ do
        raise ArgumentError, "source name #{inspect(name)} must match ^[a-zA-Z]\\w{0,63}$"
      end

      {name, grant!(name, source)}
    end)
  end

  defp grant!(name, {resource, action_name, opts}) when is_list(opts) do
    opts = Keyword.validate!(opts, [:fields, :synthetic, simulated: false])

    action = generic_action!(name, resource, action_name)
    fields = opts[:fields]

    unless is_list(fields) and fields != [] and Enum.all?(fields, &is_atom/1) do
      raise ArgumentError,
            "source #{name}: `fields` lists the keys of the action's rows a spec may show"
    end

    unless opts[:simulated] in [true, false] and opts[:synthetic] in [true, false, nil] do
      raise ArgumentError, "source #{name}: `simulated` and `synthetic` are booleans"
    end

    # Only a chart says that its rows are simulated or made up.
    labelled? = opts[:simulated] or opts[:synthetic] == true

    %{
      kinds: if(labelled?, do: [:chart], else: @row_kinds),
      resource: resource,
      action: action,
      fields: fields,
      simulated: opts[:simulated],
      synthetic: opts[:synthetic]
    }
  end

  defp grant!(name, module) when is_atom(module) and not is_nil(module) do
    Code.ensure_loaded!(module)

    kinds =
      for {kind, callbacks} <- @callbacks,
          Enum.all?(callbacks, fn {fun, arity} -> function_exported?(module, fun, arity) end),
          do: kind

    if kinds == [],
      do: raise(ArgumentError, "source #{name}: #{inspect(module)} is a source of no component")

    %{kinds: kinds, module: module}
  end

  defp grant!(name, other) do
    raise ArgumentError,
          "source #{name} must be a module, or {resource, action, fields: [...]}, got: " <>
            inspect(other)
  end

  defp generic_action!(name, resource, action_name) do
    unless Info.resource?(resource),
      do: raise(ArgumentError, "source #{name}: #{inspect(resource)} is not an Ash resource")

    case Info.action(resource, action_name) do
      %{type: :action} = action ->
        action

      _other ->
        raise ArgumentError,
              "source #{name}: #{inspect(action_name)} is not a generic action of #{inspect(resource)}"
    end
  end

  @doc "The names that serve a component of `kind`, sorted."
  def names(grants, kind),
    do: for({name, %{kinds: kinds}} <- Enum.sort(grants), kind in kinds, do: name)

  @doc "What the sources offer, in words for whoever writes the spec."
  def describe(grants) do
    Enum.map_join(Enum.sort(grants), " ", fn {name, grant} ->
      "#{name} is for a #{Enum.join(grant.kinds, " or ")}#{offers(grant)}."
    end)
  end

  defp offers(%{fields: fields} = grant) do
    labels =
      Enum.filter([simulated: grant.simulated, "made up": grant.synthetic], fn {_, told} ->
        told == true
      end)

    " over #{grant.resource |> Module.split() |> List.last()}, row keys #{Enum.join(fields, ", ")}" <>
      case params(grant) do
        [] -> ""
        params -> ", parameters #{Enum.join(params, ", ")}"
      end <> Enum.map_join(labels, fn {word, _told} -> ", its rows are #{word}" end)
  end

  defp offers(_module_grant), do: ""

  @doc "The grant a component of `kind`, on a surface over `resource`, names at `path`."
  @spec fetch(%{String.t() => grant}, term, atom, module, String.t()) ::
          {:ok, grant} | {:error, [Error.t()]}
  def fetch(grants, name, kind, resource, path) do
    grant = if is_binary(name), do: grants[name]

    cond do
      is_nil(grant) or kind not in grant.kinds ->
        offered =
          case names(grants, kind) do
            [] -> "the host offers none for a #{kind}"
            names -> "use one of: #{Enum.join(names, ", ")}"
          end

        problem =
          if is_nil(name),
            do: "a #{kind} names its source",
            else: "#{inspect(name)} is not a source of a #{kind}"

        {:error, [Error.new(path, "#{problem}: #{offered}")]}

      Map.get(grant, :resource, resource) != resource ->
        {:error, [Error.new(path, "source #{name} is not of the resource this surface renders")]}

      true ->
        {:ok, grant}
    end
  end

  @doc """
  The arguments of a grant's action that a reader may fill in. One that is not public is
  the host's own, and is not offered.
  """
  def params(%{action: action}),
    do: for(%{public?: true, name: name} <- action.arguments, do: name)

  @doc "The name of the grant a declared component's source was given, or `nil`."
  @spec name_of(%{String.t() => grant}, AshA2ui.Component.t(), module) :: String.t() | nil
  def name_of(grants, component, resource) do
    Enum.find_value(Enum.sort(grants), fn {name, grant} ->
      if component.name in grant.kinds and same?(grant, component, resource), do: name
    end)
  end

  defp same?(%{module: module}, component, _resource), do: component.source == module

  defp same?(grant, component, resource) do
    {grant.resource, grant.action.name} == {resource, component.action} and
      (component.name == :report or
         {grant.simulated, grant.synthetic} == {component.simulated, component.synthetic})
  end
end
