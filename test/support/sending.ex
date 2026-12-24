defmodule AshA2ui.Test.Sending do
  @moduledoc """
  Fixture resource for a form's submit as the person goes through it
  (`AshA2ui.FormSubmit`, admin catalog 3.100): a draft its owner sends to
  two signers. `:send_out` requires both names and the vendor's email, takes
  an optional message, and refuses as a host would: an email without an
  `@` at the field, the message `"refuse"` with words for the person, the
  message `"crash"` with an internal error.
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
    attribute :status, :string, public?: true, default: "draft"
    attribute :vendor_signer_name, :string, public?: true
    attribute :vendor_signer_email, :string, public?: true
    attribute :pmc_signer_name, :string, public?: true
    attribute :message, :string, public?: true
    attribute :owner_id, :string, public?: true
  end

  actions do
    defaults [:read, create: [:title, :owner_id]]

    # A non-nil attribute an update accepts: a form that sends it empty is
    # refused.
    update :rename do
      accept [:title]
    end

    update :send_out do
      accept [:message]
      require_atomic? false

      argument :vendor_signer_name, :string, allow_nil?: false, public?: true
      argument :vendor_signer_email, :string, allow_nil?: false, public?: true
      argument :pmc_signer_name, :string, allow_nil?: false, public?: true

      validate match(:vendor_signer_email, ~r/@/), message: "is not an email address"

      change fn changeset, _context ->
        case Ash.Changeset.get_attribute(changeset, :message) do
          "refuse" ->
            Ash.Changeset.add_error(changeset, "This contract was already sent.")

          "crash" ->
            Ash.Changeset.add_error(changeset, %RuntimeError{message: "secret row 42"})

          _send ->
            changeset
            |> Ash.Changeset.force_change_attribute(:status, "sent")
            |> Ash.Changeset.force_change_attribute(
              :vendor_signer_name,
              Ash.Changeset.get_argument(changeset, :vendor_signer_name)
            )
            |> Ash.Changeset.force_change_attribute(
              :vendor_signer_email,
              Ash.Changeset.get_argument(changeset, :vendor_signer_email)
            )
            |> Ash.Changeset.force_change_attribute(
              :pmc_signer_name,
              Ash.Changeset.get_argument(changeset, :pmc_signer_name)
            )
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

defmodule AshA2ui.Test.SendingUI do
  @moduledoc """
  The send screen of a draft: a form bound to it that asks before it sends,
  holds a dialog while it sends, offers a retry when it fails, leaves by a
  link, keeps its bar at the foot of the window, and holds its submit until
  the signers are named.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Sending
    surface_id "sending"

    context :sending do
      resource AshA2ui.Test.Sending
      option_label :title
      picker false
    end

    component :form do
      context :sending
      label "Who needs to sign this contract?"
      update_action :send_out
      submit_label "Send for signature"
      fields [:vendor_signer_name, :vendor_signer_email, :pmc_signer_name, :message]
      submit_while_empty false
      pin_action_bar true

      cancel_link do
        href "/contracts"
        page :contract
        live :navigate
      end

      confirm_submit do
        title "Send for signature?"

        body "%{vendor_signer_name} and %{pmc_signer_name} will each get an email to sign the contract."
      end

      submit_working do
        title "Sending for signature"
        body "Sending the contract to %{vendor_signer_name} and %{pmc_signer_name}…"
      end

      submit_failed do
        title "Couldn't send for signature"
        body "Nothing was sent. Your signers and message are still here."
      end
    end
  end
end
