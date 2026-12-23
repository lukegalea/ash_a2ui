defmodule AshA2ui.PrimaryAction do
  @moduledoc """
  Target struct for the `primary_action` DSL entity — a `:table`'s primary
  row action (the row click: the `select_context` selection, else View)
  drawn as one button per row, with a per-row label and variant.

  `label_from` names a field whose value picks the row's `labels` and
  `variants` entries; values without an entry (and every row when there is
  no `label_from`) get `label` (default: the row click's own label) and
  `variant`. Variants are the A2UI Button's: `:default`, `:primary` and
  `:borderless`.

  `icon` (admin catalog 3.35) draws an icon from `AshA2ui.Column.icons/0`
  in the button beside its label, at `icon_position` (`:leading`, the
  default, or `:trailing`). With `:only` (admin catalog 3.77) the button is the
  icon, and the label is its name and its tooltip: a chevron in place of an "Open"
  on every row. `icons` (admin catalog 3.46) picks the icon
  per `label_from` value like `labels`: a name, or `nil` for no icon on
  those rows; values without an entry get `icon`. A row without an icon has its
  label, whatever the position.

  `shown :on_focus` (admin catalog 3.77) leaves the button out of sight until it
  has the focus. The row itself does the same when it is pressed, and the button is
  how the keyboard and assistive technology reach it.
  """

  defstruct [
    :label_from,
    :label,
    labels: [],
    variants: [],
    icons: [],
    variant: :default,
    width: nil,
    icon: nil,
    icon_position: nil,
    shown: :always,
    __spark_metadata__: nil
  ]

  @type variant :: :default | :primary | :borderless

  @type t :: %__MODULE__{
          label_from: atom | nil,
          label: String.t() | nil,
          labels: keyword(String.t()),
          variants: keyword(variant),
          icons: keyword(atom | nil),
          variant: variant,
          width: pos_integer | nil,
          icon: atom | nil,
          icon_position: :leading | :trailing | :only | nil,
          shown: :always | :on_focus
        }

  @variants [:default, :primary, :borderless]

  @doc "The Button variants a primary action may take."
  @spec variants() :: [variant]
  def variants, do: @variants

  @doc """
  The computed row data a serialized record carries when its table declares
  a `primary_action`: `%{"_primary_label" => label, "_primary_variant" =>
  variant}`. `default_label` is the row click's own label, used when the
  action declares no `label` and the row's value has no `labels` entry.
  With `icons` it also carries `"_primary_icon"`, the row's icon name
  (`""` for none). Empty for tables without one.

  Shared by the initial render and every refresh (`serialize_row`), so a
  refreshed row reads the same as the row it replaces.
  """
  @spec row_data(t() | nil, Ash.Resource.record(), String.t(), AshA2ui.L10n.t()) ::
          %{String.t() => String.t()}
  def row_data(action, record, default_label, l10n \\ nil)
  def row_data(nil, _record, _default_label, _l10n), do: %{}

  def row_data(%__MODULE__{} = action, record, default_label, l10n) do
    value = action.label_from && Map.get(record, action.label_from)
    declared = entry(action.labels, value) || action.label

    %{
      "_primary_label" => (declared && AshA2ui.Label.translate(l10n, declared)) || default_label,
      "_primary_variant" => to_string(entry(action.variants, value) || action.variant)
    }
    |> put_icon(action, value)
  end

  # Catalog 3.46: the row's icon, its `icons` entry (`nil` for none) else
  # `icon`. Only with `icons`: without, the row click's own `icon` serves.
  defp put_icon(data, %{icons: []}, _value), do: data

  defp put_icon(data, action, value) do
    icon =
      case icon_entry(action.icons, value) do
        {:ok, icon} -> icon
        :error -> action.icon
      end

    Map.put(data, "_primary_icon", (icon && Atom.to_string(icon)) || "")
  end

  # Like `entry/2`, but an entry may be `nil` (no icon), so a found entry is
  # told apart from a missing one.
  defp icon_entry(_keyword, nil), do: :error
  defp icon_entry(keyword, value) when is_atom(value), do: Keyword.fetch(keyword, value)

  defp icon_entry(keyword, value) when is_binary(value) do
    case Enum.find(keyword, fn {key, _icon} -> Atom.to_string(key) == value end) do
      {_key, icon} -> {:ok, icon}
      nil -> :error
    end
  end

  defp icon_entry(_keyword, _value), do: :error

  # Keyword entries match atom values (including booleans), as row_layout's
  # badge_text does, and string values by name (a calculation that returns
  # a string); anything else has no entry.
  defp entry(_keyword, nil), do: nil
  defp entry(keyword, value) when is_atom(value), do: Keyword.get(keyword, value)

  defp entry(keyword, value) when is_binary(value) do
    Enum.find_value(keyword, fn {key, entry} -> Atom.to_string(key) == value && entry end)
  end

  defp entry(_keyword, _value), do: nil
end
