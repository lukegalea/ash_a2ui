defmodule AshA2ui.PinnedActsTest.DossierUI do
  @moduledoc "Fixture surface whose acts stay in view at the bottom of the page (admin catalog 3.73)."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Dossier
    surface_id "dossier_acts"

    context :dossier do
      resource AshA2ui.Test.Dossier
      option_label :owner
      picker false
    end

    pinned_acts do
      context :dossier
      label :name
      none "Choose a dossier first."

      act :open_file do
        label "Open its file"
        href :file_url
      end

      act :finish do
        run :close
        visible :open?
        variant :primary
      end
    end

    component :detail, :facts do
      section "Facts"
      context :dossier
      fields [:owner]
    end

    action :close do
      label "Close"
    end
  end
end

defmodule AshA2ui.PinnedActsTest.PlainUI do
  @moduledoc "The same without words of its own for a page on which nothing is chosen."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Dossier
    surface_id "dossier_acts_plain"

    context :dossier do
      resource AshA2ui.Test.Dossier
      option_label :name
      picker false
    end

    pinned_acts do
      context :dossier
      label :name

      act :finish do
        run :close
      end
    end

    component :detail, :facts do
      context :dossier
      fields [:owner]
    end
  end
end

defmodule AshA2ui.PinnedActsTest.HiddenUI do
  @moduledoc "A bar whose name a field policy hides from all but an administrator."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.SecureLease
    surface_id "lease_acts"

    context :lease do
      resource AshA2ui.Test.SecureLease
      option_label :name
      picker false
    end

    pinned_acts do
      context :lease
      label :rate

      act :change do
        run :update
      end
    end

    component :detail, :facts do
      context :lease
      fields [:name]
    end
  end
end

defmodule AshA2ui.PinnedActsTest.ReopenUI do
  @moduledoc "An act that its action's `visible_when` offers on a closed dossier only."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Dossier
    surface_id "dossier_acts_reopen"

    context :dossier do
      resource AshA2ui.Test.Dossier
      option_label :name
      picker false
    end

    pinned_acts do
      context :dossier
      label :name

      act :reopen do
        run :reopen
      end
    end

    component :detail, :facts do
      context :dossier
      fields [:owner]
    end

    action :reopen do
      visible_when state: :closed
    end
  end
end

defmodule AshA2ui.PinnedActsTest do
  @moduledoc """
  The acts of a page that stay in view (`pinned_acts`, admin catalog 3.73):
  what is sent, when an act is offered, that it is checked again when it is
  pressed, and what does not compile.
  """

  # Not async: capture_io(:stderr) captures a global device, and the catalog
  # is application config.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Ash.DataLayer.Ets
  alias AshA2ui.{ActionHandler, Info, Manifest}
  alias AshA2ui.Gettext.Metadata
  alias AshA2ui.PinnedActsTest.{DossierUI, HiddenUI, PlainUI, ReopenUI}
  alias AshA2ui.Test.{Dossier, Messages, SchemaHelper, SecureLease}

  @manager %{id: "m1", role: :manager}
  @clerk %{id: "c1", role: :clerk}

  setup do
    Application.put_env(:ash_a2ui, :catalog, :admin_v1)

    on_exit(fn ->
      Application.put_env(:ash_a2ui, :catalog, :basic)
      Ets.stop(Dossier)
    end)

    dossier =
      Ash.create!(Dossier, %{name: "Harbour lease", owner: "Ana", file_url: "/files/7"},
        authorize?: false
      )

    %{dossier: dossier}
  end

  defp surface(ui, dossier, opts \\ []) do
    selected = if dossier, do: %{"dossier" => %{"search" => "", "value" => dossier.id}}, else: %{}
    opts = Keyword.merge([actor: @manager, context_state: selected], opts)

    [%{"createSurface" => surface} = message] = Info.build_surface(ui, opts)
    SchemaHelper.assert_valid_agent_message(message, catalogs: SchemaHelper.admin_catalogs())
    {Map.new(surface["components"], &{&1["id"], &1}), surface["dataModel"]}
  end

  defp press(dossier, name, context \\ %{}, opts \\ []) do
    context =
      Map.merge(
        %{
          "action" => name,
          "place" => "pinned_acts",
          "recordId" => dossier.id,
          "contexts" => %{"dossier" => %{"value" => dossier.id, "label" => dossier.name}}
        },
        context
      )

    ActionHandler.handle(
      DossierUI,
      Messages.call("page_action", "dossier_acts", context),
      Keyword.merge([actor: @manager], opts)
    )
  end

  defp state(dossier), do: Ash.get!(Dossier, dossier.id, authorize?: false).state

  describe "the bar" do
    test "is the page's, with the record, its name and its acts", %{dossier: dossier} do
      {components, _model} = surface(DossierUI, dossier)

      assert components["root"]["pinned"] == "pinned_acts"
      refute "pinned_acts" in components["root"]["children"]

      assert components["pinned_acts"] == %{
               "id" => "pinned_acts",
               "component" => "pinnedActs",
               "record" => %{"@path" => "/detail/dossier"},
               "chosen" => %{"@path" => "/context/dossier/value"},
               "label" => "name",
               "actions" => [
                 %{
                   "name" => "open_file",
                   "label" => "Open its file",
                   "variant" => "secondary",
                   "href" => "file_url"
                 },
                 %{
                   "name" => "finish",
                   "label" => "Close",
                   "variant" => "primary",
                   "visible" => "_pinned_act_finish",
                   "action" => %{
                     "label" => "Close",
                     "action" => "page_action",
                     "context" => %{
                       "action" => "finish",
                       "place" => "pinned_acts",
                       "recordId" => %{"@path" => "/detail/dossier/id"},
                       "contexts" => %{"@path" => "/context"}
                     }
                   }
                 }
               ],
               "strings" => %{
                 "name" => "Acts",
                 "on" => "Acts on %{record}",
                 "idle" => "No act is offered on %{record}",
                 "unnamed" => "Acts on the chosen record. Its name is not known.",
                 "none" => "Choose a dossier first.",
                 "unread" => "What is chosen could not be read."
               }
             }
    end

    test "has the fields it reads, which no component shows", %{dossier: dossier} do
      {_components, model} = surface(DossierUI, dossier)
      record = model["detail"]["dossier"]

      assert {record["id"], record["name"], record["file_url"]} ==
               {dossier.id, "Harbour lease", "/files/7"}

      assert record["_pinned_act_finish"] == true
      assert model["context"]["dossier"]["value"] == dossier.id
    end

    test "offers an act to the person who may run it, while its field holds", %{dossier: dossier} do
      {_components, model} = surface(DossierUI, dossier, actor: @clerk)
      assert model["detail"]["dossier"]["_pinned_act_finish"] == false

      closed = Ash.update!(dossier, %{state: :closed}, authorize?: false)
      {_components, model} = surface(DossierUI, closed)
      assert model["detail"]["dossier"]["_pinned_act_finish"] == false
    end

    test "offers an act while its action's visible_when holds on the record",
         %{dossier: dossier} do
      {_components, model} = surface(ReopenUI, dossier)
      assert model["detail"]["dossier"]["_pinned_act_reopen"] == false

      closed = Ash.update!(dossier, %{state: :closed}, authorize?: false)
      {_components, model} = surface(ReopenUI, closed)
      assert model["detail"]["dossier"]["_pinned_act_reopen"] == true
    end

    test "knows that a name is hidden, and does not send it" do
      lease =
        Ash.create!(SecureLease, %{name: "Quay", rate: Decimal.new(4711)}, authorize?: false)

      on_exit(fn -> Ets.stop(SecureLease) end)
      state = %{"lease" => %{"search" => "", "value" => lease.id}}

      {_components, model} = surface(HiddenUI, nil, context_state: state)
      record = model["detail"]["lease"]
      assert is_binary(record["_masked"]["rate"])
      refute inspect(model) =~ "4711"

      {_components, model} =
        surface(HiddenUI, nil, context_state: state, actor: %{id: "a", role: :admin})

      refute Map.has_key?(model["detail"]["lease"], "_masked")
    end

    test "has the library's words when nothing is chosen and the surface has none" do
      {components, model} = surface(PlainUI, nil)
      assert components["pinned_acts"]["strings"]["none"] == "Nothing is chosen."
      assert model["context"]["dossier"]["value"] in [nil, ""]
    end

    test "has no act that runs something on a surface pinned to an instant", %{dossier: dossier} do
      {components, model} = surface(DossierUI, dossier, as_of: DateTime.utc_now())

      assert Enum.map(components["pinned_acts"]["actions"], & &1["name"]) == ["open_file"]
      refute Map.has_key?(model["detail"]["dossier"], "_pinned_act_finish")

      {components, _model} = surface(PlainUI, dossier, as_of: DateTime.utc_now())
      refute Map.has_key?(components, "pinned_acts")
      refute Map.has_key?(components["root"], "pinned")
    end

    test "is not in the basic catalog", %{dossier: dossier} do
      Application.put_env(:ash_a2ui, :catalog, :basic)
      [%{"createSurface" => surface}] = Info.build_surface(DossierUI, actor: @manager)
      refute Enum.any?(surface["components"], &(&1["id"] == "pinned_acts"))
      refute Map.has_key?(Manifest.for_surface(DossierUI, catalog: :basic), :pinned_acts)
      assert dossier.name == "Harbour lease"
    end

    test "is in the manifest, and its words in the metadata template" do
      bar = Manifest.for_surface(DossierUI, catalog: :admin_v1).pinned_acts
      assert %{context: :dossier, label_field: :name, primary_action: :finish} = bar

      assert Enum.map(bar.actions, & &1.selector) == [
               ~s([data-a2ui-pinned-acts] [data-a2ui-action="open_file"]),
               ~s([data-a2ui-pinned-acts] [data-a2ui-action="finish"])
             ]

      keys = DossierUI |> Metadata.surface_messages() |> Enum.map(&elem(&1, 1))
      assert "Choose a dossier first." in keys
      assert "Open its file" in keys
    end
  end

  describe "an act that is pressed" do
    test "is run on the record, which is sent again", %{dossier: dossier} do
      assert {:ok, messages} = press(dossier, "finish")
      assert state(dossier) == :closed

      record =
        Enum.find_value(messages, fn
          %{"updateDataModel" => %{"path" => "/detail/dossier", "value" => value}} -> value
          _other -> nil
        end)

      assert record["_pinned_act_finish"] == false
      assert record["name"] == "Harbour lease"
    end

    test "is refused where it is not offered, and changes nothing", %{dossier: dossier} do
      assert {:error, messages} = press(dossier, "finish", %{}, actor: @clerk)
      assert Messages.response(messages)["error"]
      assert {:error, _messages} = press(dossier, "open_file")
      assert {:error, _messages} = press(dossier, "close")

      # Its name is its own: the page header of this surface, of which there is none, has no such button.
      assert {:error, _messages} = press(dossier, "finish", %{"place" => nil})
      assert {:error, _messages} = press(dossier, "finish", %{}, as_of: DateTime.utc_now())
      assert state(dossier) == :open
    end
  end

  describe "what does not compile" do
    for {name, bar, message} <- [
          {"an unknown context",
           "context :other\n label :name\n act :finish do\n run :close\n end",
           "pinned_acts reads undeclared context :other"},
          {"an unknown name",
           "context :dossier\n label :nope\n act :finish do\n run :close\n end",
           ":nope is not a public attribute"},
          {"no act", "context :dossier\n label :name", "pinned_acts has no `act`"},
          {"an act that does nothing", "context :dossier\n label :name\n act :finish do\n end",
           "act :finish needs `run`"},
          {"an unknown action",
           "context :dossier\n label :name\n act :finish do\n run :nope\n end",
           ":nope is not an update action"}
        ] do
      test name do
        assert output("pinned_acts do\n#{unquote(bar)}\nend") =~ unquote(message)
      end
    end

    test "two bars" do
      bar =
        "pinned_acts do\n context :dossier\n label :name\n act :a do\n run :close\n end\n end\n"

      assert output(bar <> bar) =~ "at most once"
    end
  end

  defp output(body) do
    module = "AshA2ui.PinnedActsTest.Refused#{System.unique_integer([:positive])}"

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

          component :detail, :facts do
            context :dossier
            fields [:name]
          end

          #{body}
        end
      end
      """)
    end)
  end
end
