defmodule AshA2ui.ActionConfirmationTest do
  @moduledoc """
  Admin catalog 3.106: a row action, or a field action's button, that asks
  first in the host's words naming its record and says whom it reached
  (`AshA2ui.ActionConfirmation`), drawn as a link (`style :link`); a badge
  help with the row's values (`badge_help_values`); a `:detail` card left
  out while its context has no record (`hide_when_empty`); and a section,
  with its nav entry, that follows its components. Also the metadata these
  extract and the compile-time rules.
  """

  # Not async: capture_io(:stderr) (Warnings.capture) captures the global
  # standard error device.
  use ExUnit.Case, async: false

  alias Ash.DataLayer.Ets
  alias AshA2ui.{ActionConfirmation, ActionHandler}
  alias AshA2ui.Gettext.Metadata

  alias AshA2ui.Test.{
    Dossier,
    DossierApprover,
    DossierApproversUI,
    DossierCloseUI,
    Messages,
    SchemaHelper,
    Warnings
  }

  setup do
    on_exit(fn ->
      Ets.stop(Dossier)
      Ets.stop(DossierApprover)
    end)

    dossier = Ash.create!(Dossier, %{name: "Harbour lease", owner: "Ada"}, authorize?: false)
    other = Ash.create!(Dossier, %{name: "Elsewhere"}, authorize?: false)

    approver = fn attrs ->
      Ash.create!(DossierApprover, Map.merge(%{dossier_id: dossier.id}, attrs), authorize?: false)
    end

    tom = approver.(%{name: "Tom Becker", company: "ClearView", position: 1})

    marcus =
      approver.(%{
        name: "Marcus Chen",
        company: "Ridgeway",
        position: 2,
        status: :signed,
        decided_by: "Marcus Chen",
        decided_on: "Oct 16 at 11:27 AM"
      })

    # signed, but nobody is on record as having signed: no help with a hole in it
    nobody = approver.(%{name: "Ana Ruiz", position: 3, status: :signed})

    %{dossier: dossier, other: other, tom: tom, marcus: marcus, nobody: nobody}
  end

  defp context_state(dossier, approver \\ nil) do
    state = %{"dossier" => %{"search" => "", "value" => dossier.id, "label" => dossier.name}}

    if approver,
      do:
        Map.put(state, "lead_approver", %{"search" => "", "value" => approver.id, "label" => "x"}),
      else: state
  end

  defp build(ui, opts) do
    catalog = Keyword.get(opts, :catalog, :admin_v1)

    [%{"createSurface" => surface} = message] =
      AshA2ui.Info.build_surface(
        ui,
        [authorize?: false, catalog: catalog] ++ Keyword.delete(opts, :catalog)
      )

    if catalog == :admin_v1,
      do:
        SchemaHelper.assert_valid_agent_message(message, catalogs: SchemaHelper.admin_catalogs()),
      else: SchemaHelper.assert_valid_agent_message(message)

    surface
  end

  defp approvers(dossier, approver \\ nil),
    do: build(DossierApproversUI, context_state: context_state(dossier, approver))

  defp component(surface, id), do: Enum.find(surface["components"], &(&1["id"] == id))
  defp grid(surface), do: Enum.find(surface["components"], &(&1["component"] == "dataGrid"))
  defp rows(surface), do: Map.new(surface["dataModel"]["records"], &{&1["id"], &1})

  defp contexts(dossier),
    do: %{"dossier" => %{"value" => dossier.id, "label" => dossier.name}}

  defp remind(dossier, approver) do
    ActionHandler.handle(
      DossierApproversUI,
      Messages.call("field_action", "dossier_approvers", %{
        "component" => "approvers",
        "field" => "decided_on",
        "recordId" => approver.id,
        "contexts" => contexts(dossier)
      }),
      authorize?: false
    )
  end

  defp reminded(approver),
    do: Ash.get!(DossierApprover, approver.id, authorize?: false).reminded_count

  describe "a row's field action that asks first" do
    test "its entry names where the row keeps the question, and draws as a link",
         %{dossier: dossier} do
      column =
        dossier
        |> approvers()
        |> grid()
        |> Map.fetch!("columns")
        |> Enum.find(&(&1["path"] == "decided_on"))

      assert column["action"]["ask"] == %{
               "path" => "_ask_remind",
               "confirmLabel" => "Send reminder",
               "cancelLabel" => "Cancel"
             }

      assert column["action"]["style"] == "link"
      assert column["action"]["label"] == "Send reminder now"
    end

    test "each row carries its question, filled from it, a calculation included",
         %{dossier: dossier, tom: tom, marcus: marcus} do
      rows = dossier |> approvers() |> rows()

      assert rows[tom.id]["_ask_remind"] == %{
               "title" => "Send a reminder to Tom Becker now?",
               "body" => "Tom Becker (ClearView) will get a reminder email now."
             }

      assert rows[marcus.id]["_ask_remind"]["title"] == "Send a reminder to Marcus Chen now?"
    end

    test "a value the row has none of is put in as nothing", %{dossier: dossier, nobody: nobody} do
      rows = dossier |> approvers() |> rows()

      assert rows[nobody.id]["_ask_remind"]["body"] ==
               "Ana Ruiz () will get a reminder email now."
    end

    test "once run, the surface says whom it reached", %{dossier: dossier, tom: tom} do
      assert {:ok, messages} = remind(dossier, tom)
      assert reminded(tom) == 1
      assert Messages.feedback(messages)["message"] == "Reminder sent to Tom Becker."
      assert Messages.response(messages)["value"]["kind"] == "success"
    end

    test "a refused one says nothing of the kind", %{dossier: dossier, marcus: marcus} do
      assert {:error, messages} = remind(dossier, marcus)
      assert reminded(marcus) == 0
      refute Messages.feedback(messages)["message"] =~ "Reminder sent"
    end

    test "on a card, the question is under the card's record", %{dossier: dossier, tom: tom} do
      surface = approvers(dossier, tom)
      display = component(surface, "detail_lead_approver_field_decided_on")

      assert display["action"]["ask"]["path"] == "/detail/lead_approver/_ask_remind"
      assert display["action"]["style"] == "link"

      assert surface["dataModel"]["detail"]["lead_approver"]["_ask_remind"]["title"] ==
               "Send a reminder to Tom Becker now?"
    end
  end

  describe "a row action that asks first" do
    test "the entry and each row", %{dossier: dossier} do
      surface = build(DossierCloseUI, [])
      [close, reopen] = grid(surface)["rowActions"]

      assert close["ask"] == %{
               "path" => "_ask_close",
               "confirmLabel" => "Close",
               "cancelLabel" => "Cancel"
             }

      assert close["style"] == "link"
      refute Map.has_key?(reopen, "ask")
      refute Map.has_key?(reopen, "style")

      row = surface |> rows() |> Map.fetch!(dossier.id)

      assert row["_ask_close"] == %{
               "title" => "Close Harbour lease?",
               "body" => "Its owner, Ada, can open it again."
             }

      refute Map.has_key?(row, "_ask_reopen")
    end

    test "once run it names the row; one without a message keeps the library's words",
         %{dossier: dossier} do
      invoke = fn action ->
        ActionHandler.handle(
          DossierCloseUI,
          Messages.call("invoke", "dossier_close", %{"action" => action, "recordId" => dossier.id}),
          authorize?: false
        )
      end

      assert {:ok, closed} = invoke.("close")
      assert Messages.feedback(closed)["message"] == "Harbour lease is closed."
      assert Ash.get!(Dossier, dossier.id, authorize?: false).state == :closed

      assert {:ok, reopened} = invoke.("reopen")
      assert Messages.feedback(reopened)["message"] == "Reopen: done."
    end

    test "the basic catalog sends none of it", %{dossier: dossier} do
      surface = build(DossierCloseUI, catalog: :basic)
      refute inspect(surface["components"]) =~ "_ask_close"
      assert dossier
    end
  end

  describe "a badge help with the row's values" do
    test "fills them in, and a help missing one is left out",
         %{dossier: dossier, tom: tom, marcus: marcus, nobody: nobody} do
      rows = dossier |> approvers() |> rows()

      assert rows[marcus.id]["_badge_help_status"] ==
               "Signed by Marcus Chen on Oct 16 at 11:27 AM"

      assert rows[tom.id]["_badge_help_status"] == "Not decided yet"
      assert rows[nobody.id]["_badge_help_status"] == ""
    end

    test "on a card's badge too", %{dossier: dossier, marcus: marcus} do
      detail = approvers(dossier, marcus)["dataModel"]["detail"]["lead_approver"]
      assert detail["_badge_help_status"] == "Signed by Marcus Chen"
    end

    test "the row-layout helper", _context do
      assert AshA2ui.RowLayout.fill_values("{a} and {b}", [a: :x, b: :y], %{x: "1", y: 2}) ==
               "1 and 2"

      assert AshA2ui.RowLayout.fill_values("{a} and {c}", [a: :x], %{x: "1"}) == "1 and {c}"
      assert AshA2ui.RowLayout.fill_values("{a}", [a: :x], %{x: ""}) == ""
    end
  end

  describe "a card left out while its context has no record" do
    test "sits in a gate over its record, which only a chosen record opens",
         %{dossier: dossier, tom: tom} do
      without = approvers(dossier)

      assert component(without, "detail_gate_lead_approver") == %{
               "id" => "detail_gate_lead_approver",
               "component" => "List",
               "children" => %{
                 "componentId" => "detail_lead_approver",
                 "path" => "/detail/lead_approver/_record_shown"
               },
               "@catalogId" => component(without, "detail_gate_lead_approver")["@catalogId"]
             }

      assert "detail_gate_lead_approver" in component(without, "section_approvers")["children"]
      refute "detail_lead_approver" in component(without, "section_approvers")["children"]
      assert without["dataModel"]["detail"]["lead_approver"] == %{}

      with_record = approvers(dossier, tom)

      assert with_record["dataModel"]["detail"]["lead_approver"]["_record_shown"] == [
               %{"id" => "shown"}
             ]

      # a context of the same surface with no gated card carries no gate
      refute Map.has_key?(with_record["dataModel"]["detail"]["dossier"], "_record_shown")
    end

    test "choosing a record writes the gate open, and clearing it closes it",
         %{dossier: dossier, tom: tom} do
      call = fn name, extra ->
        ActionHandler.handle(
          DossierApproversUI,
          Messages.call(
            name,
            "dossier_approvers",
            Map.merge(%{"context" => "lead_approver", "contexts" => contexts(dossier)}, extra)
          ),
          authorize?: false
        )
      end

      select = &call.("context_select", %{"value" => &1})

      assert {:ok, chosen} = select.(tom.id)
      assert detail_write(chosen)["_record_shown"] == [%{"id" => "shown"}]

      assert {:ok, cleared} = call.("context_clear", %{})
      refute Map.has_key?(detail_write(cleared) || %{}, "_record_shown")
    end

    test "the basic catalog gates it too", %{dossier: dossier} do
      surface =
        build(DossierApproversUI, catalog: :basic, context_state: context_state(dossier))

      assert component(surface, "detail_gate_lead_approver")["component"] == "List"
    end
  end

  defp detail_write(messages) do
    Enum.find_value(messages, fn
      %{"updateDataModel" => %{"path" => "/detail/lead_approver", "value" => value}} -> value
      _other -> nil
    end)
  end

  describe "a section and its nav entry follow their components" do
    test "a section whose components are all gated carries their gates, and so does its entry",
         %{dossier: dossier} do
      root = dossier |> approvers() |> component("root")
      gates = ["/_rows_visible", "/detail/lead_approver/_record_shown"]

      assert root["sectionGates"] == %{"section_approvers" => gates}

      assert [facts, approvers] = root["nav"]["items"]
      refute Map.has_key?(facts, "gates")
      assert approvers["gates"] == gates
    end
  end

  describe "a section of tables only" do
    test "keeps its heading and its nav entry, as before 3.106", %{dossier: dossier} do
      [{module, _bytecode} | _] =
        Code.compile_string("""
        defmodule AshA2ui.ActionConfirmationTest.TablesOnlyUI do
          @moduledoc false
          use AshA2ui.Standalone

          a2ui do
            for_resource AshA2ui.Test.Dossier

            context :dossier do
              resource AshA2ui.Test.Dossier
              picker false
            end

            section_nav do
              nav_item :approvers, label: "Approvers", anchor: "approvers"
            end

            component :table, :approvers do
              section "Approvers"
              resource AshA2ui.Test.DossierApprover
              context_filter dossier_id: :dossier
              require_context [:dossier]
              hide_when_empty true
              fields [:name]
            end
          end
        end
        """)

      root = module |> build(context_state: context_state(dossier)) |> component("root")
      refute Map.has_key?(root, "sectionGates")
      refute root["nav"]["items"] |> hd() |> Map.has_key?("gates")
    end
  end

  describe "the success message on other paths" do
    test "a via action names the record it delegated with", %{dossier: dossier} do
      [{module, _bytecode} | _] =
        Code.compile_string("""
        defmodule AshA2ui.ActionConfirmationTest.ViaUI do
          @moduledoc false
          use AshA2ui.Standalone

          a2ui do
            for_resource AshA2ui.Test.Dossier
            surface_id "dossier_via"

            component :table do
              fields [:name]
              row_actions [:close]
            end

            action :close do
              via {AshA2ui.ActionConfirmationTest, :close_via, []}
              success_message "%{name} is closed for good."
            end
          end
        end
        """)

      assert {:ok, messages} =
               ActionHandler.handle(
                 module,
                 Messages.call("invoke", "dossier_via", %{
                   "action" => "close",
                   "recordId" => dossier.id
                 }),
                 authorize?: false
               )

      assert Messages.feedback(messages)["message"] == "Harbour lease is closed for good."
    end
  end

  @doc false
  def close_via(%{record: record}), do: {:ok, record}

  describe "metadata" do
    test "the question, its choices and the success message are extracted, placeholders kept" do
      msgids = DossierApproversUI |> Metadata.surface_messages() |> MapSet.new(&elem(&1, 1))

      for text <- [
            "Send a reminder to %{display_name} now?",
            "%{name} (%{company}) will get a reminder email now.",
            "Send reminder",
            "Reminder sent to %{display_name}.",
            "Signed by {who} on {when}"
          ],
          do: assert(MapSet.member?(msgids, text), "#{inspect(text)} is not extracted")
    end
  end

  describe "values as text" do
    test "fill keeps a placeholder the record does not name, and puts nothing for a missing value" do
      assert ActionConfirmation.fill(nil, "%{a} and %{b}", %{a: "x", b: nil}) == "x and "
      assert ActionConfirmation.fill(nil, nil, %{}) == nil
      assert ActionConfirmation.text_value(:open) == "open"
      assert ActionConfirmation.text_value(%Ash.ForbiddenField{}) == nil
    end
  end

  describe "the compile-time rules" do
    defp compile_ui(body, resource \\ "AshA2ui.Test.Dossier") do
      name = "AshA2ui.ActionConfirmationTest.Ui#{System.unique_integer([:positive])}"

      Warnings.capture(fn ->
        try do
          Code.compile_string("""
          defmodule #{name} do
            @moduledoc false
            use AshA2ui.Standalone

            a2ui do
              for_resource #{resource}
          #{body}
            end
          end
          """)
        rescue
          error -> IO.warn(Exception.message(error), [])
        end
      end)
    end

    defp table(row_actions),
      do: """
      component :table do
        fields [:name, :state]
        row_actions #{inspect(row_actions)}
      end
      """

    test "a sound action compiles" do
      assert compile_ui(
               table([:close]) <>
                 """
                 action :close do
                   style :link
                   success_message "%{name} closed."
                   confirmation do
                     title "Close %{name}?"
                     body "Owned by %{owner}, %{state_text}."
                   end
                 end
                 """
             ) == ""
    end

    test "words for an action no button that draws them runs" do
      assert compile_ui(
               table([]) <>
                 """
                 action :close do
                   confirmation do
                     title "Close?"
                   end
                 end
                 """
             ) =~ "no button that draws it runs the action"
    end

    test "a placeholder that is no field of the record" do
      assert compile_ui(
               table([:close]) <>
                 """
                 action :close do
                   success_message "%{nope} closed."
                 end
                 """
             ) =~ "names %{nope}, which is not a public attribute"
    end

    test "a confirmation with a blank title, prompt_fields or effects" do
      assert compile_ui(
               table([:close]) <>
                 """
                 action :close do
                   confirmation do
                     title " "
                   end
                 end
                 """
             ) =~ "blank title"

      assert compile_ui(
               table([:update]) <>
                 """
                 action :update do
                   prompt_fields [:name]
                   confirmation do
                     title "Rename?"
                   end
                 end
                 """
             ) =~ "and prompt_fields"
    end

    test "a row action that asks, on a table that draws plain buttons" do
      assert compile_ui("""
             component :table do
               display :board
               fields [:name, :state]
               row_actions [:close]
             end

             action :close do
               confirmation do
                 title "Close %{name}?"
               end
             end
             """) =~ "draws its row actions as plain buttons"
    end

    test "style :button, the default, is no declaration" do
      assert compile_ui(
               """
               component :table do
                 fields [:name, :state]
                 bulk_actions [:close]
               end
               """ <>
                 """
                 action :close do
                   style :button
                 end
                 """
             ) == ""
    end

    test "a confirmation with effects or optimistic" do
      assert compile_ui(
               table([:close]) <>
                 """
                 action :close do
                   optimistic :remove
                   confirmation do
                     title "Close?"
                   end
                 end
                 """
             ) =~ "and optimistic"
    end

    test "badge help values that do not match their texts, or name no field" do
      layout = fn values, help ->
        """
        component :table do
          fields [:name, :state]
          row_layout do
            title :name
            badge :state
            badge_help #{help}
            badge_help_values #{values}
          end
        end
        """
      end

      assert compile_ui(layout.(~s(who: :owner), ~s(closed: "Closed"))) =~
               "badge_help_values names who, but no badge_help text has {who}"

      assert compile_ui(layout.(~s(who: :owner), ~s(closed: "By {who} on {when}"))) =~
               "a badge_help text has {when}, but badge_help_values gives it no value"

      assert compile_ui(layout.(~s(who: :nope), ~s(closed: "By {who}"))) =~
               "badge_help_values who: :nope is not a public attribute"

      assert compile_ui(layout.(~s(who: :owner), ~s(closed: "By {who}"))) == ""
    end

    test "a card left out without a record: not lead, not with no_record_text" do
      card = fn opts ->
        """
        context :dossier do
          resource AshA2ui.Test.Dossier
          picker false
        end

        component :detail, :card do
          context :dossier
          fields [:name]
          hide_when_empty true
          #{opts}
        end
        """
      end

      assert compile_ui(card.("")) == ""
      assert compile_ui(card.("lead true")) =~ "with lead true"
      assert compile_ui(card.(~s(no_record_text "None."))) =~ "with no_record_text"
      assert compile_ui(card.("world :live")) =~ "world :live"
    end
  end
end
