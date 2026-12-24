defmodule AshA2ui.Argument do
  @moduledoc """
  Target struct for the `argument` DSL entity: how the surface names one
  action argument wherever it draws it as an input (a form field, a prompt
  field, a report or chart param, an editable document's value or rows
  table), and, for a list-of-maps argument, each key of its items
  (`column`, see `AshA2ui.Argument.Column`).

  The argument counterpart of a `field` override, which names a field of
  the resource. `label`, `help` and `placeholder` are translated in the
  metadata domain like a field's label.

  An `Ash.Type.File` argument (or a list of them) drawn as a form field
  takes files; `accept`, `max_file_size` and `max_files` are its limits
  (see `AshA2ui.Upload`). `widget` and `max_length` say how a form draws
  any other argument, as a field's do (admin catalog 3.101). `default`,
  `default_from` and `required` say what a form's input starts with and
  whether the form holds its submit for it (3.103, `AshA2ui.StartValue`,
  `AshA2ui.FormSubmit`).
  """

  defstruct [
    :name,
    :label,
    :help,
    :placeholder,
    :widget,
    :max_length,
    :accept,
    :max_file_size,
    :max_files,
    :default,
    :default_from,
    :required,
    columns: [],
    __spark_metadata__: nil
  ]

  @type t :: %__MODULE__{
          name: atom,
          label: String.t() | nil,
          help: String.t() | nil,
          placeholder: String.t() | nil,
          widget: :text_field | :text_area | :check_box | :switch | nil,
          max_length: pos_integer | nil,
          accept: [String.t()] | nil,
          max_file_size: pos_integer | nil,
          max_files: pos_integer | nil,
          default: term,
          default_from: atom | nil,
          required: boolean | nil,
          columns: [AshA2ui.Argument.Column.t()]
        }

  @doc "The `column` of `argument` named `name`, or `nil`."
  @spec column(t() | nil, atom) :: AshA2ui.Argument.Column.t() | nil
  def column(nil, _name), do: nil
  def column(%__MODULE__{columns: columns}, name), do: Enum.find(columns, &(&1.name == name))
end
