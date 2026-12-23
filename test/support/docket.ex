defmodule AshA2ui.Test.Docket do
  @moduledoc """
  Fixture resource for a form bound to a context (`AshA2ui.ContextForm`): a
  record its owner reads and updates, whose `:attach_copy` takes a note and
  one file and records the file's name.
  """

  use Ash.Resource,
    domain: AshA2ui.Test.Domain,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer]

  ets do
    private? true
  end

  attributes do
    uuid_primary_key :id
    attribute :title, :string, public?: true, allow_nil?: false
    attribute :note, :string, public?: true
    attribute :copy_name, :string, public?: true
    attribute :owner_id, :string, public?: true
  end

  actions do
    defaults [:read, create: [:title, :note, :owner_id]]

    update :attach_copy do
      accept [:note]
      require_atomic? false
      argument :copy, :file

      change fn changeset, _context ->
        case Ash.Changeset.get_argument(changeset, :copy) do
          nil ->
            changeset

          file ->
            {:ok, name} = Ash.Type.File.filename(file)
            Ash.Changeset.force_change_attribute(changeset, :copy_name, name)
        end
      end
    end
  end

  policies do
    policy action_type([:read, :update]) do
      authorize_if expr(owner_id == ^actor(:id))
    end

    policy action_type(:create) do
      authorize_if always()
    end
  end
end

defmodule AshA2ui.Test.DocketUI do
  @moduledoc """
  A page about one docket: its details, and a form that attaches a copy to
  it.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Docket
    surface_id "docket"

    context :docket do
      resource AshA2ui.Test.Docket
      option_label :title
      picker false
    end

    component :detail do
      context :docket
      fields [:title, :note, :copy_name]
    end

    component :form do
      context :docket
      label "Attach the signed copy"
      update_action :attach_copy
      submit_label "Attach copy"
      fields [:note, :copy]
    end
  end
end
