defmodule AshA2ui.Verifiers.VerifySaveBar do
  @moduledoc """
  Verifies at compile time that a `save_bar` (admin catalog 3.11) is sound:

    * its `context` is a declared context,
    * the surface has an editable `:detail` card for it to save,
    * a `:detail` card declaring `editable` has a `save_bar` to save it
      (nothing else would write its changes),
    * when the context's resource is resolvable: its `confirm`'s
      `then_action` is an update action of it, `then_visible` a field
      of it, a `show_while_waiting` field (3.14) a field of it, and so is
      a `show_always` field (3.93),
    * each `saved_message_when` pair (3.98) names, once, a public boolean
      attribute, calculation or aggregate of the bar's record (when
      resolvable), with a message that is not blank.

  Raises `Spark.Error.DslError` on failure.
  """

  use Spark.Dsl.Verifier

  alias Ash.Resource.Info, as: ResourceInfo
  alias Spark.Dsl.Verifier
  alias Spark.Error.DslError

  @impl true
  def verify(dsl_state) do
    module = Verifier.get_persisted(dsl_state, :module)
    entities = Verifier.get_entities(dsl_state, [:a2ui])
    bar = Enum.find(entities, &is_struct(&1, AshA2ui.SaveBar))

    editable_details =
      Enum.filter(entities, &match?(%AshA2ui.Component{name: :detail, editable: %{}}, &1))

    contexts =
      for %AshA2ui.Context{} = context <- entities, into: %{}, do: {context.name, context}

    verify_bar(bar, editable_details, contexts, module)
  end

  defp verify_bar(nil, [], _contexts, _module), do: :ok

  defp verify_bar(nil, [detail | _], _contexts, module) do
    key = AshA2ui.Component.key(detail)

    {:error,
     DslError.exception(
       module: module,
       path: [:a2ui, :component, key, :editable],
       message:
         "detail #{inspect(key)} declares an editable block but the surface has no " <>
           "save_bar: its changes wait for the bar's Save"
     )}
  end

  defp verify_bar(_bar, [], _contexts, module) do
    {:error,
     DslError.exception(
       module: module,
       path: [:a2ui, :save_bar],
       message: "save_bar saves editable :detail cards, and the surface declares none"
     )}
  end

  defp verify_bar(bar, _details, contexts, module) do
    case Map.get(contexts, bar.context) do
      nil ->
        {:error,
         DslError.exception(
           module: module,
           path: [:a2ui, :save_bar, :context],
           message: "save_bar context #{inspect(bar.context)} is not a declared context"
         )}

      context ->
        with :ok <- verify_show_field(bar, context.resource, module),
             :ok <- verify_always_field(bar, context.resource, module),
             :ok <- verify_saved_messages(bar, context.resource, module) do
          verify_confirm(bar.confirm, context.resource, module)
        end
    end
  end

  defp verify_show_field(bar, resource, module),
    do: verify_gate(AshA2ui.SaveBar.show_field(bar), :show_while_waiting, resource, module)

  defp verify_always_field(bar, resource, module),
    do: verify_gate(AshA2ui.SaveBar.always_field(bar), :show_always, resource, module)

  # Catalog 3.98: each pair a field of the bar's record, named once, with
  # a message.
  defp verify_saved_messages(bar, resource, module) do
    path = [:a2ui, :save_bar, :saved_message_when]

    bar.saved_message_when
    |> Enum.reduce_while({:ok, MapSet.new()}, fn {field, text}, {:ok, seen} ->
      case saved_message_problem(field, text, seen, resource) do
        nil ->
          {:cont, {:ok, MapSet.put(seen, field)}}

        problem ->
          {:halt,
           {:error,
            DslError.exception(
              module: module,
              path: path,
              message: "save_bar saved_message_when " <> problem
            )}}
      end
    end)
    |> case do
      {:ok, _seen} -> :ok
      error -> error
    end
  end

  defp saved_message_problem(field, text, seen, resource) do
    cond do
      MapSet.member?(seen, field) ->
        "names #{inspect(field)} more than once"

      not is_binary(text) or String.trim(text) == "" ->
        "#{inspect(field)} has a blank message"

      not resolvable?(resource) ->
        nil

      true ->
        saved_field_problem(field, field?(resource, field), resource)
    end
  end

  # The field is read with the bar's record and its value sent to the
  # client, and the message is said only on `true`: a public boolean.
  defp saved_field_problem(field, nil, resource),
    do:
      "#{inspect(field)} is not an attribute, calculation or aggregate of " <>
        inspect(resource)

  defp saved_field_problem(field, %{public?: false}, resource),
    do: "#{inspect(field)} is not public on #{inspect(resource)}"

  defp saved_field_problem(field, found, resource) do
    if boolean?(resource, found),
      do: nil,
      else: "#{inspect(field)} is not a boolean field of #{inspect(resource)}"
  end

  defp boolean?(resource, %Ash.Resource.Aggregate{} = aggregate) do
    case ResourceInfo.aggregate_type(resource, aggregate) do
      {:ok, type} -> Ash.Type.get_type(type) == Ash.Type.Boolean
      _unresolved -> false
    end
  end

  defp boolean?(_resource, %{type: type}), do: Ash.Type.get_type(type) == Ash.Type.Boolean

  defp verify_gate(field, option, resource, module) do
    cond do
      is_nil(field) ->
        :ok

      not resolvable?(resource) ->
        :ok

      field?(resource, field) ->
        :ok

      true ->
        {:error,
         DslError.exception(
           module: module,
           path: [:a2ui, :save_bar, option],
           message:
             "save_bar #{option} #{inspect(field)} is not an attribute, " <>
               "calculation or aggregate of #{inspect(resource)}"
         )}
    end
  end

  defp resolvable?(resource),
    do: is_atom(resource) and Code.ensure_loaded?(resource) and ResourceInfo.resource?(resource)

  defp field?(resource, field) do
    ResourceInfo.attribute(resource, field) || ResourceInfo.calculation(resource, field) ||
      ResourceInfo.aggregate(resource, field)
  end

  defp verify_confirm(nil, _resource, _module), do: :ok

  defp verify_confirm(confirm, resource, module) do
    if resolvable?(resource) do
      with :ok <- verify_then_action(confirm, resource, module),
           :ok <- verify_then_visible(confirm, resource, module) do
        verify_then_action_when(confirm, resource, module)
      end
    else
      :ok
    end
  end

  defp verify_then_action(%{then_action: nil}, _resource, _module), do: :ok

  defp verify_then_action(%{then_action: action}, resource, module) do
    case ResourceInfo.action(resource, action) do
      %{type: :update} ->
        :ok

      _missing_or_not_update ->
        {:error,
         DslError.exception(
           module: module,
           path: [:a2ui, :save_bar, :confirm, :then_action],
           message:
             "save_bar confirm then_action #{inspect(action)} is not an update action of " <>
               inspect(resource)
         )}
    end
  end

  # 3.105: each `then_action_when` pair names a field of the bar's record and
  # an update action of it; the choice needs a `then_action` to fall back on.
  defp verify_then_action_when(%{then_action_when: []}, _resource, _module), do: :ok

  defp verify_then_action_when(%{then_action: nil}, _resource, module),
    do:
      {:error,
       DslError.exception(
         module: module,
         path: [:a2ui, :save_bar, :confirm, :then_action_when],
         message:
           "save_bar confirm then_action_when needs a then_action: it chooses another " <>
             "action on some records, and the then_action on the rest"
       )}

  defp verify_then_action_when(%{then_action_when: pairs}, resource, module) do
    Enum.reduce_while(pairs, :ok, fn pair, :ok ->
      case then_pair_problem(pair, resource) do
        nil ->
          {:cont, :ok}

        message ->
          {:halt,
           {:error,
            DslError.exception(
              module: module,
              path: [:a2ui, :save_bar, :confirm, :then_action_when],
              message: "save_bar confirm then_action_when #{inspect([pair])} " <> message
            )}}
      end
    end)
  end

  # The gate is read with the bar's record and its value sent to the client
  # (`_then_offered` is computed from it), and the pair holds only on `true`:
  # a public boolean, as `saved_message_when`'s.
  defp then_pair_problem({field, action}, resource) when is_atom(field) and is_atom(action) do
    gate_problem = saved_field_problem(field, field?(resource, field), resource)

    cond do
      gate_problem ->
        "names a field that is unfit: " <> gate_problem

      not match?(%{type: :update}, ResourceInfo.action(resource, action)) ->
        "names #{inspect(action)}, which is not an update action of #{inspect(resource)}"

      true ->
        nil
    end
  end

  defp then_pair_problem(other, _resource),
    do: "expects `field: action` pairs, got #{inspect(other)}"

  defp verify_then_visible(%{then_visible: nil}, _resource, _module), do: :ok

  defp verify_then_visible(%{then_visible: visible}, resource, module) do
    if field?(resource, visible) do
      :ok
    else
      {:error,
       DslError.exception(
         module: module,
         path: [:a2ui, :save_bar, :confirm, :then_visible],
         message:
           "save_bar confirm then_visible #{inspect(visible)} is not an attribute, " <>
             "calculation or aggregate of #{inspect(resource)}"
       )}
    end
  end
end
