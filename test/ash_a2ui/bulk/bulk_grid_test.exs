defmodule AshA2ui.Bulk.BulkGridTest do
  @moduledoc "The rows of a grid that are ticked for its bulk actions (`bulk_selection :grid`)."

  use ExUnit.Case, async: true

  alias AshA2ui.Test.Warnings

  import AshA2ui.Test.SchemaHelper

  alias AshA2ui.ActionHandler

  alias AshA2ui.Test.{
    BulkHelpers,
    BulkProject,
    LeaveRequest,
    LeaveRequestsGridUI,
    Messages,
    Surface
  }

  setup do
    team = Ash.create!(BulkProject, %{name: "Field team"}, authorize?: false)

    for title <- ~w(Alpha Bravo Charlie Delta),
        do: Ash.create!(LeaveRequest, %{title: title, team_id: team.id}, authorize?: false)

    %{team: team}
  end

  defp surface(team, catalog) do
    opts = [authorize?: false, catalog: catalog]
    state = AshA2ui.Info.context_state_for(LeaveRequestsGridUI, %{"team" => team.id}, opts)
    [message] = AshA2ui.Info.build_surface(LeaveRequestsGridUI, opts ++ [context_state: state])
    assert_valid_agent_message(message, catalogs: if(catalog == :admin_v1, do: admin_catalogs()))
    {Surface.components_by_id(message), Surface.data_model(message)}
  end

  test "the table is the grid it would be, with a checkbox on each row and its buttons over it",
       %{
         team: team
       } do
    {components, data} = surface(team, :admin_v1)
    grid = components["data_grid_requests"]

    assert grid["component"] == "dataGrid"
    assert grid["bulkSelect"] == %{"path" => "_selected", "label" => "Select"}
    assert Enum.map(grid["columns"], & &1["path"]) == ~w(title filed_at starts_on days state)
    assert [%{"action" => "invoke"}] = grid["rowActions"]
    assert grid["sort"]["path"] == "/query/requests/sort"

    assert grid["footerLink"] == %{
             "href" => "/requests?all=1",
             "label" => "Every *request* [all teams]"
           }

    assert components["data_grid_cards"]["layout"] == "cards"

    refute is_map_key(components, "records_list_requests")

    refute Enum.any?(components, fn {id, _component} ->
             id =~ "record_row" or id =~ "card_footer"
           end)

    [children] =
      for {_id, %{"children" => children}} <- components,
          is_list(children) and "data_grid_requests" in children,
          do: children

    at = &Enum.find_index(children, fn id -> id == &1 end)
    assert at.("bulk_requests_toolbar") + 1 == at.("data_grid_requests")
    assert components["bulk_requests_action_decline_modal"]["component"] == "Modal"

    assert [%{"_selected" => false}, %{"_selected" => false}, %{"_selected" => false}] =
             data["records"]["requests"]
  end

  test "the basic catalog draws the list", %{team: team} do
    {components, _data} = surface(team, :basic)
    assert components["record_row_requests_selected"]["component"] == "CheckBox"
    assert is_map_key(components, "bulk_requests_toolbar")
    refute Enum.any?(components, fn {_id, component} -> is_map_key(component, "bulkSelect") end)
  end

  test "the next page has no row that is ticked, and a button then runs on none", %{team: team} do
    opts = [authorize?: false, catalog: :admin_v1]
    contexts = %{"team" => %{"search" => "", "value" => team.id, "label" => "Field team"}}
    {_components, data} = surface(team, :admin_v1)
    query = data["query"]["requests"]

    send = fn name, context ->
      message =
        Messages.call(
          name,
          "leave_requests_grid",
          Map.merge(%{"component" => "requests", "contexts" => contexts}, context)
        )

      {_result, replies} = ActionHandler.handle(LeaveRequestsGridUI, message, opts)
      replies
    end

    page = send.("query", %{"page" => 2, "query" => query})
    rows = BulkHelpers.value_at(page, "/records/requests")
    assert Enum.map(rows, &{&1["title"], &1["_selected"]}) == [{"Delta", false}]

    nothing = send.("bulk_invoke", %{"action" => "approve", "records" => rows, "query" => query})
    assert Messages.feedback(nothing)["message"] == "Select at least one record first."

    ticked = Enum.map(rows, &Map.put(&1, "_selected", true))
    send.("bulk_invoke", %{"action" => "approve", "records" => ticked, "query" => query})

    states =
      LeaveRequest
      |> Ash.read!(authorize?: false)
      |> Enum.filter(&(&1.team_id == team.id))
      |> Map.new(&{&1.title, &1.state})

    assert states == %{
             "Alpha" => :waiting,
             "Bravo" => :waiting,
             "Charlie" => :waiting,
             "Delta" => :approved
           }
  end

  defp refusal(body) do
    name = "AshA2ui.Bulk.BulkGridTest.Refused#{System.unique_integer([:positive])}"

    Warnings.capture(fn ->
      Code.compile_string("""
      defmodule #{name} do
        use AshA2ui.Standalone

        a2ui do
          for_resource AshA2ui.Test.LeaveRequest

          component :table do
            fields [:title, :days, :state]
            bulk_selection :grid
            #{body}
          end
        end
      end
      """)
    end)
  end

  test "it is refused where there is no grid to tick the rows in, or nothing to tick them for" do
    assert refusal("") =~ "declares bulk_selection :grid without bulk_actions"
    assert refusal("bulk_actions [:approve]") == ""

    for {with, words} <- [
          {"select_row true", "select_row"},
          {"editable do\nfields [:days]\nupdate_action :update\nend", "editable"},
          {"sections do\nscope_by :state\nfrom_rows? true\nend", "sections"}
        ] do
      assert refusal("bulk_actions [:approve]\n#{with}") =~
               "declares bulk_selection :grid and #{words}: its rows cannot be ticked in a dataGrid"
    end
  end
end
