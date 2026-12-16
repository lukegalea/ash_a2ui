defmodule AshA2ui.ActGenericActionTest.PinnedUI do
  @moduledoc "A visit whose pinned act runs a generic action given the visit's id, after asking for a reason."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.ServiceVisit
    surface_id "visit_put_off"

    context :visit do
      resource AshA2ui.Test.ServiceVisit
      option_label :name
      picker false
    end

    pinned_acts do
      context :visit
      label :name

      act :put_off do
        run :put_off
        visible :planned?
      end
    end

    component :detail, :facts do
      context :visit
      fields [:name, :notes]
    end

    action :put_off do
      label "Put off"
      prompt_fields [:reason]
      prompt_title "Put off the visit"
    end
  end
end

defmodule AshA2ui.ActGenericActionTest.HeaderUI do
  @moduledoc "The same act as a button of the page header."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.ServiceVisit
    surface_id "visit_put_off_page"

    context :visit do
      resource AshA2ui.Test.ServiceVisit
      option_label :name
      picker false
    end

    page_header do
      context :visit
      title :name

      header_action :put_off do
        run :put_off
        visible :planned?
      end
    end

    component :detail, :facts do
      context :visit
      fields [:name]
    end

    action :put_off do
      prompt_fields [:reason]
    end
  end
end

defmodule AshA2ui.ActGenericActionTest do
  @moduledoc """
  An act (`header_action`, or an `act` of `pinned_acts`) whose `run` is a generic
  action of its context's resource that takes the record's id as `record_id`, as
  a row action's generic action does: offered, asked for and run on the record
  of its context.
  """

  # Not async: capture_io(:stderr) captures a global device, and the catalog
  # is application config.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Ash.DataLayer.Ets
  alias AshA2ui.{ActionHandler, Info, PageHeader, PinnedActs}
  alias AshA2ui.ActGenericActionTest.{HeaderUI, PinnedUI}
  alias AshA2ui.Test.{Messages, SchemaHelper, ServiceVisit}

  @manager %{id: "m1", role: :manager}
  @clerk %{id: "c1", role: :clerk}

  setup do
    Application.put_env(:ash_a2ui, :catalog, :admin_v1)

    on_exit(fn ->
      Application.put_env(:ash_a2ui, :catalog, :basic)
      Ets.stop(ServiceVisit)
    end)

    visit =
      Ash.create!(ServiceVisit, %{name: "Boiler check", notes: "Gate code 4411"},
        authorize?: false
      )

    %{visit: visit}
  end

  defp surface(ui, visit) do
    selected = %{"visit" => %{"search" => "", "value" => visit.id}}

    [%{"createSurface" => surface} = message] =
      Info.build_surface(ui, actor: @manager, context_state: selected)

    SchemaHelper.assert_valid_agent_message(message, catalogs: SchemaHelper.admin_catalogs())
    Map.new(surface["components"], &{&1["id"], &1})
  end

  defp call(ui, name, visit, context, opts \\ []) do
    {surface_id, place} =
      if ui == PinnedUI,
        do: {"visit_put_off", "pinned_acts"},
        else: {"visit_put_off_page", "page_header"}

    context =
      Map.merge(
        %{
          "action" => "put_off",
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
    test "carries the prompt of its generic action, as one of an update action does",
         %{visit: visit} do
      components = surface(PinnedUI, visit)
      [act] = components["pinned_acts"]["actions"]

      assert act["action"]["action"] == "page_action"
      assert act["action"]["context"]["action"] == "put_off"
      assert act["prompt"]["title"] == "Put off the visit"
      assert act["prompt"]["open"]["context"]["prompt"] == "put_off"

      assert act["prompt"]["confirm"]["context"]["values"] == %{
               "@path" => "/prompt/values/put_off"
             }

      content = components["pinned_acts_put_off_prompt"]
      [input] = for id <- content["children"], components[id]["component"] == "TextField", do: id
      assert components[input]["value"] == %{"@path" => "/prompt/values/put_off/reason"}
    end

    test "is offered as its policies say when they are given the record's id", %{visit: visit} do
      bar = Info.pinned_acts(PinnedUI)
      visit = Ash.load!(visit, :planned?, authorize?: false)

      # The policy authorizes a manager only when the action is given a visit's id.
      assert PinnedActs.data(bar, visit, actor: @manager) == %{"_pinned_act_put_off" => true}
      assert PinnedActs.data(bar, visit, actor: @clerk) == %{"_pinned_act_put_off" => false}
      assert PageHeader.record_id(visit) == visit.id
    end
  end

  describe "the prompt" do
    test "is filled for the generic action's fields, and runs nothing", %{visit: visit} do
      assert {:ok, messages} = call(PinnedUI, "prompt", visit, %{"prompt" => "put_off"})
      assert written(messages, "/prompt/values/put_off") == %{"reason" => ""}
      assert reread(visit).state == :planned
    end
  end

  describe "the act with its values" do
    test "runs the generic action with the chosen record's id, and sends the record again",
         %{visit: visit} do
      assert {:ok, messages} =
               call(PinnedUI, "page_action", visit, %{"values" => %{"reason" => "Tenant away"}})

      visit = reread(visit)
      assert {visit.state, visit.dismiss_reason} == {:dismissed, "Put off: Tenant away"}
      assert written(messages, "/detail/visit")["_pinned_act_put_off"] == false
      assert Messages.feedback(messages)["kind"] == "success"
      assert Messages.feedback(messages)["message"] == "Put off: done."
    end

    test "cannot be pointed at another record through its values", %{visit: visit} do
      other = Ash.create!(ServiceVisit, %{name: "Roof survey"}, authorize?: false)
      values = %{"reason" => "Tenant away", "record_id" => other.id}

      assert {:ok, _messages} =
               call(PinnedUI, "page_action", visit, %{"values" => values})

      assert reread(visit).state == :dismissed
      assert reread(other).state == :planned
    end

    test "with a value the action refuses keeps the prompt, with the error on its field",
         %{visit: visit} do
      assert {:error, messages} =
               call(PinnedUI, "page_action", visit, %{"values" => %{"reason" => "no"}})

      assert is_binary(written(messages, "/errors/reason"))
      assert Messages.feedback(messages)["kind"] == "error"
      assert reread(visit).state == :planned
    end

    test "is refused to a person its policies do not let run it", %{visit: visit} do
      assert {:error, _messages} =
               call(PinnedUI, "page_action", visit, %{"values" => %{"reason" => "Tenant away"}},
                 actor: @clerk
               )

      assert reread(visit).state == :planned
    end

    test "is refused where it is not offered, whatever the values", %{visit: visit} do
      Ash.update!(visit, %{state: :dismissed}, authorize?: false)

      assert {:error, _messages} =
               call(PinnedUI, "page_action", visit, %{"values" => %{"reason" => "Tenant away"}})

      assert reread(visit).dismiss_reason == nil
    end

    test "of the page header runs as the pinned one does", %{visit: visit} do
      assert {:ok, _messages} =
               call(HeaderUI, "page_action", visit, %{"values" => %{"reason" => "Tenant away"}})

      assert reread(visit).dismiss_reason == "Put off: Tenant away"
    end
  end

  describe "what does not compile" do
    test "a generic action that takes no record_id" do
      assert output(:remind) =~
               ":remind is a generic action of AshA2ui.Test.ServiceVisit that takes no `record_id`"
    end

    test "an action that is neither an update nor a generic action" do
      assert output(:read) =~
               ":read is not an update action of AshA2ui.Test.ServiceVisit, nor a generic action"
    end
  end

  # A surface whose pinned act runs `run` on a visit.
  defp output(run) do
    module = "AshA2ui.ActGenericActionTest.Refused#{System.unique_integer([:positive])}"

    capture_io(:stderr, fn ->
      Code.compile_string("""
      defmodule #{module} do
        @moduledoc false
        use AshA2ui.Standalone

        a2ui do
          for_resource AshA2ui.Test.ServiceVisit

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

            act :go do
              run #{inspect(run)}
            end
          end
        end
      end
      """)
    end)
  end
end
