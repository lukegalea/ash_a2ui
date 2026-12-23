defmodule AshA2ui.Bulk.BulkListDrawingTest do
  @moduledoc "What a list with bulk actions says under its rows, and how it writes a date."

  use ExUnit.Case, async: true

  import AshA2ui.Test.SchemaHelper

  alias AshA2ui.Test.{BulkProject, LeaveRequest, LeaveRequestsUI, Surface}
  alias AshA2ui.Written

  @datetime %{"extensions" => %{"ash_a2ui" => %{"format" => "datetime"}}}

  setup do
    team = Ash.create!(BulkProject, %{name: "Field team"}, authorize?: false)

    Ash.create!(
      LeaveRequest,
      %{title: "Two weeks in July", filed_at: ~U[2026-03-02 09:30:00Z], team_id: team.id},
      authorize?: false
    )

    %{team: team}
  end

  defp surface(team, catalog) do
    opts = [authorize?: false, catalog: catalog]
    state = AshA2ui.Info.context_state_for(LeaveRequestsUI, %{"team" => team.id}, opts)
    [message] = AshA2ui.Info.build_surface(LeaveRequestsUI, opts ++ [context_state: state])
    catalogs = if catalog == :admin_v1, do: admin_catalogs()
    assert_valid_agent_message(message, catalogs: catalogs)
    {Surface.components_by_id(message), Surface.data_model(message)}
  end

  test "the admin catalog draws the footer under the rows, before the pages", %{team: team} do
    {components, data} = surface(team, :admin_v1)

    assert components["table_requests_card_footer"]["children"] ==
             ["table_requests_card_footer_note", "table_requests_card_footer_link"]

    assert components["table_requests_card_footer_note"]["text"] ==
             %{"@path" => "/detail/team/name"}

    assert data["detail"]["team"]["name"] == "Field team"

    assert components["table_requests_card_footer_link"]["text"] ==
             "[Every \\*request\\* \\[all teams\\]](</requests?all=1>)"

    [siblings] =
      for {_id, %{"children" => children}} <- components,
          is_list(children) and "table_requests_card_footer" in children,
          do: children

    assert siblings |> Enum.filter(&(&1 =~ "requests")) |> Enum.take(-3) ==
             ["empty_state_requests", "table_requests_card_footer", "query_requests_pagination"]

    refute is_map_key(components, "table_cards_card_footer")
  end

  test "a moment and a day of such a list are marked, and nothing else is", %{team: team} do
    {components, data} = surface(team, :admin_v1)
    marked = for {id, %{"@metadata" => @datetime}} <- components, do: id

    assert Enum.sort(marked) == [
             "record_row_cards_meta_value_starts_on",
             "record_row_cards_title",
             "table_cell_requests_filed_at_value",
             "table_cell_requests_starts_on_value"
           ]

    # The value is sent as it was: what does not read the mark draws that.
    assert hd(data["records"]["requests"])["filed_at"] == "2026-03-02T09:30:00Z"
  end

  test "the basic catalog is as it was", %{team: team} do
    {components, _data} = surface(team, :basic)
    refute Enum.any?(components, fn {id, _component} -> id =~ "card_footer" end)
    refute Enum.any?(components, &match?({_id, %{"@metadata" => @datetime}}, &1))
  end

  test "an address that is no page's is no link" do
    assert Written.markdown_link("Open", "javascript:alert(1)") == "Open"
    assert Written.markdown_link("Open", "#history") == "[Open](<#history>)"
  end
end
