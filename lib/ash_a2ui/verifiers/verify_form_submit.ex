defmodule AshA2ui.Verifiers.VerifyFormSubmit do
  @moduledoc """
  Verifies at compile time that a `:form`'s submit lifecycle (admin catalog
  3.100, `AshA2ui.FormSubmit`) is sound:

    * `confirm_submit`, `submit_working`, `submit_failed`, `cancel_link`,
      `submit_while_empty false` and `pin_action_bar true` are declared on a
      `:form` only, and not on one with nested forms or steps (drawn with
      the basic composition, which has none of them);
    * a dialog's title is not blank, and each `%{name}` in a dialog's title
      or body names a field of the form;
    * a `cancel_link` has an address: `href`, `page`, or both;
    * with `submit_while_empty false`, when the surface's resource is
      resolvable, an action the form runs (either, for a form not bound
      to a context, which creates and updates) refuses at least one of
      the form's fields empty: otherwise the option would hold nothing.

  Raises `Spark.Error.DslError` on failure.
  """

  use Spark.Dsl.Verifier

  alias Ash.Resource.Info, as: ResourceInfo
  alias AshA2ui.{Component, FormSubmit}
  alias Spark.Dsl.Verifier
  alias Spark.Error.DslError

  @impl true
  def verify(dsl_state) do
    module = Verifier.get_persisted(dsl_state, :module)

    dsl_state
    |> Verifier.get_entities([:a2ui])
    |> Enum.filter(&is_struct(&1, Component))
    |> Enum.reduce_while(:ok, fn component, :ok ->
      case problem(component, dsl_state) do
        nil ->
          {:cont, :ok}

        {option, message} ->
          {:halt,
           {:error,
            DslError.exception(
              module: module,
              path: [:a2ui, :component, Component.key(component), option],
              message: message
            )}}
      end
    end)
  end

  defp problem(component, dsl_state) do
    case declared(component) do
      [] -> nil
      [first | _] = options -> form_problem(component, first, options, dsl_state)
    end
  end

  # The submit-lifecycle options and entities the component declares.
  defp declared(component) do
    for {option, set?} <- [
          confirm_submit: not is_nil(component.confirm_submit),
          submit_working: not is_nil(component.submit_working),
          submit_failed: not is_nil(component.submit_failed),
          cancel_link: not is_nil(component.cancel_link),
          submit_while_empty: component.submit_while_empty == false,
          pin_action_bar: component.pin_action_bar == true
        ],
        set?,
        do: option
  end

  defp form_problem(%{name: name}, first, _options, _dsl_state) when name != :form,
    do: {first, "#{first} is only valid on a :form component, not on #{inspect(name)}"}

  defp form_problem(%{nested_forms: [_ | _]}, first, _options, _dsl_state),
    do:
      {first,
       "#{first} cannot be declared on a form with nested forms: it is drawn with the basic " <>
         "composition, which has no confirmation, dialogs, cancel link or pinned bar"}

  defp form_problem(%{steps: [_ | _]}, first, _options, _dsl_state),
    do:
      {first,
       "#{first} cannot be declared on a form with steps: it is drawn with the basic " <>
         "composition, which has no confirmation, dialogs, cancel link or pinned bar"}

  defp form_problem(form, _first, options, dsl_state) do
    blank_title(form) || unknown_placeholder(form) || cancel_problem(form.cancel_link) ||
      if(:submit_while_empty in options, do: empty_problem(form, dsl_state))
  end

  defp blank_title(form) do
    Enum.find_value([:confirm_submit, :submit_working, :submit_failed], fn entity ->
      if blank_title?(Map.get(form, entity)), do: {entity, "#{entity} has a blank title"}
    end)
  end

  defp blank_title?(%{title: title}) when is_binary(title), do: String.trim(title) == ""
  defp blank_title?(_undeclared), do: false

  defp unknown_placeholder(form) do
    fields = Enum.map(form.fields || [], &to_string/1)

    Enum.find_value(FormSubmit.field_texts(form), fn {entity, option, text} ->
      case Enum.reject(FormSubmit.placeholders(text), &(&1 in fields)) do
        [] ->
          nil

        [name | _] ->
          {entity,
           "#{entity} #{option} names %{#{name}}, which is not a field of the form " <>
             "(its fields: #{Enum.join(fields, ", ")})"}
      end
    end)
  end

  defp cancel_problem(%{href: nil, page: nil}),
    do: {:cancel_link, "cancel_link needs an address: href, page, or both"}

  defp cancel_problem(_link), do: nil

  defp empty_problem(form, dsl_state) do
    case target_resource(dsl_state) do
      nil -> nil
      resource -> required_problem(form, resource)
    end
  end

  # A form that creates and updates may hold only one of the two.
  defp required_problem(form, resource) do
    actions = form_actions(resource, form)

    if Enum.all?(actions, &(AshA2ui.RequiredInput.fields(resource, &1, form.fields || []) == [])) do
      {:submit_while_empty,
       "submit_while_empty false holds the submit until each field the action refuses " <>
         "empty has a value, and #{Enum.map_join(actions, " or ", &inspect/1)} refuses none " <>
         "of the form's fields empty (an argument with allow_nil? false, or a required attribute)"}
    end
  end

  # The actions the form runs, as `AshA2ui.ResolvedView` resolves them: a
  # form bound to a context only updates its record.
  defp form_actions(resource, form) do
    create = if form.context, do: nil, else: form.create_action || primary(resource, :create)
    update = form.update_action || primary(resource, :update)

    Enum.reject([create, update], &is_nil/1)
  end

  defp primary(resource, type) do
    case ResourceInfo.primary_action(resource, type) do
      nil -> nil
      action -> action.name
    end
  end

  # The surface's resource: the module being verified when the extension
  # sits on a resource (read through its DSL state), else `for_resource`
  # once it is loaded; `nil` when neither can be read.
  defp target_resource(dsl_state) do
    case Verifier.get_option(dsl_state, [:a2ui], :for_resource) do
      nil ->
        if Ash.Resource.Dsl in Verifier.get_persisted(dsl_state, :extensions, []),
          do: dsl_state

      resource ->
        if Code.ensure_loaded?(resource) and ResourceInfo.resource?(resource), do: resource
    end
  end
end
