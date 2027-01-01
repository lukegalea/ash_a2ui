defmodule AshA2ui.ManifestTest do
  @moduledoc """
  `AshA2ui.Manifest`: the per-surface description of tables, presets and row
  actions, checked against what the encoder renders for the same surface.
  """

  # ETS fixtures are private to the test process; the configured catalog is
  # never touched (every build passes `:catalog`).
  use ExUnit.Case, async: true

  alias AshA2ui.ActionHandler
  alias AshA2ui.Manifest

  alias AshA2ui.Test.{
    Dossier,
    DossierPageUI,
    Enrollment,
    ManifestNote,
    ManifestTask,
    Messages,
    Minimal,
    PseudoLocale,
    Referral
  }

  @catalogs [:basic, :admin_v1]
  @pseudo [gettext_fn: {PseudoLocale, :translate}, locale: "pseudo"]

  defp seed_tasks do
    for {title, status} <- [{"Write", :open}, {"Ship", :open}, {"Plan", :done}] do
      Ash.create!(ManifestTask, %{title: title, status: status}, authorize?: false)
    end
  end

  defp components(messages) do
    messages
    |> Enum.flat_map(
      &(get_in(&1, ["createSurface", "components"]) ||
          get_in(&1, ["updateComponents", "components"]) || [])
    )
    |> Map.new(&{&1["id"], &1})
  end

  defp data_model(messages) do
    Enum.find_value(messages, fn
      %{"createSurface" => %{"dataModel" => value}} -> value
      %{"updateDataModel" => %{"path" => "/", "value" => value}} -> value
      _other -> nil
    end)
  end

  defp at(data, "/" <> path), do: get_in(data, String.split(path, "/"))

  describe "for_surface/2" do
    test "describes each table: resource, read, columns, query and presets" do
      manifest = Manifest.for_surface(ManifestTask, catalog: :admin_v1)

      assert %{version: 3, surface_id: "manifest_tasks", resource: ManifestTask} = manifest
      assert manifest.version == Manifest.version()
      assert manifest.catalog == :admin_v1

      assert [open, done] = manifest.tables

      assert %{
               id: "open_tasks",
               label: "Open tasks",
               resource: ManifestTask,
               read_action: :read,
               display: :list,
               sectioned: false,
               component_id: "data_grid_open_tasks",
               records_path: "/records/open_tasks",
               columns: [
                 %{name: :title, label: "Task"},
                 %{name: :status, label: "Status"},
                 %{name: :note, label: "Note"}
               ],
               query: %{name: :open_query, default_preset: :live, preset_picker_label: "View"},
               row_actions: [
                 "open_tasks.complete",
                 "open_tasks.annotate",
                 "open_tasks.discard",
                 "open_tasks.purge"
               ]
             } = open

      assert open.presets == [
               %{
                 name: :live,
                 label: "Live",
                 read_action: :read,
                 filter: [
                   %{field: :status, op: :eq, value: :open},
                   %{field: :archived_at, op: :is_nil, value: nil}
                 ]
               },
               %{name: :archived, label: "Archived", read_action: :archived, filter: []}
             ]

      assert %{id: "done_tasks", read_action: :done, query: nil, presets: []} = done
      assert done.row_actions == ["done_tasks.reopen"]
    end

    test "names the card body for a table with a row_layout" do
      assert [%{component_id: "record_row_body"}] =
               Manifest.for_surface(AshA2ui.Test.Promotion, catalog: :basic).tables

      assert [
               %{component_id: "record_row_inbox_body"},
               %{component_id: "record_row_everything_content"}
             ] =
               Manifest.for_surface(AshA2ui.Test.BulkCardsUI, catalog: :basic).tables
    end

    test "names the element carrying the rows for the catalog it is built for" do
      assert [%{component_id: "record_row_open_tasks_content"}, _done] =
               Manifest.for_surface(ManifestTask, catalog: :basic).tables

      assert [%{component_id: "record_row_content"}] =
               Manifest.for_surface(Referral, catalog: :basic).tables

      assert [%{component_id: "data_grid", query: query}] =
               Manifest.for_surface(Referral, catalog: :admin_v1).tables

      assert query.default_sort == [
               %{field: :status_priority, direction: :asc},
               %{field: :code, direction: :asc}
             ]
    end

    test "a table says which element frames a row, and the column attribute is declared" do
      assert [%{row_frame: %{selector: "[data-a2ui-row-id]", visible_only: true}}] =
               Manifest.for_surface(Referral, catalog: :admin_v1).tables

      assert [%{row_frame: %{selector: "[data-a2ui-row-id]", visible_only: false}}, _done] =
               Manifest.for_surface(ManifestTask, catalog: :basic).tables

      assert %{attributes: %{column: "data-a2ui-column"}} =
               Manifest.for_surface(Referral, catalog: :admin_v1)
    end

    test "a table with no static row element has no row frame" do
      for %{component_id: nil} = table <-
            Manifest.for_surface(AshA2ui.Test.Promotion, catalog: :admin_v1).tables ++
              Manifest.for_surface(ManifestTask, catalog: :admin_v1).tables do
        assert table.row_frame == nil
      end
    end

    test "a row action with visible_when lists its conditions" do
      %{row_actions: actions} = Manifest.for_surface(ManifestTask, catalog: :basic)
      by_id = Map.new(actions, &{&1.id, &1})

      assert by_id["open_tasks.complete"].visible_when == [
               %{field: :status, op: :eq, value: :open},
               %{field: :archived_at, op: :is_nil, value: nil}
             ]

      assert by_id["done_tasks.reopen"].visible_when == [
               %{field: :status, op: :in, value: [:done]}
             ]

      assert by_id["open_tasks.annotate"].visible_when == []
    end

    test "a prompt row action lists its fields and its confirm control" do
      %{row_actions: actions} = Manifest.for_surface(ManifestTask, catalog: :admin_v1)
      annotate = Enum.find(actions, &(&1.ash_action == :annotate))

      assert %{
               id: "open_tasks.annotate",
               table: "open_tasks",
               label: "Add note",
               resource: ManifestTask,
               action_type: :update,
               via: false,
               prompt_title: "Annotate task",
               confirm: :prompt,
               confirm_label: "Add note",
               selector: ~s([data-a2ui-action="annotate"])
             } = annotate

      assert annotate.prompt_fields == [
               %{
                 name: :note,
                 label: "Note",
                 type: Ash.Type.String,
                 widget: :text_field,
                 required: true,
                 options: nil,
                 relationship: nil,
                 selector: ~s([data-a2ui-field="/prompt/values/annotate/note"])
               },
               %{
                 name: :priority,
                 label: "Priority",
                 type: Ash.Type.Atom,
                 widget: :choice_picker,
                 required: true,
                 options: [%{value: "low", label: "Low"}, %{value: "high", label: "High"}],
                 relationship: nil,
                 selector: ~s([data-a2ui-field="/prompt/values/annotate/priority"])
               },
               %{
                 name: :urgent,
                 label: "Urgent",
                 type: Ash.Type.Boolean,
                 widget: :check_box,
                 required: false,
                 options: nil,
                 relationship: nil,
                 selector: ~s([data-a2ui-field="/prompt/values/annotate/urgent"])
               }
             ]
    end

    test "a destroy is confirmed by the admin grid's dialog, not by the basic button" do
      discard = fn catalog ->
        Enum.find(
          Manifest.for_surface(ManifestTask, catalog: catalog).row_actions,
          &(&1.ash_action == :discard)
        )
      end

      assert %{action_type: :destroy, confirm: :destructive, confirm_label: "Discard"} =
               discard.(:admin_v1)

      assert %{action_type: :destroy, confirm: nil, confirm_label: nil} = discard.(:basic)
    end

    test "a declared confirmation is the admin grid's dialog, on an update too" do
      reopen = fn catalog ->
        Enum.find(
          Manifest.for_surface(ManifestTask, catalog: catalog).row_actions,
          &(&1.ash_action == :reopen)
        )
      end

      assert %{action_type: :update, confirm: :destructive, confirm_label: "Reopen"} =
               reopen.(:admin_v1)

      assert %{confirm: nil, confirm_label: nil} = reopen.(:basic)
    end

    test "the dialog's text is the server's, and only a destroy cannot be undone" do
      rendered =
        components(
          AshA2ui.Info.build_surface(
            ManifestTask,
            [authorize?: false, catalog: :admin_v1] ++ @pseudo
          )
        )

      entry = fn grid, action ->
        Enum.find(rendered[grid]["rowActions"], &(&1["context"]["action"] == action))
      end

      discard = entry.("data_grid_open_tasks", "discard")
      assert discard["destructive"] == true
      assert discard["confirmTitle"] == "⟦#{discard["label"]} this record?⟧"
      assert discard["confirmBody"] == "⟦This action cannot be undone.⟧"
      assert discard["confirmCancelLabel"] == "⟦Cancel⟧"

      reopen = entry.("data_grid_done_tasks", "reopen")
      assert reopen["destructive"] == true
      assert reopen["confirmTitle"] == "⟦#{reopen["label"]} this record?⟧"
      refute Map.has_key?(reopen, "confirmBody")

      complete = entry.("data_grid_open_tasks", "complete")
      refute Map.has_key?(complete, "destructive")
      refute Map.has_key?(complete, "confirmTitle")
      refute Map.has_key?(complete, "confirmCancelLabel")
    end

    test "a surface without row actions has tables and no row actions" do
      for catalog <- @catalogs do
        manifest = Manifest.for_surface(Minimal, catalog: catalog)

        assert manifest.row_actions == []
        assert [%{id: "table", resource: Minimal, row_actions: [], query: nil}] = manifest.tables
      end
    end

    test "is plain data: it encodes as JSON" do
      for catalog <- @catalogs, module <- Manifest.surfaces(:ash_a2ui) do
        assert {:ok, _json} = Jason.encode(Manifest.for_surface(module, catalog: catalog))
      end
    end
  end

  describe "labels are the rendered ones" do
    # Every label the manifest states is read off the payload the encoder
    # builds for the same surface, with and without a translator.
    for catalog <- @catalogs, {variant, l10n} <- [plain: [], translated: @pseudo] do
      @tag catalog: catalog, l10n: l10n
      test "#{catalog}, #{variant}", %{catalog: catalog, l10n: l10n} do
        seed_tasks()

        for module <- [ManifestTask, Referral] do
          opts = [catalog: catalog] ++ l10n
          manifest = Manifest.for_surface(module, opts)
          rendered = components(AshA2ui.Info.build_surface(module, [authorize?: false] ++ opts))

          assert manifest.row_actions != []

          for table <- manifest.tables do
            assert Map.has_key?(rendered, table.component_id), "#{table.component_id} renders"
            assert_preset_picker(rendered, manifest, table)
          end

          for action <- manifest.row_actions do
            table = Enum.find(manifest.tables, &(&1.id == action.table))
            assert_row_action_rendered(catalog, rendered, manifest, table, action)
          end

          if catalog == :admin_v1, do: assert_grid(rendered, manifest)
        end
      end
    end

    test "translated labels are the translator's" do
      manifest = Manifest.for_surface(ManifestTask, [catalog: :admin_v1] ++ @pseudo)
      annotate = Enum.find(manifest.row_actions, &(&1.ash_action == :annotate))

      assert annotate.label == "⟦Add note⟧"
      assert annotate.confirm_label == "⟦Add note⟧"
      assert annotate.prompt_title == "⟦Annotate task⟧"
      assert hd(manifest.tables).query.preset_picker_label == "⟦View⟧"
    end
  end

  defp suffix(manifest, table) do
    if length(manifest.tables) > 1, do: "_#{table.id}", else: ""
  end

  defp assert_row_action_rendered(:basic, rendered, manifest, table, action) do
    base = "row_action#{suffix(manifest, table)}_#{action.ash_action}"

    assert rendered["#{base}_text"]["text"] == action.label

    case action.confirm do
      :prompt ->
        assert rendered["#{base}_confirm_text"]["text"] == action.confirm_label
        assert rendered["#{base}_prompt_title"]["text"] == "### " <> action.prompt_title

        for field <- action.prompt_fields do
          input = rendered["#{base}_prompt_input_#{field.name}"]
          assert input["label"] == field.label
          assert_options(input, field)
        end

      nil ->
        refute Map.has_key?(rendered, "#{base}_confirm_button")
    end
  end

  defp assert_row_action_rendered(:admin_v1, rendered, manifest, table, action) do
    grid = rendered["data_grid#{suffix(manifest, table)}"]

    entry =
      Enum.find(grid["rowActions"], &(&1["context"]["action"] == to_string(action.ash_action)))

    assert entry["label"] == action.label
    assert Map.has_key?(entry, "visiblePath") == (action.visible_when != [])

    case action.confirm do
      :prompt ->
        assert entry["prompt"]["confirmLabel"] == action.confirm_label
        assert entry["prompt"]["title"] == action.prompt_title

        for field <- action.prompt_fields do
          input =
            rendered[
              "row_action#{suffix(manifest, table)}_#{action.ash_action}_prompt_input_#{field.name}"
            ]

          assert input["label"] == field.label
          assert_options(input, field)
        end

      # The grid's ConfirmDialog reads its confirm button's label off the
      # entry's own label (ash_admin_catalog.js, syncConfirmDialog).
      :destructive ->
        assert entry["destructive"] == true
        assert action.confirm_label == entry["label"]

      nil ->
        refute Map.has_key?(entry, "prompt")
        refute Map.has_key?(entry, "destructive")
    end
  end

  defp assert_options(input, %{options: nil}), do: refute(input["component"] == "ChoicePicker")

  defp assert_options(input, %{options: options}) do
    assert input["component"] == "ChoicePicker"
    assert Enum.map(input["options"], &%{value: &1["value"], label: &1["label"]}) == options
  end

  defp assert_grid(rendered, manifest) do
    for table <- manifest.tables do
      grid = rendered[table.component_id]
      assert grid["label"] == table.label

      assert Enum.map(
               grid["columns"],
               &%{name: String.to_existing_atom(&1["path"]), label: &1["label"]}
             ) ==
               table.columns
    end
  end

  defp assert_preset_picker(_rendered, _manifest, %{query: nil}), do: :ok

  defp assert_preset_picker(rendered, manifest, table) do
    picker = rendered["query#{suffix(manifest, table)}_preset_picker"]
    assert picker["label"] == table.query.preset_picker_label

    preset_options = Enum.reject(picker["options"], &(&1["value"] == ""))

    assert Enum.map(preset_options, &{&1["value"], &1["label"]}) ==
             Enum.map(table.presets, &{to_string(&1.name), &1.label})
  end

  describe "visible?/2 and filter_input/1" do
    test "agree with the rows the server marks visible, on records and on data-model rows" do
      tasks = seed_tasks()
      manifest = Manifest.for_surface(ManifestTask, catalog: :basic)

      data =
        data_model(AshA2ui.Info.build_surface(ManifestTask, authorize?: false, catalog: :basic))

      for action <- manifest.row_actions, action.visible_when != [] do
        table = Enum.find(manifest.tables, &(&1.id == action.table))

        for row <- at(data, table.records_path) do
          rendered? = row["_visible_#{action.ash_action}"] != []
          # The conditions alone, over the row's rendered values...
          assert Manifest.visible?(action.visible_when, row) == rendered?,
                 "#{action.id} on #{row["title"]}"

          # ...and the server's verdict the row carries.
          assert Manifest.visible?(action, row) == rendered?
          refute Manifest.visible?(action, Map.put(row, "_visible_#{action.ash_action}", []))
        end

        expected = tasks |> Enum.filter(&Manifest.visible?(action, &1)) |> ids()

        read =
          ManifestTask
          |> Ash.Query.filter_input(Manifest.filter_input(action))
          |> Ash.read!(authorize?: false)
          |> ids()

        assert read == expected, action.id
      end
    end

    test "an action whose conditions exclude every row renders on none" do
      seed_tasks()
      manifest = Manifest.for_surface(ManifestTask, catalog: :basic)
      purge = Enum.find(manifest.row_actions, &(&1.id == "open_tasks.purge"))
      table = hd(manifest.tables)
      live = Enum.find(table.presets, &(&1.name == table.query.default_preset))

      rows =
        at(
          data_model(
            AshA2ui.Info.build_surface(ManifestTask, authorize?: false, catalog: :basic)
          ),
          table.records_path
        )

      assert length(rows) == 2
      refute Enum.any?(rows, &Manifest.visible?(purge, &1))
      assert Enum.all?(rows, &(&1["_visible_purge"] == []))
      refute "purge" in Enum.flat_map(rows, & &1["_actions"])

      # The table's default read, narrowed to the action's rows: nothing.
      assert ManifestTask
             |> Ash.Query.for_read(live.read_action)
             |> Ash.Query.filter_input(Manifest.filter_input(live))
             |> Ash.Query.filter_input(Manifest.filter_input(purge))
             |> Ash.read!(authorize?: false) == []
    end

    test "compare values as the encoder writes them" do
      conditions = [%{field: :status, op: :in, value: [:pending, :approved]}]

      assert Manifest.visible?(conditions, %{"status" => "approved"})
      assert Manifest.visible?(conditions, %{status: :pending})
      refute Manifest.visible?(conditions, %{"status" => "declined"})

      refute Manifest.visible?([%{field: :deleted_at, op: :is_nil, value: nil}], %{
               deleted_at: ~U[2026-01-01 00:00:00Z]
             })

      assert Manifest.visible?([], %{})
      assert Manifest.filter_input([]) == %{}
    end
  end

  describe "for_surfaces/2 and surfaces/1" do
    test "keys manifests by surface id" do
      assert %{"manifest_tasks" => %{module: ManifestTask}, "referrals" => %{module: Referral}} =
               Manifest.for_surfaces([ManifestTask, Referral], catalog: :basic)
    end

    test "refuses two surfaces with one id" do
      assert_raise ArgumentError, ~r/both declare the surface id "referrals"/, fn ->
        Manifest.for_surfaces([Referral, Referral])
      end
    end

    test "finds an application's surfaces, and every one of them builds" do
      surfaces = Manifest.surfaces(:ash_a2ui)

      assert ManifestTask in surfaces
      assert Referral in surfaces
      refute AshA2ui.Manifest in surfaces
      refute AshA2ui.Test.Domain in surfaces

      for catalog <- @catalogs, module <- surfaces do
        assert %{version: 3} = Manifest.for_surface(module, catalog: catalog)
      end
    end
  end

  describe "forms, steps, search and primary actions are the rendered ones" do
    # Each label is read off the payload the encoder builds for the same
    # surface, or off the server's reply to the control that shows it.
    for catalog <- @catalogs, {variant, l10n} <- [plain: [], translated: @pseudo] do
      @tag catalog: catalog, l10n: l10n
      test "a create and an edit form, #{catalog}, #{variant}", %{catalog: catalog, l10n: l10n} do
        note = seed_notes()
        opts = [catalog: catalog] ++ l10n
        manifest = Manifest.for_surface(ManifestNote, opts)

        rendered =
          components(AshA2ui.Info.build_surface(ManifestNote, [authorize?: false] ++ opts))

        assert [%{mode: :create} = create, %{mode: :update} = update] = manifest.forms

        assert %{id: "form.create", ash_action: :create, table: "table", resource: ManifestNote} =
                 create

        assert %{id: "form.update", ash_action: :update, table: "table"} = update

        for form <- manifest.forms do
          assert Enum.map(form.fields, & &1.name) == [:title, :kind, :pinned, :due_on]
          assert form.steps == []
          assert form.submit_selector == ~s([data-a2ui-action="submit_form"])

          for field <- form.fields do
            input = rendered["form_input_#{field.name}"]
            assert input["label"] == field.label
            assert input["value"] == %{"@path" => "/form/#{field.name}"}
            assert field.selector == ~s([data-a2ui-field="/form/#{field.name}"])
            assert_options(input, field)
          end
        end

        assert Enum.map(create.fields, &{&1.widget, &1.required}) == [
                 text_field: true,
                 choice_picker: false,
                 check_box: false,
                 date_time_input: false
               ]

        assert create.open_label == rendered["create_text"]["text"]
        assert create.open_selector == ~s([data-a2ui-action="start_create"])
        assert update.open_selector == ~s([data-a2ui-action="start_edit"])

        case catalog do
          :basic ->
            assert update.open_label == rendered["edit_button_text"]["text"]

          :admin_v1 ->
            entry =
              Enum.find(rendered["data_grid"]["rowActions"], &(&1["action"] == "start_edit"))

            assert update.open_label == entry["label"]
        end

        opened = reply(ManifestNote, "manifest_notes", "start_create", %{}, opts)
        assert create.submit_label == model_value(opened, "/ui/panel")["primary_label"]

        editing =
          reply(ManifestNote, "manifest_notes", "start_edit", %{"recordId" => note.id}, opts)

        assert update.submit_label == model_value(editing, "/ui/panel")["primary_label"]
      end

      @tag catalog: catalog, l10n: l10n
      test "a stepped form, #{catalog}, #{variant}", %{catalog: catalog, l10n: l10n} do
        opts = [catalog: catalog] ++ l10n
        manifest = Manifest.for_surface(Enrollment, opts)
        rendered = components(AshA2ui.Info.build_surface(Enrollment, [authorize?: false] ++ opts))
        create = Enum.find(manifest.forms, &(&1.mode == :create))

        assert [%{id: "who"} = who, %{id: "what"} = what, %{id: "confirm"} = confirm] =
                 create.steps

        assert {who.fields, what.fields, confirm.fields} == {[:name, :email], [:role, :team], []}
        assert {who.review, confirm.review} == {false, true}

        assert %{
                 back_label: nil,
                 back_selector: nil,
                 next_selector: ~s([data-a2ui-step="who.next"])
               } =
                 who

        assert %{
                 next_label: nil,
                 next_selector: nil,
                 back_selector: ~s([data-a2ui-step="confirm.back"])
               } =
                 confirm

        for step <- create.steps do
          assert step.selector == ~s([data-a2ui-step="#{step.id}"])
          assert Map.has_key?(rendered, "form_step_#{step.id}")
          assert rendered["form_step_#{step.id}_heading"]["text"] == "### " <> step.title

          if step.back_label,
            do: assert(rendered["form_wizard_back_text"]["text"] == step.back_label)
        end

        values = %{
          "name" => "Grace",
          "email" => "grace@example.com",
          "role" => "Lead",
          "team" => "Ops"
        }

        opened = reply(Enrollment, "enrollments", "start_create", %{}, opts)

        assert Enum.map(model_value(opened, "/ui/wizard")["steps"], & &1["label"]) ==
                 Enum.map(create.steps, & &1.title)

        assert model_value(opened, "/ui/panel")["primary_label"] == who.next_label

        after_who = wizard_next(values, 0, opts)
        assert model_value(after_who, "/ui/panel/primary_label") == what.next_label

        after_what = wizard_next(values, 1, opts)
        assert model_value(after_what, "/ui/panel/primary_label") == create.submit_label
      end

      @tag catalog: catalog, l10n: l10n
      test "search and the primary action, #{catalog}, #{variant}", %{
        catalog: catalog,
        l10n: l10n
      } do
        seed_notes()
        opts = [catalog: catalog] ++ l10n
        manifest = Manifest.for_surface(ManifestNote, opts)
        messages = AshA2ui.Info.build_surface(ManifestNote, [authorize?: false] ++ opts)
        rendered = components(messages)
        [table] = manifest.tables

        assert %{fields: [:title], selector: ~s([data-a2ui-field="/query/search"])} = table.search
        assert rendered["query_search_input"]["label"] == table.search.label
        assert rendered["query_search_input"]["value"] == %{"@path" => "/query/search"}

        # Typing applies nothing: the Apply button the catalog marks applies it.
        assert table.search.apply_selector == ~s([data-a2ui-apply="/query"])

        assert %{"component" => "Button"} = rendered["query_apply_button"]

        case catalog do
          :basic ->
            assert table.primary_action == nil

          :admin_v1 ->
            action = table.primary_action

            assert %{
                     label_from: :stage,
                     select_context: nil,
                     selector: "[data-a2ui-primary-action]"
                   } =
                     action

            assert action.label == rendered["data_grid"]["rowClick"]["label"]
            labels = Map.new(action.labels, &{&1.value, &1.label})

            rows = at(data_model(messages), table.records_path)
            assert Enum.map(rows, & &1["_values"]["stage"]) |> Enum.sort() == ["done", "draft"]

            for row <- rows do
              assert row["_primary_label"] ==
                       Map.get(labels, row["_values"]["stage"], action.label)
            end
        end
      end
    end

    test "translated form labels are the translator's" do
      [create, update] = Manifest.for_surface(ManifestNote, [catalog: :admin_v1] ++ @pseudo).forms

      assert hd(create.fields).label == "⟦Note⟧"
      assert update.open_label == "⟦Edit⟧"
      assert update.submit_label == "⟦Save changes⟧"

      [table] = Manifest.for_surface(ManifestNote, [catalog: :admin_v1] ++ @pseudo).tables
      assert table.search.label == "⟦Search⟧"
      assert table.primary_action.labels == [%{value: "draft", label: "⟦Finish⟧"}]
    end

    test "a surface without a form has no forms" do
      for catalog <- @catalogs do
        assert Manifest.for_surface(Referral, catalog: catalog).forms == []
      end
    end
  end

  describe "page header and sections are the rendered ones" do
    for {variant, l10n} <- [plain: [], translated: @pseudo] do
      @tag l10n: l10n
      test "admin catalog, #{variant}", %{l10n: l10n} do
        dossier =
          Ash.create!(Dossier, %{name: "Harbour lease", owner: "Ana", file_url: "/files/7"},
            authorize?: false
          )

        opts = [catalog: :admin_v1] ++ l10n
        manifest = Manifest.for_surface(DossierPageUI, opts)

        page =
          DossierPageUI
          |> AshA2ui.Info.build_surface(
            [
              actor: %{id: "m1", role: :manager},
              context_state: %{
                "dossier" => %{"search" => "", "value" => dossier.id, "label" => dossier.name}
              }
            ] ++ opts
          )
          |> components()
          |> Map.values()
          |> Enum.find(&(&1["component"] == "entityPage"))

        header = manifest.page_header

        assert %{context: :dossier, title_field: :name, primary_action: :close} = header
        assert header.selector == "[data-a2ui-page-header]"

        assert Enum.map(header.actions, &{to_string(&1.name), &1.label}) ==
                 Enum.map(page["header"]["actions"], &{&1["name"], &1["label"]})

        assert [
                 %{name: :open_file, ash_action: nil, href_field: :file_url, variant: :secondary},
                 %{name: :close, ash_action: :close, href_field: nil, variant: :primary}
               ] = header.actions

        for action <- header.actions do
          assert action.selector ==
                   ~s([data-a2ui-page-header] [data-a2ui-action="#{action.name}"])
        end

        assert Enum.map(manifest.sections, &{&1.id, &1.label, "section_#{&1.component}"}) ==
                 Enum.map(page["nav"]["items"], &{&1["anchor"], &1["label"], &1["target"]})

        assert [%{id: "facts", fields: facts}, %{id: "notes", fields: notes}] = manifest.sections
        assert Enum.map(facts, & &1.name) == [:name, :owner]
        assert Enum.map(notes, & &1.name) == [:notes]

        for section <- manifest.sections do
          assert section.selector == ~s([data-a2ui-section="#{section.id}"])
        end
      end
    end

    test "the basic catalog draws neither, so the manifest lists neither" do
      manifest = Manifest.for_surface(DossierPageUI, catalog: :basic)
      assert manifest.page_header == nil
      assert manifest.sections == []
    end
  end

  test "an apply_on_change query's search names no apply control: it applies itself" do
    [table] = Manifest.for_surface(AshA2ui.Test.LiveFiltersUI, catalog: :admin_v1).tables
    assert %{selector: ~s([data-a2ui-field="/query/search"]), apply_selector: nil} = table.search
  end

  describe "locators" do
    test "name every anchor each catalog draws, none in a shadow root" do
      basic = Manifest.for_surface(ManifestNote, catalog: :basic).locators
      admin = Manifest.for_surface(ManifestNote, catalog: :admin_v1).locators

      assert Map.keys(basic) |> Enum.sort() == [
               :action,
               :apply,
               :component,
               :field,
               :row_id,
               :step
             ]

      assert Map.keys(admin) |> Enum.sort() ==
               [
                 :action,
                 :apply,
                 :column,
                 :component,
                 :field,
                 :page_header,
                 :primary_action,
                 :row_id,
                 :section,
                 :step
               ]

      assert admin.field == %{attribute: "data-a2ui-field", shadow: false}
      assert admin.step.attribute == "data-a2ui-step"
      assert admin.primary_action.attribute == "data-a2ui-primary-action"
      assert admin.section.attribute == "data-a2ui-section"
      assert admin.page_header.attribute == "data-a2ui-page-header"
      assert basic.apply == %{attribute: "data-a2ui-apply", shadow: false}

      for locators <- [basic, admin], {name, locator} <- locators do
        refute locator.shadow

        if attribute = Manifest.for_surface(ManifestNote, catalog: :admin_v1).attributes[name],
          do: assert(locator.attribute == attribute)
      end
    end
  end

  describe "format 3 adds keys to format 2 and changes none" do
    # Format 2 manifests recorded before format 3 (test/fixtures/manifest_v2):
    # dropping the keys format 3 adds gives them back, key for key.
    @pins Path.expand("../fixtures/manifest_v2", __DIR__)

    for {pin, module, opts} <- [
          {"tasks_basic", ManifestTask, [catalog: :basic]},
          {"tasks_admin", ManifestTask, [catalog: :admin_v1]},
          {"tasks_admin_pseudo", ManifestTask, [catalog: :admin_v1] ++ @pseudo},
          {"referrals_basic", Referral, [catalog: :basic]},
          {"referrals_admin", Referral, [catalog: :admin_v1]},
          {"enrollments_basic", Enrollment, [catalog: :basic]},
          {"enrollments_admin", Enrollment, [catalog: :admin_v1]},
          {"dossier_admin", DossierPageUI, [catalog: :admin_v1]},
          {"dossier_admin_pseudo", DossierPageUI, [catalog: :admin_v1] ++ @pseudo}
        ] do
      @tag pin: pin, surface: module, opts: opts
      test pin, %{pin: pin, surface: module, opts: opts} do
        v2 = @pins |> Path.join(pin <> ".json") |> File.read!() |> Jason.decode!()
        v3 = module |> Manifest.for_surface(opts) |> Jason.encode!() |> Jason.decode!()

        assert v2["version"] == 2
        # `anchors` came within format 3 (manifest_anchors_test.exs).
        assert Map.keys(v3) -- Map.keys(v2) == ~w(anchors forms locators page_header sections)
        assert as_format_2(v3) == v2
      end
    end
  end

  defp as_format_2(manifest) do
    manifest
    |> Map.drop(~w(anchors forms page_header sections locators))
    |> Map.put("version", 2)
    |> Map.update!("tables", fn tables ->
      Enum.map(tables, &Map.drop(&1, ~w(primary_action search)))
    end)
    |> Map.update!("row_actions", fn actions -> Enum.map(actions, &without_field_selectors/1) end)
  end

  defp without_field_selectors(action) do
    Map.update!(action, "prompt_fields", fn fields ->
      Enum.map(fields, &Map.delete(&1, "selector"))
    end)
  end

  defp seed_notes do
    Ash.Seed.seed!(ManifestNote, %{title: "Paint the fence", kind: :idea, stage: :done})
    Ash.create!(ManifestNote, %{title: "Call the vet", kind: :task}, authorize?: false)
  end

  defp reply(ui, surface, name, context, opts) do
    {:ok, messages} =
      ActionHandler.handle(ui, Messages.call(name, surface, context), [authorize?: false] ++ opts)

    messages
  end

  defp wizard_next(values, index, opts) do
    context = %{"values" => values, "recordId" => nil, "index" => index}
    reply(Enrollment, "enrollments", "wizard_next", context, opts)
  end

  defp model_value(messages, path) do
    Enum.find_value(messages, fn
      %{"updateDataModel" => %{"path" => ^path, "value" => value}} -> value
      _other -> nil
    end)
  end

  defp ids(records), do: records |> Enum.map(& &1.id) |> Enum.sort()
end
