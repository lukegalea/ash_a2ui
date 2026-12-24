defmodule AshA2ui.Test.Bulletin do
  @moduledoc """
  Fixture resource for long text with a character limit and a boolean drawn
  as a switch (admin catalog 3.101, `AshA2ui.LongText`, `AshA2ui.Switch`): a
  bulletin its owner posts, whose body takes at most 500 characters and whose
  reminders are a switch on its card.

  `:post` takes a `note` (at most 200 characters) and a `notify` boolean as
  arguments, which it stores in the attributes of the same names (a form's
  field is an attribute). `:set_reminders` accepts the attribute and is the owner's alone;
  it refuses a bulletin titled `"locked"` with words for the person. `:pin`
  takes the value as an argument named after the field, with the field's name
  as `:field`.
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
    attribute :body, :string, public?: true, constraints: [max_length: 500]
    attribute :reminders, :boolean, public?: true, allow_nil?: false, default: true
    attribute :pinned, :boolean, public?: true, allow_nil?: false, default: false
    attribute :pinned_by_field, :string, public?: true
    attribute :note, :string, public?: true
    attribute :headline, AshA2ui.Test.ShortText, public?: true
    attribute :notify, :boolean, public?: true
    attribute :owner_id, :string, public?: true
  end

  actions do
    defaults [:read, create: [:title, :body, :reminders, :owner_id]]

    create :post do
      accept [:title, :body, :headline, :reminders, :owner_id]
      argument :note, :string, constraints: [max_length: 200]
      argument :notify, :boolean, default: false

      change fn changeset, _context ->
        changeset
        |> Ash.Changeset.force_change_attribute(
          :note,
          Ash.Changeset.get_argument(changeset, :note)
        )
        |> Ash.Changeset.force_change_attribute(
          :notify,
          Ash.Changeset.get_argument(changeset, :notify)
        )
      end
    end

    update :set_reminders do
      accept [:reminders]
      require_atomic? false

      change fn changeset, _context ->
        if changeset.data.title == "locked",
          do: Ash.Changeset.add_error(changeset, "This bulletin is locked."),
          else: changeset
      end
    end

    update :pin do
      require_atomic? false
      argument :pinned, :boolean, allow_nil?: false
      argument :field, :string

      change fn changeset, _context ->
        changeset
        |> Ash.Changeset.force_change_attribute(
          :pinned,
          Ash.Changeset.get_argument(changeset, :pinned)
        )
        |> Ash.Changeset.force_change_attribute(
          :pinned_by_field,
          Ash.Changeset.get_argument(changeset, :field)
        )
      end
    end
  end

  policies do
    policy action_type([:read, :create]) do
      authorize_if always()
    end

    policy action_type(:update) do
      authorize_if expr(owner_id == ^actor(:id))
    end
  end
end

defmodule AshA2ui.Test.BulletinFormUI do
  @moduledoc """
  The form that posts a bulletin: its body and note are long text with a
  limit (the body's from its constraint, the note's declared), its title a
  text field with a declared limit, and its reminders and notify switches
  with help.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Bulletin
    surface_id "bulletin_form"

    component :form do
      create_action :post
      fields [:title, :body, :reminders, :note, :notify]
    end

    field :title do
      max_length 80
    end

    field :body do
      label "Message (optional)"
      widget :text_area
    end

    field :reminders do
      label "Remind every 3 days"
      help "A reminder goes out every 3 days until it is answered."
      widget :switch
    end

    argument :note do
      placeholder "A note for the subscribers"
      widget :text_area
      max_length 120
    end

    argument :notify do
      help "Each subscriber gets an email."
      widget :switch
    end
  end
end

defmodule AshA2ui.Test.BulletinCardUI do
  @moduledoc """
  A bulletin's card: its reminders are a switch that runs `:set_reminders`
  as soon as it is turned, its pin one that runs `:pin`.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Bulletin
    surface_id "bulletin_card"

    context :bulletin do
      resource AshA2ui.Test.Bulletin
      option_label :title
      picker false
    end

    component :detail, :settings do
      context :bulletin
      fields [:title, :reminders, :pinned]
    end

    field :reminders do
      label "Remind every 3 days"
      help "A reminder goes out every 3 days until it is answered."
      widget :switch
      field_action :set_reminders
    end

    field :pinned do
      widget :switch
      field_action :pin
    end

    action :set_reminders do
      label "Reminders"
      refreshes []
    end

    action :pin do
      refreshes []
    end
  end
end
