defmodule AshA2ui.EvidenceTest do
  @moduledoc """
  The evidence for a value (admin catalog 3.63): the mark each state decides,
  and that it is never drawn as more than it is.
  """

  # Not async: capture_io(:stderr) captures a global device, and the fixtures
  # are shared ETS tables.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Ash.DataLayer.Ets
  alias AshA2ui.{Dynamic, Evidence, Info, Mark, ResolvedView}
  alias AshA2ui.Test.{EvidencedValuesUI, MarkedLease, MarkedValue, SchemaHelper, Surface}

  @admin %{role: :admin}
  @states [
    observed: {:observed, "Observed"},
    inferred: {:proposed, "Inferred"},
    submitted: {:proposed, "Submitted"},
    accepted: {:admitted, "Accepted as evidence"},
    established: {:admitted, "Established fact"},
    unverified: {:unknown, "Not verified"},
    conflicting: {:conflicting, "Conflicting"},
    stale: {:stale, "Stale"}
  ]
  @unknown %{"mark" => "unknown", "label" => "Unknown"}

  setup do
    Ets.stop(MarkedValue)
    on_exit(fn -> Ets.stop(MarkedValue) end)
  end

  defp row(values, opts \\ []) do
    Ets.stop(MarkedValue)
    Ash.create!(MarkedValue, Map.put_new(values, :name, "a"), authorize?: false)
    opts = Keyword.put_new(opts, :actor, @admin)
    [message] = Info.build_surface(EvidencedValuesUI, opts)
    SchemaHelper.assert_valid_agent_message(message)
    [row] = Surface.data_model(message)["records"]
    row
  end

  test "each state decides one mark and has words of its own" do
    assert Evidence.states() == Keyword.keys(@states)

    for {state, {mark, label}} <- @states do
      assert Evidence.mark(state) == mark

      assert row(%{status: "open", status_evidence: to_string(state)})["_mark_status"] == %{
               "mark" => to_string(mark),
               "label" => label,
               "evidence" => to_string(state)
             }
    end
  end

  test "sources that disagree are not unknown, and only they are conflicting" do
    marks = Map.new(Evidence.states(), &{&1, Evidence.mark(&1)})
    assert for({state, :conflicting} <- marks, do: state) == [:conflicting]
    assert for({state, :unknown} <- marks, do: state) == [:unverified]
  end

  test "only what was accepted is admitted, and nothing is authorized" do
    admitted = for state <- Evidence.states(), Evidence.mark(state) == :admitted, do: state
    assert admitted == [:accepted, :established]
    refute :authorized in Enum.map(Evidence.states(), &Evidence.mark/1)
  end

  test "what is not a state is unknown, in the mark's own words" do
    for said <- [nil, "", "admitted", "authorized", "Accepted", "proven"] do
      assert row(%{status: "open", status_evidence: said})["_mark_status"] == @unknown
    end

    for said <- [%Ash.NotLoaded{}, {:error, :timeout}, true, %{state: :accepted}] do
      assert Evidence.normalize(said) == nil
    end
  end

  test "a title has its evidence" do
    assert %{"mark" => "proposed", "evidence" => "inferred"} =
             row(%{name_evidence: "inferred"})["_mark_name"]
  end

  test "evidence for a value the reader may not see is unknown" do
    view = ResolvedView.resolve(EvidencedValuesUI)
    hidden = %Ash.ForbiddenField{field: :status, type: :attribute, original_value: "open"}
    record = %MarkedValue{status: hidden, status_evidence: "accepted"}
    row = ResolvedView.record_values(view, record, [:status])
    assert ResolvedView.put_marks(row, view, record, [:status])["_mark_status"] == @unknown
  end

  test "evidence computed from a field the reader may not see does not tell what it holds" do
    for {income, state} <- [{99, "established"}, {1, "conflicting"}] do
      assert row(%{income: income})["_mark_band"]["evidence"] == state
      assert row(%{income: income}, actor: %{role: :reader})["_mark_band"] == @unknown
    end

    assert Mark.loads(MarkedValue, %{{:mark, :band} => {:evidence, :band_evidence}}) ==
             [:band_evidence, :income]
  end

  test "the basic catalog says it in words" do
    Ash.create!(MarkedValue, %{name: "a", status_evidence: "conflicting"}, authorize?: false)
    surface = Info.build_surface(EvidencedValuesUI, actor: @admin)
    components = Surface.components_by_id(surface)

    assert Enum.any?(components, fn {_id, component} ->
             component["text"] == %{"@path" => "_mark_status/label"}
           end)
  end

  test "a composed surface can only show the value's own evidence" do
    resolve = fn calc ->
      Dynamic.resolve(
        %{
          "resource" => "MarkedValue",
          "components" => [%{"kind" => "table", "fields" => ["name", "status"]}],
          "fields" => [%{"name" => "status", "evidence" => %{"calc" => calc}}]
        },
        surface_id: "s",
        allowlist: Dynamic.allowlist([MarkedValue])
      )
    end

    assert {:ok, _surface} = resolve.("status_evidence")

    assert {:error, [%{path: "fields[0].evidence", message: message}]} =
             resolve.("band_evidence")

    assert message =~ "only show the value's own evidence, from status_evidence"
  end

  describe "does not compile" do
    defp compile(parts, resource \\ MarkedValue) do
      name = Module.concat(__MODULE__, "Case#{System.unique_integer([:positive])}")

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

    defp table(layout \\ nil) do
      quote do
        component :table do
          fields [:name, :status]
          unquote(layout)
        end
      end
    end

    defp layout(options) do
      quote do
        row_layout do
          title :name
          unquote({:__block__, [], options})
        end
      end
    end

    defp field(name, options) do
      quote do
        field unquote(name) do
          unquote({:__block__, [], options})
        end
      end
    end

    @mark quote(do: mark(:proposed))
    @evidence quote(do: evidence({:calc, :name_evidence}))

    test "what is sound does" do
      assert compile([table(layout([@evidence]))]) == ""
      assert compile([table(), field(:name, [@evidence])]) == ""
    end

    test "a value with evidence and a mark" do
      both = ~r/declares `mark` and `evidence`, which decides a mark itself/
      assert compile([table(), field(:name, [@mark, @evidence])]) =~ both
      assert compile([table(layout([@mark, @evidence]))]) =~ both

      for {title, field, has} <- [
            {@mark, @evidence, "evidence"},
            {@evidence, @mark, "mark"},
            {@evidence, @evidence, "evidence"}
          ] do
        assert compile([table(layout([title])), field(:name, [field])]) =~
                 "its title :name declares a `#{has}` already"
      end
    end

    test "evidence that is no public field, or that nothing draws" do
      assert compile([table(), field(:name, [quote(do: evidence({:calc, :nope}))])]) =~
               ~r/read from :nope, which is not a public attribute/

      assert compile([table(), field(:score, [@evidence])]) =~ ~r/surface draws this field/
    end

    test "evidence computed from a related record's field that a policy can hide" do
      names = quote(do: component(:table, do: fields([:name])))
      direct = quote(do: evidence({:calc, :direct}))
      open = quote(do: evidence({:calc, :open_to_all}))

      assert compile([names, field(:name, [direct])], MarkedLease) =~ ~r/A field policy can hide/
      assert compile([names, field(:name, [open])], MarkedLease) == ""
    end

    test "a state of every record, since evidence is about one" do
      assert_raise Spark.Error.DslError, ~r/evidence/, fn ->
        compile([table(), field(:name, [quote(do: evidence(:accepted))])])
      end
    end
  end
end
