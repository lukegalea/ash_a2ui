defmodule AshA2ui.Test.RunWrappedValidation do
  @moduledoc """
  Fixture change: runs the validation it carries (`validation:`), as an extension that wraps
  every validation of an action does (AshEvents' replay wrapper).
  """

  use Ash.Resource.Change

  @impl true
  def change(changeset, opts, context) do
    %Ash.Resource.Validation{validation: {module, validation_opts}} = opts[:validation]
    {:ok, validation_opts} = module.init(validation_opts)

    case module.validate(
           changeset,
           validation_opts,
           struct(Ash.Resource.Validation.Context, Map.from_struct(context))
         ) do
      :ok -> changeset
      {:error, error} -> Ash.Changeset.add_error(changeset, error)
    end
  end
end

defmodule AshA2ui.Test.KeepAsIs do
  @moduledoc "Fixture change: changes nothing, whatever its options."

  use Ash.Resource.Change

  @impl true
  def init(opts), do: {:ok, opts}

  @impl true
  def change(changeset, _opts, _context), do: changeset
end

defmodule AshA2ui.Test.WrapValidations do
  @moduledoc """
  Fixture transformer: replaces each validation of an update action with a change that
  carries it and runs it, the shape AshEvents gives every action it tracks.
  """

  use Spark.Dsl.Transformer

  alias Spark.Dsl.Transformer

  @impl true
  def after?(_transformer), do: true

  @impl true
  def transform(dsl) do
    dsl
    |> Transformer.get_entities([:actions])
    |> Enum.filter(&(&1.type == :update))
    |> Enum.reduce({:ok, dsl}, fn action, {:ok, dsl} ->
      changes = Enum.map(action.changes, &wrap/1)

      {:ok,
       Transformer.replace_entity(
         dsl,
         [:actions],
         %{action | changes: changes},
         &(&1.name == action.name)
       )}
    end)
  end

  defp wrap(%Ash.Resource.Validation{} = validation) do
    %Ash.Resource.Change{
      change:
        {AshA2ui.Test.RunWrappedValidation, [validation: validation, message: validation.message]},
      on: validation.on,
      only_when_valid?: validation.only_when_valid?,
      description: validation.description,
      always_atomic?: false,
      where: validation.where || []
    }
  end

  defp wrap(change), do: change
end

defmodule AshA2ui.Test.WrappedCrateExtension do
  @moduledoc "Fixture extension: wraps the validations of the resource's update actions."

  use Spark.Dsl.Extension, transformers: [AshA2ui.Test.WrapValidations]
end

defmodule AshA2ui.Test.WrappedCrate do
  @moduledoc """
  Fixture: a crate shipped when nothing speaks against it (`AshA2ui.Refusal`), whose
  validations an extension has wrapped in changes, as AshEvents wraps a tracked resource's.
  """

  use Ash.Resource,
    domain: AshA2ui.Test.Domain,
    data_layer: Ash.DataLayer.Ets,
    extensions: [AshA2ui.Test.WrappedCrateExtension]

  ets do
    private? false
  end

  attributes do
    uuid_primary_key :id
    attribute :name, :string, public?: true
    attribute :held, :boolean, public?: true, default: true
    attribute :shipped, :boolean, public?: true, default: false
  end

  actions do
    defaults [:read, create: :*]

    # A wrapper that runs the validation is not atomic, as AshEvents' is not.
    update :ship do
      accept []
      require_atomic? false
      validate {AshA2ui.Refusal, reasons: :ship_reasons}
      change set_attribute(:shipped, true)
    end

    # A change whose `validation:` option is not a validation: nothing to read.
    update :stamp do
      accept []
      require_atomic? false
      change {AshA2ui.Test.KeepAsIs, validation: :not_a_validation}
    end
  end

  calculations do
    calculate :ship_reasons,
              {:array, :string},
              expr(if held, do: ["The crate is held."], else: []),
              public?: true
  end
end

defmodule AshA2ui.Test.WrappedCratesUI do
  @moduledoc "Fixture surface: a header button whose action's rule an extension has wrapped."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.WrappedCrate
    surface_id "wrapped_crates"

    context :crate do
      resource AshA2ui.Test.WrappedCrate
      option_label :name
      picker false
    end

    page_header do
      context :crate
      title :name

      header_action :ship do
        run :ship
        variant :primary
      end

      header_action :ship_page do
        label "Ship…"
        href :name
        leads_to :ship
      end
    end

    component :detail, :facts do
      context :crate
      fields [:name]
    end
  end
end
