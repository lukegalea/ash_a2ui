defmodule AshA2ui.Test.Envelope do
  @moduledoc """
  Fixture resource for a form's start values and the fields it marks
  required (admin catalog 3.103, `AshA2ui.StartValue`, `AshA2ui.FormSubmit`):
  an envelope its owner sends to a signer.

  `:send` takes plain arguments, none of them an attribute: the signer's
  name and email, optional at the action (asking again takes none, so the
  action keeps them optional and checks them itself), a message, and a
  `reminders` switch whose default is `true`. `:open` creates an envelope
  whose `copies` argument defaults to `2` and whose `stamp` argument has a
  function default, which a form leaves empty. `:suggested_email` is the
  owner's email, worked out from the record: the start of the signer's
  email on the send form.
  """

  use Ash.Resource,
    domain: AshA2ui.Test.Domain,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer]

  alias Ash.Error.Changes.InvalidArgument

  ets do
    private? true
  end

  attributes do
    uuid_primary_key :id
    attribute :title, :string, public?: true, allow_nil?: false
    attribute :owner_email, :string, public?: true
    attribute :sent_to, :string, public?: true
    attribute :sent_message, :string, public?: true
    attribute :reminders, :boolean, public?: true
    attribute :copies, :integer, public?: true
  end

  calculations do
    calculate :suggested_email, :string, expr(owner_email), public?: true
  end

  actions do
    defaults [:read]

    create :open do
      accept [:title, :owner_email]
      argument :copies, :integer, default: 2
      argument :stamp, :string, default: &__MODULE__.stamp/0

      change fn changeset, _context ->
        Ash.Changeset.force_change_attribute(
          changeset,
          :copies,
          Ash.Changeset.get_argument(changeset, :copies)
        )
      end
    end

    update :rename do
      accept [:title]
    end

    update :send do
      require_atomic? false
      argument :signer_name, :string
      argument :signer_email, :string, constraints: [match: ~r/@/]
      argument :message, :string, constraints: [max_length: 500]
      argument :reminders, :boolean, default: true, allow_nil?: false

      change fn changeset, _context ->
        case Ash.Changeset.get_argument(changeset, :signer_email) do
          email when email in [nil, ""] ->
            Ash.Changeset.add_error(
              changeset,
              InvalidArgument.exception(
                field: :signer_email,
                message: "is required"
              )
            )

          email ->
            changeset
            |> Ash.Changeset.force_change_attribute(:sent_to, email)
            |> Ash.Changeset.force_change_attribute(
              :sent_message,
              Ash.Changeset.get_argument(changeset, :message)
            )
            |> Ash.Changeset.force_change_attribute(
              :reminders,
              Ash.Changeset.get_argument(changeset, :reminders)
            )
        end
      end
    end
  end

  policies do
    policy always() do
      authorize_if always()
    end
  end

  @doc false
  def stamp, do: "stamped"
end

defmodule AshA2ui.Test.EnvelopeSendUI do
  @moduledoc """
  The send form over one envelope (a context form): the signer's name and
  email marked required though the action takes them optional, the email
  starting from the owner's, the reminders switch starting on (its
  argument's default) and the message optional.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Envelope
    surface_id "envelope_send"

    context :envelope do
      resource AshA2ui.Test.Envelope
      option_label :title
      picker false
    end

    component :form do
      context :envelope
      update_action :send
      fields [:signer_name, :signer_email, :message, :reminders]
      submit_while_empty false
    end

    argument :signer_name do
      label "Full name"
      required true
    end

    argument :signer_email do
      label "Email"
      required true
      default_from :suggested_email
    end

    argument :message do
      widget :text_area
    end

    # 3.103: a switch marked required is held for, but carries no mark
    # (only the admin TextField declares one).
    argument :reminders do
      widget :switch
      required true
    end
  end
end

defmodule AshA2ui.Test.EnvelopeTableUI do
  @moduledoc """
  Envelopes in a table, opened and renamed in its form: the title's declared
  default starts a new envelope, never a row being edited that has one.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Envelope
    surface_id "envelope_table"

    component :table do
      fields [:title]
    end

    component :form do
      create_action :open
      update_action :rename
      fields [:title]
    end

    field :title do
      default "Untitled envelope"
    end
  end
end

defmodule AshA2ui.Test.EnvelopeOpenUI do
  @moduledoc """
  The form that opens an envelope: its title starts with a declared default,
  `copies` with its argument's default, and `stamp` (a function default)
  empty.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Envelope
    surface_id "envelope_open"

    component :form do
      create_action :open
      fields [:title, :copies, :stamp]
    end

    field :title do
      default "Untitled envelope"
    end
  end
end
