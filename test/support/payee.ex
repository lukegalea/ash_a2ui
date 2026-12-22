defmodule AshA2ui.Test.Payee do
  @moduledoc """
  Fixture resource for a record choice on an editable detail card (admin
  catalog 3.92): the records a bill is paid to or approved by. Only active
  payees are offered (`:active`); an archived one is never a valid pick.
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
    attribute :city, :string, public?: true
    attribute :archived, :boolean, public?: true, default: false
  end

  actions do
    defaults [:read, create: :*]

    read :active do
      filter expr(archived == false)
    end
  end
end
