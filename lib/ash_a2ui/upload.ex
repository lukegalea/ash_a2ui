defmodule AshA2ui.Upload do
  @moduledoc """
  A form field that takes files (admin catalog 3.41): a field of a `:form`
  component whose name is an `Ash.Type.File` argument of the form's action,
  one file (`:file`) or several (`{:array, :file}`).

  Its limits are declared on the `argument` entity of that name:

      argument :attachments do
        label "Supporting documents"
        help "PDF, DOC or DOCX, up to 100 MB each"
        accept [".pdf", ".doc", ".docx"]
        max_file_size 100_000_000
        max_files 10
      end

  `accept` is a list of file extensions (`".pdf"`) and MIME types
  (`"application/pdf"`, `"image/*"`), as `Phoenix.LiveView.allow_upload/3`
  takes them; all files are accepted when it is not declared.
  `max_file_size` is in bytes (default #{8_000_000}, LiveView's).
  `max_files` caps a list argument (default 10); a single-file argument
  takes one.

  ## Where the files are, and when they move

  The browser holds the chosen files until the form is submitted. Each one
  is checked when it is chosen, on its own: a file of a type the field does
  not accept, too large, or one too many is listed with its own error and
  left out, and the files already chosen stay. The field's value in the
  data model, `/form/<field>`, describes them (`[%{"id", "name", "type",
  "size"}]`) so the surface can draw them; the files themselves live in the
  renderer's upload store, by surface and field, which outlives a live
  navigation. A flow whose pages are different LiveViews finds the files
  again when the person comes back to the page.

  On `submit_form`, the renderer sends the files through LiveView's own
  upload channel (`allow_upload/3`, a hidden `live_file_input`, see
  `AshA2ui.LiveRenderer`) and the submit after them. The LiveView waits
  until every file has arrived, checks each one again (LiveView's `accept`,
  `max_file_size` and `max_entries`), and hands them to the action as
  `Plug.Upload` structs, which `Ash.Type.File` casts. The descriptions the
  client sent at `/form/<field>` never reach the action. See ADR 0017.

  A flow's later page takes files the same way without a form (admin
  catalog 3.43, ADR 0018): a `carried_document`'s `fields` name file
  arguments of the document's action, drawn as upload fields above its bar
  and sent with its `document_submit` (`resolve_carried/2`).

  The basic catalog draws no upload field.
  """

  import AshA2ui.Gettext, only: [msg: 1, msg_plural: 2]

  alias Ash.Resource.Info, as: ResourceInfo
  alias AshA2ui.L10n

  @default_max_file_size 8_000_000
  @default_max_files 10

  defstruct [
    :field,
    multiple: false,
    accept: :any,
    max_file_size: @default_max_file_size,
    max_files: 1
  ]

  @type t :: %__MODULE__{
          field: atom,
          multiple: boolean,
          accept: :any | [String.t()],
          max_file_size: pos_integer,
          max_files: pos_integer
        }

  @doc "The default `max_file_size`, in bytes (LiveView's default)."
  @spec default_max_file_size() :: pos_integer
  def default_max_file_size, do: @default_max_file_size

  @doc "The default `max_files` of a list argument."
  @spec default_max_files() :: pos_integer
  def default_max_files, do: @default_max_files

  @doc """
  `:one` for an `Ash.Type.File` type, `:many` for a list of them, `nil` for
  any other type.
  """
  @spec kind(term) :: :one | :many | nil
  def kind({:array, type}), do: if(file?(type), do: :many)
  def kind(type), do: if(file?(type), do: :one)

  defp file?(type) when is_atom(type) and not is_nil(type),
    do: Ash.Type.get_type(type) == Ash.Type.File

  defp file?(_type), do: false

  @doc """
  The upload fields of a form: each field of `form` that is an
  `Ash.Type.File` argument (or a list of them) of one of `actions` (the
  form's create and update actions), with the limits its `argument` entity
  declares (`arguments`, by name). `%{}` without a form.
  """
  @spec resolve(Ash.Resource.t(), map | nil, [atom | nil], %{atom => AshA2ui.Argument.t()}) ::
          %{atom => t()}
  def resolve(_resource, nil, _actions, _arguments), do: %{}

  def resolve(resource, form, actions, arguments) do
    action_arguments =
      for name <- actions,
          name,
          action = ResourceInfo.action(resource, name),
          action,
          argument <- action.arguments,
          do: argument

    for field <- form.fields || [],
        %{type: type} <- [Enum.find(action_arguments, &(&1.name == field))],
        kind = kind(type),
        kind,
        into: %{} do
      {field, new(field, kind, Map.get(arguments, field))}
    end
  end

  @doc """
  The upload fields of a surface's carried documents (admin catalog 3.43):
  each of a `carried_document`'s `fields` that is an `Ash.Type.File`
  argument (or a list of them) of the document's action, on the resource
  of the module declaring it, with the limits this surface's `argument`
  entity declares. A field that is no file argument of that action is
  left out (the verifier refuses it when it can see `from`).
  """
  @spec resolve_carried([AshA2ui.EditableDocument.t()], %{atom => AshA2ui.Argument.t()}) ::
          %{atom => t()}
  def resolve_carried(documents, arguments) do
    for %{carried: %{fields: [_ | _] = fields, resource: resource}, action: action} <- documents,
        upload <- resolve(resource, %{fields: fields}, [action], arguments),
        into: %{},
        do: upload
  end

  defp new(field, kind, argument) do
    argument = argument || %AshA2ui.Argument{name: field}

    %__MODULE__{
      field: field,
      multiple: kind == :many,
      accept: argument.accept || :any,
      max_file_size: argument.max_file_size || @default_max_file_size,
      max_files: if(kind == :many, do: argument.max_files || @default_max_files, else: 1)
    }
  end

  @doc """
  The `Phoenix.LiveView.allow_upload/3` options for the field: its
  `accept`, `max_entries` and `max_file_size`, uploaded as soon as the
  renderer hands the files over (`auto_upload: true`).
  """
  @spec allow_opts(t()) :: keyword
  def allow_opts(%__MODULE__{} = upload) do
    [
      accept: upload.accept,
      max_entries: upload.max_files,
      max_file_size: upload.max_file_size,
      auto_upload: true
    ]
  end

  @doc """
  The field's props on the admin `fileUpload` component, beyond its id,
  label and bindings: its limits and every word it draws, translated.
  `placeholder` and `help` are the argument's, already translated.
  """
  @spec props(t(), L10n.t() | nil, String.t() | nil, String.t() | nil) :: map
  def props(%__MODULE__{} = upload, l10n, placeholder, help) do
    %{
      "field" => Atom.to_string(upload.field),
      "multiple" => upload.multiple,
      "accept" => if(upload.accept == :any, do: [], else: upload.accept),
      "maxFileSize" => upload.max_file_size,
      "maxFiles" => upload.max_files,
      "texts" => texts(upload, l10n, placeholder)
    }
    |> put_present("hint", help)
  end

  defp texts(upload, l10n, placeholder) do
    {choose, drop} =
      if upload.multiple,
        do: {msg("Choose files"), msg("or drag and drop them here")},
        else: {msg("Choose a file"), msg("or drag and drop it here")}

    %{
      "choose" => placeholder || L10n.t(l10n, choose),
      "drop" => L10n.t(l10n, drop),
      "preview" => L10n.t(l10n, msg("Preview")),
      "remove" => L10n.t(l10n, msg("Remove")),
      "close" => L10n.t(l10n, msg("Close")),
      "noPreview" => L10n.t(l10n, msg("This file can't be shown here.")),
      "notAccepted" => error_text(upload, :not_accepted, l10n),
      "tooLarge" => error_text(upload, :too_large, l10n),
      "tooMany" => error_text(upload, :too_many_files, l10n),
      "failed" => error_text(upload, :failed, l10n)
    }
  end

  @doc """
  The words for one file's problem: `:not_accepted`, `:too_large`,
  `:too_many_files`, or anything else (a failed transfer).
  """
  @spec error_text(t(), term, L10n.t() | nil) :: String.t()
  def error_text(_upload, :not_accepted, l10n),
    do: L10n.t(l10n, msg("This file type isn't accepted."))

  def error_text(upload, :too_large, l10n),
    do:
      L10n.t(l10n, msg("This file is larger than %{size}."),
        size: size_text(upload.max_file_size)
      )

  def error_text(upload, :too_many_files, l10n) do
    L10n.tn(
      l10n,
      msg_plural("Only %{count} file can be attached.", "Only %{count} files can be attached."),
      upload.max_files,
      count: upload.max_files
    )
  end

  def error_text(_upload, _reason, l10n),
    do: L10n.t(l10n, msg("This file couldn't be uploaded. Try again."))

  @doc """
  The field's error after a submit whose files did not all arrive: one
  `"<file name>: <problem>"` per file, joined by spaces.
  """
  @spec problems_text(t(), [{String.t(), term}], L10n.t() | nil) :: String.t()
  def problems_text(upload, problems, l10n) do
    Enum.map_join(problems, " ", fn {name, reason} ->
      L10n.t(l10n, msg("%{name}: %{problem}"),
        name: name,
        problem: error_text(upload, reason, l10n)
      )
    end)
  end

  @doc """
  A size in bytes as people read it, in decimal units: `"86 KB"`,
  `"1.2 MB"`, `"100 MB"`. The renderer writes a file's size the same way.

      iex> AshA2ui.Upload.size_text(100_000_000)
      "100 MB"

      iex> AshA2ui.Upload.size_text(1_250_000)
      "1.3 MB"

      iex> AshA2ui.Upload.size_text(512)
      "512 B"
  """
  @spec size_text(non_neg_integer) :: String.t()
  def size_text(bytes) when bytes < 1000, do: "#{bytes} B"

  def size_text(bytes) do
    {value, unit} =
      Enum.reduce_while([{"KB", 1.0e3}, {"MB", 1.0e6}, {"GB", 1.0e9}], nil, fn {unit, scale},
                                                                               _acc ->
        value = bytes / scale
        if value < 1000 or unit == "GB", do: {:halt, {value, unit}}, else: {:cont, nil}
      end)

    "#{one_decimal(value)} #{unit}"
  end

  defp one_decimal(value) do
    rounded = Float.round(value, 1)

    if rounded == Float.round(rounded),
      do: Integer.to_string(trunc(rounded)),
      else: Float.to_string(rounded)
  end

  @doc """
  Writes the files that arrived with a submit into a form's values,
  replacing whatever the client sent under each upload field: the list for
  a list argument, the one file (or `nil`) for a single one. A field with
  no files sent is dropped from the values, so the action's default stands.
  `files` maps a field name (a string) to its files.
  """
  @spec put_files(map, %{atom => t()}, %{String.t() => [term]}) :: map
  def put_files(values, uploads, files) when is_map(values) do
    Enum.reduce(uploads, values, fn {field, upload}, acc ->
      key = Atom.to_string(field)
      put_sent(acc, key, upload, Map.get(files, key))
    end)
  end

  def put_files(values, _uploads, _files), do: values

  defp put_sent(values, key, %{multiple: true}, [_ | _] = sent), do: Map.put(values, key, sent)
  defp put_sent(values, key, _upload, [first | _rest]), do: Map.put(values, key, first)
  defp put_sent(values, key, _upload, _none), do: Map.delete(values, key)

  defp put_present(map, _key, nil), do: map
  defp put_present(map, key, value), do: Map.put(map, key, value)
end
