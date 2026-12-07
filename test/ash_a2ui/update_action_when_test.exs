defmodule AshA2ui.UpdateActionWhenTest do
  @moduledoc """
  Admin catalog 3.11, `update_action_when`: a detail card whose records save
  through different update actions. A record on which a pair's field holds
  offers editing whatever `visible` says and saves through that pair's
  action; only the editable fields that action accepts open as inputs on it,
  and a save naming another is refused.
  """

  # Not async: the catalog is application config.
  use ExUnit.Case, async: false

  alias Ash.DataLayer.Ets
  alias AshA2ui.ActionHandler
  alias AshA2ui.Test.{Listing, ListingEditUI, Messages, SchemaHelper}

  setup do
    on_exit(fn ->
      Application.put_env(:ash_a2ui, :catalog, :basic)
      Ets.stop(Listing)
    end)

    :ok
  end

  defp listing!(attrs),
    do:
      Ash.create!(Listing, Map.merge(%{title: "Loft", price: 900, summary: "Bright"}, attrs),
        authorize?: false
      )

  defp contexts(listing), do: %{"listing" => %{"value" => listing.id, "label" => listing.title}}

  defp surface(listing) do
    Application.put_env(:ash_a2ui, :catalog, :admin_v1)

    [%{"createSurface" => surface} = message] =
      AshA2ui.Info.build_surface(ListingEditUI,
        authorize?: false,
        context_state: %{"listing" => %{"search" => "", "value" => listing.id, "label" => "x"}}
      )

    SchemaHelper.assert_valid_agent_message(message, catalogs: SchemaHelper.admin_catalogs())

    {Map.new(surface["components"], &{&1["id"], &1}), surface["dataModel"]["detail"]["listing"]}
  end

  defp save(listing, values) do
    Application.put_env(:ash_a2ui, :catalog, :admin_v1)

    context = %{
      "edits" => %{"facts" => %{"recordId" => listing.id, "values" => values}},
      "choice" => "save",
      "recordId" => listing.id,
      "contexts" => contexts(listing)
    }

    ActionHandler.handle(
      ListingEditUI,
      Messages.call("save_changes", "listing_edit", context),
      authorize?: false
    )
  end

  defp reload(listing), do: Ash.get!(Listing, listing.id, authorize?: false)

  describe "the wire" do
    test "a field every action accepts follows the card; one some do not, its own flag" do
      {components, _detail} = surface(listing!(%{}))

      assert components["detail_facts_field_title"]["editVisible"] ==
               %{"@path" => "/detail/listing/_editable_facts"}

      assert components["detail_facts_field_summary"]["editVisible"] ==
               %{"@path" => "/detail/listing/_editable_facts_summary"}
    end

    test "a record saved through the card's action offers every editable field" do
      {_components, detail} = surface(listing!(%{}))

      assert detail["_editable_facts"] == true
      assert detail["_editable_facts_summary"] == true
      refute Map.has_key?(detail, "_editable_facts_title")
    end

    test "a record a pair's field holds on offers editing, but not the fields its action does not take" do
      {_components, detail} = surface(listing!(%{imported: true}))

      assert detail["_editable_facts"] == true
      assert detail["_editable_facts_summary"] == false
    end

    test "a record neither offers is read-only" do
      {_components, detail} = surface(listing!(%{imported: true, archived: true}))

      assert detail["_editable_facts"] == false
      assert detail["_editable_facts_summary"] == false
    end
  end

  describe "save_changes" do
    test "a record saved through the card's action runs it" do
      listing = listing!(%{})

      assert {:ok, _messages} = save(listing, %{"title" => "Attic", "summary" => "Sunny"})

      saved = reload(listing)
      assert {saved.title, saved.summary} == {"Attic", "Sunny"}
      assert saved.corrected
      refute saved.edited
    end

    test "a record a pair's field holds on runs that pair's action, its values cast against it" do
      listing = listing!(%{imported: true})

      assert {:ok, messages} = save(listing, %{"title" => "Attic", "price" => "950"})

      saved = reload(listing)
      assert {saved.title, saved.price} == {"Attic", 950}
      assert saved.edited
      refute saved.corrected
      assert Messages.feedback(messages)["kind"] == "success"
    end

    test "the pair's action's own validations refuse, and nothing is saved" do
      listing = listing!(%{imported: true})

      assert {:error, messages} = save(listing, %{"price" => "-1"})
      assert reload(listing).price == 900
      assert Messages.feedback(messages)["kind"] == "error"
    end

    test "a field the pair's action does not take is refused on that record, and nothing saved" do
      listing = listing!(%{imported: true})

      assert {:error, messages} = save(listing, %{"title" => "Attic", "summary" => "Sunny"})

      saved = reload(listing)
      assert {saved.title, saved.summary} == {"Loft", "Bright"}
      assert Messages.feedback(messages)["message"] =~ "not editable on this record"
    end

    test "a record neither offers is refused" do
      listing = listing!(%{imported: true, archived: true})

      assert {:error, messages} = save(listing, %{"title" => "Attic"})
      assert reload(listing).title == "Loft"

      assert Messages.feedback(messages)["message"] ==
               "Editing is not available for this record."
    end
  end
end

defmodule AshA2ui.UpdateActionWhenVerifierTest do
  @moduledoc """
  Compile-time failure tests for `update_action_when` in
  `AshA2ui.Verifiers.VerifyEditable`.
  """

  # Not async: capture_io(:stderr) captures a global device.
  use ExUnit.Case

  import ExUnit.CaptureIO

  test "on a table it does not compile cleanly" do
    result =
      capture_io(:stderr, fn ->
        defmodule TableUpdateActionWhen do
          @moduledoc false
          use AshA2ui.Standalone

          a2ui do
            for_resource AshA2ui.Test.Listing

            component :table do
              fields [:title]

              editable do
                fields [:title]
                update_action :correct
                update_action_when(import_editable: :edit)
              end
            end
          end
        end
      end)

    assert result =~ ~r/cannot declare update_action_when/
  end

  test "a field the record does not have does not compile cleanly" do
    result =
      capture_io(:stderr, fn ->
        defmodule UnknownWhenField do
          @moduledoc false
          use AshA2ui.Standalone

          a2ui do
            for_resource AshA2ui.Test.Listing

            context :listing do
              resource AshA2ui.Test.Listing
              picker false
            end

            component :detail, :facts do
              context :listing
              fields [:title]

              editable do
                fields [:title]
                update_action :correct
                update_action_when(nope: :edit)
              end
            end

            save_bar do
              context :listing
            end
          end
        end
      end)

    assert result =~ ~r/names :nope, which is not an attribute, calculation or aggregate/
  end

  test "an action that is not an update does not compile cleanly" do
    result =
      capture_io(:stderr, fn ->
        defmodule ReadWhenAction do
          @moduledoc false
          use AshA2ui.Standalone

          a2ui do
            for_resource AshA2ui.Test.Listing

            context :listing do
              resource AshA2ui.Test.Listing
              picker false
            end

            component :detail, :facts do
              context :listing
              fields [:title]

              editable do
                fields [:title]
                update_action :correct
                update_action_when(import_editable: :read)
              end
            end

            save_bar do
              context :listing
            end
          end
        end
      end)

    assert result =~ ~r/names :read, which is not an update action/
  end

  test "an action that takes none of the editable fields does not compile cleanly" do
    result =
      capture_io(:stderr, fn ->
        defmodule EditTakesNoField do
          @moduledoc false
          use AshA2ui.Standalone

          a2ui do
            for_resource AshA2ui.Test.Listing

            context :listing do
              resource AshA2ui.Test.Listing
              picker false
            end

            component :detail, :facts do
              context :listing
              fields [:summary]

              editable do
                fields [:summary]
                update_action :correct
                update_action_when(import_editable: :edit)
              end
            end

            save_bar do
              context :listing
            end
          end
        end
      end)

    assert result =~ ~r/accepts none of the editable fields/
  end
end
