# Phoenix-only: under NO_PHOENIX the LiveRenderer and the test endpoint do not
# exist, so nothing here should even compile.
if Code.ensure_loaded?(Phoenix.LiveView) do
  defmodule AshA2ui.DocumentPaneShownWhenLiveTest do
    @moduledoc """
    Admin catalog 3.94: a document pane with `shown_when` opens by default on
    a record whose field is true, the address still winning when it says
    `shown` or `hidden`. Unstubbed, over a shared table: each test makes its
    own drafts and names them in the address.
    """

    use ExUnit.Case, async: true

    import Phoenix.ConnTest
    import Phoenix.LiveViewTest

    alias AshA2ui.Test.{FilledDraft, Messages, Surface}
    alias Plug.Conn.Query

    @endpoint AshA2ui.Test.Endpoint
    @path "/live-renderer/filled-draft"

    defp draft(filled) do
      Ash.create!(
        FilledDraft,
        %{title: "Draft #{System.unique_integer([:positive])}", filled: filled},
        authorize?: false
      )
    end

    defp path(draft, params \\ %{}),
      do: @path <> "?" <> Query.encode(Map.put(params, "ctx", %{"draft" => draft.id}))

    # The pane as the bootstrap drew it, and as the page around it is told.
    defp open(path) do
      conn = Plug.Test.init_test_session(build_conn(), %{})
      {:ok, view, _html} = live(conn, path)
      assert_push_event(view, "a2ui:messages", %{messages: messages}, 1_000)
      data = Surface.data_model(messages)
      {view, data["ui"]["documents"]["document"]["shown"]}
    end

    defp assigns(view) do
      assigns = :sys.get_state(view.pid).socket.assigns
      {assigns.ash_a2ui_document_state, assigns.ash_a2ui_document_shown}
    end

    defp shown_updates(messages) do
      for %{"updateDataModel" => %{"path" => "/ui/documents/document/shown", "value" => value}} <-
            messages,
          do: value
    end

    defp eventually(fun, tries \\ 100) do
      cond do
        fun.() -> true
        tries == 0 -> false
        true -> Process.sleep(20) && eventually(fun, tries - 1)
      end
    end

    test "a record whose field is true opens the pane with no parameter; another does not" do
      filled = draft(true)
      blank = draft(false)

      {view, shown} = open(path(filled))
      assert shown == true
      assert assigns(view) == {%{"document" => true}, %{"document" => true}}

      {view, shown} = open(path(blank))
      assert shown == false
      assert assigns(view) == {%{}, %{}}
    end

    test "?document=hidden keeps it closed, and ?document=shown opens it, on any record" do
      {view, shown} = open(path(draft(true), %{"document" => "hidden"}))
      assert shown == false
      assert assigns(view) == {%{}, %{}}

      {view, shown} = open(path(draft(false), %{"document" => "shown"}))
      assert shown == true
      assert assigns(view) == {%{"document" => true}, %{"document" => true}}
    end

    test "the switch writes both words, and back and forward replay them" do
      filled = draft(true)
      {view, true} = open(path(filled, %{"tab" => "notes"}))

      hide = %{"pane" => "document", "shown" => false}
      render_hook(view, "a2ui:message", Messages.call("document_pane", "filled_draft", hide))

      hidden = assert_patch(view)
      assert Query.decode(URI.parse(hidden).query)["document"] == "hidden"
      assert Query.decode(URI.parse(hidden).query)["tab"] == "notes"
      assert eventually(fn -> assigns(view) == {%{}, %{}} end)

      show = %{"pane" => "document", "shown" => true}
      render_hook(view, "a2ui:message", Messages.call("document_pane", "filled_draft", show))

      shown = assert_patch(view)
      assert Query.decode(URI.parse(shown).query)["document"] == "shown"

      # Back to the closed address, then to the first, which said nothing:
      # the record opens it again.
      render_patch(view, hidden)
      assert_push_event(view, "a2ui:messages", %{messages: messages})
      assert shown_updates(messages) == [false]

      render_patch(view, path(filled, %{"tab" => "notes"}))
      assert_push_event(view, "a2ui:messages", %{messages: messages})
      assert shown_updates(messages) == [true]
      assert assigns(view) == {%{"document" => true}, %{"document" => true}}
    end

    test "a context change to a record that does not open it closes it" do
      filled = draft(true)
      blank = draft(false)
      {view, true} = open(path(filled))

      render_hook(
        view,
        "a2ui:message",
        Messages.call("context_select", "filled_draft", %{
          "context" => "draft",
          "value" => blank.id
        })
      )

      assert_push_event(view, "a2ui:messages", %{messages: messages}, 1_000)
      assert shown_updates(messages) == [false]
      assert assigns(view) == {%{}, %{}}
    end
  end
end
