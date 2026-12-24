defmodule AshA2ui.EditableDocumentTest do
  @moduledoc """
  The `editable_document` entity (admin catalog 3.22): its wire output, the
  check and submit round trip through `AshA2ui.ActionHandler`, and the
  pinned fixture the JS tests draw (`test/fixtures/editable_document`).
  Set `UPDATE_FIXTURES=1` to rewrite the fixture from the encoder.
  """

  # Not async: a test refutes a common word ("missing") in captured logs, which
  # holds what every concurrent test logs.
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog

  alias AshA2ui.ActionHandler
  alias AshA2ui.EditableDocument

  alias AshA2ui.Test.{
    Agreement,
    AgreementAidedUI,
    AgreementCarriedFilesUI,
    AgreementCarriedUI,
    AgreementConfirmedUI,
    AgreementCountedUI,
    AgreementDocumentUI,
    AgreementFromStartUI,
    AgreementGuardedUI,
    AgreementQuietUI,
    AgreementQuoteUI,
    AgreementReviewedUI,
    AgreementStatesUI,
    AgreementStepUI,
    AgreementTitledUI,
    Messages,
    SchemaHelper
  }

  @fixture "test/fixtures/editable_document/surface.json"

  defp build(ui \\ AgreementDocumentUI, opts \\ []) do
    [%{"createSurface" => surface} = message] =
      AshA2ui.Info.build_surface(ui, Keyword.merge([catalog: :admin_v1, authorize?: false], opts))

    {message, surface}
  end

  defp component(surface),
    do: Enum.find(surface["components"], &(&1["component"] == "editableDocument"))

  defp handle(name, context, opts \\ []), do: handle_on(AgreementDocumentUI, name, context, opts)

  defp handle_on(ui, name, context, opts \\ []) do
    surface_id = AshA2ui.ResolvedView.resolve(ui).surface_id

    ActionHandler.handle(
      ui,
      Messages.call(name, surface_id, context),
      Keyword.merge([catalog: :admin_v1, authorize?: false], opts)
    )
  end

  defp write(messages, path) do
    Enum.find_value(messages, fn
      %{"updateDataModel" => %{"path" => ^path, "value" => value}} -> value
      _other -> nil
    end)
  end

  defp draft do
    {_message, surface} = build()
    surface["dataModel"]["ui"]["document"]["agreement"]
  end

  defp put_text(draft, field, text),
    do: put_in(draft, ["values", field], %{"text" => text, "state" => "typed"})

  defp put_cell(draft, index, column, text) do
    update_in(draft, ["rows", "lines"], fn rows ->
      List.update_at(
        rows,
        index,
        &put_in(&1, ["cells", column], %{"text" => text, "state" => "typed"})
      )
    end)
  end

  describe "the wire" do
    test "an admin surface carries the document, its drafts and its check, and validates" do
      {message, surface} = build()
      SchemaHelper.assert_valid_agent_message(message, catalogs: SchemaHelper.admin_catalogs())

      document = component(surface)
      assert document["id"] == "editable_document_agreement"
      assert document["label"] == "Service agreement"
      assert document["submitLabel"] == "Generate"
      assert document["pendingStatus"] == "%{count} pending review"
      assert document["draft"] == %{"@path" => "/ui/document/agreement"}
      assert document["checkAction"]["action"] == "document_check"

      assert document["submitAction"]["context"]["draft"] == %{
               "@path" => "/ui/document/agreement"
             }

      root = Enum.find(surface["components"], &(&1["id"] == "root"))
      assert "editable_document_agreement" in root["children"]

      data = surface["dataModel"]
      [title, first, second, page_break, heading, rows] = data["document"]["agreement"]["blocks"]
      assert title == %{"kind" => "title", "runs" => [%{"text" => "Service agreement"}]}

      assert first["runs"] == [
               %{"text" => "This agreement is made on "},
               %{"field" => "starts_on"},
               %{"text" => " with "},
               %{"field" => "client"},
               %{"text" => " until "},
               %{"field" => "ends_on"},
               %{"text" => "."}
             ]

      # A placeholder naming no field stays text.
      assert List.last(second["runs"]) == %{"text" => ". {not_a_field} stays text."}
      assert page_break == %{"kind" => "page_break"}
      assert heading["kind"] == "heading"
      assert rows == %{"kind" => "rows", "field" => "lines"}

      fields = data["document"]["agreement"]["fields"]
      assert fields["starts_on"]["label"] == "Start date"
      assert fields["starts_on"]["kind"] == "date"
      assert fields["starts_on"]["source"] == "From the quote request"
      assert fields["renewal"]["options"] == ["Renew", "Extend", "End"]
      assert fields["sites"]["kind"] == "list"
      assert fields["fee"]["kind"] == "money"
      assert fields["notice_days"]["kind"] == "number"

      lines = data["document"]["agreement"]["rows"]["lines"]
      assert Enum.map(lines["columns"], & &1["kind"]) == ["text", "text", "number"]
      assert lines["total"] == "price"
      assert lines["addable"] == true

      values = data["ui"]["document"]["agreement"]["values"]
      assert values["starts_on"] == %{"text" => "Nov 15, 2026", "state" => "filled"}
      assert values["client"] == %{"text" => "Northern Services", "state" => "filled"}
      # A value the source gives without saying it filled it is the host's own.
      assert values["ends_on"] == %{"text" => "Apr 15, 2027", "state" => "typed"}
      # A value the source was to fill and did not find waits, blank.
      assert values["renewal"] == %{"text" => "", "state" => "missing"}
      assert values["notice_days"] == %{"text" => "", "state" => "empty"}

      [riverside, _plaza] = data["ui"]["document"]["agreement"]["rows"]["lines"]
      assert riverside["cells"]["price"] == %{"text" => "5,000", "state" => "filled"}
      assert data["ui"]["document_check"]["agreement"]["totals"] == %{"lines" => "5,850.50"}

      # The inputs the document does not show never reach the client.
      refute inspect(surface) =~ "quote-request-7"
    end

    test "values read in the reader's locale" do
      {_message, surface} =
        build(AgreementDocumentUI, locale: "fr", gettext_fn: {__MODULE__, :identity})

      values = surface["dataModel"]["ui"]["document"]["agreement"]["values"]
      assert values["starts_on"]["text"] == "15 nov 2026"
      [riverside, _plaza] = surface["dataModel"]["ui"]["document"]["agreement"]["rows"]["lines"]
      assert riverside["cells"]["price"]["text"] == "5 000"
    end

    test "the pending status is translated with its count bound, so nothing is logged" do
      translator = [gettext_backend: {AshA2ui.Test.Gettext, "ash_a2ui"}, locale: "fr"]

      log =
        capture_log(fn ->
          # A declared status (the metadata domain) and the library's own.
          {_message, declared} = build(AgreementDocumentUI, translator)
          assert component(declared)["pendingStatus"] == "%{count} pending review"

          {_message, default} = build(AgreementReviewedUI, translator)
          assert component(default)["pendingStatus"] == "%{count} to review"
        end)

      refute log =~ "missing"
      refute log =~ "binding"
    end

    test "an unavailable source draws its message and no document" do
      {_message, surface} = build(AgreementDocumentUI, actor: %{unavailable: true})
      document = surface["dataModel"]["document"]["agreement"]
      assert document["blocks"] == []
      assert document["error"] == "This document is unavailable."
    end

    test "the source is called as the render, with the surface's selections" do
      build()
      assert_received {:document_source, :render}
    end

    test "the fixture the JS tests draw is the encoder's output" do
      {_message, surface} = build()

      fixture = %{
        "component" => component(surface),
        "dataModel" =>
          Map.take(surface["dataModel"], ["document", "ui"])
          |> update_in(["ui"], &Map.take(&1, ["document", "document_check"]))
      }

      if System.get_env("UPDATE_FIXTURES") do
        File.write!(@fixture, Jason.encode_to_iodata!(fixture, pretty: true))
      end

      assert fixture == @fixture |> File.read!() |> Jason.decode!()
    end
  end

  describe "document_check" do
    test "parses each text by its kind and answers each value's message and the totals" do
      draft =
        draft()
        |> put_text("starts_on", "April 15 2027")
        |> put_text("notice_days", "thirty")
        |> put_text("renewal", "Extend")
        |> put_text("sites", "North, South")
        |> put_text("fee", "$1,200 CAD")
        |> put_cell(1, "price", "not a price")

      assert {:ok, messages} =
               handle("document_check", %{"document" => "agreement", "draft" => draft})

      check = write(messages, "/ui/document_check/agreement")
      assert check["errors"] == %{"notice_days" => "is not a number"}
      assert check["rowErrors"] == %{"lines" => [%{}, %{"price" => "is not a number"}]}
      # A row that does not parse adds nothing to the total.
      assert check["totals"] == %{"lines" => "5,000"}

      # Quiet: the outcome line is left alone.
      refute write(messages, "/ui/feedback")
    end

    test "a choice outside its values names them; a date it cannot read is refused" do
      draft = draft() |> put_text("renewal", "lapse") |> put_text("ends_on", "04/05/2027")

      {:ok, messages} = handle("document_check", %{"document" => "agreement", "draft" => draft})
      errors = write(messages, "/ui/document_check/agreement")["errors"]
      assert errors["renewal"] == "must be one of: Renew, Extend, End"
      assert errors["ends_on"] == "is not a date"
    end

    test "a document the surface does not declare is refused" do
      assert {:error, messages} =
               handle("document_check", %{"document" => "other", "draft" => %{}})

      assert write(messages, "/ui/feedback")["message"] =~ "names no editable document"
    end
  end

  describe "document_submit" do
    test "runs the action with every value parsed again and the source's inputs" do
      draft =
        draft()
        |> put_text("renewal", "renew")
        |> put_text("notice_days", "30")
        |> put_text("sites", "North, South")
        |> put_text("fee", "$1,200.50")
        |> put_cell(0, "price", "4,800")

      # A blank row added and left empty is dropped.
      draft =
        update_in(draft, ["rows", "lines"], fn rows ->
          rows ++ [%{"key" => "n1", "cells" => %{"site" => %{"text" => " ", "state" => "empty"}}}]
        end)

      assert {:ok, messages} =
               handle("document_submit", %{"document" => "agreement", "draft" => draft})

      assert_received {:document_source, :submit}
      feedback = write(messages, "/ui/feedback")
      assert feedback["kind"] == "success"
      assert feedback["message"] == "Agreement generated."

      agreement = Ash.get!(Agreement, feedback["result"]["id"], authorize?: false)
      assert agreement.client == "Northern Services"
      assert agreement.starts_on == ~D[2026-11-15]
      assert agreement.renewal == :renew
      assert agreement.notice_days == 30
      assert agreement.sites == ["North", "South"]
      assert agreement.fee == %{amount: Decimal.new("1200.50"), currency: "CAD"}
      assert agreement.origin == "quote-request-7"

      assert [%{price: price, site: "Riverside"}, %{site: "Plaza"}] = agreement.lines
      assert Decimal.equal?(price, 4800)
    end

    test "the host's :inputs for the document's action go over the source's" do
      draft =
        draft()
        |> put_text("renewal", "renew")
        |> put_text("notice_days", "30")
        |> put_text("sites", "North")
        |> put_text("fee", "$1,200.50")
        |> put_cell(0, "price", "4,800")

      assert {:ok, messages} =
               handle("document_submit", %{"document" => "agreement", "draft" => draft},
                 inputs: %{generate: %{origin: "host-page"}, quote: %{origin: "elsewhere"}}
               )

      feedback = write(messages, "/ui/feedback")
      assert feedback["kind"] == "success"

      assert Ash.get!(Agreement, feedback["result"]["id"], authorize?: false).origin ==
               "host-page"
    end

    test "a text that does not parse refuses the submit and writes nothing" do
      draft = put_text(draft(), "starts_on", "someday")
      before = Ash.read!(Agreement, authorize?: false) |> length()

      assert {:error, messages} =
               handle("document_submit", %{"document" => "agreement", "draft" => draft})

      assert write(messages, "/ui/document_check/agreement")["errors"] == %{
               "starts_on" => "is not a date"
             }

      assert write(messages, "/ui/feedback")["code"] == "VALIDATION_FAILED"
      assert length(Ash.read!(Agreement, authorize?: false)) == before
    end

    test "the action's errors land on their values, a row's at its row" do
      draft =
        draft()
        |> put_text("client", "Refused")
        |> put_cell(1, "price", "13")

      # A blank row before it: errors follow the row, not its position in the action.
      draft =
        update_in(draft, ["rows", "lines"], fn [first, second] ->
          [first, %{"key" => "n1", "cells" => %{}}, second]
        end)

      assert {:error, messages} =
               handle("document_submit", %{"document" => "agreement", "draft" => draft})

      check = write(messages, "/ui/document_check/agreement")
      assert check["errors"] == %{"client" => "is not a client"}
      assert check["rowErrors"]["lines"] |> Enum.at(2) == %{"price" => "is unlucky"}
      assert write(messages, "/ui/feedback")["kind"] == "error"
    end

    test "a required value left empty is the action's error, at the value" do
      draft = put_text(draft(), "client", "")

      assert {:error, messages} =
               handle("document_submit", %{"document" => "agreement", "draft" => draft})

      assert write(messages, "/ui/document_check/agreement")["errors"]["client"] =~ "required"
    end

    test "keys the document does not declare are dropped" do
      draft = put_text(draft(), "origin", "forged")

      assert {:ok, messages} =
               handle("document_submit", %{"document" => "agreement", "draft" => draft})

      id = write(messages, "/ui/feedback")["result"]["id"]
      assert Ash.get!(Agreement, id, authorize?: false).origin == "quote-request-7"
    end

    test "an unavailable source refuses the submit" do
      assert {:error, messages} =
               handle("document_submit", %{"document" => "agreement", "draft" => draft()},
                 actor: %{unavailable: true}
               )

      assert write(messages, "/ui/feedback")["message"] == "This document is unavailable."
    end

    test "a generic action's map result is the feedback's result" do
      draft = %{
        "values" => %{"client" => %{"text" => "Acme"}, "starts_on" => %{"text" => "2027-01-02"}}
      }

      assert {:ok, messages} =
               handle_on(AgreementQuoteUI, "document_submit", %{
                 "document" => "quote",
                 "draft" => draft
               })

      assert write(messages, "/ui/feedback")["result"] == %{
               "client" => "Acme",
               "starts" => "2027-01-02"
             }
    end

    test "a surface pinned to an instant refuses the submit" do
      assert {:error, messages} =
               handle("document_submit", %{"document" => "agreement", "draft" => draft()},
                 as_of: ~U[2026-01-01 00:00:00Z]
               )

      assert write(messages, "/ui/feedback")["code"] == "READ_ONLY_AS_OF"
    end
  end

  describe "values waiting for review (catalog 3.25)" do
    defp reviewed_draft do
      {_message, surface} = build(AgreementReviewedUI)
      surface["dataModel"]["ui"]["document"]["agreement"]
    end

    defp review_all(draft) do
      draft
      |> update_in(["values"], &review_cells/1)
      |> update_in(["rows", "lines"], fn rows ->
        Enum.map(rows, &update_in(&1, ["cells"], fn cells -> review_cells(cells) end))
      end)
    end

    defp review_cells(cells), do: Map.new(cells, fn {key, cell} -> {key, review(cell)} end)

    defp review(%{"state" => state} = cell) when state in ["filled", "missing"],
      do: %{cell | "state" => "reviewed"}

    defp review(cell), do: cell

    defp document(ui), do: ui |> EditableDocument.documents() |> hd()

    test "the submit waits on the wire only when the document says so, and validates" do
      {message, surface} = build(AgreementReviewedUI)
      SchemaHelper.assert_valid_agent_message(message, catalogs: SchemaHelper.admin_catalogs())
      assert component(surface)["submitWhilePending"] == false

      {_message, surface} = build()
      refute Map.has_key?(component(surface), "submitWhilePending")
    end

    test "the action receives the values still waiting, and its errors land on them" do
      draft = reviewed_draft() |> put_text("client", "Typed Services")
      before = Ash.read!(Agreement, authorize?: false) |> length()

      assert {:error, messages} =
               handle_on(AgreementReviewedUI, "document_submit", %{
                 "document" => "agreement",
                 "draft" => draft
               })

      check = write(messages, "/ui/document_check/agreement")

      # client was typed: no longer waiting. renewal is missing: waiting, blank.
      assert check["errors"] == %{
               "starts_on" => "is pending review",
               "renewal" => "is pending review"
             }

      assert check["rowErrors"]["lines"] == [
               %{
                 "site" => "is pending review",
                 "service" => "is pending review",
                 "price" => "is pending review"
               },
               %{
                 "site" => "is pending review",
                 "service" => "is pending review",
                 "price" => "is pending review"
               }
             ]

      assert length(Ash.read!(Agreement, authorize?: false)) == before
    end

    test "with every value reviewed the action receives [] and runs" do
      assert {:ok, messages} =
               handle_on(AgreementReviewedUI, "document_submit", %{
                 "document" => "agreement",
                 "draft" => review_all(reviewed_draft())
               })

      assert write(messages, "/ui/feedback")["kind"] == "success"
    end

    test "keys name fields, then rows cells by their position among the rows sent" do
      draft =
        reviewed_draft()
        |> review_all()
        |> put_in(["values", "renewal", "state"], "missing")
        |> update_in(["rows", "lines"], fn [first, second] ->
          second = put_in(second, ["cells", "price", "state"], "filled")

          [
            first,
            %{"key" => "n1", "cells" => %{"site" => %{"text" => "", "state" => "empty"}}},
            second
          ]
        end)

      filled = %{starts_on: nil, client: nil, renewal: nil, lines: nil}

      assert EditableDocument.pending(document(AgreementReviewedUI), draft, filled) ==
               ["renewal", "lines.1.price"]
    end

    test "a value the draft leaves out, or gives no known state, waits when the source filled it" do
      draft = %{
        "values" => %{
          "starts_on" => %{"text" => "2026-11-15", "state" => "approved"},
          "ends_on" => %{"text" => "2027-04-15"},
          "origin" => %{"text" => "x", "state" => "filled"}
        },
        "rows" => %{"lines" => [%{"key" => "r0", "cells" => %{"site" => %{"text" => "North"}}}]}
      }

      filled = %{starts_on: nil, client: nil, lines: nil}

      # client is left out but filled; ends_on has no state and was not filled;
      # origin is no field of the document and is never read.
      assert EditableDocument.pending(document(AgreementReviewedUI), draft, filled) ==
               ["starts_on", "client", "lines.0.site", "lines.0.service", "lines.0.price"]

      assert EditableDocument.pending(document(AgreementReviewedUI), "nonsense", %{}) == []
    end

    test "each key pending/3 sends decodes to the value's error field and path" do
      draft =
        reviewed_draft()
        |> review_all()
        |> put_in(["values", "renewal", "state"], "missing")
        |> update_in(["rows", "lines"], fn [first, second] ->
          [first, put_in(second, ["cells", "price", "state"], "filled")]
        end)

      filled = %{starts_on: nil, client: nil, renewal: nil, lines: nil}
      action = Ash.Resource.Info.action(AshA2ui.Test.Agreement, :generate)

      keys = EditableDocument.pending(document(AgreementReviewedUI), draft, filled)
      assert keys == ["renewal", "lines.1.price"]

      assert Enum.map(keys, &EditableDocument.pending_error_at(&1, action)) == [
               [field: :renewal],
               [field: :price, path: [:lines, 1]]
             ]
    end

    test "a pending key naming no input keeps its name, and makes no atom" do
      action = Ash.Resource.Info.action(AshA2ui.Test.Agreement, :generate)
      unknown = "no_such_input_#{System.unique_integer([:positive])}"

      assert EditableDocument.pending_error_at(unknown, action) == [field: unknown]

      assert EditableDocument.pending_error_at("lines.0.#{unknown}", action) ==
               [field: unknown, path: [:lines, 0]]

      assert EditableDocument.pending_error_at("#{unknown}.2.price", action) ==
               [field: "price", path: [unknown, 2]]

      # No numeric position: read as a field name.
      assert EditableDocument.pending_error_at("lines.first.price", action) ==
               [field: "lines.first.price"]

      assert_raise ArgumentError, fn -> String.to_existing_atom(unknown) end
    end

    test "a document without pending_argument sends nothing extra" do
      assert {:ok, _messages} =
               handle("document_submit", %{"document" => "agreement", "draft" => draft()})
    end
  end

  describe "a confirmation before submitting with values waiting (catalog 3.30)" do
    defp confirmed_draft do
      {_message, surface} = build(AgreementConfirmedUI)
      surface["dataModel"]["ui"]["document"]["agreement"]
    end

    defp submit_confirmed(context) do
      handle_on(
        AgreementConfirmedUI,
        "document_submit",
        Map.merge(%{"document" => "agreement", "draft" => confirmed_draft()}, context)
      )
    end

    test "the confirmation is on the wire only when declared, with %{count} kept, and validates" do
      {message, surface} = build(AgreementConfirmedUI)
      SchemaHelper.assert_valid_agent_message(message, catalogs: SchemaHelper.admin_catalogs())

      assert component(surface)["confirmPending"] == %{
               "title" => "Generate with %{count} values not reviewed?",
               "titleOne" => "Generate with 1 value not reviewed?",
               "body" => "%{count} values still wait for review.",
               "confirmLabel" => "Generate anyway",
               "cancelLabel" => "Cancel"
             }

      refute Map.has_key?(component(surface), "submitWhilePending")

      {_message, surface} = build()
      refute Map.has_key?(component(surface), "confirmPending")
    end

    test "a plain submit leaves the argument unset, and the action refuses what waits" do
      assert {:error, messages} = submit_confirmed(%{})
      assert_received {:accept_unreviewed, nil}

      assert write(messages, "/ui/document_check/agreement")["errors"]["starts_on"] ==
               "is pending review"
    end

    test "the submit sent from the confirmation sets the argument to true" do
      assert {:ok, messages} = submit_confirmed(%{"confirmed" => true})
      assert_received {:accept_unreviewed, true}
      assert write(messages, "/ui/feedback")["kind"] == "success"
    end

    test "only a boolean true confirms" do
      assert {:error, _messages} = submit_confirmed(%{"confirmed" => "true"})
      assert_received {:accept_unreviewed, nil}
    end

    test "a document without confirm_pending never sets it" do
      assert {:error, _messages} =
               handle_on(AgreementReviewedUI, "document_submit", %{
                 "document" => "agreement",
                 "draft" => draft(),
                 "confirmed" => true
               })

      assert_received {:accept_unreviewed, nil}
    end
  end

  describe "a table counted as one value waiting (catalog 3.107)" do
    test "pendingAsOne is on the wire only when declared, and validates" do
      {message, surface} = build(AgreementCountedUI)
      SchemaHelper.assert_valid_agent_message(message, catalogs: SchemaHelper.admin_catalogs())
      assert component(surface)["pendingAsOne"] == ["lines"]

      {_message, surface} = build(AgreementConfirmedUI)
      refute Map.has_key?(component(surface), "pendingAsOne")

      {_message, surface} = build()
      refute Map.has_key?(component(surface), "pendingAsOne")
    end

    test "a carried page counts as its document declares" do
      {_message, step} = build(AgreementStepUI)
      assert component(step)["pendingAsOne"] == ["lines"]

      {message, carried} = build(AgreementCarriedUI)
      SchemaHelper.assert_valid_agent_message(message, catalogs: SchemaHelper.admin_catalogs())
      assert component(carried)["carried"] == true
      assert component(carried)["pendingAsOne"] == ["lines"]
    end

    test "the action is still handed every cell waiting, each at its own key" do
      {_message, surface} = build(AgreementCountedUI)
      draft = surface["dataModel"]["ui"]["document"]["agreement"]

      assert {:error, messages} =
               handle_on(AgreementCountedUI, "document_submit", %{
                 "document" => "agreement",
                 "draft" => draft
               })

      assert_received {:accept_unreviewed, nil}

      waiting = %{
        "site" => "is pending review",
        "service" => "is pending review",
        "price" => "is pending review"
      }

      # counted as one on the client, the cells are still the action's each
      assert write(messages, "/ui/document_check/agreement")["rowErrors"]["lines"] ==
               [waiting, waiting]
    end
  end

  describe "the document's title in its label (catalog 3.33)" do
    test "the label keeps %{title} for the element, and validates" do
      {message, surface} = build(AgreementTitledUI)
      SchemaHelper.assert_valid_agent_message(message, catalogs: SchemaHelper.admin_catalogs())
      assert component(surface)["label"] == "%{title} · Click any value to edit it"

      # A label without the placeholder is sent as before.
      {_message, surface} = build()
      assert component(surface)["label"] == "Service agreement"
    end

    test "the label is translated as a pattern, %{title} kept" do
      {_message, surface} =
        build(AgreementTitledUI, locale: "fr", gettext_fn: {__MODULE__, :marked})

      assert component(surface)["label"] == "[fr] %{title} · Click any value to edit it"

      log =
        capture_log(fn ->
          translator = [gettext_backend: {AshA2ui.Test.Gettext, "ash_a2ui"}, locale: "fr"]
          {_message, surface} = build(AgreementTitledUI, translator)
          assert component(surface)["label"] == "%{title} · Click any value to edit it"
        end)

      refute log =~ "missing"
      refute log =~ "binding"
    end
  end

  describe "the submit's working and failed states (catalog 3.30)" do
    defp submit_on(ui, draft),
      do: handle_on(ui, "document_submit", %{"document" => "agreement", "draft" => draft})

    test "the dialogs are on the wire only when declared, %{title} kept, and validate" do
      {message, surface} = build(AgreementStatesUI)
      SchemaHelper.assert_valid_agent_message(message, catalogs: SchemaHelper.admin_catalogs())

      assert component(surface)["submitWorking"] == %{
               "title" => "Generating",
               "body" => "Filling \"%{title}\"…"
             }

      assert component(surface)["submitFailed"] == %{
               "title" => "Couldn't generate",
               "body" => "Nothing was saved.",
               "retryLabel" => "Try again",
               "backLabel" => "Back to the document"
             }

      {_message, surface} = build()
      refute Map.has_key?(component(surface), "submitWorking")
      refute Map.has_key?(component(surface), "submitFailed")
    end

    test "a failure that is no value's error is coded so the element shows its dialog" do
      assert {:error, messages} =
               submit_on(AgreementStatesUI, put_text(draft(), "client", "Unreachable"))

      feedback = write(messages, "/ui/feedback")
      assert feedback["code"] == "ACTION_FAILED"
      assert feedback["message"] =~ "unreachable"
    end

    # Catalog 3.99: words written for the person are the failed dialog's body.
    test "a failure in words the person may read puts them on the check" do
      assert {:error, messages} =
               submit_on(AgreementStatesUI, put_text(draft(), "client", "Unreachable"))

      assert write(messages, "/ui/document_check/agreement")["failedMessage"] ==
               "the agreement service is unreachable."
    end

    test "an internal error, a forbidden one and the values' errors put no words on the check" do
      for client <- ["Crashed", "Forbidden", "Refused"] do
        assert {:error, messages} =
                 submit_on(AgreementStatesUI, put_text(draft(), "client", client))

        check = write(messages, "/ui/document_check/agreement")
        refute Map.has_key?(check, "failedMessage"), client
        refute inspect(messages) =~ "9,000"
      end
    end

    test "a success puts no words on the check" do
      assert {:ok, messages} = submit_on(AgreementStatesUI, draft())
      refute Map.has_key?(write(messages, "/ui/document_check/agreement"), "failedMessage")
    end

    test "errors that all land on values read the document's own feedback" do
      assert {:error, messages} =
               submit_on(AgreementStatesUI, put_text(draft(), "client", "Refused"))

      assert write(messages, "/ui/document_check/agreement")["errors"]["client"] ==
               "is not a client"

      assert %{"code" => "VALIDATION_FAILED", "message" => "Check the highlighted values."} =
               write(messages, "/ui/feedback")

      # A text that does not parse never reaches the action: the same words.
      assert {:error, messages} =
               submit_on(AgreementStatesUI, put_text(draft(), "starts_on", "someday"))

      assert write(messages, "/ui/feedback")["message"] == "Check the highlighted values."
    end

    test "validation_message false shows no feedback, still coded as the values' errors" do
      for draft <- [put_text(draft(), "client", "Refused"), put_text(draft(), "starts_on", "x")] do
        assert {:error, messages} = submit_on(AgreementQuietUI, draft)

        assert %{"kind" => "", "message" => "", "code" => "VALIDATION_FAILED"} =
                 write(messages, "/ui/feedback")
      end
    end

    test "without validation_message the generic sentence stays" do
      assert {:error, messages} =
               submit_on(AgreementDocumentUI, put_text(draft(), "client", "Refused"))

      assert write(messages, "/ui/feedback")["message"] ==
               "Validation failed. Please review the field errors."
    end
  end

  describe "a question before leaving with unsaved edits (catalog 3.31)" do
    test "the guard is on the wire only when declared, with the drafts as loaded, and validates" do
      {message, surface} = build(AgreementGuardedUI)
      SchemaHelper.assert_valid_agent_message(message, catalogs: SchemaHelper.admin_catalogs())

      assert component(surface)["leaveGuard"] == %{
               "title" => "Leave without saving?",
               "body" => "Your changes to this document will be lost.",
               "keepLabel" => "Keep editing",
               "discardLabel" => "Discard and leave"
             }

      model = surface["dataModel"]
      loaded = model["document"]["agreement"]["loaded"]
      assert loaded == model["ui"]["document"]["agreement"]
      assert loaded["values"]["client"] == %{"text" => "Northern Services", "state" => "filled"}

      {_message, surface} = build()
      refute Map.has_key?(component(surface), "leaveGuard")
      refute Map.has_key?(surface["dataModel"]["document"]["agreement"], "loaded")
    end
  end

  describe "aids to the review (catalog 3.31)" do
    test "the secondary action, the jump and the help are on the wire only when declared, and validate" do
      {message, surface} = build(AgreementAidedUI, page: %{back: "/agreements/new?step=1"})
      SchemaHelper.assert_valid_agent_message(message, catalogs: SchemaHelper.admin_catalogs())
      document = component(surface)

      assert document["secondaryAction"] == %{
               "label" => "‹ Previous: Choose a template",
               "href" => "/agreements/new",
               "pagePath" => "/page/back",
               "live" => "navigate"
             }

      assert surface["dataModel"]["page"] == %{"back" => "/agreements/new?step=1"}
      assert document["firstPendingLabel"] == "Go to the first value to review"

      assert document["stateHelp"] == %{
               "filled" => "Check it, edit it if needed, or mark it reviewed.",
               "missing" => "Type it, or mark it reviewed to leave it blank."
             }

      {_message, surface} = build()

      for key <- ~w(secondaryAction firstPendingLabel stateHelp),
          do: refute(Map.has_key?(component(surface), key))
    end
  end

  describe "a document as a step of a flow (catalog 3.40)" do
    defp step_draft do
      {_message, surface} = build(AgreementStepUI)
      surface["dataModel"]["ui"]["document"]["agreement"]
    end

    defp submit_carried(context) do
      handle_on(
        AgreementCarriedUI,
        "document_submit",
        Map.merge(%{"document" => "agreement", "draft" => step_draft()}, context)
      )
    end

    test "the step's next is on the wire with its carry key and the drafts as loaded, and validates" do
      {message, surface} =
        build(AgreementStepUI, page: %{next: "/agreements/new/attachments?q=1"})

      SchemaHelper.assert_valid_agent_message(message, catalogs: SchemaHelper.admin_catalogs())
      document = component(surface)

      assert document["nextStep"] == %{
               "label" => "Next: Attachments",
               "href" => "/agreements/new/attachments",
               "pagePath" => "/page/next",
               "live" => "navigate"
             }

      assert document["carryKey"] == "agreement_step:agreement"
      refute Map.has_key?(document, "carried")
      assert surface["dataModel"]["page"] == %{"next" => "/agreements/new/attachments?q=1"}

      model = surface["dataModel"]
      assert model["document"]["agreement"]["loaded"] == model["ui"]["document"]["agreement"]

      {_message, surface} = build()

      for key <- ~w(nextStep carried carryKey),
          do: refute(Map.has_key?(component(surface), key))
    end

    test "the carried page draws the document's bar, in its words, and loads nothing" do
      {message, surface} = build(AgreementCarriedUI)
      SchemaHelper.assert_valid_agent_message(message, catalogs: SchemaHelper.admin_catalogs())
      document = component(surface)

      assert document["carried"] == true
      assert document["carryKey"] == "agreement_step:agreement"
      assert document["submitLabel"] == "Generate"
      assert document["confirmPending"]["title"] == "Generate with %{count} values not reviewed?"
      assert document["leaveGuard"]["title"] == "Leave without generating?"
      refute Map.has_key?(document, "nextStep")

      assert document["secondaryAction"] == %{
               "label" => "‹ Previous: Check details",
               "href" => "/agreements/new/details",
               "live" => "navigate"
             }

      assert document["submitAction"]["context"]["document"] == "agreement"

      model = surface["dataModel"]

      assert model["document"]["agreement"] == %{
               "blocks" => [],
               "fields" => %{},
               "rows" => %{},
               "error" => ""
             }

      assert model["ui"]["document"]["agreement"] == %{"values" => %{}, "rows" => %{}}
    end

    test "the carried page's submit runs the step's action with the carried drafts" do
      assert {:error, messages} = submit_carried(%{})
      assert_received {:accept_unreviewed, nil}

      assert write(messages, "/ui/document_check/agreement")["errors"]["starts_on"] ==
               "is pending review"

      assert {:ok, messages} = submit_carried(%{"confirmed" => true})
      assert_received {:accept_unreviewed, true}
      assert write(messages, "/ui/feedback")["kind"] == "success"
    end

    test "the carried values are parsed again on the carried page" do
      draft = put_text(step_draft(), "notice_days", "soon")

      assert {:error, messages} =
               submit_carried(%{"draft" => draft, "confirmed" => true})

      assert write(messages, "/ui/document_check/agreement")["errors"]["notice_days"]
      refute_received {:accept_unreviewed, _confirmed}
    end
  end

  describe "a carried document's page that takes files (catalog 3.43)" do
    defp files_draft do
      {_message, surface} = build(AgreementStepUI)
      surface["dataModel"]["ui"]["document"]["agreement"]
    end

    defp file(name, bytes) do
      path = Path.join(System.tmp_dir!(), "a2ui_carried_#{System.unique_integer([:positive])}")
      File.write!(path, bytes)
      on_exit(fn -> File.rm(path) end)
      %AshA2ui.Test.UploadedFile{path: path, filename: name, content_type: "application/pdf"}
    end

    defp submit_files(uploads, context \\ %{}) do
      handle_on(
        AgreementCarriedFilesUI,
        "document_submit",
        Map.merge(
          %{"document" => "agreement", "draft" => files_draft(), "confirmed" => true},
          context
        ),
        uploads: uploads
      )
    end

    test "the upload field is drawn above the carried bar, with this page's limits" do
      {message, surface} = build(AgreementCarriedFilesUI)
      SchemaHelper.assert_valid_agent_message(message, catalogs: SchemaHelper.admin_catalogs())

      upload = Enum.find(surface["components"], &(&1["id"] == "carried_upload_attachments"))

      assert %{
               "component" => "fileUpload",
               "label" => "Attachments",
               "value" => %{"@path" => "/form/attachments"},
               "field" => "attachments",
               "multiple" => true,
               "accept" => [".pdf"],
               "maxFileSize" => 1000,
               "maxFiles" => 3,
               "hint" => "PDF, up to 1 KB each"
             } = upload

      assert upload["texts"]["choose"] == "Click to upload files"

      parent =
        Enum.find(surface["components"], fn component ->
          "editable_document_agreement" in List.wrap(component["children"])
        end)

      assert ["carried_upload_attachments", "editable_document_agreement" | _rest] =
               Enum.drop_while(parent["children"], &(&1 != "carried_upload_attachments"))

      assert surface["dataModel"]["form"] == %{"attachments" => []}

      assert %{attachments: %AshA2ui.Upload{multiple: true, max_files: 3}} =
               AshA2ui.ResolvedView.resolve(AgreementCarriedFilesUI).uploads

      # The page without fields takes none.
      {_message, plain} = build(AgreementCarriedUI)
      refute Enum.any?(plain["components"], &(&1["component"] == "fileUpload"))
      assert AshA2ui.ResolvedView.resolve(AgreementCarriedUI).uploads == %{}
    end

    test "the files that arrived reach the action with the carried values, in order" do
      uploads = %{"attachments" => {:ok, [file("a.pdf", "%PDF-a"), file("b.pdf", "%PDF-b")]}}

      assert {:ok, messages} = submit_files(uploads)
      assert_received {:attachments, [{"a.pdf", "%PDF-a"}, {"b.pdf", "%PDF-b"}]}
      assert write(messages, "/ui/feedback")["kind"] == "success"
      assert write(messages, "/errors") == %{}
    end

    test "no files sent runs the action with its default" do
      assert {:ok, _messages} = submit_files(%{})
      assert_received {:attachments, []}

      # The descriptions the client holds never reach the action.
      draft = Map.put(files_draft(), "attachments", [%{"id" => "1", "name" => "x.pdf"}])
      assert {:ok, _messages} = submit_files(%{}, %{"draft" => draft})
      assert_received {:attachments, []}
    end

    test "a file the transport refused refuses the submit at the field, and nothing runs" do
      uploads = %{"attachments" => {:error, [{"big.pdf", :too_large}]}}

      assert {:error, messages} = submit_files(uploads)

      assert write(messages, "/errors") == %{
               "attachments" => "big.pdf: This file is larger than 1 KB."
             }

      assert write(messages, "/ui/feedback")["code"] == "VALIDATION_FAILED"
      refute_received {:attachments, _files}
    end

    test "the action's error on one file lands under the field, not in the general message" do
      uploads = %{"attachments" => {:ok, [file("a.pdf", "%PDF-a"), file("refused.pdf", "x")]}}

      assert {:error, messages} = submit_files(uploads)
      assert write(messages, "/errors") == %{"attachments" => "is not a PDF"}
      refute write(messages, "/ui/feedback")["message"] =~ "is not a PDF"
    end

    test "a carried page without files writes no /errors" do
      assert {:ok, messages} = submit_carried(%{"confirmed" => true})
      refute write(messages, "/errors")
    end
  end

  describe "the secondary action's words from a page value (catalog 3.36)" do
    test "every variant goes on the wire, translated, with the page value that picks one" do
      page = %{start: "quote", previous: "/agreements/new?step=2"}
      {message, surface} = build(AgreementFromStartUI, page: page)
      SchemaHelper.assert_valid_agent_message(message, catalogs: SchemaHelper.admin_catalogs())

      assert component(surface)["secondaryAction"] == %{
               "label" => "‹ Previous",
               "pagePath" => "/page/previous",
               "live" => "navigate",
               "labelPagePath" => "/page/start",
               "labels" => %{
                 "template" => "‹ Previous: Choose a template",
                 "quote" => "‹ Previous: Choose a quote"
               }
             }

      assert surface["dataModel"]["page"] == %{
               "start" => "quote",
               "previous" => "/agreements/new?step=2"
             }

      {_message, translated} =
        build(AgreementFromStartUI, locale: "fr", gettext_fn: {__MODULE__, :marked})

      assert component(translated)["secondaryAction"]["labels"]["quote"] ==
               "[fr] ‹ Previous: Choose a quote"
    end

    test "a document whose secondary action reads the page carries /page without one passed" do
      {_message, surface} = build(AgreementFromStartUI)
      assert surface["dataModel"]["page"] == %{}

      {_message, surface} = build(AgreementAidedUI)
      assert surface["dataModel"]["page"] == %{}

      {_message, surface} = build()
      refute Map.has_key?(surface["dataModel"], "page")
      refute Map.has_key?(component(surface), "secondaryAction")
    end
  end

  def identity(msgid, bindings, _locale), do: AshA2ui.L10n.interpolate(msgid, bindings)

  def marked(msgid, bindings, locale),
    do: AshA2ui.L10n.interpolate("[#{locale}] " <> msgid, bindings)
end
