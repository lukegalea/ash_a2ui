defmodule AshA2ui.ClaimsTest do
  @moduledoc """
  What each source says of a value that they disagree about (admin catalog
  3.71): the page picks none, and a claim that the reader may not read is
  counted, and neither dropped nor disclosed.
  """

  # Not async: capture_io(:stderr) captures a global device, and the fixtures are
  # shared ETS tables.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Ash.DataLayer.Ets
  alias AshA2ui.{Claims, Info, Masked}
  alias AshA2ui.Dynamic.Importer

  alias AshA2ui.Test.{
    ContestedLease,
    ContestedLeasesUI,
    LeaseClaim,
    MarkedLease,
    SchemaHelper,
    Surface
  }

  @admin %{role: :admin}
  @reader %{role: :reader}
  @none %{
    "status" => "none",
    "items" => [],
    "notices" => [],
    "summary" => "",
    "label" => "",
    "name" => ""
  }
  @unknown %{
    "status" => "unknown",
    "items" => [],
    "notices" => ["What the sources say is not known."],
    "summary" => "Claims: not known",
    "label" => "What the sources say is not known.",
    "name" => "What the sources say"
  }

  setup do
    stop = fn -> Enum.each([ContestedLease, LeaseClaim], &Ets.stop/1) end
    stop.()
    on_exit(stop)
  end

  defp build(opts) do
    messages = Info.build_surface(ContestedLeasesUI, Keyword.put_new(opts, :actor, @reader))
    catalogs = if opts[:catalog] == :admin_v1, do: SchemaHelper.admin_catalogs()
    Enum.each(messages, &SchemaHelper.assert_valid_agent_message(&1, catalogs: catalogs))
    messages
  end

  defp lease!(values, claims \\ []) do
    lease = Ash.create!(ContestedLease, Map.put_new(values, :name, "a"), authorize?: false)

    for {claim, position} <- Enum.with_index(claims) do
      values = Map.merge(claim, %{lease_id: lease.id, position: position})
      Ash.create!(LeaseClaim, values, authorize?: false)
    end

    lease
  end

  defp disputed!(claims), do: lease!(%{rent: 9999, rent_evidence: "conflicting"}, claims)

  defp row(opts \\ []) do
    [message] = build(opts)
    [row] = Surface.data_model(message)["records"]
    row
  end

  @rent_roll %{amount: 1200, source: "Rent roll", said_at: ~U[2026-11-03 09:00:00Z]}
  @signed %{amount: "1250.50", source: "Signed lease"}

  describe "while its sources are in conflict a value" do
    test "is each of their claims, with who says it and when" do
      disputed!([@rent_roll, @signed])

      assert row()["_claims_rent"] == %{
               "status" => "known",
               "items" => [
                 %{
                   "value" => "1200",
                   "text" => "1200",
                   "source" => "Rent roll",
                   "at" => "2026-11-03T09:00:00Z",
                   "when" => "2026-11-03 09:00 UTC"
                 },
                 %{
                   "value" => "1250.50",
                   "text" => "1250.50",
                   "source" => "Signed lease",
                   "at" => nil,
                   "when" => "Time not given"
                 }
               ],
               "notices" => [],
               "summary" => "2 claims",
               "label" =>
                 "1200 (Rent roll, 2026-11-03 09:00 UTC); 1250.50 (Signed lease, Time not given)",
               "name" => "What the sources say"
             }
    end

    test "is not the one that the record holds, in any place that draws it" do
      lease = disputed!([@rent_roll])

      for catalog <- [:admin_v1, :basic] do
        opts = [actor: @reader, catalog: catalog]
        state = Info.context_state_for(ContestedLeasesUI, %{"lease" => lease.id}, opts)
        [message] = messages = build(opts ++ [context_state: state])
        data = Surface.data_model(message)

        assert [%{"rent" => nil, "_claims_rent" => %{"status" => "known"}}] = data["records"]

        assert %{"rent" => nil, "_claims_rent" => %{"status" => "known"}} =
                 data["detail"]["lease"]

        refute Jason.encode!(messages) =~ "9999"
      end
    end

    test "says that a claim is of no value, and who or what time is not given" do
      disputed!([%{source: "Survey"}, %{amount: 5, source: " "}])

      assert [
               %{"value" => nil, "text" => "No value", "source" => "Survey"},
               %{"value" => "5", "source" => "Source not given", "when" => "Time not given"}
             ] = row()["_claims_rent"]["items"]
    end

    test "says that none are recorded" do
      disputed!([])

      assert %{"status" => "known", "items" => [], "notices" => ["No claims are recorded."]} =
               claims = row()["_claims_rent"]

      assert claims["summary"] == "No claims"
      assert claims["label"] == "No claims are recorded."
    end
  end

  test "in any other state it is drawn as without them" do
    for state <- ["established", "unverified", "stale", "nonsense", nil] do
      Ets.stop(ContestedLease)
      lease!(%{rent: 1200, rent_evidence: state}, [@rent_roll])
      assert %{"rent" => "1200", "_claims_rent" => @none} = row()
    end
  end

  describe "a claim that the reader may not read" do
    test "is counted, and nothing more is said of it" do
      disputed!([@rent_roll, %{amount: 7777, source: "Private letter", restricted: true}])

      assert %{"items" => [%{"source" => "Rent roll"}]} = claims = row()["_claims_rent"]
      assert claims["summary"] == "2 claims, 1 withheld"
      assert claims["notices"] == ["1 claim is withheld. You do not have access to it."]
      assert claims["label"] =~ "1 claim is withheld"

      for catalog <- [:admin_v1, :basic] do
        sent = Jason.encode!(build(catalog: catalog))
        refute sent =~ "7777"
        refute sent =~ "Private letter"
      end

      assert %{"summary" => "2 claims", "notices" => [], "items" => [_, _]} =
               row(actor: @admin)["_claims_rent"]
    end

    test "is counted where all of them are" do
      disputed!([%{amount: 1, restricted: true}, %{amount: 2, restricted: true}])

      assert %{"status" => "known", "items" => [], "summary" => "2 claims, 2 withheld"} =
               claims = row()["_claims_rent"]

      assert claims["notices"] == ["2 claims are withheld. You do not have access to them."]
    end

    test "is withheld where a field policy hides its value" do
      hidden = %Ash.ForbiddenField{field: :amount, type: :attribute}

      assert %{"items" => [], "summary" => "1 claim, 1 withheld"} =
               claims = Claims.wire([%{value: hidden, source: "Private letter"}], & &1)

      refute inspect(claims) =~ "Private letter"
    end

    test "has its value where only the source, or the time, is hidden" do
      disputed!([Map.put(@rent_roll, :anonymous, true)])
      hidden = Masked.text(nil)

      assert [%{"value" => "1200", "source" => ^hidden, "when" => "2026-11-03 09:00 UTC"}] =
               row()["_claims_rent"]["items"]

      claim = %{value: 1, source: "a", at: %Ash.ForbiddenField{field: :at, type: :attribute}}

      assert [%{"source" => "a", "at" => nil, "when" => ^hidden}] =
               Claims.wire([claim], & &1)["items"]
    end
  end

  describe "what the sources say is not known" do
    test "where it is not a list, or was not read" do
      for claims <- [nil, "1200", %{"value" => 1}, 12] do
        Ets.stop(ContestedLease)
        lease!(%{tenant: "Elm", tenant_mark: "conflicting", tenant_claims: claims})
        assert %{"tenant" => nil, "_claims_tenant" => @unknown} = row()
      end

      for claims <- [%Ash.NotLoaded{}, %Ash.ForbiddenField{}, [%{value: 1} | :rest]],
          do: assert(Claims.wire(claims, & &1) == @unknown)
    end

    test "where it is computed from a field that the reader may not see" do
      lease!(%{term: 24, term_mark: "conflicting", deposit: 4321})
      assert %{"term" => nil, "_claims_term" => @unknown} = row()

      assert %{"items" => [%{"value" => 12, "source" => "Deposit of 4321"}]} =
               row(actor: @admin)["_claims_term"]
    end
  end

  test "an entry that is no claim is counted as one that could not be read" do
    claims = [
      %{"value" => "Elm Ltd", "source" => "Register", "at" => "2026-01-15"},
      %{"source" => "Nobody"},
      "Elm",
      %{"value" => "Oak", "at" => "yesterday"},
      %{"value" => "Oak", "source" => %{"name" => "Letter"}}
    ]

    lease!(%{tenant: "Elm", tenant_mark: "conflicting", tenant_claims: claims})

    assert %{
             "summary" => "5 claims",
             "items" => [%{"source" => "Register", "at" => "2026-01-15", "when" => "2026-01-15"}],
             "notices" => ["4 claims could not be read."]
           } = row()["_claims_tenant"]
  end

  test "the words are the reader's" do
    disputed!([@rent_roll, %{amount: 1, restricted: true}])
    said = row(locale: "fr", gettext_fn: {__MODULE__, :french})["_claims_rent"]
    assert said["notices"] == ["1 déclaration est masquée. Vous n'y avez pas accès."]
  end

  def french("%{count} claim is withheld. You do not have access to it.", _bindings, "fr"),
    do: "1 déclaration est masquée. Vous n'y avez pas accès."

  def french(text, _bindings, "fr"), do: text

  test "the admin catalog binds them in a column, on a card and in the record panel" do
    lease = disputed!([@rent_roll])
    opts = [actor: @admin, catalog: :admin_v1]
    state = Info.context_state_for(ContestedLeasesUI, %{"lease" => lease.id}, opts)
    components = Surface.components_by_id(build(opts ++ [context_state: state]))

    grid = Enum.find(Map.values(components), &(&1["component"] == "dataGrid"))
    column = &Enum.find(grid["columns"], fn column -> column["path"] == &1 end)
    assert column.("rent")["claims"] == %{"path" => "_claims_rent"}
    refute column.("name")["claims"]

    card = components["detail_facts_field_rent"]
    assert card["claims"] == %{"@path" => "/detail/lease/_claims_rent"}
    refute card["hideWhenEmpty"]

    assert components["field_display_rent"]["claims"] == %{
             "@path" => "/ui/panel/record/_claims_rent"
           }
  end

  test "the basic catalog says them in words" do
    texts = for {_id, c} <- Surface.components_by_id(build([])), do: c["text"]
    assert %{"@path" => "_claims_rent/label"} in texts
  end

  test "importing a surface says that a spec has none" do
    assert {:ok, spec, rejections} = Importer.import(ContestedLeasesUI)
    refute inspect(spec) =~ "claims"
    assert "claims" in Enum.map(rejections, & &1.feature)
  end

  describe "does not compile" do
    defp compile(parts, resource \\ ContestedLease) do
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

    defp table(more \\ nil) do
      quote do
        component :table do
          fields [:name, :rent]
          unquote(more)
        end
      end
    end

    defp rent(more \\ nil, name \\ :rent_claims) do
      quote do
        field :rent do
          evidence {:calc, :rent_evidence}
          claims {:calc, unquote(name)}
          unquote(more)
        end
      end
    end

    test "claims that cannot be read, or tell of a hidden field" do
      assert compile([table(), rent()]) == ""

      assert compile([table(), rent(nil, :nope)]) =~
               "the claims of :rent is read from :nope, which is not a public attribute"

      through =
        quote do
          field :name do
            mark {:calc, :name}
            claims {:calc, :direct}
          end

          component :table do
            fields [:name]
          end
        end

      assert compile([through], MarkedLease) =~ "A field policy can hide"
    end

    test "claims of a value that is never in conflict" do
      for more <- [nil, quote(do: mark(:admitted))] do
        field =
          quote do
            field :rent do
              claims {:calc, :rent_claims}
              unquote(more)
            end
          end

        assert compile([table(), field]) =~
                 "are drawn while the sources of a value are in conflict"
      end
    end

    test "claims of a value that is drawn in another way" do
      others = [
        steps: quote(do: steps(true)),
        pairs: quote(do: pairs(true)),
        link_url: quote(do: link_url(:name)),
        badge_tones: quote(do: badge_tones(high: :danger)),
        meter: quote(do: meter(maximum: {:calc, :deposit}))
      ]

      for {option, more} <- others do
        assert compile([table(), rent(more)]) =~
                 "a field with `claims` holds a plain value, and no `#{option}`"
      end
    end

    test "claims of a value that is edited in its place" do
      assert compile([table(), rent(quote(do: edit(:rent)))]) =~ "is not edited in its place"

      card =
        quote do
          context :lease do
            resource ContestedLease
            picker false
          end

          component :detail do
            context :lease
            fields [:rent]

            editable do
              fields [:rent]
              update_action :update
            end
          end

          save_bar do
            context :lease
          end
        end

      assert compile([card, rent()]) =~
               ":rent declares a `claims`, and a card that is edited in its place"
    end

    test "claims where a value is drawn without them" do
      for {option, where} <- [title: "a title or a badge", badge: "a title or a badge"] do
        layout =
          quote do
            row_layout do
              title unquote(if(option == :title, do: :rent, else: :name))
              unquote(if(option == :badge, do: quote(do: badge(:rent))))
            end
          end

        assert compile([table(layout), rent()]) =~ ":rent declares a `claims`, and #{where}"
      end

      matrix =
        quote do
          component :table, :grid do
            fields [:name, :tenant, :rent]
            display :matrix
            row_field :name
            column_field :tenant
            cell_field :rent
            cell_evidence {:calc, :rent_evidence}
          end
        end

      assert compile([matrix, rent()]) =~ ~r/:rent declares a `claims`, and a :matrix table/
    end
  end
end
