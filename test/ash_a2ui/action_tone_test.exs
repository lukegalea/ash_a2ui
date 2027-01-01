defmodule AshA2ui.ActionToneTest.TestDomain do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    allow_unregistered? true
  end
end

defmodule AshA2ui.ActionToneTest.Application do
  @moduledoc false
  use Ash.Resource,
    domain: AshA2ui.ActionToneTest.TestDomain,
    data_layer: Ash.DataLayer.Ets

  ets do
    private? true
  end

  attributes do
    uuid_primary_key :id
    attribute :name, :string, public?: true
    attribute :reason, :string, public?: true
    attribute :link, :string, public?: true
  end

  actions do
    defaults [:read, :destroy, create: [:name], update: [:name]]

    update :approve, accept: []
    update :reject, accept: []
    update :decline, accept: [:reason]

    update :strike do
      accept []
      argument :field, :string, allow_nil?: false
    end
  end
end

defmodule AshA2ui.ActionToneTest.PageUI do
  @moduledoc false
  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.ActionToneTest.Application
    surface_id "applications"

    context :application do
      resource AshA2ui.ActionToneTest.Application
      option_label :name
      picker false
    end

    page_header do
      context :application
      title :name

      header_action :approve do
        run :approve
        variant :primary
      end

      header_action :reject do
        run :reject
        variant :quiet
      end

      header_action :stop do
        label "Stop the review"
        href :link
        tone :danger
      end
    end

    component :detail, :facts do
      context :application
      fields [:name]
    end

    component :table do
      fields [:name, :reason]
      read_action :read
      row_actions [:approve, :reject, :decline, :destroy]
      select_row true
    end

    step_bar do
      step_action :leave, label: "Leave", href: "/applications", tone: :danger

      step_action :reject do
        variant :primary
        selection :table
        run :reject
      end

      step_action :approve do
        selection :table
        run :approve
      end
    end

    field :name do
      field_action :strike
    end

    action :reject do
      label "Reject"
      tone :danger
    end

    action :decline do
      prompt_fields [:reason]
      tone :danger
    end

    action :strike do
      tone :danger
    end
  end
end

defmodule AshA2ui.ActionToneTest.BulkUI do
  @moduledoc false
  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.ActionToneTest.Application
    surface_id "applications_in_bulk"

    component :table do
      fields [:name]
      read_action :read
      bulk_actions [:approve, :reject, :decline]
    end

    action :reject, tone: :danger

    action :decline do
      prompt_fields [:reason]
      tone :danger
    end
  end
end

defmodule AshA2ui.ActionToneTest.FormUI do
  @moduledoc false
  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.ActionToneTest.Application
    surface_id "decline_form"

    context :application do
      resource AshA2ui.ActionToneTest.Application
      option_label :name
      picker false
    end

    component :form do
      context :application
      fields [:reason]
      update_action :decline
      submit_label "Decline"
    end

    action :decline do
      tone :danger
    end
  end
end

defmodule AshA2ui.ActionToneTest do
  @moduledoc """
  An action's `tone :danger` (admin catalog 3.59): every button that runs the action is drawn
  as one that refuses, removes or stops, on both catalogs, and nothing else about it changes.
  """

  use ExUnit.Case, async: true

  alias AshA2ui.Test.Warnings

  alias AshA2ui.ActionToneTest.{Application, BulkUI, FormUI, PageUI}
  alias AshA2ui.Dynamic.{Importer, Parser}
  alias AshA2ui.{Encoder, ResolvedView}
  alias AshA2ui.Test.SchemaHelper

  @danger %{"extensions" => %{"ash_a2ui" => %{"tone" => "danger"}}}

  defp components(ui, catalog) do
    ScopedEnv.Test.put_env(:ash_a2ui, :catalog, catalog)

    [%{"createSurface" => surface} = message] =
      AshA2ui.Info.build_surface(ui, authorize?: false)

    catalogs = if catalog == :admin_v1, do: SchemaHelper.admin_catalogs()
    SchemaHelper.assert_valid_agent_message(message, catalogs: catalogs)
    Map.new(surface["components"], &{&1["id"], &1})
  end

  defp tones(entries), do: Map.new(entries, &{&1["name"] || &1["label"], &1["tone"]})

  describe "the admin catalog" do
    setup do
      %{components: components(PageUI, :admin_v1)}
    end

    test "a row action says its tone, and only a destroy asks first", %{components: components} do
      entries = components["data_grid"]["rowActions"]

      assert tones(entries) == %{
               "Approve" => nil,
               "Reject" => "danger",
               "Decline" => "danger",
               "Destroy" => nil
             }

      assert for(%{"destructive" => true} = entry <- entries, do: entry["label"]) == ["Destroy"]
    end

    test "a field's button says it, on the card and in the table's rows", %{
      components: components
    } do
      assert components["detail_facts_field_name"]["action"]["tone"] == "danger"

      name = Enum.find(components["data_grid"]["columns"], &(&1["path"] == "name"))
      assert name["action"]["tone"] == "danger"
    end

    test "a header button takes the tone of the action it runs, or says its own", %{
      components: components
    } do
      assert tones(components["root"]["header"]["actions"]) ==
               %{"approve" => nil, "reject" => "danger", "stop" => "danger"}
    end

    test "a step action takes the tone of the action it runs, or says its own", %{
      components: components
    } do
      assert tones(components["step_bar"]["actions"]) ==
               %{"leave" => "danger", "reject" => "danger", "approve" => nil}
    end

    test "a form's submit is the action bar's red button" do
      assert components(FormUI, :admin_v1)["action_bar"]["destructive"] == true
    end
  end

  describe "a basic Button" do
    test "carries the tone in its own metadata, keeping its variant, label and action" do
      components = components(PageUI, :basic)
      reject = components["row_action_reject_button"]

      assert reject["@metadata"] == @danger
      refute Map.has_key?(reject, "variant")
      refute Map.has_key?(reject, "tone")
      assert components[reject["child"]]["text"] == "Reject"
      refute Map.has_key?(components["row_action_approve_button"], "@metadata")
    end

    test "opens a prompt and confirms it in the same tone" do
      components = components(PageUI, :basic)

      assert components["row_action_decline_button"]["@metadata"] == @danger
      assert %{"variant" => "primary"} = components["row_action_decline_confirm_button"]
      assert components["row_action_decline_confirm_button"]["@metadata"] == @danger
    end

    # #395: a red "Confirm" on a rejection said the opposite of the act.
    test "names its confirm button after the action, on both catalogs" do
      basic = components(PageUI, :basic)
      assert basic["row_action_decline_confirm_text"]["text"] == "Decline"

      grid = components(PageUI, :admin_v1)["data_grid"]

      entry =
        Enum.find(grid["rowActions"], &(&1["context"]["action"] == "decline"))

      assert entry["prompt"]["confirmLabel"] == "Decline"

      bulk = components(BulkUI, :basic)
      assert bulk["bulk_action_decline_confirm_text"]["text"] == "Decline"
    end

    test "does so in a bulk toolbar, on both catalogs" do
      for catalog <- [:basic, :admin_v1] do
        toned = for {id, %{"@metadata" => @danger}} <- components(BulkUI, catalog), do: id

        assert Enum.sort(toned) ==
                 ~w(bulk_action_decline_button bulk_action_decline_confirm_button
                    bulk_action_reject_button)
      end
    end

    test "does so for a form's submit, and for nothing else of the form" do
      components = components(FormUI, :basic)
      assert for({id, %{"@metadata" => @danger}} <- components, do: id) == ["form_submit_button"]
    end

    test "is returned unchanged without a tone" do
      button = %{"id" => "save_button", "component" => "Button"}
      assert Encoder.put_button_tone(button, nil) == button
    end
  end

  describe "a form that creates and edits" do
    defp form_tone(tones) do
      actions =
        Map.new(tones, fn {name, tone} -> {name, %AshA2ui.Action{name: name, tone: tone}} end)

      ResolvedView.form_tone(%ResolvedView{
        create_action: :a,
        update_action: :b,
        actions: actions
      })
    end

    test "has one submit, so it has a tone only when both actions do" do
      assert form_tone(a: :danger, b: :danger) == :danger
      assert form_tone(a: :danger, b: nil) == nil
      assert form_tone(b: :danger) == nil
    end
  end

  describe "a declaration that would draw nothing" do
    defp compile(name, components, action) do
      Warnings.capture(fn ->
        Code.eval_string("""
        defmodule AshA2ui.ActionToneTest.#{name} do
          use AshA2ui.Standalone

          a2ui do
            for_resource AshA2ui.ActionToneTest.Application
            #{components}
            #{action}
          end
        end
        """)
      end)
    end

    @table "component :table do\nfields [:name]\nrow_actions [:reject]\n"

    test "another word than :danger is refused" do
      assert_raise Spark.Error.DslError,
                   ~r/expected one of \[:danger\]|invalid value for :tone/,
                   fn ->
                     compile("WrongTone", @table <> "end", "action :reject, tone: :red")
                   end
    end

    test "an action only the rows' inputs run is refused" do
      result =
        compile(
          "InlineTone",
          @table <> "editable do\nfields [:name]\nupdate_action :update\nend\nend",
          "action :update, tone: :danger"
        )

      assert result =~ "action :update declares tone :danger, but none of the buttons"
    end

    test "a tone on one of the two actions of a form's submit is refused" do
      result =
        compile(
          "HalfTone",
          "component :form do\nfields [:name]\nend",
          "action :update, tone: :danger"
        )

      assert result =~ "the form's one submit button also runs :create"
    end

    test "a row action that is also a form's action keeps its row button's tone" do
      result =
        compile(
          "RowAndForm",
          @table <> "end\ncomponent :form do\nfields [:name]\nupdate_action :reject\nend",
          "action :reject, tone: :danger"
        )

      refute result =~ "tone"
    end
  end

  describe "a composed surface" do
    test "does not say which actions refuse: the host does" do
      spec = %{
        "resource" => "Application",
        "components" => [%{"kind" => "table", "fields" => ["name"], "row_actions" => ["reject"]}],
        "actions" => [%{"name" => "reject", "tone" => "danger"}]
      }

      assert {:error, errors} = Parser.parse(spec, %{"Application" => Application})

      assert Enum.any?(errors, fn error ->
               error.path == "actions[0].tone" and
                 error.message =~ "the host says which actions refuse, remove or stop"
             end)
    end

    test "made from a declared one reports the tone it leaves out" do
      assert {:ok, _spec, rejections} = Importer.import(PageUI)

      assert for(%{feature: "tone"} = rejection <- rejections, do: rejection.reason)
             |> Enum.uniq() ==
               [
                 "declared here — the host says which actions refuse, remove or stop — keep it in " <>
                   "the declared surface, and name that one in `actions_from:`"
               ]
    end
  end
end
