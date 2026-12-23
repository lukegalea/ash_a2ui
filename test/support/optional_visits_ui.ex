defmodule AshA2ui.Test.OptionalVisitsUI do
  @moduledoc """
  Standalone UI fixture for `hide_when_empty`: an owner's visits as an
  optional table, with its own card heading, left out while the owner has
  none, beside a table that always shows.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Owner
    surface_id "optional_visits"
    component_order :declared

    context :owner do
      resource AshA2ui.Test.Owner
      option_label :email
      picker false
    end

    component :table, :visits do
      heading "Visits"
      hide_when_empty true
      resource AshA2ui.Test.Appointment
      fields [:title, :status]
      context_filter owner_id: :owner
      require_context [:owner]
    end

    component :table, :all_visits do
      label "All visits"
      resource AshA2ui.Test.Appointment
      fields [:title]
      context_filter owner_id: :owner
      require_context [:owner]
    end
  end
end
