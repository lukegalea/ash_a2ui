defmodule AshA2ui.Experience.AdminCatalogContractTest do
  @moduledoc """
  A2UI-101B/AC-1 + AC-12: the admin catalog definition declares the full
  ten-component contract vocabulary with the pinned property names, and the
  renderer asset in priv/js registers the same vocabulary — structurally
  (the visual/accessibility evidence is the host-app Playwright tier).
  """

  use ExUnit.Case, async: true

  alias AshA2ui.Experience

  @admin_catalog_path "priv/a2ui/admin_v1/catalog.json"
  @renderer_asset_path "priv/js/ash_admin_catalog.js"
  @basic_renderer_asset_path "priv/js/ash_a2ui_catalog.js"

  # The ten contract kinds in contract order
  # (notes/2026-09-07-admin-catalog-contract.md).
  @kinds ~w(entityPage dataGrid emptyState pagination recordPanel fieldDisplay formSection actionBar statusBanner confirmDialog)

  # Kinds added after 1.0, each additive within the catalog id.
  @additive_kinds ~w(calendarView liveDiagram filterPicker documentPane documentViewer alertBanner
                     saveBar helpArticle editableDocument flowProgress splitView chart fileUpload stepBar timeScrubber
                     receiptDrawer logTail worldPicker treeView diffView graphView matrixGrid pinnedActs shortcutSheet
                     chosenRecord presetTabs)

  # The pinned property names per kind, straight from the contract.
  @pinned_props %{
    "entityPage" => ~w(title description children),
    "dataGrid" => ~w(columns rows rowId label rowActions children),
    "emptyState" => ~w(message children),
    "pagination" => ~w(page pageSize total hasNext visible previousVisible nextVisible rangeText),
    "recordPanel" => ~w(mode title recordId children),
    "fieldDisplay" => ~w(label value format),
    "formSection" => ~w(title columns children),
    "actionBar" => ~w(primaryLabel busy destructive action children),
    "statusBanner" => ~w(kind message),
    "confirmDialog" => ~w(title body confirmLabel destructive)
  }

  # The catalog's own version and history (A2UI 1.0 catalogs carry them in
  # metadata.extensions, under the package's prefixed key; the top level is
  # closed).
  defp contract(catalog), do: catalog["metadata"]["extensions"]["ash_a2ui"]
  defp changelog(catalog), do: contract(catalog)["changelog"]

  # The optional props the admin catalog adds to a basic kind it draws itself.
  @admin_props %{
    "TextField" => ~w(maxLength counterLabel help required),
    "CheckBox" => ~w(variant help)
  }

  defp without_admin_props(%{"allOf" => [checkable, own]} = definition, kind) do
    props = Map.drop(own["properties"], Map.get(@admin_props, kind, []))
    %{definition | "allOf" => [checkable, %{own | "properties" => props}]}
  end

  defp without_admin_props(definition, _kind), do: definition

  @tag ac: "A2UI-101B/AC-1"
  test "catalog declares the full component vocabulary" do
    assert {:ok, catalog} =
             @admin_catalog_path |> File.read!() |> Jason.decode()

    assert catalog["catalogId"] == Experience.admin_catalog_id()

    assert Map.keys(catalog["components"]) |> Enum.sort() ==
             Enum.sort(@kinds ++ @additive_kinds ++ Experience.admin_basic_kinds())

    Enum.each(@kinds, fn kind ->
      component = catalog["components"][kind]
      assert is_map(component), "catalog component #{kind} is missing"

      declared = MapSet.new(Map.keys(component["properties"] || %{}))

      Enum.each(@pinned_props[kind], fn prop ->
        assert MapSet.member?(declared, prop),
               "catalog component #{kind} does not declare pinned property #{prop}"
      end)

      assert component["properties"]["component"]["const"] == kind
    end)
  end

  test "catalog 1.1 is additive: version, column hints, rowClick, field links, openSurface" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert contract(catalog)["version"] == Experience.admin_catalog_version()
    assert catalog["catalogId"] == Experience.admin_catalog_id()

    grid = catalog["components"]["dataGrid"]
    column = grid["properties"]["columns"]["items"]
    assert column["required"] == ["label", "path"]

    for hint <- ~w(format align mono badge link) do
      assert Map.has_key?(column["properties"], hint), "column hint #{hint} missing"
    end

    refute "rowClick" in grid["required"]
    assert Map.has_key?(grid["properties"], "rowClick")
    assert Map.has_key?(catalog["components"]["fieldDisplay"]["properties"], "link")

    open_surface = catalog["functions"]["openSurface"]
    assert open_surface["properties"]["@call"]["const"] == "openSurface"
    assert open_surface["properties"]["args"]["required"] == ["surface"]

    source = File.read!(@renderer_asset_path)

    assert source =~
             ~s(export const ADMIN_CATALOG_VERSION = "#{Experience.admin_catalog_version()}")

    assert source =~ ~s(name: "openSurface")
  end

  @tag ac: "A2UI-107/AC-4"
  test "catalog 1.3 is additive: calendarView" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert catalog["catalogId"] == Experience.admin_catalog_id()

    calendar = catalog["components"]["calendarView"]
    assert calendar["properties"]["component"]["const"] == "calendarView"

    assert calendar["required"] ==
             ["component", "granularity", "window", "windowAction", "children"]

    assert calendar["properties"]["granularity"]["enum"] == ["day", "week", "month"]
    assert Map.has_key?(changelog(catalog), "1.3.0")
  end

  test "catalog 1.18 is additive: table card headers" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["1.18.0"] =~ "table card headers"
    assert changelog(catalog)["2.0.0"] =~ "1.18"

    grid = catalog["components"]["dataGrid"]["properties"]
    assert grid["heading"]["type"] == "string"
    assert grid["description"]["type"] == "string"

    source = File.read!(@renderer_asset_path)
    assert source =~ "heading: Str.optional()"
    assert source =~ ~s(<header class="grid-heading")
  end

  test "catalog 1.17 is additive: step fields" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["1.17.0"] =~ "step fields"
    assert changelog(catalog)["2.0.0"] =~ "1.17"

    steps = catalog["components"]["fieldDisplay"]["properties"]["steps"]
    assert steps["$ref"] == "common_types.json#/$defs/DataBinding"

    source = File.read!(@renderer_asset_path)
    assert source =~ "steps: DynamicValueSchema.nullable().optional()"
    assert source =~ ~s(<ol class="field-steps")
  end

  test "catalog 1.16 is additive: card rows" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["1.16.0"] =~ "card rows"
    assert changelog(catalog)["2.0.0"] =~ "1.16"

    grid = catalog["components"]["dataGrid"]["properties"]
    # 1.16 added rows and cards; 3.22 added compact after them.
    assert grid["layout"]["enum"] == ["rows", "cards", "compact"]
    assert grid["expandLabel"]["type"] == "string"
    assert grid["columns"]["items"]["properties"]["pairs"]["type"] == "boolean"
  end

  test "catalog 1.15 is additive: document rows and table footers" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["1.15.0"] =~ "document rows and table footers"
    assert changelog(catalog)["2.0.0"] =~ "1.15"

    grid = catalog["components"]["dataGrid"]["properties"]
    assert grid["footerNote"]["$ref"] == "common_types.json#/$defs/DataBinding"
    assert grid["footerLink"]["required"] == ["href", "label"]
    assert "leading" in grid["columns"]["items"]["properties"]["placement"]["enum"]
  end

  test "catalog 1.14 is additive: grouped list rows" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["1.14.0"] =~ "grouped list rows"
    assert changelog(catalog)["2.0.0"] =~ "1.14"

    grid = catalog["components"]["dataGrid"]["properties"]
    assert grid["groupIcon"]["type"] == "string"
    assert grid["columns"]["items"]["properties"]["emptyText"]["type"] == "string"

    assert ["trailing", "expand", "group", "groupSubtitle" | _later] =
             grid["columns"]["items"]["properties"]["placement"]["enum"]

    source = File.read!(@renderer_asset_path)
    assert source =~ "groupIcon: Str.optional()"
  end

  test "catalog 1.13 is additive: plain links" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["1.13.0"] =~ "{href, label} with no surface"
    assert changelog(catalog)["2.0.0"] =~ "1.13"

    field_link = catalog["components"]["fieldDisplay"]["properties"]["link"]
    assert field_link["description"] =~ "a plain link {href, label} with no surface"
  end

  test "catalog 1.12 is additive: fieldDisplay badge, emptyText, hideWhenEmpty; grid rows" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert Map.has_key?(changelog(catalog), "1.12.0")

    field = catalog["components"]["fieldDisplay"]
    assert field["required"] == ["component", "label", "value"]

    for binding <- ~w(link badge badgeTone badgeHelp),
        do: assert(field["properties"][binding]["$ref"] == "common_types.json#/$defs/DataBinding")

    assert field["properties"]["emptyText"]["type"] == "string"
    assert field["properties"]["hideWhenEmpty"]["type"] == "boolean"

    grid = catalog["components"]["dataGrid"]["properties"]
    assert ["rows" | _later] = grid["layout"]["enum"]

    assert ["trailing", "expand" | _later] =
             grid["columns"]["items"]["properties"]["placement"]["enum"]
  end

  test "catalog 3.0 declares the basic kinds it renders itself, under a new id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()
    basic = "priv/a2ui/v1_0/catalogs/basic/v1/catalog.json" |> File.read!() |> Jason.decode!()

    assert contract(catalog)["version"] == "3.109.0"
    assert Experience.admin_catalog_version() == "3.109.0"
    assert changelog(catalog)["3.0.0"] =~ "Breaking"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"
    assert catalog["$id"] == catalog["catalogId"]

    owned = Experience.admin_basic_kinds()
    assert Enum.sort(owned) == ~w(CheckBox ChoicePicker DateTimeInput Modal TextField)

    # each is the basic catalog's definition, verbatim (a catalog may not
    # $ref into another one, so the definition is a copy), with the leaf
    # $defs it refers to, and only the optional props the admin catalog adds
    # to it (3.101)
    for kind <- owned do
      assert without_admin_props(catalog["components"][kind], kind) == basic["components"][kind],
             kind

      assert %{"$ref" => "#/components/" <> kind} in catalog["$defs"]["anyComponent"]["oneOf"]
    end

    assert catalog["$defs"]["Weight"] == basic["$defs"]["Weight"]

    # every basic kind it declares is one the renderer module draws itself
    source = File.read!(@renderer_asset_path)
    [_, list] = Regex.run(~r/const INPUT_OVERRIDE_KINDS = \[([^\]]*)\]/, source)
    inputs = Regex.scan(~r/"(\w+)"/, list, capture: :all_but_first) |> List.flatten()
    assert Enum.sort(inputs ++ ["Modal"]) == Enum.sort(owned)
    assert source =~ "export const ADMIN_BASIC_KINDS = [...INPUT_OVERRIDE_KINDS, \"Modal\"]"
    assert source =~ ~s(export const ADMIN_CATALOG_VERSION = "3.109.0")

    # the functions state who may call them
    for {name, function} <- catalog["functions"],
        do: assert(function["allowedCallers"] == "rendererOnly", name)
  end

  test "catalog 3.1 adds the fieldDisplay review, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.1.0"] =~ "review fields"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    review = catalog["components"]["fieldDisplay"]["properties"]["review"]
    assert review["$ref"] == "common_types.json#/$defs/DataBinding"
    assert review["description"] =~ "pending"
    refute "review" in catalog["components"]["fieldDisplay"]["required"]
  end

  test "catalog 3.2 adds the fieldDisplay field action, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.2.0"] =~ "field actions"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    field = catalog["components"]["fieldDisplay"]
    action = field["properties"]["action"]
    assert action["required"] == ["label", "action", "context"]

    assert Map.keys(action["properties"]) |> Enum.sort() ==
             ~w(action ask context icon label style tone)

    visible = field["properties"]["actionVisible"]
    assert visible["$ref"] == "common_types.json#/$defs/DataBinding"
    refute "action" in field["required"]
    refute "actionVisible" in field["required"]
  end

  test "catalog 3.15 previews values recalculated from unsaved changes, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.15.0"] =~ "preview_changes"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    field = catalog["components"]["fieldDisplay"]
    assert field["properties"]["preview"]["$ref"] == "common_types.json#/$defs/DataBinding"
    refute "preview" in field["required"]

    bar = catalog["components"]["saveBar"]
    assert bar["properties"]["preview"]["required"] == ["action", "context"]
    refute "preview" in (bar["required"] || [])
  end

  test "catalog 3.16 counts the table rows still waiting on the save bar, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.16.0"] =~ "_review_rows"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    assert catalog["components"]["saveBar"]["properties"]["record"]["description"] =~
             "_review_rows"
  end

  test "catalog 3.18 sends the grid's Cancel and Actions labels, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.18.0"] =~ "confirmCancelLabel"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    entry = catalog["components"]["dataGrid"]["properties"]["rowActions"]["items"]
    assert entry["properties"]["confirmCancelLabel"]["type"] == "string"
    assert entry["properties"]["prompt"]["properties"]["cancelLabel"]["type"] == "string"
    assert catalog["components"]["dataGrid"]["properties"]["actionsLabel"]["type"] == "string"
    refute "confirmCancelLabel" in (entry["required"] || [])
  end

  test "catalog 3.25 adds editableDocument's optional submitWhilePending, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.25.0"] =~ "submitWhilePending"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    document = catalog["components"]["editableDocument"]
    assert document["properties"]["submitWhilePending"]["type"] == "boolean"
    refute "submitWhilePending" in document["required"]
  end

  test "catalog 3.59 adds an action's tone wherever an action is drawn, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.59.0"] =~ "Additive: an action drawn as one that refuses"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    grid = catalog["components"]["dataGrid"]["properties"]
    column = grid["columns"]["items"]["properties"]
    header = catalog["components"]["entityPage"]["properties"]["header"]["properties"]

    for entry <- [
          grid["rowActions"]["items"],
          column["action"],
          column["pairAction"],
          catalog["components"]["fieldDisplay"]["properties"]["action"],
          header["actions"]["items"],
          catalog["components"]["stepBar"]["properties"]["actions"]["items"]
        ] do
      assert entry["properties"]["tone"]["enum"] == ["danger"]
      refute "tone" in entry["required"]
    end
  end

  test "catalog 3.70 adds the mark of sources that disagree, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.70.0"] =~ "Additive: the mark conflicting"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    assert catalog["components"]["fieldDisplay"]["properties"]["mark"]["description"] =~
             "conflicting (3.70"
  end

  test "catalog 3.71 adds what each source says of a value, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.71.0"] =~ "Additive: claims on fieldDisplay"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    field = catalog["components"]["fieldDisplay"]
    assert field["properties"]["claims"]["$ref"] == "common_types.json#/$defs/DataBinding"
    refute "claims" in field["required"]
  end

  test "catalog 3.72 adds how a page uses its window, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.72.0"] =~ "Additive: flow on entityPage"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    flows = Enum.map(AshA2ui.Layout.page_flows(), &to_string/1)

    for kind <- ["entityPage", "splitView"] do
      component = catalog["components"][kind]
      assert component["properties"]["flow"]["enum"] == flows
      refute "flow" in component["required"]
    end

    purposes = catalog["components"]["splitView"]["properties"]["columns"]["description"]
    for purpose <- AshA2ui.Layout.purposes(), do: assert(purposes =~ to_string(purpose))
  end

  test "catalog 3.102 is a detail line that takes its value, and a link that leads to an action" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.102.0"] =~ "Additive"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    columns = catalog["components"]["dataGrid"]["properties"]["columns"]["items"]["properties"]
    assert columns["detail"]["properties"]["valuePath"]["type"] == "string"

    header = catalog["components"]["entityPage"]["properties"]["header"]["properties"]
    assert header["actions"]["description"] =~ "Since 3.102 a link that leads to an action"
    assert catalog["components"]["pinnedActs"]["properties"]["actions"]["description"] =~ "3.102"
  end

  test "catalog 3.105 chooses a field's and a save bar's action per record, on the server" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.105.0"] =~ "Additive"
    assert changelog(catalog)["3.105.0"] =~ "3.104.0"
    assert changelog(catalog)["3.105.0"] =~ "_then_offered"
    assert AshA2ui.SaveBar.then_offered_key() == "_then_offered"
  end

  test "catalog 3.103 marks a form's field required on its TextField" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.103.0"] =~ "Additive"
    assert changelog(catalog)["3.103.0"] =~ "3.102.0"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    [_checkable, text] = catalog["components"]["TextField"]["allOf"]
    assert text["properties"]["required"]["type"] == "boolean"
    assert text["required"] == ~w(component label value)
  end

  test "catalog 3.107 counts a rows field as one value waiting" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()
    assert changelog(catalog)["3.107.0"] =~ "Additive"

    document = catalog["components"]["editableDocument"]
    assert document["properties"]["pendingAsOne"]["items"]["type"] == "string"
    refute "pendingAsOne" in document["required"]
  end

  test "catalog 3.109 lets a graph node carry a mark" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()
    assert changelog(catalog)["3.109.0"] =~ "Additive"
    assert catalog["components"]["graphView"]["description"] =~ "a node may carry mark"
  end

  test "catalog 3.108 lets a receipt fact link to its page" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()
    assert changelog(catalog)["3.108.0"] =~ "Additive"
    assert catalog["components"]["receiptDrawer"]["description"] =~ "href"
  end

  test "catalog 3.106 is an action that asks first in its record's words, drawn as a link, and gated sections" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()
    assert changelog(catalog)["3.106.0"] =~ "Additive"

    grid = catalog["components"]["dataGrid"]["properties"]
    column = grid["columns"]["items"]["properties"]

    actions = [
      grid["rowActions"]["items"],
      column["action"],
      column["pairAction"],
      catalog["components"]["fieldDisplay"]["properties"]["action"]
    ]

    for action <- actions do
      assert action["properties"]["ask"]["required"] == ~w(path confirmLabel cancelLabel)
      assert action["properties"]["style"]["enum"] == ["link"]
      refute "ask" in action["required"]
      refute "style" in action["required"]
    end

    page = catalog["components"]["entityPage"]["properties"]
    assert page["sectionGates"]["additionalProperties"]["items"]["type"] == "string"
    assert page["nav"]["properties"]["items"]["items"]["properties"]["gates"]["type"] == "array"
  end

  test "catalog 3.101 is long text with a character limit, and a boolean drawn as a switch" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.101.0"] =~ "Additive"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    [_checkable, text] = catalog["components"]["TextField"]["allOf"]
    assert text["properties"]["maxLength"]["type"] == "integer"
    assert text["properties"]["counterLabel"]["type"] == "string"
    assert text["properties"]["help"]["type"] == "string"
    assert text["required"] == ~w(component label value)

    [_checkable, check] = catalog["components"]["CheckBox"]["allOf"]
    assert check["properties"]["variant"]["enum"] == ~w(checkBox switch)
    assert check["properties"]["help"]["type"] == "string"
    assert check["required"] == ~w(component label value)

    field = catalog["components"]["fieldDisplay"]
    assert field["properties"]["switch"]["type"] == "boolean"
    assert field["properties"]["help"]["type"] == "string"
    refute "switch" in field["required"]
  end

  test "catalog 3.100 is a form's submit as the person goes through it, on actionBar" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()
    bar = catalog["components"]["actionBar"]["properties"]

    assert changelog(catalog)["3.100.0"] =~ "Additive"

    for prop <- ~w(confirm submitWorking submitFailed cancel pinned required),
        do: assert(Map.has_key?(bar, prop), "actionBar does not declare #{prop}")

    # the dialogs take the editable document's wire shapes
    document = catalog["components"]["editableDocument"]["properties"]
    assert bar["submitWorking"]["properties"] == document["submitWorking"]["properties"]

    assert Map.delete(bar["submitFailed"]["properties"], "messagePath") ==
             document["submitFailed"]["properties"]

    assert catalog["components"]["actionBar"]["required"] ==
             ~w(component primaryLabel busy action children)

    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"
  end

  test "catalog 3.99 is a failed submit's own words on the check, with no component or prop changed" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.99.0"] =~ "failedMessage"
    assert changelog(catalog)["3.99.0"] =~ "No component or prop changed"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"
  end

  test "catalog 3.98 is a save bar's message chosen by its record, with no component or prop changed" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.98.0"] =~ "saved_message_when"
    assert changelog(catalog)["3.98.0"] =~ "No component or prop changed"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"
  end

  test "catalog 3.97 adds presetLabel to dataGrid, its label unchanged, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.97.0"] =~ "Additive: presetLabel on dataGrid"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    grid = catalog["components"]["dataGrid"]["properties"]
    # label keeps its type: a literal string (a change of type is a major).
    assert grid["label"]["type"] == "string"
    assert grid["presetLabel"]["$ref"] == "common_types.json#/$defs/DynamicString"
    assert grid["presetLabel"]["description"] =~ "tableLabel"
    refute "presetLabel" in (catalog["components"]["dataGrid"]["required"] || [])
  end

  test "catalog 3.96 adds a record input to a field edited in place, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.96.0"] =~ "Additive: record on a fieldDisplay's edit input"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    display = catalog["components"]["fieldDisplay"]["properties"]
    edit = display["edit"]["properties"]
    assert "record" in edit["input"]["enum"]
    assert Map.has_key?(edit, "select")
    assert Map.has_key?(edit, "search")
    assert Map.has_key?(edit, "noOptionsLabel")
    assert display["editOptions"]["$ref"] == "common_types.json#/$defs/DataBinding"
    assert display["editLabel"]["$ref"] == "common_types.json#/$defs/DataBinding"
  end

  test "catalog 3.95 adds the placed review state, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.95.0"] =~ "Additive: the placed review state"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    assert catalog["components"]["fieldDisplay"]["properties"]["review"]["description"] =~
             "placed"

    assert catalog["components"]["documentViewer"]["description"] =~ "(3.95) placed"
    assert "placed" in AshA2ui.Review.states()
    assert "placed" in AshA2ui.DocumentPane.states()
  end

  test "catalog 3.94 opens a document pane by default on some records, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.94.0"] =~ "Additive: shownByDefault on a documentPane's document"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    pane = catalog["components"]["documentPane"]
    assert pane["properties"]["document"]["description"] =~ "shownByDefault? (3.94)"
    refute "shownByDefault" in pane["required"]
  end

  test "catalog 3.93 keeps a save bar on a record and guards leaving it, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.93.0"] =~ "Additive: saveBar's optional showAlways"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    bar = catalog["components"]["saveBar"]
    assert bar["properties"]["showAlways"]["type"] == ["boolean", "string"]
    assert bar["properties"]["messageSaved"]["type"] == "string"

    # the leave guard is worded as an editable document's (3.31)
    assert bar["properties"]["leaveGuard"] ==
             Map.put(
               catalog["components"]["editableDocument"]["properties"]["leaveGuard"],
               "description",
               bar["properties"]["leaveGuard"]["description"]
             )

    for key <- ~w(showAlways messageSaved leaveGuard), do: refute(key in (bar["required"] || []))
  end

  test "catalog 3.91 adds the prompt of an act, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.91.0"] =~ "Additive: prompt on a button of entityPage's header"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    assert catalog["$defs"]["actPrompt"]["required"] ==
             ~w(content title confirmLabel cancelLabel open confirm)

    header = catalog["components"]["entityPage"]["properties"]["header"]["properties"]["actions"]
    pinned = catalog["components"]["pinnedActs"]["properties"]["actions"]

    for actions <- [header, pinned] do
      assert actions["items"]["properties"]["prompt"] == %{"$ref" => "#/$defs/actPrompt"}
      refute "prompt" in actions["items"]["required"]
    end
  end

  test "catalog 3.90 adds a query's presets drawn as tabs, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.90.0"] =~ "Additive: the presetTabs component"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"
    assert %{"$ref" => "#/components/presetTabs"} in catalog["$defs"]["anyComponent"]["oneOf"]

    # `action` is absent on a query that applies on change: its Apply button sends the query.
    assert catalog["components"]["presetTabs"]["required"] == ~w(component label options value)
  end

  test "catalog 3.89: the responsiveness paths, the retained inspector and optimism" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.89.0"] =~ "/ui/pending"
    assert changelog(catalog)["3.89.0"] =~ "retained_inspector"
    assert changelog(catalog)["3.89.0"] =~ "optimistic"

    # the splitView columns name the preset and its context
    columns = catalog["components"]["splitView"]["properties"]["columns"]["description"]
    assert columns =~ "preset"
    assert columns =~ "retained_inspector"

    # a rowActions entry may carry optimistic
    items = catalog["components"]["dataGrid"]["properties"]["rowActions"]["items"]
    assert items["properties"]["optimistic"]["properties"]["kind"]["enum"] == ["remove", "set"]
  end

  test "catalog 3.88 adds a pager's words in the reader's language, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.88.0"] =~ "strings on pagination"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    assert Map.keys(catalog["components"]["pagination"]["properties"]["strings"]["properties"]) ==
             ~w(next page previous results rowsPerPage)
  end

  test "catalog 3.87 adds a dataGrid column that a row leaves out where it is empty, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.87.0"] =~ "hideEmpty"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"
    assert File.read!("priv/js/ash_admin_grid_layouts.js") =~ "export function leftOut("
  end

  test "catalog 3.86 adds a token for the width of a matrix's column headings, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.86.0"] =~ "--ash-admin-matrix-header-width"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    assert File.read!("priv/js/ash_admin_matrix.js") =~
             "var(--ash-admin-matrix-header-width, 12rem)"
  end

  test "catalog 3.85 adds a detail card that says that it has no record, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.85.0"] =~ "Additive: the chosenRecord component"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"
    assert %{"$ref" => "#/components/chosenRecord"} in catalog["$defs"]["anyComponent"]["oneOf"]

    assert catalog["components"]["chosenRecord"]["required"] ==
             ~w(component record chosen name child strings)
  end

  test "catalog 3.84 adds the checkboxes of a grid with bulk actions, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.84.0"] =~ "Additive: bulkSelect"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    grid = catalog["components"]["dataGrid"]
    assert grid["properties"]["bulkSelect"]["required"] == ["path", "label"]
    refute "bulkSelect" in grid["required"]
  end

  test "catalog 3.83 adds a matrix whose first heading is not drawn, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.83.0"] =~ "Additive: hideCorner"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    matrix = catalog["components"]["matrixGrid"]
    assert matrix["properties"]["hideCorner"]["type"] == "boolean"
    refute "hideCorner" in matrix["required"]
  end

  test "catalog 3.82 adds what a record says of an empty value, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.82.0"] =~ "Additive: emptyReason"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    %{"fieldDisplay" => field, "dataGrid" => grid} = catalog["components"]
    column = grid["properties"]["columns"]["items"]
    for place <- [field, column], do: assert(place["properties"]["emptyReason"])
    refute "emptyReason" in (field["required"] ++ column["required"])
  end

  test "catalog 3.81 adds the mark beside a title, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.81.0"] =~ "Additive: markPlace beside"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    column = catalog["components"]["dataGrid"]["properties"]["columns"]["items"]
    assert column["properties"]["markPlace"]["enum"] == ["beside"]
    refute "markPlace" in column["required"]
  end

  test "catalog 3.80 adds tokens, and no component changes" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.80.0"] =~ "Additive: theme tokens for a button"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"
  end

  test "catalog 3.79 adds a table that could not be read, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.79.0"] =~ "Additive: failed on emptyState"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    empty = catalog["components"]["emptyState"]
    assert empty["properties"]["failed"]["$ref"] =~ "DynamicBoolean"
    refute "failed" in empty["required"]
  end

  test "catalog 3.78 adds the keys of acts, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.78.0"] =~ "Additive: key on an action of pinnedActs"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    for {component, items} <- [{"pinnedActs", "actions"}, {"dataGrid", "rowActions"}] do
      items = catalog["components"][component]["properties"][items]["items"]
      assert items["properties"]["key"]["pattern"] == "^[a-z]$"
      refute "key" in Map.get(items, "required", [])
    end

    refute "shortcuts" in catalog["components"]["entityPage"]["required"]
  end

  test "catalog 3.77 adds quieter rows, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.77.0"] =~ "Additive: a list whose rows are quieter"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    grid = catalog["components"]["dataGrid"]["properties"]
    assert grid["rowClick"]["properties"]["shown"]["enum"] == ["focus"]
    assert grid["columns"]["items"]["properties"]["gaugePlace"]["enum"] == ["foot"]
    refute "shown" in grid["rowClick"]["required"]
    refute "gaugePlace" in grid["columns"]["items"]["required"]
  end

  test "catalog 3.76 adds the sign of a value, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.76.0"] =~ "Additive: sign"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    field = catalog["components"]["fieldDisplay"]
    assert field["properties"]["sign"]["$ref"] == "common_types.json#/$defs/DataBinding"
    refute "sign" in field["required"]

    column = catalog["components"]["dataGrid"]["properties"]["columns"]["items"]
    assert column["properties"]["sign"]["required"] == ["path"]
    refute "sign" in column["required"]
  end

  test "catalog 3.75 adds what an act will do, the same on every button, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.75.0"] =~ "Additive: effects"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    items = fn kind, path -> get_in(catalog["components"][kind]["properties"], path)["items"] end

    buttons = [
      items.("entityPage", ["header", "properties", "actions"]),
      items.("pinnedActs", ["actions"]),
      items.("dataGrid", ["rowActions"])
    ]

    for button <- buttons, do: refute("effects" in button["required"])

    assert [%{"required" => words}] =
             buttons |> Enum.map(& &1["properties"]["effects"]) |> Enum.uniq()

    assert Enum.sort(words) == "Release" |> AshA2ui.Effects.wire(nil) |> Map.keys() |> Enum.sort()
  end

  test "catalog 3.74 adds why an act is refused, the same on every button, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.74.0"] =~ "Additive: refusal"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    items = fn kind, path -> get_in(catalog["components"][kind]["properties"], path)["items"] end

    buttons = [
      items.("entityPage", ["header", "properties", "actions"]),
      items.("pinnedActs", ["actions"]),
      items.("dataGrid", ["rowActions"])
    ]

    for button <- buttons, do: refute("refusal" in button["required"])

    assert [%{"required" => ["path", "label", "unknown"]}] =
             buttons |> Enum.map(& &1["properties"]["refusal"]) |> Enum.uniq()
  end

  test "catalog 3.73 adds the acts pinned to a page, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.73.0"] =~ "Additive: pinnedActs"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    page = catalog["components"]["entityPage"]
    assert page["properties"]["pinned"]["$ref"] == "common_types.json#/$defs/ComponentId"
    refute "pinned" in page["required"]

    # A button of the bar is a button of the page header, word for word, that can have a key.
    bar = catalog["components"]["pinnedActs"]
    header = page["properties"]["header"]["properties"]["actions"]["items"]
    assert {_key, ^header} = pop_in(bar["properties"]["actions"]["items"], ["properties", "key"])

    assert Enum.sort(bar["properties"]["strings"]["required"]) ==
             ~w(idle name none on unnamed unread)
  end

  test "catalog 3.69 is tokens, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.69.0"] =~ "Additive: theme tokens"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"
  end

  test "catalog 3.68 adds the sign of a cell and a label that is not drawn, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.68.0"] =~ "Additive: sign among a matrixGrid's beside"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"
    beside = catalog["components"]["matrixGrid"]["properties"]["beside"]
    assert beside["items"]["enum"] == ~w(mark assurance disagreement receipt sign)
    field = catalog["components"]["fieldDisplay"]
    assert field["properties"]["hideLabel"]["type"] == "boolean"
    refute "hideLabel" in field["required"]
  end

  test "catalog 3.67 adds the meter of a value, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.67.0"] =~ "Additive: meter on fieldDisplay"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"
    field = catalog["components"]["fieldDisplay"]
    assert %{"meter" => _, "meterUnsaved" => _} = field["properties"]
    refute Enum.any?(field["required"], &(&1 =~ "meter"))
  end

  test "catalog 3.66 is tokens, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.66.0"] =~ "Additive: theme tokens"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"
  end

  test "catalog 3.65 adds a matrix with something beside its cells, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.65.0"] =~ "Additive: the matrixGrid component"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"
    assert catalog["components"]["matrixGrid"]["required"] == ~w(component matrix beside)
    assert %{"$ref" => "#/components/matrixGrid"} in catalog["$defs"]["anyComponent"]["oneOf"]
  end

  test "catalog 3.58 adds things and what connects them, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.58.0"] =~ "Additive: the graphView component"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"
    assert catalog["components"]["graphView"]["required"] == ~w(component graph child)
    assert %{"$ref" => "#/components/graphView"} in catalog["$defs"]["anyComponent"]["oneOf"]
  end

  test "catalog 3.57 adds the two sides of a comparison, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.57.0"] =~ "Additive: the diffView component"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"
    assert catalog["components"]["diffView"]["required"] == ~w(component diff)
    assert %{"$ref" => "#/components/diffView"} in catalog["$defs"]["anyComponent"]["oneOf"]
  end

  test "catalog 3.56 adds the entries of a tree, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.56.0"] =~ "Additive: the treeView component"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    assert catalog["components"]["treeView"]["required"] ==
             ~w(component tree selectAction)

    assert %{"$ref" => "#/components/treeView"} in catalog["$defs"]["anyComponent"]["oneOf"]
  end

  test "catalog 3.55 adds which world a surface shows, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.55.0"] =~ "Additive: the worldPicker component"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"
    assert catalog["components"]["worldPicker"]["required"] == ~w(component world liveAction)
    assert %{"$ref" => "#/components/worldPicker"} in catalog["$defs"]["anyComponent"]["oneOf"]
  end

  test "catalog 3.54 adds the newest lines of a log, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.54.0"] =~ "Additive: the logTail component"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"
    assert catalog["components"]["logTail"]["required"] == ~w(component log)
    assert %{"$ref" => "#/components/logTail"} in catalog["$defs"]["anyComponent"]["oneOf"]
  end

  test "catalog 3.53 adds the receipt of a value, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()
    components = catalog["components"]

    assert changelog(catalog)["3.53.0"] =~ "Additive: the receiptDrawer component"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    assert components["receiptDrawer"]["required"] ==
             ~w(component label receipt presentation closeAction)

    assert %{"$ref" => "#/components/receiptDrawer"} in catalog["$defs"]["anyComponent"]["oneOf"]

    # The button of a value is optional wherever a value is drawn.
    field = components["fieldDisplay"]
    column = components["dataGrid"]["properties"]["columns"]["items"]

    for drawn <- [field, column], key <- ~w(receipt receiptAddress) do
      assert Map.has_key?(drawn["properties"], key)
      refute key in drawn["required"]
    end
  end

  test "catalog 3.52 adds the timeline of a tape, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.52.0"] =~ "Additive: the timeScrubber component"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"
    assert catalog["components"]["timeScrubber"]["required"] == ~w(component tape moveAction)
    assert %{"$ref" => "#/components/timeScrubber"} in catalog["$defs"]["anyComponent"]["oneOf"]
  end

  test "catalog 3.51 adds the chart's types, events and labels, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()
    chart = catalog["components"]["chart"]

    assert changelog(catalog)["3.51.0"] =~ "Additive: chart takes two more types"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"
    assert chart["properties"]["type"]["enum"] == Enum.map(AshA2ui.Chart.types(), &to_string/1)
    assert chart["required"] == ["component", "type", "series"]
  end

  test "catalog 3.50 gives a splitView column an optional row, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.50.0"] =~ "Additive: a splitView column may carry row"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"
    assert catalog["components"]["splitView"]["required"] == ["component", "columns"]
  end

  test "catalog 3.49 merges the host's inputs on the server, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.49.0"] =~ "Additive, server only: inputs the host supplies"
  end

  test "catalog 3.48 picks a form's success words from its result, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.48.0"] =~ "Additive, server only: a form's success words"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"
  end

  test "catalog 3.47 adds recordPanel's optional inline, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.47.0"] =~ "Additive: recordPanel's optional inline"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    panel = catalog["components"]["recordPanel"]
    assert panel["properties"]["inline"]["type"] == "boolean"
    refute "inline" in panel["required"]
  end

  test "catalog 3.46 adds rowClick's iconPath, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.46.0"] =~ "Additive: dataGrid rowClick's optional iconPath"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    row_click = catalog["components"]["dataGrid"]["properties"]["rowClick"]
    assert row_click["properties"]["iconPath"]["type"] == "string"
    assert row_click["properties"]["icon"]["type"] == "string"
    assert row_click["required"] == ~w(label action context)
  end

  test "catalog 3.45 adds entityPage's descriptionPagePath and descriptions, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.45.0"] =~ "Additive: entityPage's optional descriptionPagePath"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    page = catalog["components"]["entityPage"]["properties"]
    assert page["descriptionPagePath"]["type"] == "string"
    assert page["descriptions"]["items"]["required"] == ~w(value text)

    assert page["descriptions"]["items"]["properties"]["text"]["$ref"] ==
             "common_types.json#/$defs/DynamicString"

    assert page["description"]["$ref"] == "common_types.json#/$defs/DynamicString"
  end

  test "catalog 3.44 adds a stepBar action's whenSelected and untilSelected, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.44.0"] =~ "Additive: a stepBar action's emphasis"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    action = catalog["components"]["stepBar"]["properties"]["actions"]["items"]
    follows = action["properties"]["whenSelected"]
    assert follows["required"] == ~w(selection variant)
    assert follows["properties"]["variant"]["enum"] == ~w(primary secondary)
    assert action["properties"]["untilSelected"]["enum"] == ["hidden"]
    assert action["required"] == ~w(name label variant)
  end

  test "catalog 3.43 sends a carried document's files with its submit, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.43.0"] =~
             "Additive: a carried editableDocument's page takes files"

    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"
  end

  test "catalog 3.42 adds alertBanner's messageLink, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.42.0"] =~ "Additive: alertBanner's optional messageLink"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    alert = catalog["components"]["alertBanner"]
    link = alert["properties"]["messageLink"]
    assert link["required"] == ~w(before label href after)
    assert link["properties"] |> Map.keys() |> Enum.sort() == ~w(after before href label newTab)
    # The button link is unchanged.
    assert Map.has_key?(alert["properties"], "linkHref")
    assert Map.has_key?(alert["properties"], "linkLabel")
    assert alert["required"] == ~w(component variant layout)
  end

  test "catalog 3.41 adds fileUpload, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.41.0"] =~ "Additive: fileUpload"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"
    assert %{"$ref" => "#/components/fileUpload"} in catalog["$defs"]["anyComponent"]["oneOf"]

    upload = catalog["components"]["fileUpload"]
    assert upload["properties"]["component"]["const"] == "fileUpload"
    assert upload["required"] == ~w(component field value)

    source = File.read!(@renderer_asset_path)
    assert source =~ ~s(fileUpload: "ash-admin-file-upload")
  end

  test "catalog 3.40 adds an editableDocument as a step of a flow, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.40.0"] =~ "Additive"
    assert changelog(catalog)["3.40.0"] =~ "nextStep"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    document = catalog["components"]["editableDocument"]
    assert document["properties"]["nextStep"]["required"] == ["label"]
    assert document["properties"]["carried"]["type"] == "boolean"
    assert document["properties"]["carryKey"]["type"] == "string"
    refute Enum.any?(~w(nextStep carried carryKey), &(&1 in document["required"]))
  end

  test "catalog 3.39 adds dataGrid's rowLink and the eye icon, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.39.0"] =~ "Additive"
    assert changelog(catalog)["3.39.0"] =~ "catalogId is unchanged"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    grid = catalog["components"]["dataGrid"]
    link = grid["properties"]["rowLink"]
    assert link["required"] == ["label", "hrefPath"]
    assert link["properties"]["newTab"]["type"] == "boolean"
    refute "rowLink" in grid["required"]

    icon = grid["properties"]["columns"]["items"]["properties"]["icon"]
    assert icon["description"] =~ "eye"
  end

  test "catalog 3.38 adds a dataGrid column's tag, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.38.0"] =~ "Additive"
    assert changelog(catalog)["3.38.0"] =~ "catalogId is unchanged"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    column = catalog["components"]["dataGrid"]["properties"]["columns"]["items"]
    tag = column["properties"]["tag"]
    assert tag["required"] == ["path"]
    assert Map.keys(tag["properties"]) |> Enum.sort() == ["path", "tonePath"]
    refute "tag" in column["required"]
  end

  test "catalog 3.37 adds the stepBar and the dataGrid selectRow, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.37.0"] =~ "Additive: the stepBar component"
    assert changelog(catalog)["3.37.0"] =~ "selectRow"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    assert %{"$ref" => "#/components/stepBar"} in catalog["$defs"]["anyComponent"]["oneOf"]
    bar = catalog["components"]["stepBar"]
    assert bar["properties"]["component"]["const"] == "stepBar"
    assert bar["required"] == ~w(component label actions)
    assert bar["properties"]["actions"]["items"]["required"] == ~w(name label variant)
    assert bar["properties"]["previous"]["required"] == ~w(label)

    grid = catalog["components"]["dataGrid"]
    assert grid["properties"]["selectRow"]["required"] == ~w(path label selectedLabel)
    refute "selectRow" in grid["required"]
  end

  test "catalog 3.36 adds the secondary action's words from a page value, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.36.0"] =~ "Additive"
    assert changelog(catalog)["3.36.0"] =~ "labelPagePath"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    action = catalog["components"]["editableDocument"]["properties"]["secondaryAction"]
    assert action["properties"]["labelPagePath"]["type"] == "string"
    assert action["properties"]["labels"]["additionalProperties"] == %{"type" => "string"}
    assert action["required"] == ["label"]
  end

  test "catalog 3.35 adds an icon to the dataGrid rowClick, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.35.0"] =~ "Additive: a table's primary action button"
    assert changelog(catalog)["3.35.0"] =~ "chevron_right"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    grid = catalog["components"]["dataGrid"]["properties"]
    row_click = grid["rowClick"]["properties"]
    assert row_click["icon"]["type"] == "string"
    assert row_click["iconPosition"]["enum"] == ~w(leading trailing only)
    refute "icon" in grid["rowClick"]["required"]

    icon = grid["columns"]["items"]["properties"]["icon"]
    assert icon["description"] =~ "chevron_right"
  end

  test "catalog 3.34 draws the entityPage description under a declared header, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.34.0"] =~ "Additive: entityPage description"
    assert changelog(catalog)["3.34.0"] =~ "formatString"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    page = catalog["components"]["entityPage"]
    assert page["properties"]["description"]["$ref"] == "common_types.json#/$defs/DynamicString"
    assert page["properties"]["description"]["description"] =~ "declared header"
    refute "description" in page["required"]
  end

  test "catalog 3.33 adds %{title} in editableDocument's label, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.33.0"] =~ "Additive: editableDocument's label may hold %{title}"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    label = catalog["components"]["editableDocument"]["properties"]["label"]
    assert label["type"] == "string"
    assert label["description"] =~ "%{title}"
  end

  test "catalog 3.32 adds the alertBanner ai variant, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.32.0"] =~ "Additive: alertBanner variant gains ai"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    variants = catalog["components"]["alertBanner"]["properties"]["variant"]["enum"]
    assert variants == ~w(info success warning danger neutral ai)
  end

  test "catalog 3.31 adds editableDocument's leaveGuard, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.31.0"] =~ "Additive"
    assert changelog(catalog)["3.31.0"] =~ "leaveGuard"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    document = catalog["components"]["editableDocument"]
    guard = document["properties"]["leaveGuard"]
    assert guard["type"] == "object"
    assert guard["required"] == ~w(title keepLabel discardLabel)
    refute "leaveGuard" in document["required"]
  end

  test "catalog 3.30 adds editableDocument's confirmPending, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.30.0"] =~ "Additive"
    assert changelog(catalog)["3.30.0"] =~ "confirmPending"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    document = catalog["components"]["editableDocument"]
    confirm = document["properties"]["confirmPending"]
    assert confirm["type"] == "object"
    assert confirm["required"] == ~w(title confirmLabel cancelLabel)
    refute "confirmPending" in document["required"]

    assert changelog(catalog)["3.30.0"] =~ "submitWorking"
    assert changelog(catalog)["3.30.0"] =~ "submitFailed"
    assert document["properties"]["submitWorking"]["required"] == ~w(title)
    assert document["properties"]["submitFailed"]["required"] == ~w(title retryLabel backLabel)
  end

  test "catalog 3.29 adds the entityPage topBar and eyebrow, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.29.0"] =~ "Additive: entityPage topBar and eyebrow"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    page = catalog["components"]["entityPage"]
    assert page["required"] == ~w(component title children)

    bar = page["properties"]["topBar"]
    assert bar["required"] == ["progress"]
    assert bar["properties"]["progress"]["$ref"] == "common_types.json#/$defs/ComponentId"

    assert Map.keys(bar["properties"]["back"]["properties"]) |> Enum.sort() ==
             ~w(href label live pagePath)

    assert bar["properties"]["back"]["properties"]["live"]["enum"] == ~w(navigate patch)
    assert page["properties"]["eyebrow"]["$ref"] == "common_types.json#/$defs/DynamicString"

    source = File.read!(@renderer_asset_path)
    assert source =~ "topBar: RecordAny.optional()"
    assert source =~ "eyebrow: DynamicStringSchema.nullable().optional()"
  end

  test "catalog 3.28 adds a value's and a column's optional help and placeholder, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.28.0"] =~ "Additive"
    assert changelog(catalog)["3.28.0"] =~ "placeholder"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    document = catalog["components"]["editableDocument"]["properties"]["document"]
    assert document["description"] =~ "3.28"
    assert document["description"] =~ "help"
  end

  test "catalog 3.23 adds flowProgress, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.23.0"] =~ "Additive: flowProgress"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"
    assert %{"$ref" => "#/components/flowProgress"} in catalog["$defs"]["anyComponent"]["oneOf"]

    flow = catalog["components"]["flowProgress"]
    assert flow["required"] == ~w(component label steps)
    assert flow["properties"]["component"]["const"] == "flowProgress"
    assert Map.keys(flow["properties"]) |> Enum.sort() == ~w(component label steps weight)
    assert flow["properties"]["steps"]["$ref"] == "common_types.json#/$defs/DataBinding"

    for state <- ~w(done current todo skipped),
        do: assert(flow["properties"]["steps"]["description"] =~ state)

    source = File.read!(@renderer_asset_path)
    assert source =~ ~s(flowProgress: "ash-admin-flow-progress")
  end

  test "catalog 3.22 adds editableDocument, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.22.0"] =~ "Additive: editableDocument"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    assert %{"$ref" => "#/components/editableDocument"} in catalog["$defs"]["anyComponent"][
             "oneOf"
           ]

    document = catalog["components"]["editableDocument"]
    assert document["properties"]["component"]["const"] == "editableDocument"

    assert document["required"] ==
             ~w(component label document draft check submitLabel checkAction submitAction)

    for binding <- ~w(document draft check),
        do: assert(document["properties"][binding]["$ref"] =~ "DataBinding", binding)

    source = File.read!(@renderer_asset_path)
    assert source =~ ~s(editableDocument: "ash-admin-editable-document")
  end

  test "catalog 3.21 adds helpArticle, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.21.0"] =~ "Additive: helpArticle"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"
    assert %{"$ref" => "#/components/helpArticle"} in catalog["$defs"]["anyComponent"]["oneOf"]

    article = catalog["components"]["helpArticle"]
    assert article["required"] == ~w(component title steps)
    assert article["properties"]["component"]["const"] == "helpArticle"

    assert Map.keys(article["properties"]) |> Enum.sort() ==
             ~w(component goal outcome proof showMe steps title)

    assert article["properties"]["steps"] == %{
             "type" => "array",
             "minItems" => 1,
             "items" => %{"$ref" => "#/$defs/helpStep"},
             "description" => "The steps, in the order they are done."
           }

    show_me = article["properties"]["showMe"]
    assert show_me["required"] == ~w(label action)
    assert show_me["properties"]["action"] == %{"$ref" => "#/$defs/actionEvent"}
    assert show_me["additionalProperties"] == false

    defs = catalog["$defs"]
    step = defs["helpStep"]
    assert step["required"] == ~w(number text)
    assert Map.keys(step["properties"]) |> Enum.sort() == ~w(actor figures notes number text)

    assert step["properties"]["number"] |> Map.take(~w(type minimum)) == %{
             "type" => "integer",
             "minimum" => 1
           }

    assert step["properties"]["text"]["items"]["items"] == %{"$ref" => "#/$defs/helpRun"}

    assert defs["helpRun"]["required"] == ["text"]
    assert Map.keys(defs["helpRun"]["properties"]) |> Enum.sort() == ~w(strong text)

    figure = defs["helpFigure"]
    assert figure["required"] == ~w(src alt width height)
    assert Map.keys(figure["properties"]) |> Enum.sort() == ~w(alt caption height src width)
    assert figure["properties"]["alt"]["pattern"] == "\\S"

    note = defs["helpNote"]
    assert note["required"] == ~w(kind text)
    assert note["properties"]["kind"]["enum"] == ~w(info tip warning)

    for name <- ~w(helpStep helpRun helpFigure helpNote),
        do: assert(defs[name]["additionalProperties"] == false, name)

    source = File.read!(@renderer_asset_path)
    assert source =~ ~s(helpArticle: "ash-admin-help-article")
  end

  test "catalog 3.20 marks the control that applies a query, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.20.0"] =~ "Additive"
    assert changelog(catalog)["3.20.0"] =~ "data-a2ui-apply"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"
    assert File.read!(@basic_renderer_asset_path) =~ ~s|setAttribute("data-a2ui-apply", path)|
  end

  test "catalog 3.19 adds selection anchors only, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.19.0"] =~ "Additive: selection anchors"
    assert changelog(catalog)["3.19.0"] =~ "data-a2ui-field"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    source = File.read!(@renderer_asset_path)

    for attribute <- ~w(data-a2ui-primary-action data-a2ui-section data-a2ui-action="submit_form"),
        do: assert(source =~ attribute, attribute)
  end

  test "catalog 3.17 counts the fields reviewed on the save bar, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.17.0"] =~ "statusReviewed"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    bar = catalog["components"]["saveBar"]
    assert bar["properties"]["statusReviewed"]["type"] == "string"
    assert bar["properties"]["statusReviewedOne"]["type"] == "string"
    refute "statusReviewed" in (bar["required"] || [])
    refute "statusReviewedOne" in (bar["required"] || [])
  end

  test "catalog 3.14 shows a save bar while reviews wait, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.14.0"] =~ "showWhileWaiting"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    bar = catalog["components"]["saveBar"]
    assert bar["properties"]["showWhileWaiting"]["type"] == ["boolean", "string"]
    refute "showWhileWaiting" in (bar["required"] || [])
  end

  test "catalog 3.13 sends a destructive entry's dialog text, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.13.0"] =~ "confirm :destructive"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    entry = catalog["components"]["dataGrid"]["properties"]["rowActions"]["items"]
    assert entry["properties"]["confirmTitle"]["type"] == "string"
    assert entry["properties"]["confirmBody"]["type"] == "string"
    refute "confirmTitle" in (entry["required"] || [])
    refute "confirmBody" in (entry["required"] || [])
  end

  test "catalog 3.12 adds the masked binding, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.12.0"] =~ "masked fields"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    field = catalog["components"]["fieldDisplay"]
    masked = field["properties"]["masked"]
    assert masked["$ref"] == "common_types.json#/$defs/DataBinding"
    assert masked["description"] =~ "data-a2ui-masked"
    refute "masked" in field["required"]

    column = catalog["components"]["dataGrid"]["properties"]["columns"]["items"]
    column_masked = column["properties"]["masked"]
    assert column_masked["required"] == ["path"]
    assert Map.keys(column_masked["properties"]) == ["path"]
    assert column_masked["description"] =~ "data-a2ui-masked"
    refute "masked" in column["required"]

    # the stock renderer draws the masked value and marks it
    source = File.read!(@renderer_asset_path)
    assert source =~ "data-a2ui-masked"
  end

  test "catalog 3.4 adds the document pane and viewer, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.4.0"] =~ "document panes"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    pane = catalog["components"]["documentPane"]
    assert pane["allowedParents"] == ["entityPage"]

    assert pane["required"] ==
             ~w(component pane label document shown viewer children)

    viewer = catalog["components"]["documentViewer"]
    assert viewer["allowedParents"] == ["documentPane"]
    assert viewer["required"] == ~w(component src regions)
    assert viewer["description"] =~ "reviewed-selected, linked, empty"

    for kind <- ~w(documentPane documentViewer) do
      assert %{"$ref" => "#/components/" <> kind} in catalog["$defs"]["anyComponent"]["oneOf"]
    end

    assert catalog["components"]["fieldDisplay"]["properties"]["review"]["description"] =~
             "boxes"
  end

  test "catalog 3.3 adds the dataGrid column review and subtitle reviewPath, under the same id" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.3.0"] =~ "review fields in tables"
    assert catalog["catalogId"] == "https://github.com/lukegalea/ash_a2ui/catalogs/admin/v3"

    column = catalog["components"]["dataGrid"]["properties"]["columns"]["items"]
    review = column["properties"]["review"]
    assert review["required"] == ["path"]
    assert Map.keys(review["properties"]) == ["path"]
    assert review["description"] =~ "pending"
    refute "review" in column["required"]

    subtitle = column["properties"]["subtitle"]
    assert Map.keys(subtitle["properties"]) |> Enum.sort() == ~w(path reviewPath)
    assert subtitle["required"] == ["path"]
  end

  test "catalog 2.0 is the A2UI 1.0 wire: filterPicker, the more tag's words" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert Map.has_key?(changelog(catalog), "2.0.0")
    assert changelog(catalog)["3.0.0"] =~ "every 2.0.0 component"

    [checkable, picker] = catalog["components"]["filterPicker"]["allOf"]
    assert checkable == %{"$ref" => "common_types.json#/$defs/Checkable"}
    assert picker["properties"]["component"]["const"] == "filterPicker"

    for key <- ~w(hint counts dynamicOptions),
        do: assert(Map.has_key?(picker["properties"], key))

    more =
      catalog["components"]["dataGrid"]["properties"]["columns"]["items"]["properties"]["more"]

    assert Enum.sort(Map.keys(more["properties"])) ==
             ~w(captionPath labelPath path textPath valuesPath)

    source = File.read!(@renderer_asset_path)
    assert source =~ ~s(filterPicker: "ash-admin-filter-picker")
  end

  test "catalog 1.11 is additive: badge helpPath, column caption and sortFirst, sort reset" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert Map.has_key?(changelog(catalog), "1.11.0")

    grid = catalog["components"]["dataGrid"]["properties"]
    column = grid["columns"]["items"]
    assert column["required"] == ["label", "path"]
    assert column["properties"]["badge"]["properties"]["helpPath"]["type"] == "string"
    assert column["properties"]["caption"]["required"] == ["path"]
    assert column["properties"]["caption"]["properties"]["text"]["type"] == "string"
    assert column["properties"]["sortFirst"]["enum"] == ["desc"]
    assert grid["sort"]["properties"]["reset"]["type"] == "boolean"
    assert grid["sort"]["required"] == ["path", "action"]
  end

  test "catalog 1.10 is additive: column help and sortField, detail helpPath, page sizes" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert Map.has_key?(changelog(catalog), "1.10.0")

    column = catalog["components"]["dataGrid"]["properties"]["columns"]["items"]
    assert column["required"] == ["label", "path"]
    assert column["properties"]["help"]["required"] == ["body"]
    assert column["properties"]["sortField"]["type"] == "string"
    assert column["properties"]["detail"]["properties"]["helpPath"]["type"] == "string"

    pagination = catalog["components"]["pagination"]
    assert pagination["properties"]["pageSizeOptions"]["items"]["type"] == "integer"
    assert Map.has_key?(pagination["properties"], "pageSizeAction")
    refute "pageSizeOptions" in pagination["required"]
  end

  test "catalog 1.9 is additive: dataGrid rowClick labelPath, variantPath and inline" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert Map.has_key?(changelog(catalog), "1.9.0")

    row_click = catalog["components"]["dataGrid"]["properties"]["rowClick"]
    assert row_click["properties"]["labelPath"]["type"] == "string"
    assert row_click["properties"]["variantPath"]["type"] == "string"
    assert row_click["properties"]["inline"]["type"] == "boolean"
    assert row_click["required"] == ["label", "action", "context"]
  end

  test "catalog 1.8 is additive: dataGrid column subtitle, icon, more and detail" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert Map.has_key?(changelog(catalog), "1.8.0")

    column = catalog["components"]["dataGrid"]["properties"]["columns"]["items"]
    assert column["required"] == ["label", "path"]

    assert %{"subtitle" => subtitle, "icon" => icon, "more" => more, "detail" => detail} =
             column["properties"]

    assert subtitle["required"] == ["path"]
    assert icon["required"] == ["path", "labelPath"]
    assert more["required"] == ["path"]
    assert detail["required"] == ["path"]
  end

  test "catalog 1.7 is additive: sortable dataGrid headers" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert Map.has_key?(changelog(catalog), "1.7.0")

    grid = catalog["components"]["dataGrid"]
    assert grid["properties"]["columns"]["items"]["properties"]["sortable"]["type"] == "boolean"
    assert grid["properties"]["sort"]["required"] == ["path", "action"]
    refute "sort" in grid["required"]
  end

  test "catalog 1.6 is additive: entityPage headerVisible" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert Map.has_key?(changelog(catalog), "1.6.0")

    page = catalog["components"]["entityPage"]
    assert page["properties"]["headerVisible"]["type"] == "boolean"
    assert page["required"] == ["component", "title", "children"]
  end

  test "catalog 1.5 is additive: calendarView granularities" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert Map.has_key?(changelog(catalog), "1.5.0")

    sizes = catalog["components"]["calendarView"]["properties"]["granularities"]
    assert sizes["items"]["enum"] == ["day", "week", "month"]
  end

  @tag ac: "A2UI-108/AC-4"
  test "catalog 1.4 is additive: liveDiagram" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert catalog["catalogId"] == Experience.admin_catalog_id()

    diagram = catalog["components"]["liveDiagram"]
    assert diagram["properties"]["component"]["const"] == "liveDiagram"
    assert diagram["required"] == ["component", "source", "markers"]
    assert Map.has_key?(changelog(catalog), "1.4.0")
  end

  @tag ac: "A2UI-101B/AC-12"
  test "renderer asset declares the component vocabulary" do
    assert File.exists?(@renderer_asset_path),
           "renderer asset #{@renderer_asset_path} is missing"

    source = File.read!(@renderer_asset_path)

    # the public surface: createAshAdminCatalog/1 (+ default export)
    assert source =~ "export function createAshAdminCatalog"
    assert source =~ "export default createAshAdminCatalog"

    # the admin catalog id the encoder emits on createSurface
    assert source =~ Experience.admin_catalog_id()

    # all ten contract kinds (and the additive ones) registered under their
    # ash-admin-* tags
    Enum.each(@kinds ++ @additive_kinds, fn kind ->
      assert Regex.match?(~r/#{kind}:\s*"ash-admin-/, source),
             "renderer asset does not register #{kind}"
    end)
  end

  test "catalog 3.27.0 is additive: the file icons" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.27.0"] =~ "Additive"
    assert changelog(catalog)["3.27.0"] =~ "catalogId is unchanged"

    icon =
      catalog["components"]["dataGrid"]["properties"]["columns"]["items"]["properties"]["icon"]

    for name <- ~w(file file_pdf file_doc file_image) do
      assert changelog(catalog)["3.27.0"] =~ name
      assert icon["description"] =~ name
      assert String.to_existing_atom(name) in AshA2ui.Column.icons()
    end
  end

  @tag ac: "ADR 0095"
  test "catalog 3.26.0 is additive: splitView, chart, and the table interaction contract" do
    catalog = @admin_catalog_path |> File.read!() |> Jason.decode!()

    assert changelog(catalog)["3.26.0"] =~ "Additive"
    assert changelog(catalog)["3.26.0"] =~ "splitView"
    assert changelog(catalog)["3.26.0"] =~ "chart"
    assert changelog(catalog)["3.26.0"] =~ "table interaction contract"
    assert changelog(catalog)["3.26.0"] =~ "compact"

    grid = catalog["components"]["dataGrid"]["properties"]
    # The contract rides on the dataGrid, and 3.22 adds display :compact.
    assert grid["moreActionsLabel"]["type"] == "string"
    assert grid["rowActions"]["type"] == "array"
    assert Map.has_key?(grid, "rowClick")
    assert "compact" in grid["layout"]["enum"]

    # Row 9's server half: the reserved per-row reason key is documented
    # where the row visibility is computed, and marked in the changelog.
    conditions = File.read!("lib/ash_a2ui/conditions.ex")
    assert conditions =~ ~s("_row_actions_reason")
    assert changelog(catalog)["3.26.0"] =~ "_row_actions_reason"

    # Row 3's anchor: a journey names the row's More actions button.
    manifest = File.read!("lib/ash_a2ui/manifest.ex")
    assert manifest =~ ~s(.reveal.actions")
    assert manifest =~ ~s([data-a2ui-reveal="actions"])

    # 3.22 also names the resting column: splitView.listColumn, and the
    # changelog says so.
    split = catalog["components"]["splitView"]["properties"]
    assert Map.has_key?(split, "listColumn")
    assert changelog(catalog)["3.26.0"] =~ "listColumn"
  end
end
