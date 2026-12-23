defmodule AshA2ui.EmptyReasonTest do
  @moduledoc """
  `empty_text {:calc, name}` (admin catalog 3.82): what a record says of a value that it does not
  have, in a table and on a card, and that it says nothing more than its reader may see.
  """

  # Not async: capture_io(:stderr) captures a global device, and the fixture is a
  # shared ETS table.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Ash.DataLayer.Ets
  alias AshA2ui.Dynamic.Importer
  alias AshA2ui.{Info, Mark}
  alias AshA2ui.Test.{Inspection, InspectionsUI, SchemaHelper, Surface}

  @admin %{role: :admin}
  @reader %{role: :reader}
  @at ~U[2026-03-02 09:30:00Z]

  setup do
    Ets.stop(Inspection)
    on_exit(fn -> Ets.stop(Inspection) end)
  end

  defp build(values, opts \\ []) do
    Ets.stop(Inspection)

    %{id: id} =
      Ash.create!(Inspection, Map.put_new(values, :name, "Hall"), authorize?: false)

    state = %{"inspection" => %{"search" => "", "value" => id, "label" => "Hall"}}
    opts = Keyword.merge([actor: @admin, catalog: :admin_v1, context_state: state], opts)
    surface = Info.build_surface(InspectionsUI, opts)

    if opts[:catalog] == :admin_v1,
      do:
        SchemaHelper.assert_valid_agent_messages(surface, catalogs: SchemaHelper.admin_catalogs())

    surface
  end

  defp row(values, opts \\ []),
    do: values |> build(opts) |> Surface.data_model() |> Map.fetch!("records") |> hd()

  defp card(values),
    do: values |> build() |> Surface.data_model() |> get_in(["detail", "inspection"])

  test "a value that does not apply says so, and a missing one says nothing" do
    for record <- [&row/1, &card/1] do
      assert record.(%{remote: true})["_empty_visited_at"] == "Does not apply"
      refute is_map_key(record.(%{remote: false}), "_empty_visited_at")
      refute is_map_key(record.(%{}), "_empty_visited_at")
    end
  end

  test "a value that is there has no words for its absence" do
    there = %{visited_at: @at, hidden_at: @at, places: ["hall"]}
    row = row(Map.merge(there, %{remote: true, sealed: "Closed"}))
    refute Enum.any?(Map.keys(row), &String.starts_with?(&1, "_empty_"))
  end

  test "a list of nothing is no value" do
    assert row(%{places: [], sealed: "Closed"})["_empty_places"] == "Closed"
    refute is_map_key(row(%{places: []}), "_empty_places")
  end

  test "the reader is told nothing that they may not see" do
    assert row(%{sealed: "Closed"})["_empty_places"] == "Closed"
    refute is_map_key(row(%{sealed: "Closed"}, actor: @reader), "_empty_places")

    # Nor that a value they may not see is not there.
    assert row(%{remote: true})["_empty_hidden_at"] == "Does not apply"
    row = row(%{remote: true}, actor: @reader)
    assert row["hidden_at"] == "Hidden"
    refute is_map_key(row, "_empty_hidden_at")
  end

  test "nothing is said of a value that nothing read, and words of nothing are no words" do
    sources = %{{:empty_text, :visited_at} => {:calc, :why_no_visit}}
    record = struct(Inspection, visited_at: nil, why_no_visit: "Does not apply")
    said = &Mark.data(sources, record, %{"visited_at" => nil}, nil, fn _field -> &1 end)

    assert said.(false) == %{"_empty_visited_at" => "Does not apply"}
    assert said.(true) == %{}

    blank = %{record | why_no_visit: "  "}
    assert Mark.data(sources, blank, %{"visited_at" => nil}, nil) == %{}
  end

  test "is bound in a column and on a card, and the same words for every record are as they were" do
    components = %{} |> build() |> Surface.components_by_id() |> Map.values()
    %{"columns" => columns} = Enum.find(components, &(&1["component"] == "dataGrid"))
    columns = Map.new(columns, &{&1["path"], &1})

    assert columns["visited_at"]["emptyReason"] == %{"path" => "_empty_visited_at"}
    assert columns["name"]["emptyText"] == "No name"
    refute columns["name"]["emptyReason"]
    refute columns["visited_at"]["emptyText"]

    fields = for %{"component" => "fieldDisplay"} = field <- components, do: field["emptyReason"]
    assert %{"@path" => "/detail/inspection/_empty_visited_at"} in fields
  end

  test "the basic catalog draws a blank" do
    assert row(%{remote: true}, catalog: :basic)["visited_at"] == nil
  end

  test "an import says what a composed surface cannot have" do
    assert {:ok, spec, rejections} = Importer.import(InspectionsUI)
    assert inspect(rejections) =~ "empty_text"
    said = for %{"empty_text" => text} <- spec["fields"], do: text
    assert said == ["No name"]
  end

  test "is read from a public field of the record" do
    assert compile({:calc, :why_no_visit}) == ""
    assert compile({:calc, :nothing}) =~ ~r/the empty_text of :visited_at is\s+read from :nothing/
    assert compile(:why_no_visit) =~ "invalid value for :empty_text option"
  end

  defp compile(text) do
    name = Module.concat(__MODULE__, "Case#{System.unique_integer([:positive])}")

    capture_io(:stderr, fn ->
      Code.compile_quoted(
        quote do
          defmodule unquote(name) do
            use AshA2ui.Standalone

            a2ui do
              for_resource unquote(Inspection)

              field :visited_at do
                empty_text unquote(Macro.escape(text))
              end

              component :table do
                fields [:name, :visited_at]
              end
            end
          end
        end
      )
    end)
  rescue
    error -> Exception.message(error)
  end
end
