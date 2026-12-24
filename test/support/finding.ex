defmodule AshA2ui.Test.Finding do
  @moduledoc """
  Fixture resource for field actions (admin catalog 3.2): a finding whose
  title and amount a person checks one at a time. `:check_field` records
  the field it is run for (its `:field` argument); `title_open` says
  whether the title still waits for its check.

  A finding a template filled (`template_filled`) has its values confirmed
  instead (`:confirm_field`, recorded in `confirmed_fields`): another write
  per record (`field_action_when`, admin catalog 3.105).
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
    attribute :amount, :integer, public?: true
    attribute :note, :string, public?: true
    attribute :checked_fields, {:array, :atom}, public?: true, default: []
    attribute :template_filled, :boolean, public?: true, default: false
    attribute :confirmed_fields, {:array, :atom}, public?: true, default: []
  end

  actions do
    defaults [:read, :destroy, create: :*, update: :*]

    update :check_field do
      require_atomic? false

      argument :field, :atom do
        allow_nil? false
        constraints one_of: [:title, :amount]
      end

      change fn changeset, _context ->
        field = Ash.Changeset.get_argument(changeset, :field)
        checked = Ash.Changeset.get_attribute(changeset, :checked_fields) || []
        Ash.Changeset.change_attribute(changeset, :checked_fields, Enum.uniq(checked ++ [field]))
      end
    end

    update :confirm_field do
      require_atomic? false

      argument :field, :atom do
        allow_nil? false
        constraints one_of: [:title, :amount]
      end

      validate attribute_equals(:template_filled, true)

      change fn changeset, _context ->
        field = Ash.Changeset.get_argument(changeset, :field)
        confirmed = Ash.Changeset.get_attribute(changeset, :confirmed_fields) || []

        Ash.Changeset.change_attribute(
          changeset,
          :confirmed_fields,
          Enum.uniq(confirmed ++ [field])
        )
      end
    end
  end

  calculations do
    calculate :title_to_confirm,
              :boolean,
              fn records, _context ->
                Enum.map(
                  records,
                  &(&1.template_filled and :title not in (&1.confirmed_fields || []))
                )
              end do
      public? true
    end

    calculate :title_open,
              :boolean,
              fn records, _context ->
                Enum.map(records, &(:title not in (&1.checked_fields || [])))
              end do
      public? true
    end
  end
end
