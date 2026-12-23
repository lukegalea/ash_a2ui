defmodule AshA2ui.SignTest do
  @moduledoc """
  The sign of a value that is a yes or a no, or tells of one, and the words that a
  host has for a mark (admin catalog 3.76): what goes to the wire, what is never
  a no, what never looks accepted, and what does not compile.
  """

  # Not async: capture_io(:stderr) captures a global device, and the fixture is a
  # shared ETS table.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Ash.DataLayer.Ets
  alias AshA2ui.{Dynamic, Evidence, Info, Mark, Sign}
  alias AshA2ui.Gettext.Metadata

  alias AshA2ui.Test.{PseudoLocale, SchemaHelper, SignedValue, SignedValuesUI, Surface}

  @admin %{role: :admin}
  @reader %{role: :reader}

  setup do
    Ets.stop(SignedValue)
    on_exit(fn -> Ets.stop(SignedValue) end)
  end

  defp build(opts \\ []) do
    [message] = Info.build_surface(SignedValuesUI, Keyword.put_new(opts, :actor, @admin))
    catalogs = if opts[:catalog] == :admin_v1, do: SchemaHelper.admin_catalogs()
    SchemaHelper.assert_valid_agent_message(message, catalogs: catalogs)
    message
  end

  defp row(values, opts \\ []) do
    Ets.stop(SignedValue)
    Ash.create!(SignedValue, Map.merge(%{name: "a"}, values), authorize?: false)
    %{"records" => [row]} = opts |> build() |> Surface.data_model()
    row
  end

  defp decided(way, mark, opts \\ []),
    do: row(%{decided_by: "Ana", confirmed: way, decided_by_mark: mark}, opts)

  describe "the sign of a boolean" do
    test "is its own, and only true and false have one" do
      assert row(%{dated: true})["_sign_dated"] ==
               %{"sign" => "yes", "label" => "Yes", "own" => true}

      assert row(%{dated: false})["_sign_dated"] ==
               %{"sign" => "no", "label" => "No", "own" => true}

      assert row(%{dated: nil})["_sign_dated"] == %{
               "sign" => "none",
               "label" => "",
               "own" => true
             }
    end
  end

  describe "the sign of a value that tells of a yes or a no" do
    test "is the boolean that it names" do
      assert decided(true, "admitted")["_sign_decided_by"] == %{"sign" => "yes", "label" => "Yes"}
      assert decided(false, "admitted")["_sign_decided_by"] == %{"sign" => "no", "label" => "No"}
    end

    test "is not known where nobody said, and is none where there is no value" do
      unknown = %{"sign" => "unknown", "label" => "Not known"}
      assert decided(nil, "admitted")["_sign_decided_by"] == unknown
      assert row(%{})["_sign_decided_by"] == %{"sign" => "none", "label" => ""}
      # Text that says "no" is not `false`.
      assert Sign.wire({:calc, :x}, {:ok, "false"}, false, nil) == unknown
    end

    test "does not tell what the reader may not see" do
      values = %{sealed_way: false}
      assert row(values)["_sign_name"]["sign"] == "no"
      assert row(values, actor: @reader)["_sign_name"]["sign"] == "unknown"
      # Nor is it told by there being none.
      assert row(%{name: nil}, actor: @reader)["_sign_name"]["sign"] == "unknown"
    end
  end

  describe "the host's words for a mark" do
    test "stand alone where the mark vouches for the value, with the sign that they say" do
      assert decided(true, "admitted")["_mark_decided_by"] ==
               %{"mark" => "admitted", "label" => "Confirmed", "sign" => "yes"}

      assert decided(false, "admitted")["_mark_decided_by"] ==
               %{"mark" => "admitted", "label" => "Rejected", "sign" => "no"}
    end

    test "are left out where nobody said which of the two it is" do
      assert decided(nil, "admitted")["_mark_decided_by"] ==
               %{"mark" => "admitted", "label" => "Admitted"}
    end

    test "follow the mark's own everywhere else" do
      assert decided(true, "proposed")["_mark_decided_by"]["label"] == "Proposed: Rule"
      assert decided(true, "unknown")["_mark_decided_by"]["label"] == "Unknown: No decision yet"
      assert decided(true, "stale")["_mark_decided_by"]["label"] == "Stale"
    end

    test "are not for a mark that the library fell back to" do
      for mark <- [nil, "verified"] do
        assert decided(true, mark)["_mark_decided_by"] ==
                 %{"mark" => "unknown", "label" => "Unknown"}
      end
    end

    test "are for a state of evidence too, and say the mark of one that does not vouch" do
      named = &row(%{decided_by_evidence: &1})["_mark_name"]
      assert named.("accepted")["label"] == "On file"
      assert named.("established")["label"] == "Established fact"
      assert named.("unverified")["label"] == "Not verified: Read by nobody"
    end

    test "are translated, and so are the words round them" do
      row =
        decided(true, "proposed", gettext_fn: {PseudoLocale, :translate}, locale: "pseudo")

      assert row["_mark_decided_by"]["label"] == "⟦⟦Proposed⟧: ⟦Rule⟧⟧"
      assert row["_sign_decided_by"]["label"] == "⟦Yes⟧"
      said = for {_context, id} <- Metadata.surface_messages(SignedValuesUI), do: id
      assert ["Confirmed", "Rejected", "Rule", "On file", "Read by nobody"] -- said == []
    end
  end

  describe "the catalogs" do
    test "the admin catalog binds it in a column and on a card" do
      components = Surface.components_by_id(build(catalog: :admin_v1))
      columns = Map.new(components["data_grid"]["columns"], &{&1["path"], &1})
      assert columns["dated"]["sign"] == %{"path" => "_sign_dated"}
      assert columns["decided_by"]["sign"] == %{"path" => "_sign_decided_by"}

      assert components["detail_facts_field_dated"]["sign"] ==
               %{"@path" => "/detail/request/_sign_dated"}
    end

    test "the basic catalog says it beside the value" do
      components = Surface.components_by_id(build())

      for {id, path} <- [
            {"record_row_title_sign", "_sign_decided_by/label"},
            {"record_row_meta_dated_sign", "_sign_dated/label"},
            {"detail_facts_field_dated_sign", "/detail/request/_sign_dated/label"}
          ],
          do: assert(%{"text" => %{"@path" => ^path}} = components[id])
    end
  end

  test "a composed surface cannot declare them, and an import says what it left out" do
    assert {:ok, spec, rejections} = Dynamic.Importer.import(SignedValuesUI)
    refute Enum.any?(spec["fields"], &(Map.has_key?(&1, "sign") or &1["mark_words"]))
    lost = Enum.map(rejections, & &1.feature)
    for option <- ["sign", "mark_words"], do: assert(option in lost)
  end

  describe "does not compile" do
    test "what is sound does" do
      for parts <- [
            [field(:dated, sign: :yes_no)],
            [field(:name, sign: {:calc, :repeated})],
            [field(:name, mark: :admitted, mark_words: [admitted: "On file"])],
            [field(:name, mark: :stale, mark_words: [stale: "Old rule"])],
            [
              field(:name,
                sign: {:calc, :confirmed},
                evidence: {:calc, :decided_by_evidence},
                mark_words: [accepted: [no: "Rejected", yes: "Confirmed"]]
              )
            ]
          ],
          do: assert(compile(parts) == "")
    end

    test "a sign of what is not a boolean" do
      assert compile([field(:name, sign: :yes_no)]) =~
               ~r/the sign of :name is that of :name, which is not a boolean/

      assert compile([field(:name, sign: {:calc, :decided_by})]) =~
               ~r/the sign of :name is that of :decided_by, which is not a boolean/

      assert compile([field(:name, sign: {:calc, :nope})]) =~ ~r/:nope, which is not a public/
    end

    test "a sign of a value that is edited in its place, or is drawn as something else" do
      edited =
        quote do
          context :request do
            resource unquote(SignedValue)
            picker false
          end

          component :detail, :facts do
            context :request
            fields [:name]

            editable do
              fields [:name]
              update_action :update
            end
          end

          save_bar do
            context :request
          end
        end

      assert compile([edited, field(:name, sign: {:calc, :confirmed})]) =~
               ~r/a card that is edited in its place draws its value without one/

      assert compile([field(:dated, sign: :yes_no, badge_tones: [true: :success])]) =~
               ~r/the field declares `badge_tones`/
    end

    test "words that claim another mark" do
      words = fn mark, words -> compile([field(:name, mark: mark, mark_words: words)]) end
      claims = ~r/cannot be called "Admitted", which is the word of another mark/
      assert words.(:proposed, proposed: " admitted ") =~ claims

      assert words.({:calc, :decided_by_mark}, unknown: "Established fact") =~
               ~r/cannot be called "Established fact"/

      # A state may have the words of another one that decides the same mark.
      assert Mark.claimed(:admitted, "Established fact") == nil
      assert Evidence.mark(:established) == :admitted
    end

    test "words that nothing says" do
      for {options, message} <- [
            {[mark_words: [admitted: "On file"]], ~r/Declare a `mark` or an `evidence`/},
            {[mark: :admitted, mark_words: [proposed: "Rule"]],
             ~r/a word for :proposed, which this field never says/},
            {[mark: :admitted, mark_words: [admitted: " "]],
             ~r/the word for :admitted is text, or/},
            {[mark: :admitted, mark_words: [admitted: [yes: "Confirmed"]]],
             ~r/the word for :admitted is text, or/},
            {[mark: :admitted, mark_words: [admitted: [yes: "Seen", no: "Seen"]]],
             ~r/the word for :admitted is text, or/},
            {[mark: :admitted, mark_words: [admitted: [yes: "Confirmed", no: "Rejected"]]],
             ~r/the field has no `sign`\s+that says which it is/}
          ],
          do: assert(compile([field(:name, options)]) =~ message)
    end
  end

  defp field(name, options) do
    calls = for {option, value} <- options, do: {option, [], [Macro.escape(value)]}

    quote do
      field unquote(name) do
        (unquote_splicing(calls))
      end
    end
  end

  defp compile(parts) do
    name = Module.concat(__MODULE__, "Case#{System.unique_integer([:positive])}")

    table =
      quote do
        component :table do
          fields [:name, :dated, :decided_by]
        end
      end

    capture_io(:stderr, fn ->
      Code.compile_quoted(
        quote do
          defmodule unquote(name) do
            use AshA2ui.Standalone

            a2ui do
              for_resource unquote(SignedValue)
              unquote({:__block__, [], [table | parts]})
            end
          end
        end
      )
    end)
  end
end
