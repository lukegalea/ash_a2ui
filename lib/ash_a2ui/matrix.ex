defmodule AshA2ui.Matrix do
  @moduledoc """
  Matrices: a `:table` whose records are laid out as a grid
  (`display :matrix`), one row per `row_field` value and one column per
  `column_field` value, each cell showing `cell_field`.

      a2ui do
        component :table do
          display :matrix
          row_field :case_name
          column_field :candidate
          cell_field :outcome
          query :results
        end
      end

  A matrix adds no catalog component. Its rows and columns vary with the
  data, so the server builds the grid and the composition binds to it:

    * the grid is served at the reserved root path `/_matrix_<table>`
      (`path/1`) as `%{"columns" => [%{"text" => ...}], "rows" =>
      [%{"cells" => [%{"text" => ..., "recorded" => boolean}]}]}`. The first
      column is the row heading (the `row_field` label), and the first cell
      of each row is that row's value;
    * rows are the `row_field` values in the order the table reads them
      (its sort applies); columns are an enumerated `column_field`'s values
      in declaration order (an empty column is kept), else the values in
      read order;
    * a cell holds the `cell_field` display value of the first record read
      at that row and column. A cell with no record, or whose record has no
      `cell_field` value, is `"recorded" => false` with the text "Not
      recorded": a missing result is never shown as a value, and never as
      an empty string that reads like one;
    * the composition (`components/2`) is a `Column` holding a header `Row`
      templated over `columns` and a `List` of `Row`s templated over `rows`,
      each templated over its `cells`. Basic catalog only, under both
      catalogs, so a client that advertises only the basic catalog renders
      it in full.

  The table's query, filters and pagination apply to the records read, and
  the grid is built from that page: a page that splits a row's records
  shows that row partly. Give a matrix a page size that holds the grid.
  The initial data model and every records refresh driven by an action or a
  `"query"` action rewrite `/_matrix_<table>` beside the records. A
  records-only push (`encode_data_model(view, records, scope: :records)`)
  replaces `/records` alone, as it leaves board totals.

  ## Marks and receipts in the cells

      component :table, :results do
        display :matrix
        row_field :case_name
        column_field :candidate
        cell_field :outcome
        cell_mark {:calc, :outcome_mark}
        cell_receipt {:calc, :outcome_receipt}
        query :results
      end

  `cell_mark`, `cell_evidence`, `cell_assurance`, `cell_disagreement` and
  `cell_receipt` are for the cells what `mark`, `evidence`, `assurance`,
  `disagreement` and `receipt` are for a field (`AshA2ui.Mark`,
  `AshA2ui.Evidence`, `AshA2ui.Gauge`, `AshA2ui.Receipt`), each read from the
  cell's own record (admin catalog 3.65, ADR 0034). A matrix that declares one
  of them is a `matrixGrid` in the admin catalog, a table with row and column
  headers, and says the words under each cell in the basic one.

  In such a matrix these cells are `:unknown`, whatever it declares, and none
  of them is empty:

    * one with no record. Whether there is none, or one that the reader may
      not see, that a filter leaves out or that is on another page, is not
      known here, so the four say the same: "Not known";
    * one with more than one record. The first one read is not more true than
      the others;
    * each of them, while the query has more records than it read: another page
      may have a second one. The cell shows its value, under an `:unknown` mark;
    * one whose row or column the reader may not see, or that was not read;
    * one whose value the reader may not see ("Hidden"), or that is empty with
      nothing that vouches for it. An empty value under a mark that does is
      "No value".

  A record is in the row and the column of its own values, and not of their
  words: with a `source` that gives the name of a related record, two of the
  same name have a row each. One whose related record the reader may not see,
  or that is gone, is in a row that says "Not known", and only one that names
  none is in "No value". An enumerated column has its declared values, and what
  else the records have after them.

  A cell then carries what it has beside its text: `"mark"` (`{mark, label,
  evidence?}`), `"assurance"` and `"disagreement"` (`{value, label}`), and
  `"receipt"`, a list of one `{address}`, or of none. Its `"recorded"` is
  whether the text is the value of a record.

  ## Cells that are a yes or a no

      component :table do
        display :matrix
        row_field :rule
        column_field :case_name
        cell_field :holds
        cell_sign :yes_no
        cell_mark {:calc, :holds_mark}
      end

  `cell_sign :yes_no` draws a boolean `cell_field` as a tick or a cross (admin
  catalog 3.68, ADR 0036). It says what the value is. A mark and an evidence say
  how it is known, so it goes with either of them, with the other options, or
  alone. It reads no field: the sign is of the value itself, and cannot
  disagree with it.

  The cell's text is "Yes" or "No" in the reader's language, which is the name
  and the tooltip of the sign, and what the basic catalog draws. The cell
  carries it as `"sign"` (`"yes"` or `"no"`) as well. Where there is no value to
  read there is no sign, and the cell is unknown as above: hatched, and never
  a "no".

  `cell_sign_words yes: "Holds", no: "Does not hold"` gives the two words of the host's
  own. They are the same in every cell, and neither can be the library's word for the
  other, or for a cell that is not known.

  ## Rules

  Rules (`validate/2`, run at compile time by
  `AshA2ui.Verifiers.VerifyTableDisplays` and over composed surfaces):
  `:table` only; `row_field`, `column_field` and `cell_field` are required,
  distinct public attributes of the table's resource, among its `fields`
  when it declares them; `cell_sign` only where the `cell_field` is a boolean;
  no `sections`, `row_layout`, `row_actions`,
  `bulk_actions` or `editable`; and the options of a matrix only with
  `display :matrix`. `AshA2ui.Verifiers.VerifyMarks` and
  `AshA2ui.Verifiers.VerifyReceipts` check what the cells have beside them.
  """

  import AshA2ui.Gettext

  alias Ash.Resource.Info, as: ResourceInfo
  alias AshA2ui.{Gauge, L10n, Label, Mark, Masked, TypeMapper}

  @options [:row_field, :column_field, :cell_field]

  # What a matrix declares beside its cells, by the name it has on a field.
  @beside [
    mark: :cell_mark,
    evidence: :cell_evidence,
    assurance: :cell_assurance,
    disagreement: :cell_disagreement,
    receipt: :cell_receipt
  ]

  @typedoc """
  The resolved matrix config of a table: its three fields, and what its cells
  have beside their text (`[]` for a matrix that declares nothing).
  """
  @type config :: %{
          row_field: atom,
          column_field: atom,
          cell_field: atom,
          beside: [Mark.channel() | :receipt | :sign],
          sign_words: [yes: String.t(), no: String.t()] | []
        }

  @typedoc "What a matrix declares of its cells, shaped as a row layout declares it of its title."
  @type beside :: %{
          title: atom,
          mark: {:calc, atom} | nil,
          evidence: {:calc, atom} | nil,
          assurance: {:calc, atom} | nil,
          disagreement: {:calc, atom} | nil,
          receipt: {:calc, atom} | nil
        }

  @doc """
  The resolved matrix config of a `display :matrix` table component, or
  `nil` for any other component.
  """
  @spec resolve(AshA2ui.Component.t()) :: config | nil
  def resolve(%{display: :matrix} = component) do
    %{
      row_field: component.row_field,
      column_field: component.column_field,
      cell_field: component.cell_field,
      beside: declared(component),
      sign_words: component.cell_sign_words
    }
  end

  def resolve(_component), do: nil

  defp declared(component) do
    beside = beside(component) || %{}

    marked = if beside[:mark] || beside[:evidence], do: [:mark], else: []
    others = for option <- [:assurance, :disagreement, :receipt], beside[option], do: option
    sign = if component.cell_sign, do: [:sign], else: []

    marked ++ others ++ sign
  end

  @doc false
  # The options that say what is beside a cell, by the name each has on a field.
  def beside_options, do: @beside

  @doc """
  What a table declares beside one value of each record: its `row_layout`, for
  the title, or what a matrix declares of its cells, in the same shape. `nil`
  for a table that declares neither.
  """
  @spec beside(AshA2ui.Component.t()) :: AshA2ui.RowLayout.t() | beside | nil
  def beside(%{display: :matrix} = component) do
    declared = Map.new(@beside, fn {name, option} -> {name, Map.fetch!(component, option)} end)

    if Enum.any?(declared, fn {_name, source} -> source end),
      do: Map.put(declared, :title, component.cell_field)
  end

  def beside(%{row_layout: layout}), do: layout

  @doc "Whether a resolved table is a matrix."
  @spec matrix?(map) :: boolean
  def matrix?(table), do: not is_nil(Map.get(table, :matrix))

  @doc """
  The fields a matrix table's rows must carry for its grid (`row_field`,
  `column_field`, `cell_field`), whatever its `fields` say; `[]` for any
  other table.
  """
  @spec fields(map | nil) :: [atom]
  def fields(%{matrix: %{} = config}),
    do: [config.row_field, config.column_field, config.cell_field]

  def fields(_table), do: []

  @doc "The reserved root path a matrix table's grid is served at."
  @spec path(map) :: String.t()
  def path(table), do: "/_matrix_#{table.name}"

  @doc """
  The matrix rules of one component; `:ok` or `{:error, option, message}`.
  """
  @spec validate(AshA2ui.Component.t(), module | map | nil) :: :ok | {:error, atom, String.t()}
  def validate(%{display: :matrix} = component, resource) do
    with :ok <- validate_table(component),
         :ok <- validate_required(component),
         :ok <- validate_distinct(component),
         :ok <- validate_compatible(component),
         :ok <- validate_fields(component, resource),
         :ok <- validate_sign_words(component) do
      validate_sign(component, resource)
    end
  end

  def validate(component, _resource) do
    options = @options ++ Keyword.values(@beside) ++ [:cell_sign, :cell_sign_words]

    case Enum.find(options, &(Map.get(component, &1) not in [nil, []])) do
      nil -> :ok
      option -> {:error, option, "#{option} is only supported with display :matrix"}
    end
  end

  defp validate_table(%{name: :table}), do: :ok

  defp validate_table(_component),
    do: {:error, :display, "display :matrix is only supported on :table components"}

  defp validate_required(component) do
    case Enum.find(@options, &is_nil(Map.get(component, &1))) do
      nil ->
        :ok

      option ->
        {:error, :display,
         "display :matrix needs #{option}: row_field, column_field and cell_field name the " <>
           "attributes that give the rows, the columns and each cell"}
    end
  end

  defp validate_distinct(component) do
    if @options |> Enum.map(&Map.get(component, &1)) |> Enum.uniq() |> length() == 3,
      do: :ok,
      else: {:error, :cell_field, "row_field, column_field and cell_field must be distinct"}
  end

  defp validate_compatible(component) do
    case Enum.find(
           [
             sections: "a sections block",
             row_layout: "a row_layout",
             row_actions: "row_actions",
             bulk_actions: "bulk_actions",
             editable: "an editable block"
           ],
           fn {option, _what} -> Map.get(component, option) not in [nil, []] end
         ) do
      nil -> :ok
      {option, what} -> {:error, option, "a display :matrix table cannot declare #{what}"}
    end
  end

  defp validate_fields(_component, nil), do: :ok

  defp validate_fields(component, resource) do
    Enum.reduce_while(@options, :ok, fn option, :ok ->
      field = Map.get(component, option)

      cond do
        not match?(%{public?: true}, ResourceInfo.attribute(resource, field)) ->
          {:halt,
           {:error, option,
            "#{option} #{inspect(field)} must be a public attribute of the table's resource"}}

        is_list(component.fields) and field not in component.fields ->
          {:halt,
           {:error, option,
            "#{option} #{inspect(field)} must be one of the table's fields " <>
              "(#{inspect(component.fields)})"}}

        true ->
          {:cont, :ok}
      end
    end)
  end

  defp validate_sign_words(%{cell_sign_words: []}), do: :ok

  defp validate_sign_words(%{cell_sign: nil}),
    do: {:error, :cell_sign_words, "cell_sign_words are the words of a cell_sign. Declare it"}

  defp validate_sign_words(%{cell_sign_words: words}) do
    said =
      for {sign, word} when is_binary(word) <- words,
          do: {sign, word |> String.trim() |> String.downcase()}

    case Enum.sort(said) do
      [no: no, yes: yes]
      when no not in ["", "yes", "not known", yes] and yes not in ["", "no", "not known"] ->
        :ok

      _other ->
        {:error, :cell_sign_words,
         "cell_sign_words has a word for a yes and another for a no, as in " <>
           ~s([yes: "Holds", no: "Does not hold"], and neither is the word for the other one ) <>
           "or for what is not known, got: #{inspect(words)}"}
    end
  end

  defp validate_sign(%{cell_sign: sign}, resource) when is_nil(sign) or is_nil(resource), do: :ok

  defp validate_sign(%{cell_field: field}, resource) do
    if Ash.Type.get_type(ResourceInfo.attribute(resource, field).type) == Ash.Type.Boolean,
      do: :ok,
      else:
        {:error, :cell_sign,
         "cell_sign :yes_no draws a cell as a yes or a no, and cell_field #{inspect(field)} " <>
           "is not a boolean"}
  end

  @doc """
  The grid of a matrix `table` over its serialized `rows` (the rows the
  encoder writes at the table's records path), with headings from `labels`
  (field name to display label) and text translated with `l10n`. See the
  module documentation for the shape. `query_state` is that of the read that
  gave the rows, which says whether it gave them all.
  """
  @spec data(map, [map], %{atom => String.t()}, L10n.t() | nil, map | nil) :: map
  def data(table, rows, labels, l10n, query_state \\ nil)

  def data(%{matrix: %{beside: [_ | _]}} = table, rows, labels, l10n, query_state),
    do: marked_data(table, rows, labels, l10n, query_state)

  def data(%{matrix: config} = table, rows, labels, l10n, _query_state) do
    row_keys = keys(rows, config.row_field)

    column_keys =
      case TypeMapper.choices(table.resource, config.column_field, l10n) do
        [] -> keys(rows, config.column_field)
        choices -> Enum.map(choices, fn {value, label} -> {to_string(value), label} end)
      end

    cells =
      Enum.reduce(rows, %{}, fn row, acc ->
        Map.put_new(
          acc,
          {shown_key(row, config.row_field), shown_key(row, config.column_field)},
          row[to_string(config.cell_field)]
        )
      end)

    missing = L10n.t(l10n, msg("Not recorded"))

    %{
      "columns" =>
        [%{"text" => Map.fetch!(labels, config.row_field)}] ++
          Enum.map(column_keys, fn {_key, label} -> %{"text" => label} end),
      "rows" =>
        Enum.map(row_keys, fn {row_key, row_label} ->
          %{
            "cells" =>
              [%{"text" => row_label, "recorded" => true}] ++
                Enum.map(column_keys, fn {column_key, _label} ->
                  case Map.get(cells, {row_key, column_key}) do
                    nil -> %{"text" => missing, "recorded" => false}
                    value -> %{"text" => text(value), "recorded" => true}
                  end
                end)
          }
        end)
    }
  end

  # --- a matrix with something beside its cells -----------------------------------------

  @doc """
  The serialized `rows` of a table as they go to `/records`: without what its
  grid has of them, when it is a matrix with something beside its cells.
  """
  @spec records(map, [map]) :: [map]
  def records(%{matrix: %{beside: [_ | _] = beside, cell_field: field}}, rows) do
    keys = ["_place" | Enum.map(beside, &"_#{&1}_#{field}")]
    Enum.map(rows, &Map.drop(&1, keys))
  end

  def records(_table, rows), do: rows

  @doc false
  # The place of a record in a matrix with something beside its cells, from its
  # own values: two of them may read the same, and one may be hidden or not read.
  # `records/2` takes it out again before the row is sent.
  def put_place(row, view, %{matrix: %{beside: [_ | _]} = config}, record) do
    places =
      for field <- [config.row_field, config.column_field], do: key_of(view, record, row, field)

    Map.put(row, "_place", places)
  end

  def put_place(row, _view, _table, _record), do: row

  defp key_of(view, record, row, field) do
    shown = row[to_string(field)]

    cond do
      is_map_key(Map.get(row, "_masked", %{}), to_string(field)) -> :hidden
      AshA2ui.ResolvedView.unread?(view, record, field) -> :unknown
      nothing?(shown) -> :empty
      match?(%{source: [_ | _]}, view.fields[field]) -> key({Map.get(record, field), shown})
      true -> key(Map.get(record, field))
    end
  end

  # One key for what is one value, however it is written.
  defp key(value), do: {:value, one(value)}

  defp one(%Decimal{} = value),
    do: {:decimal, value |> Decimal.normalize() |> Decimal.to_string()}

  defp one(%Ash.CiString{} = value), do: Ash.CiString.to_comparable_string(value)
  defp one(%struct{} = value), do: {struct, value |> Map.from_struct() |> one()}

  defp one(value) when is_map(value),
    do: value |> Enum.map(fn {name, value} -> {name, one(value)} end) |> Enum.sort()

  defp one(value) when is_list(value), do: Enum.map(value, &one/1)
  defp one(value) when is_tuple(value), do: value |> Tuple.to_list() |> one()
  defp one(value) when is_atom(value) and not is_nil(value), do: Atom.to_string(value)
  defp one(value), do: value

  defp marked_data(%{matrix: config} = table, rows, labels, l10n, query_state) do
    read = places(rows, 1, config.column_field, l10n)

    # An enumerated column has its values, and what else there is after them.
    column_keys =
      table.resource
      |> TypeMapper.choices(config.column_field, l10n)
      |> Enum.map(fn {value, label} -> {key(value), heading(label, true)} end)
      |> Kernel.++(read)
      |> Enum.uniq_by(&elem(&1, 0))

    records = Enum.group_by(rows, &List.to_tuple(&1["_place"]))
    unknown = l10n |> unknown_cell(config) |> Map.put(:partial?, partial?(query_state))

    %{
      "columns" => [
        heading(Map.fetch!(labels, config.row_field), true)
        | Enum.map(column_keys, &elem(&1, 1))
      ],
      "rows" =>
        for {row_key, row_heading} <- places(rows, 0, config.row_field, l10n) do
          cells =
            for {column_key, _heading} <- column_keys do
              records
              |> Map.get({row_key, column_key})
              |> cell(row_key, column_key, config, unknown)
            end

          %{"cells" => [row_heading | cells]}
        end
    }
  end

  # The headings, each with the key of its place. A record whose place its
  # reader may not see is in one of its own, which is no value's.
  defp places(rows, at, field, l10n) do
    rows
    |> Enum.uniq_by(&Enum.at(&1["_place"], at))
    |> Enum.map(fn row ->
      case Enum.at(row["_place"], at) do
        :empty -> {:empty, heading(L10n.t(l10n, msg("No value")), false)}
        :hidden -> {:hidden, heading(Masked.text(l10n), false)}
        :unknown -> {:unknown, heading(L10n.t(l10n, msg("Not known")), false)}
        key -> {key, heading(said(row[to_string(field)]), true)}
      end
    end)
  end

  # Whether the table has more records than these.
  defp partial?(%{} = state), do: state["hasMore"] == true or (state["page"] || 1) > 1
  defp partial?(nil), do: false

  defp heading(text, recorded?), do: %{"text" => text, "recorded" => recorded?}

  defp hidden?(row, field), do: is_map_key(Map.get(row, "_masked", %{}), to_string(field))

  # One record that this reader may place, with a value that it vouches for, is
  # the only cell that is not unknown.
  defp cell(nil, _row_key, _column_key, _config, unknown), do: unknown.none

  defp cell(_records, row_key, column_key, _config, unknown)
       when row_key in [:hidden, :unknown] or column_key in [:hidden, :unknown],
       do: unknown.none

  defp cell([row], _row_key, _column_key, config, unknown), do: record_cell(row, config, unknown)
  defp cell(_several, _row_key, _column_key, _config, unknown), do: unknown.several

  defp record_cell(row, config, unknown) do
    field = to_string(config.cell_field)
    value = row[field]

    # What the record says, under a mark that is unknown unless it has one. With
    # records that were not read there may be another one for this cell.
    beside =
      for channel <- config.beside, channel != :sign, into: %{} do
        {to_string(channel), row["_#{channel}_#{field}"]}
      end

    beside = if unknown.partial?, do: Map.put(beside, "mark", unknown.mark), else: beside

    doubted = Map.put_new(beside, "mark", unknown.mark)
    sign = if :sign in config.beside, do: sign(value)

    cond do
      hidden?(row, config.cell_field) ->
        Map.merge(doubted, %{"text" => value, "recorded" => false})

      sign ->
        text = Map.fetch!(unknown.signs, sign)
        Map.merge(beside, %{"text" => text, "recorded" => true, "sign" => sign})

      not nothing?(value) ->
        Map.merge(beside, %{"text" => said(value), "recorded" => true})

      # What was tested of a value that is not known is not known either. Where
      # the sources disagree none of them has settled that there is no value.
      doubted["mark"]["mark"] in ["unknown", "conflicting"] ->
        Map.merge(unknown.none, Map.take(doubted, ["mark", "receipt"]))

      true ->
        Map.merge(beside, %{"text" => unknown.empty, "recorded" => false})
    end
  end

  defp sign(true), do: "yes"
  defp sign(false), do: "no"
  defp sign(_value), do: nil

  # The cells that no one record fills, and the words of the others.
  defp unknown_cell(l10n, config) do
    mark = Mark.wire(:unknown, l10n)

    nothing =
      for kind <- config.beside,
          kind not in [:mark, :sign],
          into: %{"mark" => mark, "recorded" => false} do
        {to_string(kind), if(kind == :receipt, do: [], else: Gauge.wire(kind, nil, l10n))}
      end

    %{
      mark: mark,
      signs: sign_words(config, l10n),
      empty: L10n.t(l10n, msg("No value")),
      none: Map.put(nothing, "text", L10n.t(l10n, msg("Not known"))),
      several: Map.put(nothing, "text", L10n.t(l10n, msg("More than one record")))
    }
  end

  @doc false
  # The words of a yes and of a no in the reader's language, the host's where it has them.
  @spec sign_words(config, L10n.t()) :: %{String.t() => String.t()}
  def sign_words(%{sign_words: [_ | _] = words}, l10n),
    do: Map.new(words, fn {sign, word} -> {to_string(sign), Label.translate(l10n, word)} end)

  def sign_words(_config, l10n),
    do: %{"yes" => L10n.t(l10n, msg("Yes")), "no" => L10n.t(l10n, msg("No"))}

  # The distinct values of `field` over `rows`, in read order, as
  # {key, display label}: the raw value of a rewritten choice (`_values`) is
  # the key, so two values with one label stay apart.
  defp keys(rows, field) do
    rows
    |> Enum.map(&{shown_key(&1, field), text(&1[to_string(field)])})
    |> Enum.uniq_by(&elem(&1, 0))
  end

  defp shown_key(row, field) do
    name = to_string(field)

    case row do
      %{"_values" => %{^name => value}} -> text(value)
      _plain -> text(row[name])
    end
  end

  defp text(nil), do: ""
  defp text(value) when is_binary(value), do: value
  defp text(%Decimal{} = value), do: Decimal.to_string(value)
  defp text(value) when is_atom(value) or is_number(value), do: to_string(value)
  # As it is in /records: what its encoder leaves out is not for the browser.
  defp text(%_struct{} = value) do
    sent = Jason.encode!(value)

    case Jason.decode!(sent) do
      text when is_binary(text) -> text
      _other -> sent
    end
  end

  defp text(value), do: inspect(value)

  # What a cell or a heading says of a value, and whether there is one to say.
  defp said(value) when is_list(value), do: Enum.map_join(value, ", ", &said/1)
  defp said(%{} = value) when not is_struct(value), do: Jason.encode!(value)
  defp said(value), do: text(value)

  defp nothing?(value) when value in [nil, []] or value == %{}, do: true
  defp nothing?(value) when is_binary(value), do: String.trim(value) == ""
  defp nothing?(_value), do: false

  @doc """
  The basic composition of a matrix table under the multi-table suffix
  `sfx`: its root is `matrix<sfx>`.
  """
  @spec components(map, String.t()) :: [map]
  def components(table, sfx) do
    base = "matrix#{sfx}"
    path = path(table)

    [
      %{"id" => base, "component" => "Column", "children" => ["#{base}_head", "#{base}_body"]},
      %{
        "id" => "#{base}_head",
        "component" => "Row",
        "children" => %{"componentId" => "#{base}_heading", "path" => "#{path}/columns"}
      },
      %{
        "id" => "#{base}_heading",
        "component" => "Text",
        "text" => AshA2ui.Encoder.heading(5, %{"@path" => "text"})
      },
      %{
        "id" => "#{base}_body",
        "component" => "List",
        "children" => %{"componentId" => "#{base}_row", "path" => "#{path}/rows"}
      },
      %{
        "id" => "#{base}_row",
        "component" => "Row",
        "children" => %{"componentId" => "#{base}_cell", "path" => "cells"}
      },
      %{"id" => "#{base}_cell", "component" => "Text", "text" => %{"@path" => "text"}}
    ]
  end
end
