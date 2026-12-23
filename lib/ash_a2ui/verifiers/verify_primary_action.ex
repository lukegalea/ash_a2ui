defmodule AshA2ui.Verifiers.VerifyPrimaryAction do
  @moduledoc """
  Verifies at compile time that `primary_action` declarations are sound:

    * `primary_action` appears only on `:table` components,
    * the table has a row click to draw: a `select_context`, or a `:form`
      component on the surface with the table reading the surface's own
      resource (the View task),
    * `label_from` is a public attribute, calculation or aggregate of the
      table's resource,
    * `labels`, `variants` and `icons` are declared only alongside
      `label_from`, `labels` values are strings and `variants` values are
      `AshA2ui.PrimaryAction.variants/0`,
    * `icon` is one of `AshA2ui.Column.icons/0`, and `icon_position` is
      declared only alongside `icon` or `icons`,
    * `icons` (admin catalog 3.46) is declared only alongside `label_from`,
      and its values are `AshA2ui.Column.icons/0` or `nil`.

  Skipped for the resource checks when no resource can be resolved
  (standalone UI module without a compilable `for_resource`).

  Raises `Spark.Error.DslError` (surfaced by Spark as a compile-time
  diagnostic) on failure.
  """

  use Spark.Dsl.Verifier

  alias Ash.Resource.Info
  alias AshA2ui.PrimaryAction
  alias Spark.Dsl.Verifier
  alias Spark.Error.DslError

  @impl true
  def verify(dsl_state) do
    module = Verifier.get_persisted(dsl_state, :module)
    components = components(dsl_state)
    form? = Enum.any?(components, &(&1.name == :form))
    target = target_resource(dsl_state)

    components
    |> Enum.filter(& &1.primary_action)
    |> Enum.reduce_while(:ok, fn component, :ok ->
      case verify_component(component, form?, target, module) do
        :ok -> {:cont, :ok}
        {:error, error} -> {:halt, {:error, error}}
      end
    end)
  end

  defp verify_component(component, form?, target, module) do
    key = AshA2ui.Component.key(component)
    action = component.primary_action

    with :ok <- verify_table(component, key, module),
         :ok <- verify_row_click(component, form?, key, module),
         :ok <- verify_mappings(action, key, module),
         :ok <- verify_icon(action, key, module) do
      verify_label_from(action, component, target, key, module)
    end
  end

  defp verify_table(%{name: :table}, _key, _module), do: :ok

  defp verify_table(_component, key, module) do
    error(
      module,
      key,
      "component #{inspect(key)} declares a primary_action: `primary_action` is only " <>
        "supported on :table components"
    )
  end

  # The primary action IS the row click; a table without one has nothing to
  # draw. A `row_opens` table's click is its link navigation (catalog 3.89)
  # — a click to draw all the same.
  defp verify_row_click(%{select_context: context}, _form?, _key, _module)
       when not is_nil(context),
       do: :ok

  defp verify_row_click(%{row_opens: field}, _form?, _key, _module)
       when not is_nil(field),
       do: :ok

  defp verify_row_click(%{resource: nil}, true, _key, _module), do: :ok

  defp verify_row_click(_component, _form?, key, module) do
    error(
      module,
      key,
      "table #{inspect(key)} declares a primary_action but has no row click to draw: " <>
        "declare `select_context`, `row_opens`, or a :form component on the surface " <>
        "(the View task of a table over the surface's own resource)"
    )
  end

  defp verify_mappings(
         %{label_from: nil, labels: labels, variants: variants, icons: icons},
         key,
         module
       )
       when labels != [] or variants != [] or icons != [] do
    error(
      module,
      key,
      "the primary_action of table #{inspect(key)} declares labels, variants or icons " <>
        "without label_from: they are picked by the label_from field's value"
    )
  end

  defp verify_mappings(action, key, module) do
    cond do
      not Enum.all?(action.labels, fn {_value, label} -> is_binary(label) end) ->
        error(
          module,
          key,
          "the primary_action of table #{inspect(key)} has a non-string label in " <>
            "labels: #{inspect(action.labels)}"
        )

      not Enum.all?(action.variants, fn {_value, variant} ->
        variant in PrimaryAction.variants()
      end) ->
        error(
          module,
          key,
          "the primary_action of table #{inspect(key)} has an unknown variant in " <>
            "variants: #{inspect(action.variants)} (variants are " <>
            "#{inspect(PrimaryAction.variants())})"
        )

      not Enum.all?(action.icons, fn {_value, icon} ->
        is_nil(icon) or icon in AshA2ui.Column.icons()
      end) ->
        error(
          module,
          key,
          "the primary_action of table #{inspect(key)} has an unknown icon in icons: " <>
            "#{inspect(action.icons)} (icons are #{inspect(AshA2ui.Column.icons())}, or nil " <>
            "for none)"
        )

      true ->
        :ok
    end
  end

  defp verify_icon(%{icon: nil, icons: [], icon_position: position}, key, module)
       when not is_nil(position) do
    error(
      module,
      key,
      "the primary_action of table #{inspect(key)} declares icon_position without icon " <>
        "or icons"
    )
  end

  defp verify_icon(%{icon: nil}, _key, _module), do: :ok

  defp verify_icon(%{icon: icon}, key, module) do
    if icon in AshA2ui.Column.icons() do
      :ok
    else
      error(
        module,
        key,
        "the primary_action of table #{inspect(key)} has an unknown icon #{inspect(icon)} " <>
          "(icons are #{inspect(AshA2ui.Column.icons())})"
      )
    end
  end

  defp verify_label_from(%{label_from: nil}, _component, _target, _key, _module), do: :ok
  defp verify_label_from(_action, _component, nil, _key, _module), do: :ok

  defp verify_label_from(action, component, target, key, module) do
    resource = AshA2ui.Component.resource(component, target)
    name = action.label_from

    if public_field?(resource, name) do
      :ok
    else
      error(
        module,
        key,
        "the primary_action of table #{inspect(key)} has label_from #{inspect(name)}, which " <>
          "is not a public attribute, calculation or aggregate of the table's resource"
      )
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
       path: [:a2ui, :component, key, :primary_action],
       message: message
     )}
  end

  defp components(dsl_state) do
    dsl_state
    |> Verifier.get_entities([:a2ui])
    |> Enum.filter(&is_struct(&1, AshA2ui.Component))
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
