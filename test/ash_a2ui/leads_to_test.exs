defmodule AshA2ui.LeadsToTest do
  @moduledoc """
  A link of the page header or of the pinned acts that `leads_to` an action
  (admin catalog 3.102): it is offered as a button that runs the action would
  be, and while the action's `AshA2ui.Refusal` rule gives a reason it carries
  that rule's key, so the page draws it as not available with the reasons as
  its tooltip.
  """

  # Not async: the catalog is application config.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Ash.DataLayer.Ets
  alias AshA2ui.Info
  alias AshA2ui.Test.{LinkedParcelsUI, Parcel, SchemaHelper}

  @manager %{id: "m1", role: :manager}
  @visitor %{id: "v1", role: :visitor}

  setup do
    Application.put_env(:ash_a2ui, :catalog, :admin_v1)
    Application.put_env(:ash, :disable_async?, true)

    on_exit(fn ->
      Application.delete_env(:ash, :disable_async?)
      Application.put_env(:ash_a2ui, :catalog, :basic)
      Ets.stop(Parcel)
    end)
  end

  defp parcel(says, attrs \\ %{}) do
    Ash.create!(Parcel, Map.merge(%{name: "/parcels/#{says}", says: says}, attrs),
      authorize?: false
    )
  end

  defp surface(parcel, opts \\ []) do
    selected = %{"parcel" => %{"search" => "", "value" => parcel.id}}
    opts = Keyword.merge([actor: @manager, context_state: selected], opts)

    [%{"createSurface" => surface} = message] = Info.build_surface(LinkedParcelsUI, opts)
    SchemaHelper.assert_valid_agent_message(message, catalogs: SchemaHelper.admin_catalogs())
    surface
  end

  defp chosen(parcel, opts \\ []), do: surface(parcel, opts)["dataModel"]["detail"]["parcel"]

  defp component(surface, kind),
    do: Enum.find(surface["components"], &(&1["component"] == kind))

  defp header_links(surface), do: component(surface, "entityPage")["header"]["actions"]
  defp bar_links(surface), do: component(surface, "pinnedActs")["actions"]
  defp named(links, name), do: Enum.find(links, &(&1["name"] == name))

  @refusal %{
    "path" => "_refused_release",
    "label" => "Not available now:",
    "unknown" => "Whether this can be done now is not known."
  }

  test "a link that leads to an action carries where the record says whether it is offered, and why it is refused" do
    surface = surface(parcel(:clear))

    assert named(header_links(surface), "release_page") == %{
             "name" => "release_page",
             "label" => "Release",
             "variant" => "primary",
             "href" => "name",
             "visible" => "_header_action_release_page",
             "refusal" => @refusal
           }

    assert %{"visible" => "_pinned_act_release_page", "refusal" => @refusal, "href" => "name"} =
             named(bar_links(surface), "release_page")

    # It is a link: it sends nothing, and asks nothing first.
    for link <- [
          named(header_links(surface), "release_page"),
          named(bar_links(surface), "release_page")
        ] do
      refute Map.has_key?(link, "action")
      refute Map.has_key?(link, "effects")
      refute Map.has_key?(link, "prompt")
    end
  end

  test "a link that leads to no action is as it was" do
    assert named(header_links(surface(parcel(:clear))), "about") == %{
             "name" => "about",
             "label" => "About",
             "variant" => "secondary",
             "href" => "name"
           }
  end

  test "the record says what refuses the action, and nothing for an empty list" do
    blocked = chosen(parcel(:blocked))

    assert blocked["_refused_release"] == [
             "The fee is not paid.",
             "The delivery is not confirmed."
           ]

    assert blocked["_header_action_release_page"] == true
    assert blocked["_pinned_act_release_page"] == true

    assert chosen(parcel(:clear))["_refused_release"] == []
  end

  test "policies still decide who sees it, and so do its action's conditions" do
    # A visitor may not release a parcel: the link is not offered to them, refused or not.
    for says <- [:clear, :blocked] do
      record = chosen(parcel(says), actor: @visitor)
      assert record["_header_action_release_page"] == false
      assert record["_pinned_act_release_page"] == false
    end

    # The action's `visible_when held: true`: a released parcel is not released again.
    record = chosen(parcel(:clear, %{released: true}))
    assert record["_header_action_release_page"] == false
    assert record["_pinned_act_release_page"] == false
  end

  test "a surface that is read and not acted on keeps the links that lead to no action" do
    surface = surface(parcel(:blocked), as_of: DateTime.utc_now())
    assert Enum.map(header_links(surface), & &1["name"]) == ["about"]
    refute component(surface, "pinnedActs")
    refute Map.has_key?(surface["dataModel"]["detail"]["parcel"], "_refused_release")
  end

  describe "what does not compile" do
    test "a link that leads to an action that is not about its record" do
      assert output("header_action :a do\n href :name\n leads_to :read\n end") =~
               ":read is not an update action of AshA2ui.Test.ParcelBox"
    end

    test "leads_to beside run" do
      assert output("header_action :a do\n run :fine\n href :name\n leads_to :fine\n end") =~
               "declares both `run` and `href`"

      assert output("header_action :a do\n run :fine\n leads_to :fine\n end") =~
               "declares `leads_to` with `run`"
    end

    test "leads_to without a link" do
      assert output("header_action :a do\n leads_to :fine\n end") =~
               "needs `run` (an action) or `href` (a link)"
    end

    test "a link that leads to an action whose rule the surface can follow compiles" do
      assert output("header_action :a do\n href :name\n leads_to :fine\n end") == ""
    end
  end

  defp output(header) do
    module = "AshA2ui.LeadsToTest.Linked#{System.unique_integer([:positive])}"

    capture_io(:stderr, fn ->
      Code.compile_string("""
      defmodule #{module} do
        @moduledoc false
        use AshA2ui.Standalone

        a2ui do
          for_resource AshA2ui.Test.ParcelBox

          context :box do
            resource AshA2ui.Test.ParcelBox
            picker false
          end

          page_header do
            context :box
            title :name
            #{header}
          end

          component :table do
            fields [:name]
          end
        end
      end
      """)
    end)
  end
end
