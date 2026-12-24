defmodule AshA2ui.StartValue do
  @moduledoc """
  What a form's input starts with (admin catalog 3.103).

  A form sends every one of its fields, so an input that starts empty but
  that the action fills in from a default would send a value the person never
  saw: a switch drawn off whose argument defaults to `true` turns reminders on.
  Each form field therefore starts with, in order:

    1. on an edit form, the record's value of the field's `default_from` (a
       public field of the record, read with it as the actor), when it has
       one;
    2. the field's declared `default` (on its `field` or `argument` entity);
    3. the default of the form's action argument of that name, or on a create
       form of the attribute, when that default is a value (a function or an
       MFA default is worked out by the action when it runs, so the input
       starts empty);

  and empty otherwise. On an edit form a field whose attribute the record
  holds a value for always keeps that value, as before: a start is for an
  argument the record does not hold, or an attribute it holds no value for.
  `default_from` is read only on an edit form (a create form has no record).
  Start values are a form's: prompts, reports and editable documents ignore
  `default`, `default_from` and `required`. Upload fields and nested
  forms keep their own start (`AshA2ui.ResolvedView.initial_form/1`).

  The values go out as `/form/<field>` in the same shape as a record's
  values (`AshA2ui.WireValue.input/2`). The action stays the rule: a start
  value is a value the person sees and may change, not one the server trusts.

      argument :reminders_enabled do
        widget :switch          # starts on: the argument's `default true`
      end

      argument :pmc_signer_email do
        default_from :suggested_signer_email
      end
  """

  alias Ash.Resource.Info, as: ResourceInfo
  alias AshA2ui.{ResolvedView, WireValue}

  @doc """
  The start values of the view's form fields in `mode` (`:create` or
  `:edit`), as `%{"field" => wire value}`: only the fields that have one.
  `record` is the record an edit form edits (`nil` before there is one).
  """
  @spec values(ResolvedView.t(), :create | :edit, Ash.Resource.record() | nil) :: %{
          String.t() => term
        }
  def values(view, mode, record \\ nil)

  def values(%ResolvedView{} = view, mode, record) do
    action = action(view, mode)

    for name <- fields(view),
        not Map.has_key?(view.uploads, name),
        not Map.has_key?(view.nested_forms, name),
        {:ok, value} <- [start(view, action, mode, record, name)],
        into: %{},
        do: {to_string(name), WireValue.input(value, view.l10n)}
  end

  @doc """
  The fields of the record the view's form fields start from
  (`default_from`): loaded with the record an edit form edits.
  """
  @spec loads(ResolvedView.t()) :: [atom]
  def loads(%ResolvedView{} = view) do
    for name <- fields(view),
        %{default_from: from} when is_atom(from) and not is_nil(from) <- [view.fields[name]],
        uniq: true,
        do: from
  end

  defp fields(view) do
    case Enum.find(view.components, &(&1.name == :form)) do
      %{fields: fields} when is_list(fields) -> fields
      _no_form -> []
    end
  end

  defp action(view, :create),
    do: view.create_action && ResourceInfo.action(view.resource, view.create_action)

  defp action(view, :edit),
    do: view.update_action && ResourceInfo.action(view.resource, view.update_action)

  defp start(view, action, mode, record, name) do
    field = view.fields[name] || %{}

    with :none <- held(view, mode, record, action, name),
         :none <- from_record(record, Map.get(field, :default_from)),
         :none <- declared(Map.get(field, :default)) do
      action_default(view.resource, action, mode, name)
    end
  end

  # An edit form shows what the record holds: a field whose attribute has a
  # value keeps it (sent by the form's own read), whatever start the surface
  # declares, so an untouched save never writes a start over real data. An
  # empty one starts as an argument the record does not hold does.
  defp held(view, :edit, record, _action, name) do
    with %{} <- ResourceInfo.attribute(view.resource, name),
         %{} <- record,
         value when not is_nil(value) <- Map.get(record, name) do
      :held
    else
      _empty -> :none
    end
  end

  defp held(_view, :create, _record, _action, _name), do: :none

  defp from_record(nil, _from), do: :none
  defp from_record(_record, nil), do: :none

  defp from_record(record, from) do
    case Map.get(record, from) do
      nil -> :none
      %Ash.NotLoaded{} -> :none
      %Ash.ForbiddenField{} -> :none
      value -> {:ok, value}
    end
  end

  defp declared(nil), do: :none
  defp declared(value), do: {:ok, value}

  defp action_default(_resource, nil, _mode, _name), do: :none

  defp action_default(resource, action, mode, name) do
    case Enum.find(action.arguments, &(&1.name == name)) do
      %{default: default} ->
        literal(default)

      nil when mode == :create ->
        case ResourceInfo.attribute(resource, name) do
          %{default: default} -> literal(default)
          nil -> :none
        end

      nil ->
        :none
    end
  end

  defp literal(nil), do: :none
  defp literal(default) when is_function(default), do: :none

  defp literal({module, function, args})
       when is_atom(module) and is_atom(function) and is_list(args),
       do: :none

  defp literal(default), do: {:ok, default}
end
