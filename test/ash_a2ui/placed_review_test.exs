defmodule AshA2ui.PlacedReviewTest do
  @moduledoc """
  Admin catalog 3.95: the `placed` review state, for a value the
  application wrote into the document rather than read from it. It cites
  its page and boxes like the other states, so its page tag and its region
  link both ways, but nothing waits on it: no save bar or review summary
  counts it.
  """

  use ExUnit.Case, async: true

  alias Ash.DataLayer.Ets
  alias AshA2ui.{DocumentPane, Pairs, Review, SaveBar}
  alias AshA2ui.Test.{Dossier, DossierLine, DossierLinesReviewUI, DossierLinesSaveBarUI}
  alias AshA2ui.Test.{FilledAgreement, FilledAgreementUI, SchemaHelper}

  @fee_box %{page: 2, x: 0.4, y: 0.3, width: 0.2, height: 0.02}
  @placed %{state: :placed, page: 2, boxes: [@fee_box]}

  setup do
    on_exit(fn ->
      for resource <- [FilledAgreement, Dossier, DossierLine], do: Ets.stop(resource)
    end)

    :ok
  end

  defp surface(ui, context, record) do
    ScopedEnv.Test.put_env(:ash_a2ui, :catalog, :admin_v1)

    [%{"createSurface" => surface} = message] =
      AshA2ui.Info.build_surface(ui,
        authorize?: false,
        context_state: %{context => %{"search" => "", "value" => record.id, "label" => "x"}}
      )

    SchemaHelper.assert_valid_agent_message(message, catalogs: SchemaHelper.admin_catalogs())
    {Map.new(surface["components"], &{&1["id"], &1}), surface["dataModel"]["detail"][context]}
  end

  describe "AshA2ui.Review" do
    test "placed is a review state with its own words" do
      assert "placed" in Review.states()

      assert Review.normalize(@placed) == %{
               "state" => "placed",
               "stateLabel" => "Placed in the document",
               "page" => 2,
               "pageLabel" => "p. 2",
               "boxes" => [
                 %{"page" => 2, "x" => 0.4, "y" => 0.3, "width" => 0.2, "height" => 0.02}
               ]
             }

      assert %{"state" => "placed"} = Review.normalize(%{"state" => "placed"})
    end

    test "its words are a library string" do
      assert File.read!("priv/gettext/ash_a2ui.pot") =~ ~s(msgid "Placed in the document")
    end
  end

  describe "a placed field beside its document" do
    setup do
      agreement =
        Ash.create!(
          FilledAgreement,
          %{
            name: "Harbour lease",
            fee: "$14,400",
            name_review: %{
              state: :pending,
              page: 1,
              boxes: [%{page: 1, x: 0.1, y: 0.1, width: 0.3, height: 0.02}]
            },
            fee_review: @placed,
            document: %{url: "/agreements/1/file", name: "agreement.pdf"},
            document_regions: [
              %{
                id: "signature",
                page: 2,
                x: 0.1,
                y: 0.8,
                width: 0.3,
                height: 0.05,
                state: :placed
              }
            ]
          },
          authorize?: false
        )

      %{agreement: agreement}
    end

    test "draws a neutral page tag that links to its region", %{agreement: agreement} do
      {components, record} = surface(FilledAgreementUI, "agreement", agreement)

      # the page tag opens the pane at the field's region, as a cited value's does
      assert record["_review_fee"] == %{
               "state" => "placed",
               "stateLabel" => "Placed in the document",
               "page" => 2,
               "pageLabel" => "p. 2",
               "href" => "#document=fee",
               "boxes" => [
                 %{"page" => 2, "x" => 0.4, "y" => 0.3, "width" => 0.2, "height" => 0.02}
               ]
             }

      # and the region names the field, in the placed state
      regions = record["_document_agreement"]["regions"]
      assert %{"state" => "placed", "label" => "Fee", "page" => 2} = region(regions, "fee")
      assert %{"state" => "pending"} = region(regions, "name")

      fee =
        Enum.find(Map.values(components), fn component ->
          component["component"] == "fieldDisplay" and component["label"] == "Fee"
        end)

      assert fee["review"] == %{"@path" => "/detail/agreement/_review_fee"}

      viewer = components["document_viewer_agreement"]
      assert viewer["strings"]["placed"] == "Placed in the document"
    end

    test "a region no field cites may be placed too", %{agreement: agreement} do
      {_components, record} = surface(FilledAgreementUI, "agreement", agreement)

      assert %{"state" => "placed", "page" => 2} =
               region(record["_document_agreement"]["regions"], "signature")

      assert %{"state" => "placed"} =
               DocumentPane.region(Map.merge(@fee_box, %{id: "seal", state: "placed"}))
    end
  end

  describe "nothing counts a placed value" do
    test "the save bar's waiting states leave it out" do
      refute "placed" in SaveBar.waiting_states()
      refute Pairs.waiting?(%{"review" => Review.normalize(@placed)})
    end

    test "the save bar's rows and the review summary count none of it" do
      dossier =
        Ash.create!(Dossier, %{name: "Harbour lease", name_review: @placed}, authorize?: false)

      for position <- 1..2 do
        Ash.create!(
          DossierLine,
          %{
            dossier_id: dossier.id,
            label: "Line #{position}",
            position: position,
            amount: 10,
            amount_review: @placed,
            period_review: @placed
          },
          authorize?: false
        )
      end

      {_components, bar} = surface(DossierLinesSaveBarUI, "dossier", dossier)
      assert bar[SaveBar.rows_key()] == %{"waiting" => 0, "reviewed" => 0}
      assert bar["_review_name"]["state"] == "placed"

      {_components, summary} = surface(DossierLinesReviewUI, "dossier", dossier)
      assert summary["_review_summary_to_review"]["count"] == 0
    end
  end

  defp region(regions, id), do: Enum.find(regions, &(&1["id"] == id))
end
