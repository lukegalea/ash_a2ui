defmodule AshA2ui.Receipt.Address do
  @moduledoc """
  The address of a value, as a record a `context` can select. It is the
  resource of a `:receipt` component's context when the host has no resource
  of its own for it (see `AshA2ui.Receipt`):

      context :receipt do
        resource AshA2ui.Receipt.Address
        picker false
      end

  Nothing is stored and nothing is read: the address asked for comes back as
  it is, whether a value is there or not. The receipt's source answers that,
  as the reader. Asked for no address in particular it has no records.
  """

  use Ash.Resource, domain: AshA2ui.Receipt.Domain

  resource do
    require_primary_key? true
  end

  actions do
    read :read do
      primary? true
      manual AshA2ui.Receipt.Address.Read
    end
  end

  attributes do
    attribute :id, :string do
      primary_key? true
      allow_nil? false
      public? true
      constraints trim?: false
      description "The address."
    end
  end
end
