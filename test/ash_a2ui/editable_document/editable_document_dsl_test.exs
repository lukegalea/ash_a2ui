defmodule AshA2ui.EditableDocumentDslTest do
  @moduledoc """
  The `editable_document` entity (admin catalog 3.22): resolution onto the
  view, and the compile-time rules. Verifier cases use the
  `AshA2ui.Test.Warnings.capture/1` + regex pattern of the other verifier suites.
  """

  use ExUnit.Case, async: true

  alias AshA2ui.Test.Warnings

  alias AshA2ui.ResolvedView

  test "declares documents, with their rows" do
    assert [document] = ResolvedView.resolve(AshA2ui.Test.AgreementDocumentUI).editable_documents
    assert document.name == :agreement
    assert document.action == :generate
    assert document.source == AshA2ui.Test.AgreementDocument
    assert document.kinds == [fee: :money]
    assert [rows] = document.rows
    assert rows.name == :lines
    assert rows.columns == [:site, :service, :price]
    assert rows.total == :price

    assert ResolvedView.resolve(AshA2ui.Test.MinimalUI).editable_documents == []
  end

  defp compile_ui(body) do
    name = "AshA2ui.EditableDocumentDslTest.Ui#{System.unique_integer([:positive])}"

    Warnings.capture(fn ->
      try do
        Code.compile_string("""
        defmodule #{name} do
          @moduledoc false
          use AshA2ui.Standalone

          a2ui do
            for_resource AshA2ui.Test.Agreement
        #{body}
          end
        end
        """)
      rescue
        error -> IO.warn(Exception.message(error), [])
      end
    end)
  end

  defp document(opts) do
    """
    editable_document :agreement do
      source AshA2ui.Test.AgreementDocument
      #{opts}
    end
    """
  end

  test "rejects unsound documents" do
    cases = [
      {document("action :generate") <> document("action :generate"),
       ~r/duplicate editable_document :agreement/},
      {"""
       editable_document :Agreement do
         source AshA2ui.Test.AgreementDocument
         action :generate
       end
       """, ~r/must be a lowercase identifier/},
      {"""
       editable_document :agreement do
         source AshA2ui.Test.Agreement
         action :generate
       end
       """, ~r/does not export document\/1/},
      {"""
       editable_document :agreement do
         source {AshA2ui.Test.AgreementDocument, :missing, []}
         action :generate
       end
       """, ~r/AgreementDocument.missing\/1 is not exported/},
      {document("action :read"), ~r/action :read is a read action/},
      {document("action :nope"), ~r/action :nope is not an action of the resource/},
      {document("action :generate\nfields [:id]"), ~r/:id is not an input of action :generate/},
      {document("action :quote\nfields [:renewal]"),
       ~r/:renewal is not an input of action :quote/},
      {document("action :generate\nfields [:client]\nkinds fee: :money"),
       ~r/kinds names :fee, which is no field of it/},
      {document("action :generate\nfields [:fee]\nkinds fee: :currency"),
       ~r/kind :currency is not one of/},
      {document("action :generate\nrows :client do\ncolumns [:a]\nend"),
       ~r/rows :client must fill a list input/},
      {document("action :generate\nrows :lines do\ncolumns [:site]\ntotal :price\nend"),
       ~r/total :price is not one of its columns/},
      {document("action :generate\nfields [:sites]\nrows :sites do\ncolumns [:a]\nend"),
       ~r/:sites is both a field and a rows entity/},
      {document("action :generate\nfields [:client]\nsubmit_while_pending false"),
       ~r/submit_while_pending false needs a pending_argument/},
      {document("action :generate\nfields [:client]\npending_argument :nope"),
       ~r/pending_argument :nope is not an argument of action :generate/},
      {document("action :generate\nfields [:client]\npending_argument :client"),
       ~r/pending_argument :client is also a field or a rows entity/},
      {document("action :quote\nfields [:client]\npending_argument :starts_on"),
       ~r/pending_argument :starts_on must be a list argument/},
      {document("action :generate\nfields [:client]\n" <> confirm(":nope")),
       ~r/confirm_pending argument :nope is not an argument of action :generate/},
      {document("action :generate\nfields [:client]\n" <> confirm(":pending")),
       ~r/confirm_pending argument :pending must be a :boolean argument/},
      {document(
         "action :generate\nfields [:client]\npending_argument :pending\n" <>
           confirm(":pending")
       ), ~r/confirm_pending argument :pending is also a field, a rows entity or the pending/},
      {document(
         "action :generate\nfields [:client]\npending_argument :pending\n" <>
           "submit_while_pending false\n" <> confirm(":accept_unreviewed")
       ), ~r/it cannot be declared with submit_while_pending false/},
      {document("action :generate\nfields [:client]\npending_as_one [:client]"),
       ~r/pending_as_one :client is a field, not a rows entity/},
      {document(
         "action :generate\nfields [:client]\npending_as_one [:nope]\n" <>
           "rows :lines do\ncolumns [:site]\nend"
       ), ~r/pending_as_one :nope names no rows entity of the document/},
      {document("action :generate\nfields [:client]\nsecondary_action \"Back\""),
       ~r/secondary_action "Back" needs an address: href or page/},
      {document("action :generate\nfields [:client]\nnext_step \"Next\""),
       ~r/next_step "Next" needs an address: href or page/},
      {document(
         "action :generate\nfields [:client]\n" <>
           ~s(secondary_action "Back", page: :back, labels: [template: "Back to templates"])
       ), ~r/secondary_action "Back": labels need a label_page whose value picks them/},
      {document(
         "action :generate\nfields [:client]\n" <>
           ~s(secondary_action "Back", page: :back, label_page: :start)
       ), ~r/secondary_action "Back": label_page :start needs labels to pick from/}
    ]

    for {body, expected} <- cases do
      assert compile_ui(body) =~ expected, "expected #{inspect(expected)} for:\n#{body}"
    end
  end

  defp confirm(argument) do
    """
    confirm_pending do
      argument #{argument}
      title "Go on with %{count} waiting?"
    end
    """
  end

  test "a sound document compiles" do
    assert compile_ui(document("action :generate\nfields [:client, :starts_on]")) == ""

    assert compile_ui(
             document(
               "action :generate\nfields [:client]\npending_as_one [:lines]\n" <>
                 "rows :lines do\ncolumns [:site]\nend"
             )
           ) == ""

    assert compile_ui(
             document(
               "action :generate\nfields [:client]\npending_argument :pending\nsubmit_while_pending false"
             )
           ) == ""

    assert compile_ui(
             document(
               "action :generate\nfields [:client]\npending_argument :pending\n" <>
                 confirm(":accept_unreviewed")
             )
           ) == ""

    assert compile_ui(
             document(
               "action :generate\nfields [:client]\n" <>
                 ~s(secondary_action "Back", page: :back, live: :patch)
             )
           ) == ""

    assert compile_ui(
             document(
               "action :generate\nfields [:client]\n" <>
                 ~s(secondary_action "Back", page: :back, label_page: :start, ) <>
                 ~s(labels: [template: "Back to templates"])
             )
           ) == ""
  end

  describe "carried_document (catalog 3.40)" do
    test "resolves to the document of its from, with its own secondary action" do
      assert [document] = ResolvedView.resolve(AshA2ui.Test.AgreementCarriedUI).editable_documents
      assert document.name == :agreement
      assert document.action == :generate
      assert document.next_step == nil
      assert document.secondary_action.label == "‹ Previous: Check details"

      assert document.carried == %{
               from: AshA2ui.Test.AgreementStepUI,
               resource: AshA2ui.Test.Agreement,
               surface_id: "agreement_step",
               fields: []
             }

      assert [files] =
               ResolvedView.resolve(AshA2ui.Test.AgreementCarriedFilesUI).editable_documents

      assert files.carried.fields == [:attachments]
    end

    test "rejects unsound carried documents" do
      cases = [
        {document("action :generate\nfields [:client]") <>
           "carried_document :agreement do\n  from AshA2ui.Test.AgreementStepUI\nend",
         ~r/carried_document :agreement: the surface also declares an editable_document :agreement/},
        {"carried_document :agreement do\n  from AshA2ui.Test.AgreementDocumentUI\nend",
         ~r/AgreementDocumentUI's editable_document :agreement declares no next_step/},
        {"carried_document :other do\n  from AshA2ui.Test.AgreementStepUI\nend",
         ~r/AgreementStepUI declares no editable_document :other/},
        {"carried_document :agreement do\n  from AshA2ui.Test.AgreementStepUI\n" <>
           "  secondary_action \"Back\"\nend", ~r/secondary_action "Back" needs an address/},
        # 3.43: fields are file arguments of the document's action
        {"carried_document :agreement do\n  from AshA2ui.Test.AgreementStepUI\n" <>
           "  fields [:client]\nend", ~r/field :client is no file argument/},
        {"carried_document :agreement do\n  from AshA2ui.Test.AgreementStepUI\n" <>
           "  fields [:nothing]\nend", ~r/field :nothing is no file argument/}
      ]

      for {body, expected} <- cases do
        assert compile_ui(body) =~ expected, "expected #{inspect(expected)} for:\n#{body}"
      end
    end

    test "a sound step and carried document compile" do
      assert compile_ui(
               document(
                 "action :generate\nfields [:client]\n" <>
                   ~s(next_step "Next", page: :next, live: :navigate)
               )
             ) == ""

      assert compile_ui(
               "carried_document :agreement do\n  from AshA2ui.Test.AgreementStepUI\n" <>
                 ~s(  secondary_action "Back", href: "/back"\nend)
             ) == ""

      # 3.43: a file field, its limits declared on this page
      assert compile_ui(
               "carried_document :agreement do\n  from AshA2ui.Test.AgreementStepUI\n" <>
                 "  fields [:attachments]\nend\n" <>
                 ~s(argument :attachments do\n  accept [".pdf"]\n  max_files 2\nend)
             ) == ""
    end
  end
end
