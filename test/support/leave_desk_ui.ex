defmodule AshA2ui.Test.LeaveDeskUI do
  @moduledoc """
  Cards and plain rows with more buttons than a phone is wide: each request has four
  row actions and opens in the detail under the list.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.LeaveRequest
    surface_id "leave_desk"

    context :team do
      resource AshA2ui.Test.BulkProject
      picker false
    end

    context :request do
      resource AshA2ui.Test.LeaveRequest
      picker false
    end

    component :table, :desk do
      label "Requests to decide"
      fields [:title, :state, :filed_at, :starts_on]
      context_filter team_id: :team
      row_actions [:approve, :decline, :ask, :send_back]
      bulk_actions [:approve, :decline]
      select_context :request

      row_layout do
        title :title
        badge :state
        meta [:filed_at, :starts_on]
        columns 2
      end
    end

    component :table, :rows do
      label "Requests as rows"
      fields [:title, :state, :starts_on]
      context_filter team_id: :team
      row_actions [:approve, :ask]
      bulk_actions [:approve]
    end

    action :approve do
      label "Approve"
    end

    action :decline do
      label "Decline"
      tone :danger
    end

    action :ask do
      label "Ask for more information"
    end

    action :send_back do
      label "Send back"
    end
  end
end
