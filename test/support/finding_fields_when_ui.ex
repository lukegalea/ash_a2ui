defmodule AshA2ui.Test.FindingFieldsWhenUI do
  @moduledoc """
  Standalone UI fixture for a field action chosen per record (admin catalog
  3.105): a finding's title is checked (`:check_field`) while it waits, and
  on a finding a template filled it is confirmed instead (`:confirm_field`),
  while it is to confirm.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Finding
    surface_id "finding_fields_when"

    context :finding do
      resource AshA2ui.Test.Finding
      option_label :title
      picker false
    end

    component :detail, :facts do
      context :finding
      fields [:title, :amount]
    end

    field :title do
      field_action :check_field
      field_action_visible :title_open
      field_action_when title_to_confirm: :confirm_field
    end

    field :amount do
      field_action :check_field
    end

    action :check_field do
      label "Mark as checked"
      icon "check"
      refreshes []
    end

    action :confirm_field do
      label "Confirm"
      refreshes []
    end
  end
end
