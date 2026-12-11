defmodule AshA2ui.UploadTest do
  @moduledoc """
  Form fields that take files (admin catalog 3.41, `AshA2ui.Upload`): the
  field's wire, the files reaching the action on `submit_form`, a refused
  file refusing the submit, the stepped form's Next, and the compile-time
  rules. The LiveView side (allow_upload, the held submit) is in
  `test/live_renderer_test.exs`.
  """

  # Not async: capture_io(:stderr) captures a global device.
  use ExUnit.Case

  import ExUnit.CaptureIO

  alias AshA2ui.ActionHandler
  alias AshA2ui.ResolvedView
  alias AshA2ui.Test.{Messages, Packet, PacketStepsUI, PacketUI, SchemaHelper, UploadedFile}
  alias AshA2ui.Upload

  @fixture "test/fixtures/file_upload/surface.json"

  defp build(ui, catalog) do
    [%{"createSurface" => surface} = message] =
      AshA2ui.Info.build_surface(ui, catalog: catalog, authorize?: false)

    {message, surface}
  end

  defp component(surface, id), do: Enum.find(surface["components"], &(&1["id"] == id))

  defp upload_file(name, type, bytes) do
    path = Path.join(System.tmp_dir!(), "a2ui_upload_#{System.unique_integer([:positive])}")
    File.write!(path, bytes)
    on_exit(fn -> File.rm(path) end)
    %UploadedFile{path: path, filename: name, content_type: type}
  end

  defp submit(ui, values, opts) do
    message = Messages.call("submit_form", "packet", %{"values" => values})
    ActionHandler.handle(ui, message, [authorize?: false] ++ opts)
  end

  describe "the field" do
    test "an Ash.Type.File argument, or a list of them, takes files" do
      view = ResolvedView.resolve(PacketUI)

      assert %{attachments: attachments, cover: cover} = view.uploads
      assert view.fields.attachments.widget == :file_upload
      assert view.fields.cover.widget == :file_upload
      assert view.fields.title.widget == :text_field

      assert attachments == %Upload{
               field: :attachments,
               multiple: true,
               accept: [".pdf", "text/plain"],
               max_file_size: 1000,
               max_files: 3
             }

      assert cover == %Upload{
               field: :cover,
               multiple: false,
               accept: :any,
               max_file_size: 8_000_000,
               max_files: 1
             }

      assert ResolvedView.initial_form(view) == %{"attachments" => [], "cover" => []}
    end

    test "the admin catalog draws a fileUpload with its limits and words" do
      {message, surface} = build(PacketUI, :admin_v1)
      SchemaHelper.assert_valid_agent_message(message, catalogs: SchemaHelper.admin_catalogs())

      assert component(surface, "form_input_attachments") == %{
               "id" => "form_input_attachments",
               "component" => "fileUpload",
               "label" => "Supporting documents",
               "value" => %{"@path" => "/form/attachments"},
               "field" => "attachments",
               "multiple" => true,
               "accept" => [".pdf", "text/plain"],
               "maxFileSize" => 1000,
               "maxFiles" => 3,
               "hint" => "PDF or text, up to 1 KB each",
               "texts" => %{
                 "choose" => "Add documents",
                 "drop" => "or drag and drop them here",
                 "preview" => "Preview",
                 "remove" => "Remove",
                 "close" => "Close",
                 "noPreview" => "This file can't be shown here.",
                 "notAccepted" => "This file type isn't accepted.",
                 "tooLarge" => "This file is larger than 1 KB.",
                 "tooMany" => "Only 3 files can be attached.",
                 "failed" => "This file couldn't be uploaded. Try again."
               }
             }

      cover = component(surface, "form_input_cover")
      assert cover["multiple"] == false
      assert cover["accept"] == []
      assert cover["texts"]["choose"] == "Choose a file"
      assert cover["texts"]["drop"] == "or drag and drop it here"
      refute Map.has_key?(cover, "hint")

      assert surface["dataModel"]["form"] == %{"attachments" => [], "cover" => []}

      # The surface the renderer tests draw (test/js/ash_admin_file_upload.test.mjs).
      fixture = %{
        "components" => [component(surface, "form_input_attachments")],
        "dataModel" => %{"form" => surface["dataModel"]["form"], "errors" => %{}}
      }

      if System.get_env("RECORD_UPLOAD_FIXTURE") do
        File.mkdir_p!(Path.dirname(@fixture))
        File.write!(@fixture, Jason.encode_to_iodata!(fixture, pretty: true))
      end

      assert Jason.decode!(File.read!(@fixture)) == fixture
    end

    test "the basic catalog draws nothing for it" do
      {message, surface} = build(PacketUI, :basic)
      SchemaHelper.assert_valid_agent_message(message)

      assert component(surface, "form_input_attachments") == %{
               "id" => "form_input_attachments",
               "component" => "Column",
               "children" => []
             }
    end

    test "sizes read in decimal units" do
      assert Upload.size_text(0) == "0 B"
      assert Upload.size_text(999) == "999 B"
      assert Upload.size_text(1000) == "1 KB"
      assert Upload.size_text(86_000) == "86 KB"
      assert Upload.size_text(1_200_000) == "1.2 MB"
      assert Upload.size_text(999_999) == "1000 KB"
      assert Upload.size_text(100_000_000) == "100 MB"
      assert Upload.size_text(2_500_000_000) == "2.5 GB"
    end

    test "LiveView's options come from the field's limits" do
      assert Upload.allow_opts(ResolvedView.resolve(PacketUI).uploads.attachments) == [
               accept: [".pdf", "text/plain"],
               max_entries: 3,
               max_file_size: 1000,
               auto_upload: true
             ]
    end
  end

  describe "submit_form" do
    test "the files that arrived reach the action, never the client's descriptions" do
      values = %{
        "title" => "Quarterly",
        "attachments" => [%{"id" => "f1", "name" => "forged.pdf", "type" => "", "size" => 1}],
        "cover" => [%{"id" => "f2", "name" => "forged.png", "type" => "", "size" => 1}]
      }

      files = %{
        "attachments" =>
          {:ok,
           [
             upload_file("a.pdf", "application/pdf", "%PDF-a"),
             upload_file("b.txt", "text/plain", "bee")
           ]},
        "cover" => {:ok, [upload_file("cover.png", "image/png", "png")]}
      }

      assert {:ok, messages} = submit(PacketUI, values, uploads: files)
      assert %{"value" => %{"kind" => "success"}} = Messages.response(messages)

      [packet] = Ash.read!(Packet, authorize?: false)
      assert packet.title == "Quarterly"
      assert packet.cover_name == "cover.png"

      assert packet.received == [
               %{"name" => "a.pdf", "type" => "application/pdf", "bytes" => "%PDF-a"},
               %{"name" => "b.txt", "type" => "text/plain", "bytes" => "bee"}
             ]
    end

    test "without files the action's defaults stand" do
      values = %{"title" => "Empty", "attachments" => [%{"id" => "x", "name" => "x"}]}
      assert {:ok, _messages} = submit(PacketUI, values, [])

      packet = Packet |> Ash.read!(authorize?: false) |> Enum.find(&(&1.title == "Empty"))
      assert packet.received == []
      assert packet.cover_name == nil
    end

    test "a file that did not arrive refuses the submit at its field, naming the file" do
      files = %{
        "attachments" => {:error, [{"big.pdf", :too_large}, {"notes.exe", :not_accepted}]}
      }

      assert {:error, messages} = submit(PacketUI, %{"title" => "Refused"}, uploads: files)

      assert %{"error" => %{"code" => "VALIDATION_FAILED"}} = Messages.response(messages)

      assert Enum.any?(messages, fn
               %{"updateDataModel" => %{"path" => "/errors/attachments", "value" => text}} ->
                 text ==
                   "big.pdf: This file is larger than 1 KB. " <>
                     "notes.exe: This file type isn't accepted."

               _other ->
                 false
             end)

      refute Packet |> Ash.read!(authorize?: false) |> Enum.any?(&(&1.title == "Refused"))
    end

    test "Next on a stepped form never judges the files" do
      message =
        Messages.call("wizard_next", "packet_steps", %{
          "index" => 0,
          "values" => %{"attachments" => [%{"id" => "x", "name" => "a.pdf"}]}
        })

      assert {:ok, messages} = ActionHandler.handle(PacketStepsUI, message, authorize?: false)

      refute Enum.any?(
               messages,
               &match?(%{"updateDataModel" => %{"path" => "/errors/" <> _}}, &1)
             )
    end
  end

  describe "the verifier" do
    defp compile_ui(body) do
      name = "AshA2ui.Test.UploadVerifier#{System.unique_integer([:positive])}"

      capture_io(:stderr, fn ->
        try do
          Code.compile_string("""
          defmodule #{name} do
            @moduledoc false
            use AshA2ui.Standalone

            a2ui do
              for_resource AshA2ui.Test.Packet

              component :form do
                create_action :create
                fields [:title, :attachments, :cover]
              end

          #{body}
            end
          end
          """)
        rescue
          error -> IO.puts(:stderr, Exception.message(error))
        end
      end)
    end

    test "refuses file limits on an argument that is no file" do
      assert compile_ui("""
             argument :title do
               max_file_size 10
             end
             """) =~ ~r/no argument of the resource's actions|no file argument/
    end

    test "refuses max_files on a single file" do
      assert compile_ui("""
             argument :cover do
               max_files 2
             end
             """) =~ ~r/argument :cover takes one file/
    end

    test "refuses an accept entry that is neither an extension nor a MIME type" do
      assert compile_ui("""
             argument :attachments do
               accept ["pdf"]
             end
             """) =~ ~r/accept entry "pdf" is neither/
    end

    test "takes extensions and MIME types" do
      assert compile_ui("""
             argument :attachments do
               accept [".pdf", "image/*", "application/vnd.ms-excel"]
             end
             """) == ""
    end
  end
end
