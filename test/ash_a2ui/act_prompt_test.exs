defmodule AshA2ui.ActPromptTest.PinnedUI do
  @moduledoc "A visit whose pinned act asks for a reason before it dismisses the visit (admin catalog 3.91)."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.ServiceVisit
    surface_id "visit_acts"

    context :visit do
      resource AshA2ui.Test.ServiceVisit
      option_label :name
      picker false
    end

    pinned_acts do
      context :visit
      label :name

      act :dismiss do
        run :dismiss
        visible :planned?
        variant :primary
      end
    end

    component :detail, :facts do
      context :visit
      fields [:name, :notes]
    end

    action :dismiss do
      label "Dismiss"
      prompt_fields [:reason, :notes]
      prompt_title "Dismiss the visit"
    end
  end
end

defmodule AshA2ui.ActPromptTest.HeaderUI do
  @moduledoc "The same act as a button of the page header."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.ServiceVisit
    surface_id "visit_page"

    context :visit do
      resource AshA2ui.Test.ServiceVisit
      option_label :name
      picker false
    end

    page_header do
      context :visit
      title :name

      header_action :call_off do
        label "Call off"
        run :dismiss
        visible :planned?
      end
    end

    component :detail, :facts do
      context :visit
      fields [:name, :notes]
    end

    action :dismiss do
      prompt_fields [:reason]
    end
  end
end

defmodule AshA2ui.ActPromptTest.CrossUI do
  @moduledoc """
  A row action that asks for notes, and an act of the same name on a context of
  another resource, which compiles as it did before acts asked and runs with no input.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.ServiceVisit
    surface_id "visit_cross"

    context :dossier do
      resource AshA2ui.Test.Dossier
      option_label :name
      picker false
    end

    component :table do
      fields [:name]
      row_actions [:close]
    end

    pinned_acts do
      context :dossier
      label :name

      act :close do
        run :close
      end
    end

    action :close do
      prompt_fields [:notes]
    end
  end
end

defmodule AshA2ui.ActPromptTest.ScopedUI do
  @moduledoc "Visits of the chosen dossier: the act's record is read within that scope."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.ServiceVisit
    surface_id "visit_scoped"

    context :dossier do
      resource AshA2ui.Test.Dossier
      option_label :name
      picker false
    end

    context :visit do
      resource AshA2ui.Test.ServiceVisit
      option_label :name
      depends_on :dossier
      depends_on_path [:dossier_id]
      picker false
    end

    pinned_acts do
      context :visit
      label :name

      act :dismiss do
        run :dismiss
      end
    end

    component :detail, :facts do
      context :visit
      fields [:name]
    end

    action :dismiss do
      prompt_fields [:reason]
    end
  end
end

defmodule AshA2ui.ActPromptTest do
  @moduledoc """
  An act that asks for input first: a `header_action` or an `act` of
  `pinned_acts` whose action declares `prompt_fields` (admin catalog 3.91).
  What is sent, the prompt's pre-fill, the run with its values, the refusals,
  and what does not compile.
  """

  use ExUnit.Case, async: true

  alias AshA2ui.Test.Warnings

  alias Ash.DataLayer.Ets
  alias AshA2ui.{ActionHandler, Info, Manifest, Refresh}
  alias AshA2ui.ActPromptTest.{CrossUI, HeaderUI, PinnedUI, ScopedUI}
  alias AshA2ui.Test.{Dossier, Messages, SchemaHelper, ServiceVisit}

  @manager %{id: "m1", role: :manager}
  @clerk %{id: "c1", role: :clerk}

  setup do
    ScopedEnv.Test.put_env(:ash_a2ui, :catalog, :admin_v1)

    on_exit(fn ->
      Ets.stop(ServiceVisit)
    end)

    visit =
      Ash.create!(ServiceVisit, %{name: "Boiler check", notes: "Gate code 4411"},
        authorize?: false
      )

    %{visit: visit}
  end

  defp surface(ui, visit, opts \\ []) do
    selected = %{"visit" => %{"search" => "", "value" => visit.id}}
    opts = Keyword.merge([actor: @manager, context_state: selected], opts)

    [%{"createSurface" => surface} = message] = Info.build_surface(ui, opts)
    SchemaHelper.assert_valid_agent_message(message, catalogs: SchemaHelper.admin_catalogs())
    Map.new(surface["components"], &{&1["id"], &1})
  end

  defp call(ui, name, visit, context, opts \\ []) do
    {surface_id, place} =
      if ui == PinnedUI, do: {"visit_acts", "pinned_acts"}, else: {"visit_page", "page_header"}

    context =
      Map.merge(
        %{
          "place" => place,
          "recordId" => visit.id,
          "contexts" => %{"visit" => %{"value" => visit.id, "label" => visit.name}}
        },
        context
      )

    ActionHandler.handle(
      ui,
      Messages.call(name, surface_id, context),
      Keyword.merge([actor: @manager], opts)
    )
  end

  defp written(messages, path) do
    Enum.find_value(messages, fn
      %{"updateDataModel" => %{"path" => ^path, "value" => value}} -> value
      _other -> nil
    end)
  end

  defp reread(visit), do: Ash.get!(ServiceVisit, visit.id, authorize?: false)

  describe "the act" do
    test "carries the prompt the grid opens, and its inputs", %{visit: visit} do
      components = surface(PinnedUI, visit)
      [act] = components["pinned_acts"]["actions"]

      # The act's own envelope is as before: Confirm sends `prompt.confirm`, which has the values.
      assert act["action"] == %{
               "label" => "Dismiss",
               "action" => "page_action",
               "context" => %{
                 "action" => "dismiss",
                 "place" => "pinned_acts",
                 "recordId" => %{"@path" => "/detail/visit/id"},
                 "contexts" => %{"@path" => "/context"}
               }
             }

      assert act["prompt"] == %{
               "content" => "pinned_acts_dismiss_prompt",
               "title" => "Dismiss the visit",
               "confirmLabel" => "Dismiss",
               "cancelLabel" => "Cancel",
               "open" => %{
                 "action" => "prompt",
                 "context" => %{
                   "action" => "dismiss",
                   "place" => "pinned_acts",
                   "prompt" => "dismiss",
                   "recordId" => %{"@path" => "/detail/visit/id"},
                   "contexts" => %{"@path" => "/context"}
                 }
               },
               "confirm" =>
                 put_in(act["action"], ["context", "values"], %{
                   "@path" => "/prompt/values/dismiss"
                 })
             }

      content = components["pinned_acts_dismiss_prompt"]
      assert content["component"] == "Column"

      assert Enum.map(content["children"], &components[&1]["component"]) ==
               ["TextField", "Text", "TextField", "Text"]

      inputs = for id <- content["children"], components[id]["component"] == "TextField", do: id

      assert Enum.map(inputs, &components[&1]["value"]) == [
               %{"@path" => "/prompt/values/dismiss/reason"},
               %{"@path" => "/prompt/values/dismiss/notes"}
             ]
    end

    test "of the page header carries its own place", %{visit: visit} do
      components = surface(HeaderUI, visit)
      [button] = components["root"]["header"]["actions"]

      # #395: the act's own words, and not the name of the action it runs.
      assert button["label"] == "Call off"
      assert button["prompt"]["confirmLabel"] == "Call off"
      assert button["prompt"]["content"] == "page_header_call_off_prompt"
      assert button["prompt"]["open"]["context"]["place"] == "page_header"
      assert button["prompt"]["open"]["context"]["action"] == "call_off"
      refute Map.has_key?(button["action"]["context"], "values")

      assert button["prompt"]["confirm"]["context"]["values"] == %{
               "@path" => "/prompt/values/dismiss"
             }

      refute Map.has_key?(button["action"]["context"], "place")
      assert components["page_header_call_off_prompt"]["component"] == "Column"
    end

    test "is in the manifest with the words of a header act of another name" do
      [act] = Manifest.for_surface(HeaderUI, catalog: :admin_v1).page_header.actions

      assert %{confirm: :prompt, confirm_label: "Call off"} = act
    end

    test "is not drawn by the basic catalog, nor are its inputs" do
      ScopedEnv.Test.put_env(:ash_a2ui, :catalog, :basic)

      for ui <- [PinnedUI, HeaderUI] do
        [%{"createSurface" => surface}] = Info.build_surface(ui, actor: @manager)
        ids = Enum.map(surface["components"], & &1["id"])
        refute Enum.any?(ids, &String.starts_with?(&1, ["pinned_acts", "page_header"]))
      end
    end

    test "on a context of another resource does not ask, where a row action does",
         %{visit: visit} do
      dossier = Ash.create!(Dossier, %{name: "Harbour lease"}, authorize?: false)
      on_exit(fn -> Ets.stop(Dossier) end)
      state = %{"dossier" => %{"search" => "", "value" => dossier.id}}

      components = surface(CrossUI, visit, context_state: state)
      [act] = components["pinned_acts"]["actions"]
      refute Map.has_key?(act, "prompt")
      refute Map.has_key?(components, "pinned_acts_close_prompt")
      assert Map.has_key?(components, "row_action_close_prompt")

      refute Map.has_key?(
               hd(Manifest.for_surface(CrossUI, catalog: :admin_v1).pinned_acts.actions),
               :confirm
             )

      # It runs with no input, as before: values are not the prompt's, and Dossier's :close takes none.
      assert {:ok, _messages} =
               ActionHandler.handle(
                 CrossUI,
                 Messages.call("page_action", "visit_cross", %{
                   "action" => "close",
                   "place" => "pinned_acts",
                   "recordId" => dossier.id,
                   "values" => %{"notes" => "Moved"},
                   "contexts" => %{"dossier" => %{"value" => dossier.id}}
                 }),
                 actor: @manager
               )

      assert Ash.get!(Dossier, dossier.id, authorize?: false).state == :closed

      assert {:error, _messages} =
               ActionHandler.handle(
                 CrossUI,
                 Messages.call("prompt", "visit_cross", %{
                   "action" => "close",
                   "place" => "pinned_acts",
                   "recordId" => dossier.id,
                   "contexts" => %{"dossier" => %{"value" => dossier.id}}
                 }),
                 actor: @manager
               )
    end

    test "is in the manifest as one that asks for its fields" do
      [act] = Manifest.for_surface(PinnedUI, catalog: :admin_v1).pinned_acts.actions

      assert %{confirm: :prompt, confirm_label: "Dismiss", prompt_title: "Dismiss the visit"} =
               act

      assert Enum.map(act.prompt_fields, &{&1.name, &1.required}) == [
               {:reason, true},
               {:notes, false}
             ]
    end
  end

  describe "the prompt" do
    test "is filled from the chosen record, and runs nothing", %{visit: visit} do
      assert {:ok, messages} = call(PinnedUI, "prompt", visit, %{"action" => "dismiss"})

      assert written(messages, "/prompt/values/dismiss") == %{
               "reason" => "",
               "notes" => "Gate code 4411"
             }

      assert written(messages, "/errors") == %{}
      assert reread(visit).state == :planned
    end

    test "of the page header is filled the same way", %{visit: visit} do
      assert {:ok, messages} = call(HeaderUI, "prompt", visit, %{"action" => "call_off"})
      assert written(messages, "/prompt/values/dismiss") == %{"reason" => ""}
    end

    test "is refused where the act is not offered, and writes no values", %{visit: visit} do
      refused = [
        call(PinnedUI, "prompt", visit, %{"action" => "dismiss"}, actor: @clerk),
        call(
          PinnedUI,
          "prompt",
          Ash.update!(visit, %{state: :dismissed}, authorize?: false),
          %{"action" => "dismiss"}
        ),
        # The client names the button, never the action, and no other place.
        call(PinnedUI, "prompt", visit, %{"action" => "nope"}),
        call(HeaderUI, "prompt", visit, %{"action" => "dismiss"})
      ]

      for answer <- refused do
        assert {:error, messages} = answer
        refute written(messages, "/prompt/values/dismiss")
      end
    end

    test "reads the record through its context: an unknown one, or one outside its scope, is refused",
         %{visit: visit} do
      assert {:error, messages} =
               call(PinnedUI, "prompt", visit, %{
                 "action" => "dismiss",
                 "recordId" => Ash.UUID.generate()
               })

      refute written(messages, "/prompt/values/dismiss")

      here = Ash.create!(Dossier, %{name: "Here"}, authorize?: false)
      there = Ash.create!(Dossier, %{name: "There"}, authorize?: false)
      on_exit(fn -> Ets.stop(Dossier) end)

      elsewhere =
        Ash.create!(ServiceVisit, %{name: "Roof", notes: "Ladder", dossier_id: there.id},
          authorize?: false
        )

      scoped = fn record ->
        ActionHandler.handle(
          ScopedUI,
          Messages.call("prompt", "visit_scoped", %{
            "action" => "dismiss",
            "place" => "pinned_acts",
            "recordId" => record.id,
            "contexts" => %{
              "dossier" => %{"value" => here.id},
              "visit" => %{"value" => record.id}
            }
          }),
          actor: @manager
        )
      end

      assert {:error, messages} = scoped.(elsewhere)
      refute written(messages, "/prompt/values/dismiss")

      inside =
        Ash.create!(ServiceVisit, %{name: "Gutter", notes: "Side gate", dossier_id: here.id},
          authorize?: false
        )

      assert {:ok, messages} = scoped.(inside)
      assert written(messages, "/prompt/values/dismiss") == %{"reason" => ""}
    end

    test "of a record other than the one chosen is that record's, as the act would run on it",
         %{visit: visit} do
      other = Ash.create!(ServiceVisit, %{name: "Roof", notes: "Ladder"}, authorize?: false)

      assert {:ok, messages} =
               call(PinnedUI, "prompt", visit, %{"action" => "dismiss", "recordId" => other.id})

      assert written(messages, "/prompt/values/dismiss") == %{"reason" => "", "notes" => "Ladder"}
    end
  end

  describe "the act with its values" do
    test "runs on the chosen record and sends it again", %{visit: visit} do
      values = %{"reason" => "Tenant away", "notes" => "Call first", "state" => "planned"}

      assert {:ok, messages} =
               call(PinnedUI, "page_action", visit, %{"action" => "dismiss", "values" => values})

      visit = reread(visit)

      assert {visit.state, visit.dismiss_reason, visit.notes} ==
               {:dismissed, "Tenant away", "Call first"}

      record = written(messages, "/detail/visit")
      assert record["_pinned_act_dismiss"] == false
      assert record["notes"] == "Call first"
      assert Messages.feedback(messages)["kind"] == "success"
      assert Messages.feedback(messages)["message"] == "Dismiss: done."
    end

    test "with a value the action refuses keeps the prompt, with the error on its field",
         %{visit: visit} do
      assert {:error, messages} =
               call(PinnedUI, "page_action", visit, %{
                 "action" => "dismiss",
                 "values" => %{"reason" => "no", "notes" => ""}
               })

      assert is_binary(written(messages, "/errors/reason"))
      assert Messages.feedback(messages)["kind"] == "error"
      assert reread(visit).state == :planned

      assert {:error, messages} =
               call(PinnedUI, "page_action", visit, %{"action" => "dismiss"})

      assert is_binary(written(messages, "/errors/reason"))
      assert reread(visit).state == :planned
    end

    test "sent without its prompt's values, as a renderer that ignores the prompt sends it, writes nothing",
         %{visit: visit} do
      assert {:error, _messages} =
               call(PinnedUI, "page_action", visit, %{"action" => "dismiss"})

      visit = reread(visit)
      assert {visit.state, visit.notes, visit.dismiss_reason} == {:planned, "Gate code 4411", nil}
    end

    test "is refused for a button or a place that is not its own", %{visit: visit} do
      values = %{"reason" => "Tenant away"}

      assert {:error, _messages} =
               call(PinnedUI, "page_action", visit, %{"action" => "nope", "values" => values})

      assert {:error, _messages} =
               call(HeaderUI, "page_action", visit, %{"action" => "dismiss", "values" => values})

      assert {:error, _messages} =
               call(PinnedUI, "page_action", visit, %{
                 "action" => "dismiss",
                 "place" => "page_header",
                 "values" => values
               })

      assert reread(visit).state == :planned
    end

    test "is refused where it is not offered, whatever the values", %{visit: visit} do
      values = %{"reason" => "Tenant away"}

      assert {:error, messages} =
               call(
                 PinnedUI,
                 "page_action",
                 visit,
                 %{"action" => "dismiss", "values" => values},
                 actor: @clerk
               )

      assert Messages.response(messages)["error"]
      assert reread(visit).state == :planned

      dismissed =
        Ash.update!(visit, %{state: :dismissed, dismiss_reason: "Earlier"}, authorize?: false)

      assert {:error, _messages} =
               call(PinnedUI, "page_action", dismissed, %{
                 "action" => "dismiss",
                 "values" => values
               })

      assert reread(dismissed).dismiss_reason == "Earlier"
    end

    test "of the page header runs as the pinned one does", %{visit: visit} do
      assert {:ok, _messages} =
               call(HeaderUI, "page_action", visit, %{
                 "action" => "call_off",
                 "values" => %{"reason" => "Tenant away"}
               })

      assert reread(visit).dismiss_reason == "Tenant away"
    end
  end

  # A refresh that nobody asked for (ADR 0053) treats an act's prompt as a row's.
  describe "a refresh while the prompt is open" do
    test "leaves it alone, and says when its record is gone", %{visit: visit} do
      opts = [
        actor: @manager,
        context_state: %{"visit" => %{"search" => "", "value" => visit.id}}
      ]

      held = Refresh.track(Refresh.new(), Info.build_surface(PinnedUI, opts))

      opened =
        Messages.call("prompt", "visit_acts", %{
          "action" => "dismiss",
          "place" => "pinned_acts",
          "recordId" => visit.id,
          "contexts" => %{"visit" => %{"value" => visit.id}}
        })

      {:ok, answer} = ActionHandler.handle(PinnedUI, opened, opts)
      held = Refresh.track(held, answer, opened)

      refresh = fn held ->
        Refresh.messages(PinnedUI, [Info.build_data_model(PinnedUI, opts)], held, opts)
      end

      Ash.create!(ServiceVisit, %{name: "Somebody else's"}, authorize?: false)
      {messages, held} = refresh.(held)
      paths = for %{"updateDataModel" => %{"path" => path}} <- messages, do: path
      refute Enum.any?(paths, &String.starts_with?(&1, "/prompt"))

      Ash.destroy!(visit, authorize?: false)
      {messages, _held} = refresh.(held)
      assert %{"recordId" => id, "message" => _} = written(messages, "/prompt/gone/dismiss")
      assert id == visit.id
      assert written(messages, "/prompt/values/dismiss") == %{}
    end
  end

  describe "what does not compile" do
    test "prompt fields that are not the action's" do
      assert output(":dismiss", "prompt_fields [:state]") =~
               "prompt field :state is neither an argument nor an accepted attribute"
    end

    test "a prompt that is also a preview of what the act does" do
      assert output(":dismiss", "prompt_fields [:reason]\n effects :planned?") =~
               "and prompt_fields. The prompt is the action's confirmation"
    end

    test "a prompt that also asks for a confirmation" do
      assert output(":dismiss", "prompt_fields [:reason]\n confirm :destructive") =~
               "declares both confirm and prompt_fields — the prompt is the action's confirmation"
    end

    test "an act that asks on a record of another resource" do
      assert output(":dismiss", "prompt_fields [:reason]", AshA2ui.Test.Dossier) =~
               "act :dismiss runs it on a record of AshA2ui.Test.ServiceVisit"
    end
  end

  # A surface whose pinned act runs `run` on a visit, with an `action` entity of `setting`.
  defp output(run, setting, for_resource \\ ServiceVisit) do
    module = "AshA2ui.ActPromptTest.Refused#{System.unique_integer([:positive])}"
    name = String.trim_leading(run, ":")

    Warnings.capture(fn ->
      Code.compile_string("""
      defmodule #{module} do
        @moduledoc false
        use AshA2ui.Standalone

        a2ui do
          for_resource #{inspect(for_resource)}

          context :visit do
            resource AshA2ui.Test.ServiceVisit
            picker false
          end

          component :detail, :facts do
            context :visit
            fields [:name]
          end

          pinned_acts do
            context :visit
            label :name

            act :#{name} do
              run #{run}
            end
          end

          action #{run} do
            #{setting}
          end
        end
      end
      """)
    end)
  end
end
