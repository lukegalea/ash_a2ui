defmodule AshA2ui.Dynamic.PageHeaderTest do
  @moduledoc """
  The heading of a page over one record, in a spec: drawn as the DSL's `page_header`, with
  the links left to the host.
  """

  # Not async: it writes the shared (public ETS) host-words account table.
  use ExUnit.Case, async: false

  import AshA2ui.Test.SchemaHelper

  alias Ash.DataLayer.Ets
  alias AshA2ui.{Dynamic, Info}
  alias AshA2ui.Dynamic.Importer
  alias AshA2ui.Test.{Dossier, DossierActsUI, DossierPageUI, HostWord, Messages, Surface}
  alias AshA2ui.Test.HostWord.{Account, AccountUI}

  @manager %{id: "m1", role: :manager}
  @clerk %{id: "c1", role: :clerk}

  setup do
    on_exit(fn -> for resource <- [Account, Dossier], do: Ets.stop(resource) end)

    %{
      dossier: Ash.create!(Dossier, %{name: "Harbour lease", owner: "Ana"}, authorize?: false),
      account: Ash.create!(Account, %{name: "Ana"}, authorize?: false)
    }
  end

  @header %{
    "context" => "dossier",
    "title" => "name",
    "eyebrow" => "Dossier",
    "tags" => [%{"field" => "state_text", "tone" => "state_tone", "help_field" => "state_help"}],
    "meta" => [%{"field" => "owner", "icon" => "user", "help" => "Who looks after it"}],
    "actions" => [
      %{"name" => "close", "run" => "close", "visible" => "open?", "variant" => "primary"}
    ]
  }

  defp spec(header \\ %{}) do
    %{
      "resource" => "Dossier",
      "contexts" => [%{"name" => "dossier", "resource" => "Dossier", "picker" => false}],
      "components" => [%{"kind" => "detail", "context" => "dossier", "fields" => ["notes"]}],
      "page_header" => Map.merge(@header, header)
    }
  end

  defp resolve(spec, opts \\ [actions_from: DossierPageUI]),
    do: Dynamic.resolve(spec, [allowlist: Dynamic.allowlist([Dossier]), surface_id: "s"] ++ opts)

  defp resolve!(spec) do
    assert {:ok, surface} = resolve(spec)
    surface
  end

  defp refused(spec) do
    assert {:error, errors} = resolve(spec)
    Enum.map(errors, &{&1.path, &1.message})
  end

  defp selected(name, record),
    do: %{name => %{"search" => "", "value" => record.id, "label" => record.name}}

  defp build(surface, opts) do
    opts = [catalog: :admin_v1] ++ opts

    messages =
      if is_atom(surface),
        do: Info.build_surface(surface, opts),
        else: Dynamic.build_surface(surface, opts)

    assert_valid_agent_messages(messages, catalogs: admin_catalogs())
    page = messages |> Surface.components() |> Enum.find(&(&1["component"] == "entityPage"))
    {page, Surface.data_model(messages)}
  end

  test "is the one a declared surface has, without its links", %{dossier: dossier} do
    {:ok, spec, rejections} = Importer.import(DossierPageUI)

    assert %{"context" => "dossier", "title" => "name", "actions" => [%{"name" => "close"}]} =
             spec["page_header"]

    # The links are the host's, and each is told.
    for path <- ["page_header.crumbs", "page_header.actions[0].href"],
        do: assert(path in Enum.map(rejections, & &1.path), path)

    opts = [actor: @manager, context_state: selected("dossier", dossier)]
    {declared, record} = build(DossierPageUI, opts)
    {composed, composed_record} = spec |> resolve!() |> build(opts)

    [_open_file, close] = declared["header"]["actions"]

    assert composed["header"] ==
             Map.merge(declared["header"], %{"breadcrumb" => [], "actions" => [close]})

    for field <- ~w(name state_text state_tone state_help owner _header_action_close),
        do:
          assert(
            composed_record["detail"]["dossier"][field] == record["detail"]["dossier"][field]
          )
  end

  test "a button whose action shows by a rule is offered as declared", %{dossier: dossier} do
    acts = [%{"name" => "close", "run" => "close"}, %{"name" => "reopen", "run" => "reopen"}]
    assert {:ok, surface} = resolve(spec(%{"actions" => acts}), actions_from: DossierActsUI)

    for record <- [dossier, Ash.update!(dossier, %{state: :closed}, authorize?: false)] do
      opts = [actor: @manager, context_state: selected("dossier", record)]
      {composed, composed_record} = build(surface, opts)
      {declared, declared_record} = build(DossierActsUI, opts)

      assert composed["header"]["actions"] == declared["header"]["actions"]

      for field <- ~w(_header_action_close _header_action_reopen),
          do:
            assert(
              composed_record["detail"]["dossier"][field] ==
                declared_record["detail"]["dossier"][field]
            )
    end
  end

  describe "the host's crumbs" do
    @crumbs [%{label: "Dossiers", href: "/dossiers", page: :back, live: :navigate}]

    test "are drawn as the declared surface's", %{dossier: dossier} do
      {:ok, spec, _rejections} = Importer.import(DossierPageUI)
      opts = [actor: @manager, context_state: selected("dossier", dossier)]
      {declared, _record} = build(DossierPageUI, opts)

      assert {:ok, surface} = resolve(spec, actions_from: DossierPageUI, crumbs: @crumbs)
      {composed, _record} = build(surface, opts)

      assert composed["header"]["breadcrumb"] == declared["header"]["breadcrumb"]

      assert [%{"label" => "Dossiers", "href" => "/dossiers", "pagePath" => "/page/back"}] =
               composed["header"]["breadcrumb"]

      # A keyword list says the same, and a crumb needs no more than its words.
      assert {:ok, surface} =
               resolve(spec(), actions_from: DossierPageUI, crumbs: [[label: "Dossiers"]])

      {composed, _record} = build(surface, opts)
      assert composed["header"]["breadcrumb"] == [%{"label" => "Dossiers"}]
    end

    test "are not part of the spec" do
      assert {:ok, surface} = resolve(spec(), actions_from: DossierPageUI, crumbs: @crumbs)
      refute Map.has_key?(surface.spec["page_header"], "crumbs")

      {:ok, source} =
        Dynamic.to_dsl_source(surface,
          module: AshA2ui.Test.PromotedDossierHeader,
          allowlist: Dynamic.allowlist([Dossier]),
          actions_from: DossierPageUI
        )

      refute source =~ "crumb"
    end

    test "leave a spec without a page header as it is" do
      spec = Map.delete(spec(), "page_header")
      assert {:ok, surface} = resolve(spec, actions_from: DossierPageUI, crumbs: @crumbs)
      refute Enum.any?(surface.dsl_state[[:a2ui]].entities, &is_struct(&1, AshA2ui.PageHeader))
    end

    test "of another shape are refused" do
      for crumbs <- [
            [%{href: "/dossiers"}],
            [%{label: "Dossiers", live: :reload}],
            [%{label: "Dossiers", target: "_blank"}],
            ["Dossiers"],
            %{label: "Dossiers"}
          ] do
        assert_raise ArgumentError, fn ->
          resolve(spec(), actions_from: DossierPageUI, crumbs: crumbs)
        end
      end
    end
  end

  test "says what kind of record it is over the title", %{dossier: dossier} do
    opts = [actor: @manager, context_state: selected("dossier", dossier)]
    {page, _record} = spec() |> resolve!() |> build(opts)
    assert page["eyebrow"] == "Dossier"

    plain = update_in(spec(), ["page_header"], &Map.delete(&1, "eyebrow"))
    {page, _record} = plain |> resolve!() |> build(opts)

    refute Map.has_key?(page, "eyebrow")
  end

  test "is drawn without actions, and for a reader who may not run them", %{dossier: dossier} do
    state = selected("dossier", dossier)
    {page, _} = %{"actions" => []} |> spec() |> resolve!() |> build(context_state: state)
    assert page["header"]["actions"] == []

    {_page, data} = spec() |> resolve!() |> build(actor: @clerk, context_state: state)
    assert data["detail"]["dossier"]["_header_action_close"] == false
  end

  test "hides a name that the reader may not see", %{account: account} do
    spec = %{
      "resource" => "Account",
      "contexts" => [%{"name" => "account", "resource" => "Account", "picker" => false}],
      "components" => [%{"kind" => "detail", "context" => "account", "fields" => ["state"]}],
      "page_header" => %{"context" => "account", "title" => "name"}
    }

    {:ok, surface} =
      Dynamic.resolve(spec, allowlist: Dynamic.allowlist([Account, HostWord.Steward]))

    opts = [actor: %{role: :visitor}, context_state: selected("account", account)]

    for source <- [surface, AccountUI] do
      {_page, data} = build(source, opts)
      assert data["detail"]["account"]["name"] == "Hidden"
      refute inspect(Map.delete(data, "context")) =~ ~s("Ana")
    end
  end

  test "its buttons run as a declared header's do", %{dossier: dossier} do
    surface = resolve!(spec())

    press = fn name, actor ->
      context = %{
        "action" => name,
        "recordId" => dossier.id,
        "contexts" => %{"dossier" => %{"value" => dossier.id, "label" => dossier.name}}
      }

      Dynamic.handle_action(surface, Messages.call("page_action", "s", context),
        actor: actor,
        catalog: :admin_v1
      )
    end

    assert {:error, _messages} = press.("close", @clerk)
    assert {:error, _messages} = press.("update", @manager)
    assert {:ok, _messages} = press.("close", @manager)
    assert Ash.get!(Dossier, dossier.id, authorize?: false).state == :closed
  end

  describe "is refused" do
    test "with a link or a tone, which the host has" do
      act = hd(@header["actions"])

      for {header, path} <- [
            {%{"crumbs" => [%{"label" => "x", "href" => "/"}]}, "page_header.crumbs"},
            {%{"actions" => [Map.put(act, "href", "file_url")]}, "page_header.actions[0].href"},
            {%{"actions" => [Map.put(act, "tone", "danger")]}, "page_header.actions[0].tone"},
            {%{"actions" => [Map.put(act, "confirm", nil)]}, "page_header.actions[0].confirm"},
            {%{"actions" => [%{"name" => "close"}]}, "page_header.actions[0].run"},
            {%{"actions" => [Map.put(act, "variant", "danger")]},
             "page_header.actions[0].variant"},
            {%{"tags" => [%{"field" => "state_text", "href" => "/"}]},
             "page_header.tags[0].href"},
            {%{"meta" => ["owner"]}, "page_header.meta[0]"},
            {%{"eyebrow" => %{"a" => 1}}, "page_header.eyebrow"}
          ],
          do: assert([{^path, _message}] = refused(spec(header)))
    end

    test "with buttons, where the host names no surface that has the word on them" do
      assert {:error, [error]} = resolve(spec(), [])
      assert error.path == "page_header.actions"
      assert error.message =~ "actions_from:"

      # Without buttons it is drawn.
      assert {:ok, _surface} = resolve(spec(%{"actions" => []}), [])
    end

    test "over what the record does not have, in the words of the DSL" do
      for {header, words} <- [
            {%{"title" => "file"}, "file"},
            {%{"context" => "nowhere", "actions" => []}, "nowhere"},
            {%{"tags" => [%{"field" => "create"}]}, ":create is not a public attribute"},
            {%{"actions" => [%{"name" => "remove", "run" => "destroy"}]}, "do not offer :destroy"}
          ] do
        text = header |> spec() |> refused() |> inspect()
        assert text =~ "page_header"
        assert text =~ words
      end
    end

    test "when it is no object" do
      assert [{"page_header", "page_header must be a JSON object"}] =
               refused(Map.put(spec(), "page_header", ["Dossier"]))
    end
  end

  test "a change of it is a change of the spec" do
    act = hd(@header["actions"])

    proposed =
      spec(%{
        "title" => "owner",
        "actions" => [Map.delete(act, "variant"), %{"name" => "shut", "run" => "close"}]
      })

    changes = Dynamic.diff(spec(), proposed).changes

    assert Enum.sort(Enum.map(changes, &{&1.kind, &1.entity, &1.option})) == [
             {:added, :header_action, nil},
             {:changed, :header_action, "variant"},
             {:changed, :page_header, "title"}
           ]

    assert Dynamic.diff(Map.delete(spec(), "page_header"), spec()).changes != []
  end
end
