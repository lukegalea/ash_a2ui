defmodule AshA2ui.Verifiers.VerifyRefusals do
  @moduledoc """
  Verifies at compile time that a surface can say what refuses the actions that
  its buttons run (see `AshA2ui.Refusal`). Of each rule on an action that a table's
  `row_actions`, the `page_header` or the `pinned_acts` offer:

    * it has no `where`: the button would give reasons that do not refuse the
      action,
    * it reads a calculation of the resource,
    * which is not computed from a field of another record that a field policy can
      hide, because nothing then says whether the reader may know it. A field policy
      on the calculation itself settles that.

  A resource is not checked when it cannot be loaded yet (cross-module compile
  ordering), as in the other verifiers.
  """

  use Spark.Dsl.Verifier

  alias Ash.Resource.Info, as: ResourceInfo
  alias AshA2ui.{Component, Mark, PageHeader, PinnedActs, Refusal}
  alias Spark.Dsl.Verifier
  alias Spark.Error.DslError

  @impl true
  def verify(dsl_state) do
    module = Verifier.get_persisted(dsl_state, :module)
    entities = Verifier.get_entities(dsl_state, [:a2ui])
    target = Verifier.get_option(dsl_state, [:a2ui], :for_resource) || dsl_state

    problem =
      Enum.find_value(offered(entities, target), fn {path, resource, action} ->
        message = readable?(resource) && problem(resource, action)
        message && {path, message}
      end)

    case problem do
      nil ->
        :ok

      {path, message} ->
        {:error, DslError.exception(module: module, path: path, message: message)}
    end
  end

  @doc false
  # A resource that extends AshA2ui itself is its DSL state while it compiles.
  def readable?(resource) when is_map(resource), do: true
  def readable?(resource), do: Code.ensure_loaded?(resource) and ResourceInfo.resource?(resource)

  @doc false
  # {path, resource, action} of each button that acts on the one record it stands for.
  def offered(entities, target) do
    contexts =
      for %AshA2ui.Context{} = each <- entities, into: %{}, do: {each.name, each.resource}

    rows =
      for %Component{name: :table, row_actions: actions} = table <- entities,
          action <- actions,
          do: {[:a2ui, :component, Component.key(table), :row_actions], target, action}

    buttons =
      for %place{context: context, actions: actions} when place in [PageHeader, PinnedActs] <-
            entities,
          act <- actions,
          run = PageHeader.Action.act(act),
          not is_nil(run),
          resource = contexts[context],
          do: {[:a2ui, section(place), act.name], resource, run}

    rows ++ buttons
  end

  defp section(PageHeader), do: :page_header
  defp section(PinnedActs), do: :pinned_acts

  defp problem(resource, action) do
    Enum.find_value(Refusal.validations(resource, action), fn {where, opts} ->
      name = opts[:reasons]
      message(resource, name, where) && "#{inspect(action)} #{message(resource, name, where)}"
    end)
  end

  defp message(_resource, name, [_ | _]) do
    "is refused by AshA2ui.Refusal with a `where`, which a surface cannot follow: its button " <>
      "would give reasons that do not refuse it. Put the condition in #{inspect(name)}"
  end

  defp message(resource, name, _where) do
    if is_nil(ResourceInfo.calculation(resource, name)) do
      "is refused by AshA2ui.Refusal with #{inspect(name)}, which is not a calculation of " <>
        "its resource"
    else
      why = unsettled(resource, name)
      why && "is refused with the words of #{inspect(name)}, " <> why
    end
  end

  @doc false
  # Why nothing says whether a reader may know what the calculation `name` tells, or nil.
  def unsettled(resource, name) do
    # A resource that is still compiling cannot be asked about its policies.
    with false <- is_map(resource) or Mark.hideable?(resource, name),
         {other, field} <- Mark.hidden_elsewhere(resource, name) do
      field = if field == :any, do: "a field", else: inspect(field)

      "which is computed from #{field} of #{inspect(other)}. A field policy can hide that " <>
        "from a reader, and #{inspect(name)} would tell them of it. Put a field policy on " <>
        "#{inspect(name)} that says who may see it"
    else
      _settled -> nil
    end
  end
end
