defmodule AshA2ui.Test.Signup do
  @moduledoc """
  Fixture resource for a form's submit result (`on_form_submit`,
  `success_from`/`success_messages`): `:register` says in its record's
  `__metadata__` how it went, `:existing` for the name "Ada", else
  `:created`.
  """

  use Ash.Resource,
    domain: AshA2ui.Test.Domain,
    data_layer: Ash.DataLayer.Ets

  ets do
    private? true
  end

  attributes do
    uuid_primary_key :id
    attribute :name, :string, public?: true, allow_nil?: false
  end

  actions do
    defaults [:read]

    create :register do
      accept [:name]

      change after_action(fn _changeset, record, _context ->
               outcome = if record.name == "Ada", do: :existing, else: :created
               {:ok, Ash.Resource.put_metadata(record, :outcome, outcome)}
             end)
    end
  end
end

defmodule AshA2ui.Test.SignupUI do
  @moduledoc "A form whose success words follow its action's result."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Signup
    surface_id "signup"

    component :form do
      create_action :register
      fields [:name]
      success_from :outcome
      success_messages created: "Registered.", existing: "Already registered."
    end
  end
end

defmodule AshA2ui.Test.SignupPlainUI do
  @moduledoc "The same form with the stock success words."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Signup
    surface_id "signup_plain"

    component :form do
      create_action :register
      fields [:name]
    end
  end
end
