defmodule AshA2ui.ManifestAnchorsTest do
  @moduledoc """
  The manifest's `anchors`: what a person does to a table besides its row
  actions, forms and search, each with an id unique on the surface and a
  kind. The change that added them is additive: the manifest version, every
  other key of every surface's manifest, and every surface's payload are
  what they were (`test/fixtures/anchors/before.json`, recorded on the
  commit before them).
  """

  # Not async: the card fixtures print their refusals to standard error, which
  # the async tests that capture it to prove a clean compile would read.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias AshA2ui.Manifest
  alias AshA2ui.Test.{HubUI, ManifestNote}

  @before Path.expand("../fixtures/anchors/before.json", __DIR__)

  describe "a table's anchors, as the admin catalog draws it" do
    setup do
      %{manifest: Manifest.for_surface(HubUI, catalog: :admin_v1)}
    end

    test "are listed by id and kind, in kind order", %{manifest: manifest} do
      assert Enum.map(manifest.anchors, &{&1.id, &1.kind}) == [
               {"table.primary_action", :primary_action},
               {"table.reveal.property_name", :reveal},
               {"table.sort.name", :sort},
               {"table.sort.status_text", :sort},
               {"table.page", :page},
               {"table.tab.all", :tab},
               {"table.tab.archived", :tab},
               {"table.card.expiring", :card},
               {"table.card.unverified", :card},
               {"table.history", :history}
             ]

      assert manifest.version == 3
      assert Enum.uniq_by(manifest.anchors, & &1.id) == manifest.anchors
      assert Enum.all?(manifest.anchors, &(&1.kind in Manifest.anchor_kinds()))
      assert Enum.all?(manifest.anchors, &(&1.table == "table"))
    end

    test "each says who draws it, what finds it and what it changes", %{manifest: manifest} do
      by_id = Map.new(manifest.anchors, &{&1.id, &1})

      assert %{
               drawn_by: :catalog,
               row: true,
               label: "Open",
               selector: "[data-a2ui-primary-action]",
               select_context: :contract,
               state: nil
             } = by_id["table.primary_action"]

      assert %{
               drawn_by: :catalog,
               row: true,
               column: :property_name,
               selector:
                 ~s([data-a2ui-column="property_name"] [data-a2ui-reveal="property_name"]),
               revealed_selector:
                 ~s([data-a2ui-column="property_name"] [data-a2ui-revealed="property_name"]),
               values_key: "_more_values_property_name"
             } = by_id["table.reveal.property_name"]

      assert %{
               column: :name,
               sort_field: :name,
               first: :asc,
               selector: ~s([data-a2ui-id="data_grid"] [data-a2ui-sort="name"]),
               state: "/query/sort"
             } = by_id["table.sort.name"]

      # A column sorted by another field names the field /query/sort carries.
      assert %{column: :status_text, sort_field: :status, label: "Status"} =
               by_id["table.sort.status_text"]

      assert %{
               selector: ~s([data-a2ui-pager="pagination"]),
               previous_selector: ~s([data-a2ui-pager="pagination"] [data-a2ui-page="previous"]),
               next_selector: ~s([data-a2ui-pager="pagination"] [data-a2ui-page="next"]),
               state: "/query/page"
             } = by_id["table.page"]

      assert %{
               drawn_by: :host,
               preset: :archived,
               label: "Archived",
               selector: ~s([data-a2ui-tab="archived"]),
               state: "/query/preset"
             } = by_id["table.tab.archived"]

      assert %{
               drawn_by: :host,
               card: :expiring,
               label: "Expiring soon",
               filters: %{status: ["expiring_soon", "renewal_scheduled"]},
               selector: ~s([data-a2ui-card="expiring"]),
               state: "/query/filters"
             } = by_id["table.card.expiring"]

      assert %{label: "Unverified", filters: %{verified: ["false"]}} =
               by_id["table.card.unverified"]

      assert %{drawn_by: :browser, selector: nil, state: "/query"} = by_id["table.history"]
    end

    test "encode as JSON", %{manifest: manifest} do
      assert %{"anchors" => [%{"kind" => "primary_action"} | _]} =
               manifest |> Jason.encode!() |> Jason.decode!()
    end
  end

  test "the basic catalog draws none of the grid's anchors; the page's tabs, cards and history stay" do
    manifest = Manifest.for_surface(HubUI, catalog: :basic)

    assert Enum.map(manifest.anchors, & &1.kind) == [:tab, :tab, :card, :card, :history]
  end

  test "a query with a preset picker draws no tabs, and a table without a query has no anchors" do
    kinds = ManifestNote |> Manifest.for_surface(catalog: :admin_v1) |> Map.fetch!(:anchors)
    refute Enum.any?(kinds, &(&1.kind == :tab))

    assert Manifest.for_surface(AshA2ui.Test.BucketWordsUI, catalog: :admin_v1).anchors
           |> Enum.all?(&(&1.table != nil))
  end

  test "translated labels are the translator's" do
    manifest =
      Manifest.for_surface(HubUI,
        catalog: :admin_v1,
        gettext_fn: {AshA2ui.Test.PseudoLocale, :translate},
        locale: "pseudo"
      )

    labels = Map.new(manifest.anchors, &{&1.id, &1.label})
    assert labels["table.card.expiring"] == "⟦Expiring soon⟧"
    assert labels["table.tab.archived"] == "⟦Archived⟧"
    assert labels["table.primary_action"] == "⟦Open⟧"
  end

  describe "adding anchors changed nothing else" do
    # Every surface the package's tests declared on the commit before anchors,
    # with both catalogs: the SHA-256 of the canonical JSON of its payload
    # (`Encoder.encode_surface/3` with no records) and of its manifest without
    # `anchors`. A payload that cannot be built from no records is pinned as
    # the error it raised.
    test "every surface's payload and manifest are byte for byte the same" do
      pinned = @before |> File.read!() |> Jason.decode!()
      assert map_size(pinned) > 100

      differing =
        for {key, %{"payload" => payload, "manifest" => manifest}} <- pinned,
            # The calendar surfaces are left out: AshA2ui.Calendar defaults a window to
            # today, so their payload changes with the date and cannot stay pinned.
            not String.starts_with?(key, "AshA2ui.Test.Calendar."),
            now = fingerprint(key),
            now != %{"payload" => payload, "manifest" => manifest},
            do: key

      assert differing == []
    end
  end

  describe "a card's declaration is checked" do
    test "a card naming a filter the query does not have is refused, naming both" do
      result = define_card(quote(do: card(:late, filters: [ghost: true])))

      assert result =~
               ~r/card :late of query :default: :ghost is not a filter of the query \(its filters are \[:status\]\)/
    end

    test "a card setting no filter is refused" do
      assert define_card(quote(do: card(:empty, filters: []))) =~
               "card :empty of query :default: a card must set at least one filter"
    end

    test "two cards of one name are refused" do
      body =
        quote do
          card(:late, filters: [status: :late])
          card(:late, filters: [status: :open])
        end

      assert define_card(body) =~ "card :late of query :default: duplicate card name"
    end

    test "a card on a declared filter compiles" do
      assert define_card(quote(do: card(:late, filters: [status: [:late, :open]]))) == ""
    end
  end

  defp fingerprint(key) do
    [module, catalog] = String.split(key, "/")
    module = Module.concat([module])
    catalog = String.to_existing_atom(catalog)

    payload =
      try do
        module
        |> AshA2ui.ResolvedView.resolve(catalog: catalog)
        |> AshA2ui.Encoder.encode_surface([], [])
        |> sha()
      rescue
        error -> "error:" <> inspect(error.__struct__)
      end

    manifest = module |> Manifest.for_surface(catalog: catalog) |> Map.delete(:anchors) |> sha()

    %{"payload" => payload, "manifest" => manifest}
  end

  # The SHA-256 of a term's canonical JSON: map keys sorted, since the order
  # of a map's atom keys depends on the order atoms were made in.
  defp sha(term), do: :crypto.hash(:sha256, term |> canonical() |> Jason.encode!()) |> hex()

  defp hex(digest), do: Base.encode16(digest, case: :lower)

  defp canonical(%_{} = struct), do: inspect(struct)

  defp canonical(map) when is_map(map),
    do: map |> Enum.map(fn {k, v} -> [to_string(k), canonical(v)] end) |> Enum.sort()

  defp canonical(list) when is_list(list), do: Enum.map(list, &canonical/1)
  defp canonical(tuple) when is_tuple(tuple), do: tuple |> Tuple.to_list() |> canonical()

  defp canonical(atom) when is_atom(atom) and atom not in [nil, true, false],
    do: Atom.to_string(atom)

  defp canonical(other), do: other

  # What compiling a fixture with `card` warned about it. Standard error is
  # shared with the other async tests, so only the warnings that name this
  # fixture are its own.
  defp define_card(card) do
    fixture = Module.concat(__MODULE__, :"Fixture#{System.unique_integer([:positive])}")

    :stderr
    |> capture_io(fn -> define_card(fixture, card) end)
    |> String.split(~r/(?=warning: )/)
    |> Enum.filter(&String.contains?(&1, inspect(fixture)))
    |> Enum.join()
  end

  defp define_card(fixture, card) do
    Module.create(
      fixture,
      quote do
        use Ash.Resource, domain: nil, extensions: [AshA2ui]

        attributes do
          uuid_primary_key :id
          attribute :status, :atom, public?: true
        end

        actions do
          defaults [:read]
        end

        a2ui do
          query :default do
            filters [:status]
            unquote(card)
          end

          component :table do
            fields [:status]
            query :default
          end
        end
      end,
      Macro.Env.location(__ENV__)
    )
  end
end
