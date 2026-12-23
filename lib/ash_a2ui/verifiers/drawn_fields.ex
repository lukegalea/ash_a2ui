defmodule AshA2ui.Verifiers.DrawnFields do
  @moduledoc false

  # What a component draws and of which resource, for the verifiers of the
  # options that read another field of the same record (`receipt`, `mark`).

  alias Ash.Resource.Info, as: ResourceInfo
  alias AshA2ui.Component
  alias Spark.Dsl.Verifier

  # The resource of the surface's tables: named, or the one it is declared on.
  def target(dsl_state, module) do
    Verifier.get_option(dsl_state, [:a2ui], :for_resource) ||
      if(Ash.Resource.Dsl in Verifier.get_persisted(dsl_state, :extensions, []), do: module)
  end

  # The resource whose records `component` draws; nil when it cannot be loaded
  # yet (cross-module compile ordering), as in the other verifiers.
  def resource(%Component{name: :detail, context: context}, _target, contexts),
    do: contexts[context] && loaded(contexts[context].resource)

  def resource(%Component{} = component, target, _contexts),
    do: loaded(component.resource || target)

  # A field of the record a surface may read. Names are compared as text: an
  # undeclared `<field>_receipt` is no atom yet.
  def readable?(resource, name) do
    (ResourceInfo.public_attributes(resource) ++
       ResourceInfo.public_calculations(resource) ++
       ResourceInfo.public_aggregates(resource))
    |> Enum.any?(&(to_string(&1.name) == to_string(name)))
  end

  defp loaded(resource) do
    if is_atom(resource) and not is_nil(resource) and Code.ensure_loaded?(resource) and
         ResourceInfo.resource?(resource),
       do: resource
  end
end
