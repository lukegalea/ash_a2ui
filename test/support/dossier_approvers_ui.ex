defmodule AshA2ui.Test.DossierApproversUI do
  @moduledoc """
  Standalone UI fixture for admin catalog 3.106: a dossier's approvers in a
  related table, each with a "Send reminder now" link that asks first and
  names the approver, a status badge whose help says who decided and when,
  and a card for one approver that is left out while none is chosen. The
  approvers' section, and its nav entry, follow the table and the card.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Dossier
    surface_id "dossier_approvers"
    component_order :declared

    context :dossier do
      resource AshA2ui.Test.Dossier
      option_label :name
      picker false
    end

    context :lead_approver do
      resource AshA2ui.Test.DossierApprover
      option_label :name
      picker false
    end

    section_nav do
      nav_item :facts, label: "Facts", anchor: "facts"
      nav_item :approvers, label: "Approvers", anchor: "approvers"
    end

    component :detail, :facts do
      section "Facts"
      context :dossier
      fields [:name]
    end

    query :approvers do
      default_sort position: :asc
    end

    component :table, :approvers do
      section "Approvers"
      resource AshA2ui.Test.DossierApprover
      query :approvers
      context_filter dossier_id: :dossier
      require_context [:dossier]
      hide_when_empty true
      fields [:name, :status, :decided_on]

      row_layout do
        title :name
        badge :status
        badge_text waiting: "Waiting", signed: "Signed", declined: "Declined"
        badge_help signed: "Signed by {who} on {when}", waiting: "Not decided yet"
        badge_help_values who: :decided_by, when: :decided_on
        trailing [:decided_on]
      end
    end

    component :detail, :lead_approver do
      section "Approvers"
      context :lead_approver
      hide_when_empty true
      fields [:name, :status, :decided_on]
    end

    field :decided_on do
      label "When"
      field_action :remind
      field_action_visible :remindable
    end

    field :status do
      badge_text waiting: "Waiting", signed: "Signed"
      badge_help signed: "Signed by {who}"
      badge_help_values who: :decided_by
    end

    action :remind do
      label "Send reminder now"
      style :link
      success_message "Reminder sent to %{display_name}."
      refreshes [:approvers]

      confirmation do
        title "Send a reminder to %{display_name} now?"
        body "%{name} (%{company}) will get a reminder email now."
        confirm_label "Send reminder"
      end
    end
  end
end
