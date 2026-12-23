defmodule AshA2ui.Switch do
  @moduledoc """
  A boolean drawn as a switch (admin catalog 3.101), and the switch on a
  `:detail` card that runs an action as soon as it is turned.

  `widget :switch` draws a boolean as a switch instead of a check box: on a
  form the admin `CheckBox` with `variant: "switch"`, bound to the form like
  any input. On a `:detail` card a field with a `field_action` draws its
  value as a switch that is the action's control, in place of its button;
  without one it shows its value as any boolean does.

      component :detail, :reminders do
        context :order
        fields [:reminders_enabled]
      end

      field :reminders_enabled do
        label "Remind every 3 days"
        help "A reminder goes out every 3 days until it is answered."
        widget :switch
        field_action :set_reminders
      end

  Turning it sends the field action's `field_action` call with the value
  the person chose (`"value"`, a boolean). The server finds the action in
  the field's declaration, never in the call, reads the card's record
  again through its context, and runs the action on it as the actor with
  the value as the field's input (the action accepts the attribute, or
  takes an argument of its name; and the field's name as `:field` when it
  takes one, as for any field action). The card's record is then read
  again and sent, so the switch shows what was stored. A failure is said in
  the surface's feedback, and the switch, which never wrote the data model,
  shows the stored value again.

  Whether the person may turn it is `_switch_<field>` in the card's record
  (`data/4`): the record offers the action (`field_action_visible`), the
  surface is not pinned to another moment, and `Ash.can?/3` lets the actor
  run the action on the record with the other value. A switch the person
  may not turn is drawn disabled, with its value.
  """

  alias Ash.Resource.Info, as: ResourceInfo
  alias AshA2ui.ResolvedView

  @doc "Whether `field` is drawn as a switch."
  @spec switch?(AshA2ui.Field.t() | nil) :: boolean
  def switch?(%AshA2ui.Field{widget: :switch}), do: true
  def switch?(_field), do: false

  @doc "Whether `field` is a switch that runs its `field_action` when it is turned."
  @spec toggle?(AshA2ui.Field.t() | nil) :: boolean
  def toggle?(%AshA2ui.Field{widget: :switch, field_action: action}) when not is_nil(action),
    do: true

  def toggle?(_field), do: false

  @doc "The key of the record that says whether the switch of `field` may be turned."
  @spec key(atom) :: String.t()
  def key(field), do: "_switch_#{field}"

  @doc """
  The switches' data for the record of `context`: `_switch_<field>` for
  each switch with an action on a `:detail` card reading that context
  (`offered?/3`). `%{}` when there is none.
  """
  @spec data(ResolvedView.t(), atom, struct(), keyword) :: %{String.t() => boolean}
  def data(%ResolvedView{} = view, context, record, opts) do
    for %{context: ^context, fields: fields, component: component} <- view.details,
        Map.get(component, :world) != :live,
        name <- fields,
        field = view.fields[name],
        toggle?(field),
        into: %{},
        do: {key(name), offered?(field, record, opts)}
  end

  @doc """
  Whether the person may turn the switch of `field` on `record`: the record
  offers its action (`field_action_visible`), the surface is not pinned to
  another moment, and `Ash.can?/3` lets the actor run it with the other
  value (`maybe_is: false`: a check that cannot decide is a no). With
  `authorize?: false`, as the action then runs, only the first two.
  """
  @spec offered?(AshA2ui.Field.t(), struct(), keyword) :: boolean
  def offered?(%AshA2ui.Field{} = field, record, opts) do
    ResolvedView.field_action_offered?(field, record) and not AshA2ui.AsOf.pinned?(opts) and
      allowed?(field, record, opts)
  end

  defp allowed?(field, %resource{} = record, opts) do
    if Keyword.get(opts, :authorize?, true) == false do
      true
    else
      action = field.field_action
      value = Map.get(record, field.name) != true

      Ash.can?(
        {record, action, inputs(field, resource, value)},
        opts[:actor],
        Keyword.merge([tenant: opts[:tenant], maybe_is: false], in_world(opts, resource, action))
      ) == true
    end
  rescue
    # What the action must carry in this world is not known: it cannot run.
    AshA2ui.World.Refused -> false
  end

  defp in_world(opts, resource, action) do
    if AshA2ui.World.of(opts),
      do:
        opts |> AshA2ui.World.action_opts(resource, action) |> Keyword.take([:tenant, :context]),
      else: []
  end

  @doc """
  The value a call to turn the switch carries (`"value"`, a boolean), or
  `:error` when it carries none.
  """
  @spec value(map) :: {:ok, boolean} | :error
  def value(%{"value" => value}) when is_boolean(value), do: {:ok, value}
  def value(_context), do: :error

  @doc """
  The input the switch of `field` runs its action with on a record of
  `resource`: the value as the field's input, and the field's name as the
  action's `:field` argument when it takes one.
  """
  @spec inputs(AshA2ui.Field.t(), module, boolean) :: map
  def inputs(%AshA2ui.Field{name: name, field_action: action}, resource, value) do
    base = %{name => value}

    case ResourceInfo.action(resource, action) do
      %{arguments: arguments} ->
        if Enum.any?(arguments, &(&1.name == :field)),
          do: Map.put(base, :field, Atom.to_string(name)),
          else: base

      _other ->
        base
    end
  end

  @doc """
  Why `field` may not be a switch, or `nil`: a switch draws a boolean, and
  a switch with an action needs one that takes the value (it accepts the
  attribute, or takes an argument of its name). `resource` is the record's.
  """
  @spec error(AshA2ui.Field.t(), module) :: String.t() | nil
  def error(%AshA2ui.Field{widget: :switch, name: name} = field, resource) do
    cond do
      not boolean?(resource, name) ->
        "field #{inspect(name)} is drawn as a :switch but is not a boolean of the record " <>
          "that draws it"

      toggle?(field) and not takes?(resource, field.field_action, name) ->
        "field #{inspect(name)} is a :switch whose field_action #{inspect(field.field_action)} " <>
          "does not take it: the action must accept #{inspect(name)} or take an argument of " <>
          "that name"

      true ->
        nil
    end
  end

  def error(_field, _resource), do: nil

  defp boolean?(resource, name) do
    case ResourceInfo.attribute(resource, name) || ResourceInfo.calculation(resource, name) do
      %{type: type} -> AshA2ui.LongText.base_type(type) == Ash.Type.Boolean
      nil -> false
    end
  end

  defp takes?(resource, action, name) do
    case ResourceInfo.action(resource, action) do
      %{arguments: arguments} = action ->
        Enum.any?(arguments, &(&1.name == name)) or name in (Map.get(action, :accept) || [])

      nil ->
        false
    end
  end
end
