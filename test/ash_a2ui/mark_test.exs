defmodule AshA2ui.MarkTest do
  @moduledoc """
  The mark of a value (admin catalog 3.62): what each mark is on the wire, on a
  field, a cell, a card and the record panel, in both catalogs, what is never
  drawn as a fact, and what does not compile.
  """

  # Not async: capture_io(:stderr) captures a global device, and the fixtures
  # are shared ETS tables.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Ash.DataLayer.Ets
  alias AshA2ui.{ActionHandler, Dynamic, Info, Mark, ResolvedView}

  alias AshA2ui.Test.{
    MarkedGrant,
    MarkedGrantsUI,
    MarkedLease,
    MarkedValue,
    MarkedValuesUI,
    Messages,
    SchemaHelper,
    SecureLease,
    Surface
  }

  @admin %{role: :admin}
  @reader %{role: :reader}
  @words %{
    proposed: "Proposed",
    observed: "Observed",
    admitted: "Admitted",
    authorized: "Authorized",
    unknown: "Unknown",
    conflicting: "Conflicting",
    stale: "Stale"
  }

  setup do
    stop = fn -> Enum.each([MarkedValue, MarkedGrant], &Ets.stop/1) end
    stop.()
    on_exit(stop)
  end

  defp create(resource, values), do: Ash.create!(resource, values, authorize?: false)

  defp build(ui, opts \\ []) do
    opts =
      if id = opts[:value],
        do: Keyword.put(opts, :context_state, %{"value" => %{"value" => id, "label" => "x"}}),
        else: opts

    [message] =
      Info.build_surface(ui, opts |> Keyword.delete(:value) |> Keyword.put_new(:actor, @admin))

    catalogs = if opts[:catalog] == :admin_v1, do: SchemaHelper.admin_catalogs()
    SchemaHelper.assert_valid_agent_message(message, catalogs: catalogs)
    message
  end

  # The first row of a table, its marks as atoms.
  defp row(message, table) do
    [row | _rest] = Surface.data_model(message)["records"][table]
    row
  end

  defp mark(record, field) do
    %{"mark" => mark, "label" => label} = record["_mark_#{field}"]
    mark = String.to_existing_atom(mark)
    assert label == @words[mark]
    mark
  end

  defp row_mark(values, field, opts \\ []) do
    create(MarkedValue, Map.merge(%{name: "a", score: 1, status: "open"}, values))
    MarkedValuesUI |> build(opts) |> row("plain") |> mark(field)
  end

  describe "a mark" do
    test "is one of seven" do
      assert Mark.marks() ==
               [:proposed, :observed, :admitted, :authorized, :unknown, :conflicting, :stale]

      assert Enum.all?(Mark.marks(), &Mark.valid?/1)
      refute Enum.any?([nil, :accepted, "admitted", true], &Mark.valid?/1)
    end

    test "is read as an atom or as text, and everything else is unknown" do
      for mark <- Mark.marks() do
        assert Mark.normalize(mark) == mark
        assert Mark.normalize(Atom.to_string(mark)) == mark
      end

      for other <- [
            nil,
            "",
            "Admitted",
            " admitted",
            :accepted,
            true,
            1,
            %{},
            [:admitted],
            {:ok, :admitted},
            {:error, "timeout"},
            %Ash.NotLoaded{},
            %Ash.ForbiddenField{field: :mark, type: :attribute, original_value: :admitted}
          ] do
        assert Mark.normalize(other) == :unknown
      end
    end

    test "is unknown over a value that nothing read" do
      data = fn score ->
        record = %MarkedValue{score: score, score_mark: "admitted"}
        Mark.data(%{{:mark, :score} => {:calc, :score_mark}}, record, %{"score" => nil}, nil)
      end

      assert data.(nil)["_mark_score"]["mark"] == "admitted"
      assert data.(%Ash.NotLoaded{field: :score})["_mark_score"]["mark"] == "unknown"
    end

    test "has words of its own, and none has another's" do
      assert Map.new(Mark.marks(), &{&1, Mark.label(&1)}) == @words
      assert @words |> Map.values() |> Enum.uniq() |> length() == 7
    end

    test "speaks the reader's language" do
      create(MarkedValue, %{name: "a", score: 1, score_mark: "observed"})

      row =
        MarkedValuesUI
        |> build(locale: "fr", gettext_fn: {__MODULE__, :french})
        |> row("plain")

      assert row["_mark_score"] == %{"mark" => "observed", "label" => "Constaté"}
    end
  end

  describe "on the wire" do
    test "every mark, in a row of a table, a card, a detail and the record panel" do
      for mark <- Mark.marks() -- [:authorized] do
        Ets.stop(MarkedValue)
        record = create(MarkedValue, %{name: "a", score: 7, score_mark: to_string(mark)})
        message = build(MarkedValuesUI, value: record.id)

        assert message |> row("plain") |> mark(:score) == mark
        assert message |> row("cards") |> mark(:score) == mark
        assert Surface.data_model(message)["detail"]["value"] |> mark(:score) == mark
        assert record |> panel() |> mark(:score) == mark
      end
    end

    test "a field that declares no mark has none" do
      create(MarkedValue, %{name: "a", score: 7})
      message = build(MarkedValuesUI)
      refute Map.has_key?(row(message, "plain"), "_mark_name")
    end

    test "a row layout's mark is the one of its title" do
      create(MarkedValue, %{name: "a", income: 10})
      assert MarkedValuesUI |> build() |> row("cards") |> mark(:name) == :admitted
    end

    test "a refresh says what the first render said" do
      record = create(MarkedValue, %{name: "a", score: 7, score_mark: "proposed"})
      first = build(MarkedValuesUI, value: record.id)

      refreshed =
        handle("context_select", %{"context" => "value", "value" => record.id})
        |> Enum.find_value(&update(&1, "/detail/value"))

      assert mark(refreshed, :score) == :proposed

      assert refreshed["_mark_score"] ==
               Surface.data_model(first)["detail"]["value"]["_mark_score"]
    end
  end

  describe "the admin catalog" do
    test "binds the mark of a column, a detail field and a record panel field" do
      components = Surface.components_by_id(build(MarkedValuesUI, catalog: :admin_v1))

      plain = columns(components["data_grid_plain"])
      assert plain["score"]["mark"] == %{"path" => "_mark_score"}
      refute Map.has_key?(plain["name"], "mark")

      cards = columns(components["data_grid_cards"])
      assert cards["name"]["mark"] == %{"path" => "_mark_name"}
      assert cards["status"]["mark"] == %{"path" => "_mark_status"}

      assert components["detail_facts_field_score"]["mark"] == %{
               "@path" => "/detail/value/_mark_score"
             }

      refute Map.has_key?(components["detail_facts_field_name"], "mark")

      assert components["field_display_score"]["mark"] == %{
               "@path" => "/ui/panel/record/_mark_score"
             }
    end

    test "has the words for a change that is not saved, of a value edited in place" do
      card =
        quote do
          context :value do
            resource unquote(MarkedValue)
            picker false
          end

          component :detail, :facts do
            context :value
            fields [:name, :score]

            editable do
              fields [:name, :score]
              update_action :update
            end
          end

          save_bar do
            context :value
          end
        end

      name = Module.concat(__MODULE__, "Edited")

      assert compile([table(), card, field(:score, {:calc, :score_mark})], MarkedValue, name) ==
               ""

      components = Surface.components_by_id(build(name, catalog: :admin_v1))

      assert components["detail_facts_field_score"]["edit"]
      assert components["detail_facts_field_score"]["markUnsaved"] == "Unknown"
      refute Map.has_key?(components["detail_facts_field_name"], "markUnsaved")
    end

    test "an empty field with a mark is not left out of its card" do
      components = Surface.components_by_id(build(MarkedValuesUI, catalog: :admin_v1))
      assert components["detail_facts_field_name"]["hideWhenEmpty"]
      refute Map.has_key?(components["detail_facts_field_status"], "hideWhenEmpty")
    end
  end

  describe "the basic catalog" do
    test "says the mark in words beside the value" do
      components = Surface.components_by_id(build(MarkedValuesUI))

      for {id, parent, path} <- [
            {"table_cell_plain_score_mark", "table_cell_plain_score_row", "_mark_score/label"},
            {"record_row_cards_meta_score_mark", "record_row_cards_meta_cell_score",
             "_mark_score/label"},
            {"record_row_cards_title_mark", "record_row_cards_heading", "_mark_name/label"},
            {"record_row_cards_badge_mark", "record_row_cards_header_right",
             "_mark_status/label"},
            {"detail_facts_field_score_mark", "detail_facts_field_score",
             "/detail/value/_mark_score/label"},
            {"panel_view_score_mark", "panel_view_score", "/ui/panel/record/_mark_score/label"}
          ] do
        assert %{"component" => "Text", "text" => %{"@path" => ^path}} = components[id]
        assert id in components[parent]["children"]
      end

      refute components["table_cell_plain_name_mark"]
    end
  end

  # The displays that have no component of their own in the admin catalog are
  # drawn with the basic ones there, and say the mark in words.
  describe "every other display of a table" do
    test "has the mark too" do
      create(MarkedValue, %{name: "a", score: 7, stage: :todo, score_mark: "stale"})

      layout =
        quote do
          row_layout do
            title :name
            meta [:score]
          end
        end

      displays = [
        list: nil,
        rows: layout,
        cards: layout,
        compact: nil,
        board: {:__block__, [], [quote(do: sections(do: scope_by(:stage))), layout]}
      ]

      for {display, more} <- displays, catalog <- [:basic, :admin_v1] do
        table =
          table(
            [:name, :score, :status],
            {:__block__, [], [quote(do: display(unquote(display))), more]}
          )

        name = Module.concat(__MODULE__, "Display#{System.unique_integer([:positive])}")
        assert compile([table, field(:score, {:calc, :score_mark})], MarkedValue, name) == ""

        message = build(name, catalog: catalog)
        bound = for component <- Surface.components(message), binds?(component), do: component
        assert bound != [], "#{display} in #{catalog} draws no mark"
        assert Jason.encode!(Surface.data_model(message)) =~ ~s("mark":"stale")
      end
    end

    defp binds?(component), do: Jason.encode!(component) =~ "_mark_score"
  end

  describe "what is never drawn as a fact" do
    test "a record whose mark is missing, or is not a mark" do
      for said <- [nil, "", "verified", "ADMITTED"] do
        Ets.stop(MarkedValue)
        assert row_mark(%{score_mark: said}, :score) == :unknown
      end
    end

    test "observed is observed everywhere" do
      record = create(MarkedValue, %{name: "a", score: 7, score_mark: "observed"})
      message = build(MarkedValuesUI, value: record.id)

      for said <- [
            row(message, "plain"),
            row(message, "cards"),
            Surface.data_model(message)["detail"]["value"],
            panel(record)
          ] do
        assert said["_mark_score"] == %{"mark" => "observed", "label" => "Observed"}
      end
    end

    test "no value, under a mark that the surface declares" do
      assert row_mark(%{status: "open"}, :status) == :admitted

      for empty <- [nil, ""] do
        Ets.stop(MarkedValue)
        assert row_mark(%{status: empty}, :status) == :unknown
      end
    end

    test "a record's own mark may say that there is no value" do
      assert row_mark(%{score: nil, score_mark: "admitted"}, :score) == :admitted
    end

    test "a value or a mark that the reader may not see" do
      values = %{income: 99, income_mark: :admitted}
      assert row_mark(values, :income) == :admitted
      Ets.stop(MarkedValue)
      assert row_mark(values, :income, actor: @reader) == :unknown
    end

    test "a visible mark of a hidden value" do
      # As when the mark is the host's word about a value it hides.
      view = ResolvedView.resolve(MarkedValuesUI)
      record = %MarkedValue{score: hidden(:score), score_mark: "admitted"}
      row = ResolvedView.record_values(view, record, [:score])
      marked = ResolvedView.put_marks(row, view, record, [:score])

      assert marked["_masked"]["score"]
      assert mark(marked, :score) == :unknown
    end

    test ":authorized, of a record that is no grant" do
      assert row_mark(%{score_mark: "authorized"}, :score) == :unknown
    end

    test ":authorized, of one that is" do
      create(MarkedGrant, %{right: "read", right_mark: "authorized"})
      [row] = Surface.data_model(build(MarkedGrantsUI))["records"]
      assert mark(row, :right) == :authorized
    end
  end

  describe "a mark that is computed from a field the reader may not see" do
    # `band` is for everyone, and its mark is computed from `income`.
    test "does not tell what the field holds" do
      for {income, seen} <- [{99, :admitted}, {1, :observed}] do
        Ets.stop(MarkedValue)
        assert row_mark(%{income: income}, :band) == seen
        Ets.stop(MarkedValue)
        assert row_mark(%{income: income}, :band, actor: @reader) == :unknown
      end
    end

    test "nor on a detail card, nor in the record panel's, nor of a title" do
      record = create(MarkedValue, %{name: "a", score: 1, income: 99})
      message = build(MarkedValuesUI, value: record.id, actor: @reader)
      assert Surface.data_model(message)["detail"]["value"] |> mark(:band) == :unknown
      # The title's is a module calculation, which says in load/3 what it reads.
      assert message |> row("cards") |> mark(:name) == :unknown
    end

    test "through another calculation" do
      assert Mark.loads(MarkedValue, %{{:mark, :band} => {:calc, :through_mark}}) |> Enum.sort() ==
               [:income, :through_mark]

      assert Mark.loads(MarkedValue, %{{:mark, :band} => {:calc, :score_mark}}) == [:score_mark]
      assert Mark.loads(MarkedValue, %{{:mark, :band} => :admitted}) == []
    end

    test "of another record, is found" do
      assert Mark.hidden_elsewhere(MarkedLease, :direct) == {SecureLease, :rate}
      assert Mark.hidden_elsewhere(MarkedLease, :any) == {SecureLease, :rate}
      assert Mark.hidden_elsewhere(MarkedLease, :inline) == {SecureLease, :any}
      assert Mark.hidden_elsewhere(MarkedLease, :over) == {SecureLease, :rate}
      assert Mark.hidden_elsewhere(MarkedLease, :open_to_all) == nil
      assert Mark.hidden_elsewhere(MarkedLease, :name) == nil

      assert compile([table([:name]), field(:name, {:calc, :direct})], MarkedLease) =~
               ~r/computed from :rate of AshA2ui.Test.SecureLease/

      assert compile([table([:name]), field(:name, {:calc, :open_to_all})], MarkedLease) == ""
      # The host has said who may see this one.
      assert Mark.hidden_elsewhere(MarkedLease, :guarded) == {SecureLease, :rate}
      assert compile([table([:name]), field(:name, {:calc, :guarded})], MarkedLease) == ""
    end
  end

  describe "a composed surface" do
    defp spec(more) do
      Map.merge(
        %{
          "resource" => "MarkedValue",
          "components" => [%{"kind" => "table", "fields" => ["name", "score", "band"]}]
        },
        more
      )
    end

    defp resolve(spec) do
      Dynamic.resolve(spec,
        surface_id: "s",
        allowlist: Dynamic.allowlist([MarkedValue])
      )
    end

    defp marked(name, mark), do: spec(%{"fields" => [%{"name" => name, "mark" => mark}]})

    test "shows a value under the mark that the record gives it" do
      create(MarkedValue, %{name: "a", score: 7, score_mark: "proposed"})
      assert {:ok, surface} = resolve(marked("score", %{"calc" => "score_mark"}))
      [message] = Dynamic.build_surface(surface, actor: @admin)
      assert [row] = Surface.data_model(message)["records"]
      assert mark(row, :score) == :proposed
    end

    test "can neither choose a mark nor borrow another value's" do
      assert {:error, [%{path: "fields[0].mark", message: message}]} =
               resolve(marked("score", "admitted"))

      assert message =~ ~s(must be {"calc": "<field>_mark"})

      assert {:error, [%{path: "fields[0].mark", message: message}]} =
               resolve(marked("score", %{"calc" => "band_mark"}))

      assert message =~ "only show the value's own mark, from score_mark"

      layout = %{"title" => "name", "meta" => ["score"], "mark" => %{"calc" => "score_mark"}}
      table = %{"kind" => "table", "fields" => ["name", "score"], "row_layout" => layout}

      assert {:error, [%{path: "components[0].row_layout.mark"}]} =
               resolve(spec(%{"components" => [table]}))
    end

    test "leaves out a host's mark that a spec cannot say, and says so" do
      assert {:ok, spec, rejections} = Dynamic.Importer.import(MarkedValuesUI)

      fields = Map.new(spec["fields"], &{&1["name"], &1["mark"]})
      assert fields["score"] == %{"calc" => "score_mark"}
      assert fields["status"] == nil

      lost = for %{feature: "mark"} = rejection <- rejections, do: rejection

      # `mark :admitted` of the status, and the title's, which is not `name_mark`.
      assert [%{path: "components" <> _, reason: title}, %{path: "fields" <> _, reason: status}] =
               Enum.sort_by(lost, & &1.path)

      assert title =~ "own mark, from name_mark"
      assert status =~ "own mark, from status_mark"
    end

    test "is promoted with its marks" do
      spec = marked("score", %{"calc" => "score_mark"})

      assert {:ok, source} =
               Dynamic.to_dsl_source(spec,
                 module: AshA2ui.Test.PromotedMarks,
                 allowlist: Dynamic.allowlist([MarkedValue])
               )

      assert source =~ ~r/mark\(?\s*\{:calc, :score_mark\}/
    end
  end

  describe "the frozen structs" do
    test "Field and RowLayout have the key, nil by default" do
      assert %AshA2ui.Field{}.mark == nil
      assert %AshA2ui.RowLayout{}.mark == nil
    end
  end

  describe "does not compile" do
    test "what is sound does" do
      for parts <- [
            [table(), field(:score, :proposed)],
            [table(), field(:score, {:calc, :score_mark}), field(:status, :stale)],
            [table([:name], layout(:name, :admitted))]
          ] do
        assert compile(parts) == ""
      end
    end

    test "a mark that is not one" do
      for mark <- [:accepted, true, "admitted", {:other, :score_mark}] do
        assert_raise Spark.Error.DslError, ~r/mark/, fn ->
          compile([table(), field(:score, mark)])
        end
      end
    end

    test "a mark that is not a public field of the record" do
      assert compile([table(), field(:score, {:calc, :nope})]) =~
               ~r/the mark of :score is read from :nope, which is not a public attribute/
    end

    test ":authorized, outside a grant or an effect" do
      message = ~r/:authorized, which is for a grant or an effect.*declares no `effects`/s
      assert compile([table(), field(:score, :authorized)]) =~ message
      assert compile([table([:name], layout(:name, :authorized))]) =~ message
      assert compile([table([:right]), field(:right, :authorized)], MarkedGrant) == ""
    end

    test "a title with two marks" do
      assert compile([table([:score], layout(:score, :stale)), field(:score, :proposed)]) =~
               ~r/its title :score declares a `mark` already/
    end

    test "a field that nothing draws" do
      assert compile([table([:name]), field(:score, :proposed)]) =~
               ~r/no table, :detail or form component of the surface draws this field/
    end

    test "a place that would draw the value without its mark" do
      matrix =
        quote do
          display :matrix
          row_field :name
          column_field :status
          cell_field :score
        end

      folded =
        quote do
          column :name do
            subtitle :score
          end
        end

      group =
        quote do
          row_layout do
            title :name
            group_by :score
          end
        end

      editable =
        quote do
          editable do
            fields [:score]
          end
        end

      for {more, where} <- [
            {matrix,
             ~r/a :matrix table that does not declare the same of its cells .* draws its value without one/},
            {folded, ~r/a `column` draws its value without one/},
            {group, ~r/the header of a group draws its value without one/},
            {editable, ~r/a cell that is edited in its row draws its value without one/}
          ] do
        assert compile([table([:name, :status, :score], more), field(:score, :proposed)]) =~ where
      end

      alert =
        quote do
          context :value do
            resource unquote(MarkedValue)
            picker false
          end

          component :detail, :warning do
            context :value
            fields [:score]

            alert do
              message :score
            end
          end
        end

      assert compile([table(), alert, field(:score, :proposed)]) =~
               ~r/an alert draws its value without one/
    end
  end

  def french("Observed", _bindings, "fr"), do: "Constaté"
  def french(text, _bindings, "fr"), do: text

  # --- helpers ------------------------------------------------------------------------

  defp hidden(field),
    do: %Ash.ForbiddenField{field: field, type: :attribute, original_value: 99}

  defp columns(grid), do: Map.new(grid["columns"], &{&1["path"], &1})

  defp handle(name, context) do
    call = Messages.call(name, "marked_values", context)
    assert {:ok, messages} = ActionHandler.handle(MarkedValuesUI, call, actor: @admin)
    messages
  end

  defp update(%{"updateDataModel" => %{"path" => path, "value" => value}}, path), do: value
  defp update(_message, _path), do: nil

  # The record panel, as `view_record` fills it.
  defp panel(record) do
    "view_record"
    |> handle(%{"recordId" => record.id})
    |> Enum.find_value(&update(&1, "/ui/panel/record"))
  end

  defp table(fields \\ [:name, :score, :status], more \\ nil) do
    quote do
      component :table do
        fields unquote(fields)
        unquote(more)
      end
    end
  end

  defp layout(title, mark) do
    quote do
      row_layout do
        title unquote(title)
        mark(unquote(mark))
      end
    end
  end

  defp field(name, mark) do
    quote do
      field unquote(name) do
        mark(unquote(mark))
      end
    end
  end

  defp compile(parts, resource \\ MarkedValue, name \\ nil) do
    name = name || Module.concat(__MODULE__, "Case#{System.unique_integer([:positive])}")

    capture_io(:stderr, fn ->
      Code.compile_quoted(
        quote do
          defmodule unquote(name) do
            use AshA2ui.Standalone

            a2ui do
              for_resource unquote(resource)
              unquote({:__block__, [], parts})
            end
          end
        end
      )
    end)
  end
end
