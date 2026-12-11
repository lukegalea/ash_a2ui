defmodule AshA2ui.Verifiers.VerifyDescription do
  @moduledoc """
  Verifies a surface's `description` (admin catalog 3.33):

    * the surface declares at most one;
    * each `bind` source is `{:page, key}` or `{:context, context, field}`;
    * every `%{name}` placeholder of the text has a source, and every
      source a placeholder;
    * a context source reads a declared context, and its field is a public
      attribute, calculation or aggregate of that context's resource.
  """

  use Spark.Dsl.Verifier

  alias Ash.Resource.Info
  alias AshA2ui.Description
  alias Spark.Dsl.Verifier
  alias Spark.Error.DslError

  @impl true
  def verify(dsl_state) do
    module = Verifier.get_persisted(dsl_state, :module)
    entities = Verifier.get_entities(dsl_state, [:a2ui])

    case Enum.filter(entities, &is_struct(&1, Description)) do
      [] ->
        :ok

      [description] ->
        contexts =
          for %AshA2ui.Context{} = context <- entities, into: %{}, do: {context.name, context}

        description_error(description, contexts, module)

      [_first, _second | _rest] ->
        error(module, [:a2ui, :description], "description is declared more than once")
    end
  end

  defp description_error(description, contexts, module) do
    names = Enum.map(description.bind, fn {name, _source} -> Atom.to_string(name) end)
    placeholders = Description.placeholders(description.text)

    with :ok <- sources_error(description.bind, module),
         :ok <- unbound_error(placeholders -- names, module),
         :ok <- unused_error(names -- placeholders, module) do
      Enum.find_value(description.bind, :ok, &context_error(&1, contexts, module))
    end
  end

  defp sources_error(bind, module) do
    case Enum.find(bind, fn {_name, source} -> not source?(source) end) do
      nil ->
        :ok

      {name, source} ->
        error(
          module,
          [:a2ui, :description, :bind, name],
          "description bind #{inspect(name)} is #{inspect(source)}; give it {:page, key} or " <>
            "{:context, context, field}"
        )
    end
  end

  defp source?({:page, key}), do: is_atom(key)

  defp source?({:context, context, field}), do: is_atom(context) and is_atom(field)

  defp source?(_source), do: false

  defp unbound_error([], _module), do: :ok

  defp unbound_error([name | _rest], module) do
    error(
      module,
      [:a2ui, :description, :bind],
      "description placeholder %{#{name}} has no source; add #{name}: to its bind"
    )
  end

  defp unused_error([], _module), do: :ok

  defp unused_error([name | _rest], module) do
    error(
      module,
      [:a2ui, :description, :bind],
      "description bind #{name} is not a placeholder of its text; add %{#{name}} or remove it"
    )
  end

  defp context_error({_name, {:page, _key}}, _contexts, _module), do: nil

  defp context_error({name, {:context, context, field}}, contexts, module) do
    path = [:a2ui, :description, :bind, name]

    case contexts[context] do
      nil ->
        error(
          module,
          path,
          "description bind #{inspect(name)} reads undeclared context #{inspect(context)}"
        )

      %{resource: resource} ->
        if loaded?(resource) and not known_field?(resource, field) do
          error(
            module,
            path,
            "#{inspect(field)} is not a public attribute, calculation or aggregate of " <>
              inspect(resource)
          )
        end
    end
  end

  defp loaded?(resource), do: Code.ensure_loaded?(resource) and Info.resource?(resource)

  defp known_field?(resource, field) do
    Enum.any?(
      [
        Info.public_attributes(resource),
        Info.public_calculations(resource),
        Info.public_aggregates(resource)
      ],
      fn fields -> Enum.any?(fields, &(&1.name == field)) end
    )
  end

  defp error(module, path, message),
    do: {:error, DslError.exception(module: module, path: path, message: message)}
end
