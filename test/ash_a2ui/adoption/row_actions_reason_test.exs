defmodule AshA2ui.Adoption.RowActionsReasonTest do
  @moduledoc """
  Contract row 9's server half: when every one of a table's row actions is
  hidden for a record, the row carries the reserved `_row_actions_reason`
  key — the translated one-line reason the grid draws in place of controls.
  Derived from the per-row visibility the encoder already computes
  (`_visible_<action>` / `_actions`); it never queries.
  """

  use ExUnit.Case, async: false

  alias AshA2ui.Test.Adoption.{Job, RowActionsReasonUI}

  @red %{id: "u-red", team: "red"}

  setup do
    Application.put_env(:ash_a2ui, :catalog, :admin_v1)
    on_exit(fn -> Application.put_env(:ash_a2ui, :catalog, :basic) end)

    Job
    |> Ash.read!(actor: @red, authorize?: false)
    |> Enum.each(&Ash.destroy!(&1, authorize?: false))

    open = Ash.create!(Job, %{title: "Open job", team: "red"}, authorize?: false)

    done =
      Ash.create!(Job, %{title: "Done job", team: "red", status: :done}, authorize?: false)

    %{open: open, done: done}
  end

  defp rows do
    [%{"createSurface" => %{"components" => components, "dataModel" => data}}] =
      AshA2ui.Info.build_surface(RowActionsReasonUI, actor: @red)

    grid = Map.new(components, &{&1["id"], &1})["data_grid"]
    {grid, Map.new(data["records"], &{&1["title"], &1})}
  end

  test "a row whose actions are all hidden carries the reason; a runnable row does not" do
    {_grid, rows} = rows()

    assert rows["Done job"]["_visible_claim"] == []
    assert rows["Done job"]["_visible_finish"] == []
    assert rows["Done job"]["_actions"] == []
    assert is_binary(rows["Done job"]["_row_actions_reason"])
    assert rows["Done job"]["_row_actions_reason"] != ""

    assert rows["Open job"]["_visible_claim"] != []
    refute Map.has_key?(rows["Open job"], "_row_actions_reason")
  end

  test "the grid's props name the overflow menu label only past two row actions" do
    {grid, _rows} = rows()
    # claim + finish: exactly two actions, no overflow button.
    refute Map.has_key?(grid, "moreActionsLabel")
  end

  test "the reason string is a library string (in the shipped template)" do
    pot = File.read!("priv/gettext/ash_a2ui.pot")
    assert pot =~ ~s(msgid "No actions available for this record.")
  end
end

defmodule AshA2ui.Test.Adoption.RowActionsReasonUI do
  @moduledoc """
  A table whose every row action is conditional, so a record can be left
  with none runnable.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Adoption.Job
    surface_id "adoption_row_actions_reason"

    component :table do
      fields [:title, :status]
      row_actions [:claim, :finish]
    end

    action :claim do
      visible_when status: :open
    end

    action :finish do
      visible_when status: :claimed
    end
  end
end
