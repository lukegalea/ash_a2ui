defmodule AshA2ui.LongTextAndSwitchTest do
  @moduledoc """
  Admin catalog 3.101: long text with a character limit and a boolean drawn
  as a switch on a form (`AshA2ui.LongText`), and the switch on a `:detail`
  card that runs its field action when it is turned (`AshA2ui.Switch`): the
  wire, the policies, the call, the metadata template and the compile-time
  rules.
  """

  use ExUnit.Case, async: true

  alias Ash.DataLayer.Ets
  alias AshA2ui.ActionHandler
  alias AshA2ui.Gettext.Metadata
  alias AshA2ui.Test.{Bulletin, BulletinCardUI, BulletinFormUI, Messages, SchemaHelper, Warnings}

  @owner %{id: "owner-1"}
  @stranger %{id: "someone-else"}

  setup do
    on_exit(fn -> Ets.stop(Bulletin) end)

    bulletin =
      Ash.create!(Bulletin, %{title: "Gate code", owner_id: @owner.id}, authorize?: false)

    %{bulletin: bulletin}
  end

  defp components(%{"createSurface" => surface}),
    do: Map.new(surface["components"], &{&1["id"], &1})

  defp form_surface(catalog) do
    [message] = AshA2ui.Info.build_surface(BulletinFormUI, catalog: catalog, authorize?: false)
    catalogs = if catalog == :admin_v1, do: SchemaHelper.admin_catalogs()
    SchemaHelper.assert_valid_agent_message(message, catalogs: catalogs)
    components(message)
  end

  defp card_surface(catalog, bulletin, actor) do
    [message] =
      AshA2ui.Info.build_surface(BulletinCardUI,
        catalog: catalog,
        actor: actor,
        context_state: %{"bulletin" => %{"search" => "", "value" => bulletin.id, "label" => "x"}}
      )

    catalogs = if catalog == :admin_v1, do: SchemaHelper.admin_catalogs()
    SchemaHelper.assert_valid_agent_message(message, catalogs: catalogs)
    %{"createSurface" => surface} = message
    {components(message), surface["dataModel"]["detail"]["bulletin"]}
  end

  defp turn(bulletin, field, context, actor) do
    ScopedEnv.Test.put_env(:ash_a2ui, :catalog, :admin_v1)

    context =
      Map.merge(
        %{
          "component" => "settings",
          "field" => field,
          "recordId" => bulletin.id,
          "contexts" => %{"bulletin" => %{"value" => bulletin.id, "label" => bulletin.title}}
        },
        context
      )

    ActionHandler.handle(
      BulletinCardUI,
      Messages.call("field_action", "bulletin_card", context),
      actor: actor
    )
  end

  defp detail_write(messages) do
    Enum.find_value(messages, fn
      %{"updateDataModel" => %{"path" => "/detail/bulletin", "value" => value}} -> value
      _other -> nil
    end)
  end

  defp stored(bulletin), do: Ash.get!(Bulletin, bulletin.id, authorize?: false)

  describe "a form's long text" do
    test "is the multiline input, its limit the attribute's constraint, with the counter's words" do
      body = form_surface(:admin_v1)["form_input_body"]

      assert body["component"] == "TextField"
      assert body["variant"] == "longText"
      assert body["label"] == "Message (optional)"
      assert body["maxLength"] == 500
      assert body["counterLabel"] == "%{count} of %{max} characters"
      refute Map.has_key?(body, "help")
    end

    test "a declared limit wins over the argument's constraint, and its placeholder stays" do
      note = form_surface(:admin_v1)["form_input_note"]

      assert note["variant"] == "longText"
      assert note["maxLength"] == 120
      assert note["placeholder"] == "A note for the subscribers"
    end

    test "a plain text field takes a declared limit; one without a limit has none" do
      title = form_surface(:admin_v1)["form_input_title"]

      assert title["component"] == "TextField"
      assert title["maxLength"] == 80
      refute Map.has_key?(title, "variant")
    end

    test "the basic catalog draws the multiline input with no limit" do
      components = form_surface(:basic)

      assert components["form_input_body"]["variant"] == "longText"

      for id <- ~w(form_input_body form_input_note form_input_title) do
        refute Map.has_key?(components[id], "maxLength"), id
        refute Map.has_key?(components[id], "counterLabel"), id
      end
    end

    test "the action stays the rule: a body over its limit is refused at the field" do
      assert {:error, %Ash.Error.Invalid{} = error} =
               Ash.create(
                 Bulletin,
                 %{title: "Long", body: String.duplicate("a", 501), owner_id: @owner.id},
                 action: :post,
                 authorize?: false
               )

      assert Enum.any?(error.errors, &(&1.field == :body))
    end
  end

  describe "a form's switch" do
    test "is the check box drawn as a switch, with the field's help" do
      reminders = form_surface(:admin_v1)["form_input_reminders"]

      assert reminders == %{
               "id" => "form_input_reminders",
               "component" => "CheckBox",
               "label" => "Remind every 3 days",
               "value" => %{"@path" => "/form/reminders"},
               "variant" => "switch",
               "help" => "A reminder goes out every 3 days until it is answered."
             }
    end

    test "an argument says how the form draws it, and lends it its help" do
      notify = form_surface(:admin_v1)["form_input_notify"]

      assert notify["component"] == "CheckBox"
      assert notify["variant"] == "switch"
      assert notify["help"] == "Each subscriber gets an email."
    end

    test "the basic catalog draws a check box" do
      components = form_surface(:basic)

      for id <- ~w(form_input_reminders form_input_notify) do
        assert components[id]["component"] == "CheckBox"
        refute Map.has_key?(components[id], "variant"), id
        refute Map.has_key?(components[id], "help"), id
      end
    end
  end

  describe "a card's switch: the wire" do
    test "rides on its fieldDisplay as the field action, bound to whether it may be turned",
         %{bulletin: bulletin} do
      {components, detail} = card_surface(:admin_v1, bulletin, @owner)
      reminders = components["detail_settings_field_reminders"]

      assert reminders["switch"] == true
      assert reminders["format"] == "boolean"
      assert reminders["help"] == "A reminder goes out every 3 days until it is answered."
      assert reminders["actionVisible"] == %{"@path" => "/detail/bulletin/_switch_reminders"}

      assert reminders["action"] == %{
               "label" => "Reminders",
               "action" => "field_action",
               "context" => %{
                 "component" => "settings",
                 "field" => "reminders",
                 "recordId" => %{"@path" => "/detail/bulletin/id"},
                 "contexts" => %{"@path" => "/context"}
               }
             }

      refute Map.has_key?(components["detail_settings_field_title"], "switch")
      assert detail["reminders"] == true
      assert detail["_switch_reminders"] == true
      assert detail["_switch_pinned"] == true
    end

    test "is disabled for an actor the policies do not let run its action", %{bulletin: bulletin} do
      {_components, detail} = card_surface(:admin_v1, bulletin, @stranger)

      assert detail["_switch_reminders"] == false
      assert detail["_switch_pinned"] == false
    end

    test "the basic catalog shows the value alone", %{bulletin: bulletin} do
      {components, _detail} = card_surface(:basic, bulletin, @owner)

      refute Enum.any?(Map.values(components), &Map.has_key?(&1, "switch"))
    end
  end

  describe "a card's switch: turning it" do
    test "runs the action with the value, and sends the record read again", %{bulletin: bulletin} do
      assert {:ok, messages} = turn(bulletin, "reminders", %{"value" => false}, @owner)

      refute stored(bulletin).reminders

      detail = detail_write(messages)
      assert detail["reminders"] == false
      assert detail["_switch_reminders"] == true
      assert Messages.response(messages)["value"]["kind"] == "success"

      assert {:ok, _messages} = turn(bulletin, "reminders", %{"value" => true}, @owner)
      assert stored(bulletin).reminders
    end

    test "an action that takes the value as an argument gets it, and the field's name",
         %{bulletin: bulletin} do
      assert {:ok, _messages} = turn(bulletin, "pinned", %{"value" => true}, @owner)

      assert %{pinned: true, pinned_by_field: "pinned"} = stored(bulletin)
    end

    test "the policies refuse an actor who may not run it", %{bulletin: bulletin} do
      assert {:error, messages} = turn(bulletin, "reminders", %{"value" => false}, @stranger)

      assert Messages.response(messages)["error"]
      assert stored(bulletin).reminders
    end

    test "the action's refusal is said, and nothing changes" do
      locked = Ash.create!(Bulletin, %{title: "locked", owner_id: @owner.id}, authorize?: false)

      assert {:error, messages} = turn(locked, "reminders", %{"value" => false}, @owner)

      assert Messages.response(messages)["error"]["message"] =~ "This bulletin is locked."
      assert stored(locked).reminders
    end

    test "a call without a boolean value is refused", %{bulletin: bulletin} do
      for context <- [%{}, %{"value" => "false"}, %{"value" => nil}] do
        assert {:error, messages} = turn(bulletin, "reminders", context, @owner)
        assert Messages.response(messages)["error"]["message"] =~ "value"
      end

      assert stored(bulletin).reminders
    end

    test "a surface pinned to an earlier moment may not turn it", %{bulletin: bulletin} do
      view = AshA2ui.ResolvedView.resolve(BulletinCardUI)
      field = view.fields[:reminders]

      refute AshA2ui.Switch.offered?(field, bulletin,
               actor: @owner,
               as_of: ~U[2026-01-01 00:00:00Z]
             )

      assert AshA2ui.Switch.offered?(field, bulletin, actor: @owner)
      assert AshA2ui.Switch.offered?(field, bulletin, authorize?: false)
    end
  end

  test "the metadata template holds a field's help, drawn only by the admin catalog" do
    keys = Metadata.surface_messages(BulletinCardUI)

    assert {nil, "A reminder goes out every 3 days until it is answered."} in keys

    form_keys = Metadata.surface_messages(BulletinFormUI)
    assert {nil, "Each subscriber gets an email."} in form_keys
  end

  describe "compile-time checks" do
    defp compile(name, body) do
      Warnings.capture(fn ->
        Code.eval_quoted(
          quote do
            defmodule unquote(Module.concat(__MODULE__, name)) do
              @moduledoc false
              use AshA2ui.Standalone

              a2ui do
                for_resource AshA2ui.Test.Bulletin

                context :bulletin do
                  resource AshA2ui.Test.Bulletin
                  picker false
                end

                unquote(body)
              end
            end
          end
        )
      end)
    end

    test "a switch draws a boolean" do
      body =
        quote do
          component :detail, :card do
            context :bulletin
            fields [:title]
          end

          field :title, widget: :switch
        end

      assert compile("NotBoolean", body) =~ ~r/:title is drawn as a :switch but is not a boolean/
    end

    test "a switch's action takes its value" do
      body =
        quote do
          component :detail, :card do
            context :bulletin
            fields [:pinned]
          end

          field :pinned do
            widget :switch
            field_action :set_reminders
          end
        end

      assert compile("NotTaken", body) =~ ~r/does not take it/
    end

    test "a switch with an action is not drawn in a table" do
      body =
        quote do
          component :table do
            fields [:title, :reminders]
          end

          field :reminders do
            widget :switch
            field_action :set_reminders
          end
        end

      assert compile("InTable", body) =~ ~r/only a :detail card draws/
    end

    test "a limit is not above the constraint" do
      body =
        quote do
          component :form do
            create_action :post
            fields [:body]
          end

          field :body, widget: :text_area, max_length: 600
        end

      assert compile("OverLimit", body) =~ ~r/max_length 600 is above the field's own max_length/
    end

    test "a limit is for a text input, and long text for a string" do
      check_box =
        quote do
          component :form do
            create_action :post
            fields [:reminders]
          end

          field :reminders, widget: :switch, max_length: 5
        end

      assert compile("LimitOnSwitch", check_box) =~ ~r/max_length is for a text input/

      text_area =
        quote do
          component :form do
            create_action :post
            fields [:reminders]
          end

          field :reminders, widget: :text_area
        end

      assert compile("LongBoolean", text_area) =~ ~r/drawn as a :text_area must be a string/
    end

    test "an argument drawn as a switch is a boolean, and its limit not above the constraint" do
      switch =
        quote do
          argument :note, widget: :switch
        end

      assert compile("ArgumentSwitch", switch) =~ ~r/argument :note is drawn as a :switch/

      over =
        quote do
          argument :note, widget: :text_area, max_length: 201
        end

      assert compile("ArgumentOver", over) =~ ~r/max_length 201 is above the argument's own/
    end

    test "a field's limit holds for the argument its action takes in its place" do
      body =
        quote do
          component :form do
            create_action :post
            fields [:note]
          end

          field :note, max_length: 300
        end

      assert compile("FieldOverArgument", body) =~ ~r/max_length 300 is above the field's own/
    end

    test "a string type of its own is a string, and its own limit counts" do
      within =
        quote do
          component :form do
            fields [:headline]
          end

          field :headline, widget: :text_area, max_length: 40
        end

      refute compile("OwnTypeWithin", within) =~ ~r/max_length|text_area/

      over =
        quote do
          component :form do
            fields [:headline]
          end

          field :headline, widget: :text_area, max_length: 41
        end

      assert compile("OwnTypeOver", over) =~
               ~r/max_length 41 is above the field's own max_length constraint \(40\)/
    end

    test "a limit within the constraint compiles" do
      body =
        quote do
          component :form do
            create_action :post
            fields [:body, :note]
          end

          field :body, widget: :text_area, max_length: 500
          argument :note, widget: :text_area, max_length: 200
        end

      refute compile("WithinLimit", body) =~ ~r/max_length|switch|text_area/
    end
  end
end
