defmodule AshA2ui.Verifiers.VerifyRowLink do
  @moduledoc """
  Verifies at compile time that `row_link` declarations are sound:

    * `row_link` appears only on `:table` components,
    * its `label` is not blank,
    * its `icon`, when declared, is one of `AshA2ui.Column.icons/0`,
    * `href` is a public attribute, calculation or aggregate of the table's
      resource.

  Skipped for the resource check when no resource can be resolved
  (standalone UI module without a compilable `for_resource`).

  Raises `Spark.Error.DslError` (surfaced by Spark as a compile-time
  diagnostic) on failure.
  """

  use Spark.Dsl.Verifier

  alias Ash.Resource.Info
  alias Spark.Dsl.Verifier
  alias Spark.Error.DslError

  @impl true
  def verify(dsl_state) do
    module = Verifier.get_persisted(dsl_state, :module)
    target = target_resource(dsl_state)

    dsl_state
    |> Verifier.get_entities([:a2ui])
    |> Enum.filter(&(is_struct(&1, AshA2ui.Component) and not is_nil(&1.row_link)))
    |> Enum.find_value(:ok, &verify_component(&1, target, module))
  end

  defp verify_component(component, target, module) do
    key = AshA2ui.Component.key(component)
    link = component.row_link

    cond do
      component.name != :table ->
        error(
          module,
          key,
          "component #{inspect(key)} declares a row_link: `row_link` is only supported on " <>
            ":table components"
        )

      String.trim(link.label) == "" ->
        error(module, key, "the row_link of table #{inspect(key)} has a blank label")

      not is_nil(link.icon) and link.icon not in AshA2ui.Column.icons() ->
        error(
          module,
          key,
          "the row_link of table #{inspect(key)} has icon #{inspect(link.icon)}, which is not " <>
            "one of #{inspect(AshA2ui.Column.icons())}"
        )

      not is_nil(target) and
          not public_field?(AshA2ui.Component.resource(component, target), link.href) ->
        error(
          module,
          key,
          "the row_link of table #{inspect(key)} has href #{inspect(link.href)}, which is not " <>
            "a public attribute, calculation or aggregate of the table's resource"
        )

      true ->
        nil
    end
  end

  defp public_field?(resource, name) do
    Enum.any?(
      [
        Info.public_attribute(resource, name),
        Info.public_calculation(resource, name),
        Info.public_aggregate(resource, name)
      ],
      & &1
    )
  end

  defp error(module, key, message) do
    {:error,
     DslError.exception(
       module: module,
       path: [:a2ui, :component, key, :row_link],
       message: message
     )}
  end

  defp target_resource(dsl_state) do
    case Verifier.get_option(dsl_state, [:a2ui], :for_resource) do
      nil ->
        if Ash.Resource.Dsl in Verifier.get_persisted(dsl_state, :extensions, []),
          do: dsl_state

      resource ->
        if Code.ensure_loaded?(resource) and Info.resource?(resource), do: resource
    end
  end
end
