defmodule AshA2ui.ActInputsTest.SignUI do
  @moduledoc "Fixture surface whose act sends what the page showed of its record (`inputs`)."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Dossier
    surface_id "dossier_sign"

    context :dossier do
      resource AshA2ui.Test.Dossier
      option_label :name
      picker false
    end

    page_header do
      context :dossier
      title :name

      header_action :sign_here do
        label "Sign it here"
        run :sign
        inputs shown_as: :shown_as
      end
    end

    pinned_acts do
      context :dossier
      label :name

      act :sign do
        run :sign
        inputs shown_as: :shown_as
        variant :primary
      end
    end

    component :detail, :facts do
      context :dossier
      fields [:owner]
    end
  end
end

defmodule AshA2ui.ActInputsTest do
  # The surface's catalog is application config.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Ash.DataLayer.Ets
  alias AshA2ui.ActInputsTest.SignUI
  alias AshA2ui.{ActionHandler, Info}
  alias AshA2ui.Test.{Dossier, Messages, SchemaHelper}

  @person %{id: "p1", role: :clerk}

  setup do
    Application.put_env(:ash_a2ui, :catalog, :admin_v1)

    on_exit(fn ->
      Application.put_env(:ash_a2ui, :catalog, :basic)
      Ets.stop(Dossier)
    end)

    dossier = Ash.create!(Dossier, %{name: "Harbour lease", owner: "Ana"}, authorize?: false)
    %{dossier: dossier}
  end

  defp surface(dossier) do
    opts = [
      actor: @person,
      context_state: %{"dossier" => %{"search" => "", "value" => dossier.id}}
    ]

    [%{"createSurface" => surface} = message] = Info.build_surface(SignUI, opts)
    SchemaHelper.assert_valid_agent_message(message, catalogs: SchemaHelper.admin_catalogs())
    {Map.new(surface["components"], &{&1["id"], &1}), surface["dataModel"]}
  end

  defp press(dossier, name, place, more) do
    context =
      Map.merge(
        %{
          "action" => name,
          "recordId" => dossier.id,
          "contexts" => %{"dossier" => %{"value" => dossier.id, "label" => dossier.name}}
        },
        Map.merge(place, more)
      )

    ActionHandler.handle(SignUI, Messages.call("page_action", "dossier_sign", context),
      actor: @person
    )
  end

  defp pinned(dossier, more), do: press(dossier, "sign", %{"place" => "pinned_acts"}, more)

  defp state(dossier), do: Ash.get!(Dossier, dossier.id, authorize?: false).state

  defp words(messages), do: inspect(messages)

  describe "an act with inputs" do
    test "binds each to the record's field, which the page reads", %{dossier: dossier} do
      {components, model} = surface(dossier)

      [act] = components["pinned_acts"]["actions"]

      assert act["action"]["context"]["inputs"] == %{
               "shown_as" => %{"@path" => "/detail/dossier/shown_as"}
             }

      [button] = components["root"]["header"]["actions"]

      assert button["action"]["context"]["inputs"] == %{
               "shown_as" => %{"@path" => "/detail/dossier/shown_as"}
             }

      assert model["detail"]["dossier"]["shown_as"] == "Harbour lease / Ana"
    end

    test "is offered though its argument is required", %{dossier: dossier} do
      {_components, model} = surface(dossier)
      assert model["detail"]["dossier"]["_pinned_act_sign"] == true
      assert model["detail"]["dossier"]["_header_action_sign_here"] == true
    end

    test "runs with what the page showed", %{dossier: dossier} do
      assert {:ok, _messages} =
               pinned(dossier, %{"inputs" => %{"shown_as" => "Harbour lease / Ana"}})

      assert state(dossier) == :closed
    end

    test "runs from the header too", %{dossier: dossier} do
      assert {:ok, _messages} =
               press(dossier, "sign_here", %{}, %{
                 "inputs" => %{"shown_as" => "Harbour lease / Ana"}
               })

      assert state(dossier) == :closed
    end

    test "is refused in the action's words when the record changed since it was shown",
         %{dossier: dossier} do
      {_components, model} = surface(dossier)
      shown = model["detail"]["dossier"]["shown_as"]
      Ash.update!(dossier, %{owner: "Ben"}, authorize?: false)

      assert {:error, messages} = pinned(dossier, %{"inputs" => %{"shown_as" => shown}})
      assert words(messages) =~ "the dossier changed since it was shown"
      assert state(dossier) == :open
    end

    test "says a refusal of what it sent without a field label: the page shows no such field",
         %{dossier: dossier} do
      {_components, model} = surface(dossier)
      shown = model["detail"]["dossier"]["shown_as"]
      Ash.update!(dossier, %{owner: "Ben"}, authorize?: false)

      assert {:error, messages} = pinned(dossier, %{"inputs" => %{"shown_as" => shown}})
      assert words(messages) =~ ~s("the dossier changed since it was shown")
      refute words(messages) =~ "Shown as:"
    end

    test "sends nothing the client did not send, and the action decides", %{dossier: dossier} do
      assert {:error, _messages} = pinned(dossier, %{})
      assert {:error, _messages} = pinned(dossier, %{"inputs" => "Harbour lease / Ana"})
      assert state(dossier) == :open
    end

    test "sends only the arguments it declares", %{dossier: dossier} do
      inputs = %{"shown_as" => "Harbour lease / Ana", "state" => "open", "name" => "Other"}
      assert {:ok, _messages} = pinned(dossier, %{"inputs" => inputs})

      signed = Ash.get!(Dossier, dossier.id, authorize?: false)
      assert {signed.state, signed.name} == {:closed, "Harbour lease"}
    end
  end

  describe "what does not compile" do
    for {name, act, message} <- [
          {"inputs on a link", "label \"File\"\n href :file_url\n inputs shown_as: :shown_as",
           "declares `inputs` without `run`"},
          {"an argument the action does not take", "run :close\n inputs shown_as: :shown_as",
           ":shown_as is neither an argument of :close"},
          {"an unknown field", "run :sign\n inputs shown_as: :nope",
           ":nope is not a public attribute"}
        ] do
      test name do
        assert output(unquote(act)) =~ unquote(message)
      end
    end
  end

  defp output(act) do
    module = "AshA2ui.ActInputsTest.Refused#{System.unique_integer([:positive])}"

    capture_io(:stderr, fn ->
      Code.compile_string("""
      defmodule #{module} do
        @moduledoc false
        use AshA2ui.Standalone

        a2ui do
          for_resource AshA2ui.Test.Dossier

          context :dossier do
            resource AshA2ui.Test.Dossier
            picker false
          end

          pinned_acts do
            context :dossier
            label :name

            act :sign do
              #{act}
            end
          end

          component :detail, :facts do
            context :dossier
            fields [:owner]
          end
        end
      end
      """)
    end)
  rescue
    error -> Exception.message(error)
  end
end
