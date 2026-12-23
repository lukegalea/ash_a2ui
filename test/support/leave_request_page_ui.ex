defmodule AshA2ui.Test.LeaveRequestPageUI do
  @moduledoc """
  Standalone UI fixture for a list with the chosen row's details under it: one card that
  says that nothing is chosen in its own words, one in the library's, and one that draws
  its empty fields.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.LeaveRequest
    surface_id "leave_request_page"

    context :request do
      resource AshA2ui.Test.LeaveRequest
      option_label :title
      picker false
    end

    component :table do
      fields [:title, :state]
      select_context :request
    end

    component :detail, :request do
      label "Request"
      context :request
      fields [:title, :filed_at, :starts_on, :days, :state, :reason]
      no_record_text "Choose a request to see it here."
    end

    component :detail, :dates do
      context :request
      fields [:filed_at, :starts_on]
      no_record_text :default
    end

    component :detail, :plain do
      context :request
      fields [:state]
    end
  end
end
