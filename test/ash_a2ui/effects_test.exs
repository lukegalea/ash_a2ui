defmodule AshA2ui.EffectsTest do
  @moduledoc """
  What an act will do, before it is confirmed (`AshA2ui.Effects`, admin catalog 3.75): read for the
  one record when a button asks, and nothing but an empty list reads as "nothing more".
  """

  # Not async: the catalog is application config.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO
  import ExUnit.CaptureLog

  alias Ash.DataLayer.Ets
  alias AshA2ui.{ActionHandler, Info, Manifest}
  alias AshA2ui.Test.{Messages, Parcel, ParcelsUI, SchemaHelper}

  @manager %{id: "m1", role: :manager}
  @clerk %{id: "c1", role: :clerk}

  @unknown "What this does is not known. It can have effects that are not shown here."
  @hidden "What this does depends on something that you do not have access to. It can have effects that are not shown here."

  setup do
    Application.put_env(:ash_a2ui, :catalog, :admin_v1)

    # Ash computes in linked tasks, and one that is left when another raises takes the test with it.
    Application.put_env(:ash, :disable_async?, true)

    on_exit(fn ->
      Application.delete_env(:ash, :disable_async?)
      Application.put_env(:ash_a2ui, :catalog, :basic)
      Ets.stop(Parcel)
    end)
  end

  defp parcel(name), do: Ash.create!(Parcel, %{name: name, says: :clear}, authorize?: false)

  defp ask(of, context, opts \\ []) do
    call = Messages.call("act_effects", "parcels", Map.put(context, "of", of))
    ActionHandler.handle(ParcelsUI, call, Keyword.merge([actor: @manager], opts))
  end

  defp answer(of, context, opts \\ []) do
    assert {:ok, [%{"agentFunctionResponse" => %{"value" => value}} = message]} =
             ask(of, context, opts)

    SchemaHelper.assert_valid_agent_message(message, catalogs: SchemaHelper.admin_catalogs())
    value
  end

  defp row(parcel, action \\ "release", opts \\ []),
    do: answer("invoke", %{"action" => action, "recordId" => parcel.id}, opts)

  defp not_known(why), do: %{"known" => false, "why" => why}

  describe "what the dialog is told" do
    test "is the same for a row, the header and the bar, and changes nothing" do
      parcel = parcel("plain")

      told = %{
        "known" => true,
        "effects" => ["The carrier is told by mail.", "It cannot be changed."]
      }

      assert row(parcel) == told

      page = %{
        "action" => "release",
        "recordId" => parcel.id,
        "contexts" => %{"parcel" => %{"value" => parcel.id}}
      }

      assert answer("page_action", page) == told
      assert answer("page_action", Map.put(page, "place", "pinned_acts")) == told
      refute Ash.get!(Parcel, parcel.id, authorize?: false).released
    end

    test "is that there is nothing more for an empty list, and for nothing else" do
      assert row(parcel("nothing")) == %{"known" => true, "effects" => []}

      for name <- ~w(missing fails),
          do: assert(row(parcel(name)) == not_known(@unknown), name)

      log =
        capture_log(fn -> assert row(parcel("raises")) == not_known(@unknown) end)

      assert log =~ "the preview :release_effects raised"
      refute log =~ "the register"
    end

    test "counts what is withheld and what could not be read" do
      assert row(parcel("partly")) == %{
               "known" => true,
               "effects" => [
                 "The carrier is told by mail.",
                 "2 effects are withheld. You do not have access to them.",
                 "2 effects could not be read."
               ]
             }
    end

    test "is read as the reader, and keeps what they may not see to itself" do
      assert row(parcel("reader"), "release", actor: @clerk)["effects"] == ["c1 signs it."]

      parcel = parcel("stamped")
      assert row(parcel, "recall")["effects"] == ["The stamp is void."]
      assert row(parcel, "recall", actor: @clerk) == not_known(@hidden)
    end

    test "is that it is not known for a record that is gone, or on which the act is not offered" do
      gone = %{"action" => "release", "recordId" => Ash.UUID.generate()}
      assert answer("invoke", gone) == not_known(@unknown)
      assert answer("page_action", gone) == not_known(@unknown)

      released = Ash.update!(parcel("plain"), %{released: true}, authorize?: false)
      assert row(released) == not_known(@unknown)
      assert row(released, "destroy")["known"]
    end

    test "is refused for an action without a preview, and for one that is none of the page's" do
      id = parcel("plain").id

      for {of, context, why} <- [
            {"invoke", %{"action" => "rename", "recordId" => id}, "declares no effects"},
            {"page_action", %{"action" => "touch", "recordId" => id}, "declares no effects"},
            {"invoke", %{"action" => "update", "recordId" => id}, "not allowed"},
            {"page_action", %{"action" => "recall", "recordId" => id}, "not allowed"},
            {"page_action", %{"action" => "release"}, "recordId"},
            {"submit_form", %{"action" => "release", "recordId" => id}, "Malformed act_effects"}
          ] do
        assert {:error, messages} = ask(of, context)
        assert Messages.feedback(messages)["message"] =~ why
      end
    end

    test "is refused on a page that shows an earlier moment" do
      assert {:error, messages} =
               ask("invoke", %{"action" => "release", "recordId" => parcel("plain").id},
                 as_of: ~U[2020-01-01 00:00:00Z]
               )

      assert Messages.feedback(messages)["code"] == "READ_ONLY_AS_OF"
    end
  end

  describe "a surface" do
    defp buttons(parcel) do
      selected = %{"parcel" => %{"search" => "", "value" => parcel.id}}
      opts = [actor: @manager, context_state: selected]
      [%{"createSurface" => surface} = message] = Info.build_surface(ParcelsUI, opts)
      SchemaHelper.assert_valid_agent_message(message, catalogs: SchemaHelper.admin_catalogs())

      named = fn kind ->
        Enum.find(surface["components"], &(&1["component"] == kind))
      end

      rows = Map.new(named.("dataGrid")["rowActions"], &{&1["context"]["action"], &1})
      acts = &Map.new(&1, fn act -> {act["name"], act} end)

      {rows, acts.(named.("entityPage")["header"]["actions"]),
       acts.(named.("pinnedActs")["actions"]), surface}
    end

    test "has the dialog's words on each button of the action, and on no other" do
      {rows, header, pinned, surface} = buttons(parcel("plain"))

      words = %{
        "title" => "Release this record?",
        "cancelLabel" => "Cancel",
        "label" => "What this does:",
        "reading" => "Reading what this does…",
        "none" => "Nothing besides the act itself.",
        "unknown" => @unknown
      }

      for buttons <- [rows, header, pinned], do: assert(buttons["release"]["effects"] == words)
      for button <- [rows["rename"], header["touch"]], do: refute(Map.has_key?(button, "effects"))

      # A destroy still says that it cannot be undone.
      assert %{"destructive" => true, "confirmBody" => "This action cannot be undone."} =
               rows["destroy"]

      # It is read when a button asks, and not with the rows.
      refute inspect(surface["dataModel"]) =~ "carrier"
    end

    test "says in its manifest which buttons ask" do
      manifest = Manifest.for_surface(ParcelsUI)
      rows = Map.new(manifest.row_actions, &{&1.ash_action, &1})

      assert %{confirm: :effects, confirm_label: "Release"} = rows.release
      assert %{confirm: :destructive} = rows.destroy
      assert %{confirm: nil} = rows.rename

      header = Map.new(manifest.page_header.actions, &{&1.name, &1})
      assert %{confirm: :effects, confirm_label: "Release"} = header.release
      refute Map.has_key?(header.touch, :confirm)
    end
  end

  describe "a declaration is refused" do
    defp refusal_of(body) do
      code = """
      defmodule AshA2ui.Test.EffectsUI#{System.unique_integer([:positive])} do
        use AshA2ui.Standalone

        a2ui do
          for_resource AshA2ui.Test.ParcelBox
          surface_id "boxes"

          #{body}
        end
      end
      """

      capture_io(:stderr, fn ->
        try do
          Code.compile_string(code)
        rescue
          error -> IO.puts(:stderr, Exception.message(error))
        end
      end)
    end

    defp table(actions, declared) do
      "component :table do\nfields [:name]\nrow_actions #{inspect(actions)}\nend\n" <> declared
    end

    test "where no button asks, with a prompt, and for what is no calculation" do
      assert refusal_of(table([], "action :fine do\neffects :name_reasons\nend")) =~
               "no button that asks runs it"

      assert refusal_of(
               table(
                 [:update],
                 "action :update do\neffects :name_reasons\nprompt_fields [:name]\nend"
               )
             ) =~ "The prompt is the action's confirmation"

      assert refusal_of(table([:fine], "action :fine do\neffects :name\nend")) =~
               "which is not a calculation of the resource"
    end

    test "where it would tell of a hidden field of another record" do
      refused = refusal_of(table([:fine], "action :fine do\neffects :fee_reasons\nend"))
      assert refused =~ "which is computed from :fee of AshA2ui.Test.Parcel"
      assert refused =~ "Put a field policy on :fee_reasons"
    end

    test "and not otherwise" do
      refute refusal_of(table([:fine], "action :fine do\neffects :name_reasons\nend")) =~
               "effects"
    end
  end
end
