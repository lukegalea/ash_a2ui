defmodule AshA2ui.ContextFormTest do
  @moduledoc """
  A form bound to a context (`AshA2ui.ContextForm`): open on the record the
  context selects, its submit running the update on that record read again
  as the actor (never on an id the client sends), the files of its upload
  fields, the record tasks it has none of, and the compile-time rules.
  """

  # Not async: capture_io(:stderr) captures a global device.
  use ExUnit.Case

  import ExUnit.CaptureIO

  alias AshA2ui.ActionHandler
  alias AshA2ui.ResolvedView
  alias AshA2ui.Test.{Docket, DocketUI, Messages, SchemaHelper, UploadedFile}

  @owner %{id: "owner"}
  @stranger %{id: "stranger"}

  defp docket!(attrs \\ %{}) do
    Docket
    |> Ash.Changeset.for_create(:create, Map.merge(%{title: "First", owner_id: "owner"}, attrs))
    |> Ash.create!(authorize?: false)
  end

  defp contexts(docket), do: %{"docket" => %{"value" => docket.id, "label" => docket.title}}

  defp build(ui, catalog, docket, actor \\ @owner) do
    state =
      if docket,
        do: AshA2ui.Info.context_state_for(ui, %{"docket" => docket.id}, actor: actor),
        else: %{}

    [%{"createSurface" => surface} = message] =
      AshA2ui.Info.build_surface(ui, catalog: catalog, actor: actor, context_state: state)

    {message, surface}
  end

  defp component(surface, id), do: Enum.find(surface["components"], &(&1["id"] == id))

  defp writes(messages, path) do
    for %{"updateDataModel" => %{"path" => ^path, "value" => value}} <- messages, do: value
  end

  defp submit(docket, values, opts) do
    context =
      %{"values" => values, "contexts" => contexts(docket)}
      |> Map.merge(Keyword.get(opts, :context, %{}))

    message = Messages.call("submit_form", "docket", context)
    ActionHandler.handle(DocketUI, message, Keyword.delete(opts, :context))
  end

  defp upload_file(name, bytes) do
    path = Path.join(System.tmp_dir!(), "a2ui_context_form_#{System.unique_integer([:positive])}")
    File.write!(path, bytes)
    on_exit(fn -> File.rm(path) end)
    %UploadedFile{path: path, filename: name, content_type: "application/pdf"}
  end

  describe "the surface" do
    test "the form names its context and runs no create" do
      view = ResolvedView.resolve(DocketUI)

      assert view.form_context == :docket
      assert view.update_action == :attach_copy
      assert view.create_action == nil
      assert Map.keys(view.uploads) == [:copy]
    end

    test "opens on the context's record, in edit mode, with no Cancel" do
      docket = docket!(%{note: "kept"})

      for catalog <- [:basic, :admin_v1] do
        {message, surface} = build(DocketUI, catalog, docket)

        catalogs =
          if catalog == :admin_v1,
            do: SchemaHelper.admin_catalogs(),
            else: Messages.catalogs()

        SchemaHelper.assert_valid_agent_message(message, catalogs: catalogs)

        data = surface["dataModel"]
        assert data["form"] == %{"id" => docket.id, "note" => "kept", "copy" => []}
        assert data["ui"]["intent"] == "edit"

        assert %{
                 "mode" => "edit",
                 "record_id" => record_id,
                 "title" => "Attach the signed copy",
                 "primary_label" => "Attach copy",
                 "form_visible" => [_],
                 "submit_visible" => [_]
               } = data["ui"]["panel"]

        assert record_id == docket.id
        refute component(surface, "form_cancel_button")
      end

      {_message, surface} = build(DocketUI, :admin_v1, docket)
      assert component(surface, "action_bar")["children"] == []
      assert component(surface, "record_panel")["inline"] == true

      {_message, surface} = build(DocketUI, :basic, docket)
      assert component(surface, "form_footer")["children"] == ["form_submit_slot"]
    end

    test "is closed while the context has no record" do
      {_message, surface} = build(DocketUI, :basic, nil)

      assert surface["dataModel"]["form"] == %{"copy" => []}
      assert surface["dataModel"]["ui"]["intent"] == "browse"
      assert surface["dataModel"]["ui"]["panel"]["mode"] == nil
    end

    test "is closed on a record the actor cannot read" do
      docket = docket!()
      {_message, surface} = build(DocketUI, :basic, docket, @stranger)

      assert surface["dataModel"]["ui"]["panel"]["mode"] == nil
    end
  end

  describe "the submit" do
    test "updates the context's record and stays open on it" do
      docket = docket!()

      assert {:ok, messages} = submit(docket, %{"note" => "signed"}, actor: @owner)
      assert Messages.feedback(messages)["kind"] == "success"
      assert Ash.get!(Docket, docket.id, authorize?: false).note == "signed"

      assert [%{"id" => id, "note" => "signed", "copy" => []}] = writes(messages, "/form")
      assert id == docket.id
      assert [%{"mode" => "edit", "record_id" => ^id}] = writes(messages, "/ui/panel")
      assert writes(messages, "/ui/intent") == ["edit"]
      assert [%{"note" => "signed"}] = writes(messages, "/detail/docket")
    end

    test "never runs on the id the client sends" do
      docket = docket!()
      other = docket!(%{title: "Second"})

      assert {:ok, _messages} =
               submit(docket, %{"note" => "signed", "id" => other.id},
                 actor: @owner,
                 context: %{"recordId" => other.id}
               )

      assert Ash.get!(Docket, docket.id, authorize?: false).note == "signed"
      assert Ash.get!(Docket, other.id, authorize?: false).note == nil
    end

    test "a record the actor cannot read is refused and left as it was" do
      docket = docket!()

      assert {:error, messages} = submit(docket, %{"note" => "signed"}, actor: @stranger)
      assert Messages.feedback(messages)["kind"] == "error"
      assert Ash.get!(Docket, docket.id, authorize?: false).note == nil
    end

    test "takes its upload field's files" do
      docket = docket!()
      file = upload_file("signed.pdf", "%PDF-1.7")

      assert {:ok, messages} =
               submit(docket, %{"copy" => [%{"name" => "signed.pdf"}]},
                 actor: @owner,
                 uploads: %{"copy" => {:ok, [file]}}
               )

      assert Ash.get!(Docket, docket.id, authorize?: false).copy_name == "signed.pdf"
      assert [%{"copy_name" => "signed.pdf"}] = writes(messages, "/detail/docket")
    end
  end

  describe "the context" do
    test "a selection fills the form and a clear closes it" do
      docket = docket!()

      select =
        Messages.call("context_select", "docket", %{"context" => "docket", "value" => docket.id})

      assert {:ok, messages} = ActionHandler.handle(DocketUI, select, actor: @owner)
      assert [%{"id" => id}] = writes(messages, "/form")
      assert id == docket.id
      assert writes(messages, "/ui/intent") == ["edit"]

      clear =
        Messages.call("context_clear", "docket", %{
          "context" => "docket",
          "contexts" => contexts(docket)
        })

      assert {:ok, messages} = ActionHandler.handle(DocketUI, clear, actor: @owner)
      assert writes(messages, "/form") == [%{"copy" => []}]
      assert writes(messages, "/ui/intent") == ["browse"]
    end

    test "the record tasks are refused" do
      docket = docket!()

      for name <- ~w(start_create view_record start_edit cancel_record_task) do
        message = Messages.call(name, "docket", %{"recordId" => docket.id})
        assert {:error, messages} = ActionHandler.handle(DocketUI, message, actor: @owner)
        assert Messages.feedback(messages)["message"] =~ "edits its context's record"
      end
    end
  end

  describe "the verifier" do
    defp compile_ui(form, contexts \\ nil) do
      name = "AshA2ui.Test.ContextFormVerifier#{System.unique_integer([:positive])}"

      contexts =
        contexts ||
          """
          context :docket do
            resource AshA2ui.Test.Docket
            picker false
          end
          """

      capture_io(:stderr, fn ->
        try do
          Code.compile_string("""
          defmodule #{name} do
            @moduledoc false
            use AshA2ui.Standalone

            a2ui do
              for_resource AshA2ui.Test.Docket
          #{contexts}
              component :form do
          #{form}
              end
            end
          end
          """)
        rescue
          error -> IO.puts(:stderr, Exception.message(error))
        end
      end)
    end

    test "accepts a form bound to a context" do
      assert compile_ui("""
             context :docket
             update_action :attach_copy
             fields [:note]
             """) == ""
    end

    test "refuses an undeclared context" do
      assert compile_ui("""
             context :nothing
             update_action :attach_copy
             """) =~ ":nothing is not a declared context"
    end

    test "refuses a context over another resource" do
      assert compile_ui(
               """
               context :packet
               update_action :attach_copy
               """,
               """
               context :packet do
                 resource AshA2ui.Test.Packet
                 picker false
               end
               """
             ) =~ "a form's context must be over the surface's resource"
    end

    test "refuses a context form without an update_action, or with a create_action" do
      assert compile_ui("context :docket") =~ "must declare the update_action"

      assert compile_ui("""
             context :docket
             update_action :attach_copy
             create_action :create
             """) =~ "creates none"
    end

    test "refuses steps" do
      assert compile_ui("""
             context :docket
             update_action :attach_copy
             fields [:note]

             step :one do
               fields [:note]
             end
             """) =~ "does not take steps"
    end
  end
end
