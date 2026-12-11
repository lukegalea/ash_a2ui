defmodule AshA2ui.Test.Packet do
  @moduledoc """
  Fixture resource for form fields that take files (admin catalog 3.41,
  `AshA2ui.Upload`): `:create` takes a list of files (`attachments`) and one
  file (`cover`), and records what each one held, so a test can see the
  action got the bytes, the name and the type.
  """

  use Ash.Resource,
    domain: AshA2ui.Test.Domain,
    data_layer: Ash.DataLayer.Ets

  ets do
    private? true
  end

  attributes do
    uuid_primary_key :id
    attribute :title, :string, public?: true, allow_nil?: false
    attribute :received, {:array, :map}, public?: true, default: []
    attribute :cover_name, :string, public?: true
  end

  actions do
    defaults [:read]

    create :create do
      accept [:title]
      argument :attachments, {:array, :file}, default: []
      argument :cover, :file

      change fn changeset, _context ->
        files = Ash.Changeset.get_argument(changeset, :attachments) || []

        received =
          Enum.map(files, fn file ->
            {:ok, name} = Ash.Type.File.filename(file)
            {:ok, type} = Ash.Type.File.content_type(file)
            {:ok, path} = Ash.Type.File.path(file)
            %{"name" => name, "type" => type, "bytes" => File.read!(path)}
          end)

        cover =
          case Ash.Changeset.get_argument(changeset, :cover) do
            nil -> nil
            file -> file |> Ash.Type.File.filename() |> elem(1)
          end

        # The LiveView tests read what arrived from here (the Ets table is
        # the LiveView process's own).
        case Application.get_env(:ash_a2ui, :live_renderer_test_listener) do
          pid when is_pid(pid) -> send(pid, {:packet_received, received})
          _none -> :ok
        end

        changeset
        |> Ash.Changeset.force_change_attribute(:received, received)
        |> Ash.Changeset.force_change_attribute(:cover_name, cover)
      end
    end
  end
end

defmodule AshA2ui.Test.PacketUI do
  @moduledoc """
  A form whose `attachments` take up to three PDF or text files of at most
  1 KB each, and one `cover` file of any type.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Packet
    surface_id "packet"

    component :form do
      create_action :create
      fields [:title, :attachments, :cover]
    end

    argument :attachments do
      label "Supporting documents"
      help "PDF or text, up to 1 KB each"
      placeholder "Add documents"
      accept [".pdf", "text/plain"]
      max_file_size 1000
      max_files 3
    end
  end
end

defmodule AshA2ui.Test.PacketStepsUI do
  @moduledoc "The packet's form in two steps, the files on the first."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Packet
    surface_id "packet_steps"

    component :form do
      create_action :create
      fields [:attachments, :title]

      step :files do
        fields [:attachments]
      end

      step :details do
        fields [:title]
      end
    end
  end
end

defmodule AshA2ui.Test.UploadedFile do
  @moduledoc """
  A file as a transport hands it to `AshA2ui.ActionHandler.handle/3`'s
  `:uploads`, without Plug (the NO_PHOENIX job has none): a path, a name and
  a type that `Ash.Type.File` casts.
  """

  @behaviour Ash.Type.File.Implementation

  defstruct [:path, :filename, :content_type]

  @impl Ash.Type.File.Implementation
  def path(%__MODULE__{path: path}), do: {:ok, path}

  @impl Ash.Type.File.Implementation
  def open(%__MODULE__{path: path}, modes), do: File.open(path, modes)

  @impl Ash.Type.File.Implementation
  def filename(%__MODULE__{filename: filename}), do: {:ok, filename}

  @impl Ash.Type.File.Implementation
  def content_type(%__MODULE__{content_type: content_type}), do: {:ok, content_type}

  defimpl Ash.Type.File.Source do
    def implementation(_file), do: {:ok, AshA2ui.Test.UploadedFile}
  end
end
