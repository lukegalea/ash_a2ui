defmodule AshA2ui.Test.Receipt do
  @moduledoc """
  Fixture resource for inputs the host supplies to a form's action
  (`AshA2ui.ActionHandler.handle/3`'s `:inputs`): `:file_receipt` takes a
  `title` from the form and a `channel` the form never shows.
  """

  use Ash.Resource,
    domain: AshA2ui.Test.Domain,
    data_layer: Ash.DataLayer.Ets

  ets do
    private? true
  end

  attributes do
    uuid_primary_key :id
    attribute :title, :string, public?: true, allow_nil?: false
    attribute :channel, :string, public?: true
  end

  actions do
    defaults [:read]

    create :file_receipt do
      accept [:title]
      argument :channel, :string
      change set_attribute(:channel, arg(:channel))

      # The LiveView tests read what arrived from here (the Ets table is the
      # LiveView process's own).
      change fn changeset, _context ->
        case Application.get_env(:ash_a2ui, :live_renderer_test_listener) do
          pid when is_pid(pid) ->
            send(pid, {:receipt_channel, Ash.Changeset.get_argument(changeset, :channel)})

          _none ->
            :ok
        end

        changeset
      end
    end

    create :other do
      accept [:title]
    end
  end
end

defmodule AshA2ui.Test.ReceiptUI do
  @moduledoc "A form showing only the receipt's title."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Receipt
    surface_id "receipt"

    component :form do
      create_action :file_receipt
      fields [:title]
    end
  end
end
