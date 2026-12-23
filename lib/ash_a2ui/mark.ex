defmodule AshA2ui.Mark do
  @moduledoc """
  The mark of a value: whether what is shown is a fact, a suggestion or not
  known (admin catalog 3.62, ADR 0031).

      field :score do
        mark {:calc, :score_mark}
      end

      field :suggested_owner do
        mark :proposed
      end

  There are seven:

  | Mark | Says | Drawn as |
  |---|---|---|
  | `:proposed` | A suggestion. Nobody has accepted it. | A dashed outline |
  | `:observed` | A source recorded it. Nobody has accepted it as fact. | Four corner brackets, no side, no ground |
  | `:admitted` | Accepted, by a person or by a rule that a person approved. | A solid outline |
  | `:authorized` | A grant, or an effect that may run. | A solid outline with a notch in its corner |
  | `:unknown` | Nothing vouches for it. | Hatching, the words on a solid ground |
  | `:conflicting` | Its sources disagree, and nobody has settled it (3.70, ADR 0037). | A double outline |
  | `:stale` | Was accepted. Something it rests on has changed. | A dotted outline and a clock |

  The outline and the word tell the marks apart. Colour only repeats them.

  `mark` on a `field` marks its value wherever a table, a `:detail` card or the
  form's record panel draws it. `mark` on a `row_layout` marks its title. It is
  one of the marks, for a field whose every value has the same one, or
  `{:calc, name}`: a public attribute, calculation or aggregate of the same
  record that returns a mark, as an atom or as text.

  ## What is never drawn as a fact

  The server decides these, for every record, whatever the surface declares:

    * A field that declares a mark has one, unless the record says that it has none
      (`:none`, below). Where the record's is `nil`, is not a mark, was not read, or is hidden from the reader by a field
      policy, the mark is `:unknown`.
    * A value that the reader may not see is `:unknown`, whatever the record
      says of it.
    * A mark that is computed from a field of the record that the reader may
      not see is `:unknown`, so it does not tell them what that field holds. A
      module calculation names the fields it reads in its `load/3`.
    * A mark that the surface declares for every value (`mark :admitted`)
      speaks of a value. Where there is none, it is `:unknown`.
    * `:authorized` is the mark of a grant or an effect. A resource that
      declares no `effects` has neither, so `mark :authorized` on it does not
      compile, and a record of it that says `:authorized` is `:unknown`.

  A field that declares no mark is drawn without one. That says nothing about
  its value.

  ## A value that has none

  A list often has a mark on the few rows that need one, such as the stale ones.
  Where the calculation of a `mark`, or of an `evidence` (ADR 0048), returns `:none`
  (admin catalog 3.77, ADR 0044), the value of that record is drawn as one whose
  field declares no mark:

      row_layout do
        title :name
        # :stale for some, :none for the others
        mark {:calc, :freshness_mark}
      end

  `:none` has to be said. `nil` is not `:none`: it is unknown, as is a value that
  the reader may not see, and a `:none` that is computed from a field that they may
  not see. It is no mark, so a surface cannot declare it for every value.

  A list in which such a mark is the exception may have it beside the title and not
  round it: `mark_place :beside` on a `row_layout` (admin catalog 3.81). The outline
  is then that of the sign alone, and the word is its name and its tooltip. A mark
  that has no sign, `:admitted` and `:authorized`, has its word there.

  Where there is evidence for a value, declare `evidence` in place of `mark`
  (`AshA2ui.Evidence`). What it comes to decides the mark.

  ## Words of the host's own

  "Admitted" is true of everything that is accepted, and says little of a
  decision. `mark_words` gives a mark, or a state of evidence, a short word of the
  host's own (admin catalog 3.76, ADR 0043):

      field :decided_by do
        sign {:calc, :confirmed}
        mark {:calc, :decided_by_mark}
        mark_words admitted: [yes: "Confirmed", no: "Rejected"], proposed: "Rule"
      end

  One word, or one for a yes and one for a no where the field has a `sign`
  (`AshA2ui.Sign`). They are translated in the metadata domain.

  The library cannot read them, so it does not rely on them:

    * Only a value that is admitted or authorized has the host's word alone. On any
      other it follows the mark's: "Proposed: Rule". No word makes such a value
      look accepted.
    * A word that is another mark's does not compile.
    * A mark that is `:unknown` because nothing was said, or because the reader may
      not see it, keeps the library's word. A word for `:unknown` is for a record
      that says so itself.

  ## On the wire

  Each record carries `_mark_<field>`: `%{"mark" => "proposed", "label" =>
  "Proposed"}`, the mark and its words in the reader's language, the state
  of its `"evidence"` where that decided the mark, and the `"sign"` that its words
  say, where they are those of a yes or a no. The admin
  catalog draws the outline and the words, the basic catalog the words beside
  the value.
  """

  import AshA2ui.Gettext, only: [msg: 1]

  alias Ash.Policy.Check.Static
  alias Ash.Policy.Info, as: PolicyInfo
  alias Ash.Resource.Calculation.{Context, Expression}
  alias Ash.Resource.Info, as: ResourceInfo
  alias AshA2ui.{Claims, Evidence, Field, Gauge, L10n, Label, Matrix, Meter, Sign}
  alias Spark.Dsl.Extension

  @marks [:proposed, :observed, :admitted, :authorized, :unknown, :conflicting, :stale]

  @type mark ::
          :proposed | :observed | :admitted | :authorized | :unknown | :conflicting | :stale

  @typedoc "What a `field` or a `row_layout` declares."
  @type declared :: mark | {:calc, atom}

  @typedoc "Where a value's mark is from: declared, or decided by its `evidence`."
  @type source :: declared | {:evidence, atom}

  @typedoc """
  What a value can have beside it: its mark, the two of `AshA2ui.Gauge`, its
  `AshA2ui.Meter`, the `AshA2ui.Claims` about it and its `AshA2ui.Sign`.
  """
  @type channel :: :mark | Gauge.kind() | :meter | :claims | :sign

  @typedoc "The host's words for a mark or a state of evidence: one, or one for a yes and one for a no."
  @type words :: [{mark | Evidence.state(), String.t() | [yes: String.t(), no: String.t()]}]

  @typedoc "What a field declares that a record says of a value, or of a number beside it, that it does not have."
  @type empty_text :: :empty_text | :assurance_empty_text | :disagreement_empty_text

  @typedoc "What is declared for the fields of a component, by channel and field."
  @type sources :: %{
          {channel | :mark_words | :assurance_steps | empty_text, atom} =>
            source | Sign.declared() | words | [String.t()]
        }

  @channels [:mark, :assurance, :disagreement, :meter, :claims, :sign]

  # What a field declares to be said of two of them, and in place of a value that is not there.
  @empty_texts [:empty_text, :assurance_empty_text, :disagreement_empty_text]
  @words [:mark_words, :assurance_steps | @empty_texts]

  # What a record says of a value that has no mark.
  @no_mark [:none, "none"]

  # The marks that vouch for a value as much as a mark can.
  @settled [:admitted, :authorized]

  @doc "The marks."
  @spec marks() :: [mark]
  def marks, do: @marks

  @doc "Whether `value` is a mark."
  @spec valid?(term) :: boolean
  def valid?(value), do: value in @marks

  @doc """
  The mark that a record's value says, as an atom or as text. Everything else
  is `:unknown`: `nil`, another word, a value that was not read and one that
  the reader may not see.
  """
  @spec normalize(term) :: mark
  def normalize(value) when value in @marks, do: value

  def normalize(value) when is_binary(value),
    do: Enum.find(@marks, :unknown, &(Atom.to_string(&1) == value))

  def normalize(_value), do: :unknown

  @doc "A mark in the reader's words."
  @spec label(mark, L10n.t()) :: String.t()
  def label(mark, l10n \\ nil)
  def label(:proposed, l10n), do: L10n.t(l10n, msg("Proposed"))
  def label(:observed, l10n), do: L10n.t(l10n, msg("Observed"))
  def label(:admitted, l10n), do: L10n.t(l10n, msg("Admitted"))
  def label(:authorized, l10n), do: L10n.t(l10n, msg("Authorized"))
  def label(:unknown, l10n), do: L10n.t(l10n, msg("Unknown"))
  def label(:conflicting, l10n), do: L10n.t(l10n, msg("Conflicting"))
  def label(:stale, l10n), do: L10n.t(l10n, msg("Stale"))

  # --- what a surface declares --------------------------------------------------------

  @doc false
  # What a field declares that a record says of what it does not have.
  @spec empty_texts() :: [empty_text]
  def empty_texts, do: @empty_texts

  @doc "What a value can have beside it, in the order it is drawn."
  @spec channels() :: [channel]
  def channels, do: @channels

  @doc """
  What is declared for the fields `names`: `%{{:mark, :score} => {:calc,
  :score_mark}}`, with the `:assurance` and the `:disagreement` of each. What a
  `row_layout` declares is of the field that is its title, and what a matrix
  declares of its cells is of its `cell_field` (`AshA2ui.Matrix.beside/1`).
  Evidence decides a mark, and is `{:evidence, name}`. The host's words for a mark are
  under `{:mark_words, name}`, and the names of the steps of an assurance under
  `{:assurance_steps, name}`. What a record says of a value that it does not have
  (`empty_text {:calc, name}`) is under `{:empty_text, name}`, and of the two numbers beside it
  under `{:assurance_empty_text, name}` and `{:disagreement_empty_text, name}`. They are no channels.
  """
  @spec sources(%{atom => Field.t()}, [atom], AshA2ui.RowLayout.t() | Matrix.beside() | nil) ::
          sources
  def sources(fields, names, layout \\ nil) do
    titled = if layout, do: [{layout.title, layout}], else: []

    for {name, %{} = declares} <- Enum.map(names, &{&1, fields[&1]}) ++ titled,
        channel <- @words ++ @channels,
        source = source(channel, declares),
        into: %{},
        do: {{channel, name}, source}
  end

  defp source(:mark, %{evidence: {:calc, name}}), do: {:evidence, name}

  # Of a field alone: neither a title nor a cell has a place for a bar.
  defp source(:meter, declares) do
    if declared = Map.get(declares, :meter), do: {:meter, declared}
  end

  # Of a field alone too: a title and a cell have room for one value.
  defp source(:claims, declares), do: Map.get(declares, :claims)
  defp source(:sign, declares), do: Map.get(declares, :sign)

  defp source(:empty_text, declares),
    do: with(text when not is_tuple(text) <- Map.get(declares, :empty_text), do: nil)

  defp source(words, declares) when words in @words do
    with [] <- Map.get(declares, words, []), do: nil
  end

  defp source(channel, declares), do: Map.fetch!(declares, channel)

  @doc false
  # The fields of the record that a source is read from.
  @spec read_from(source) :: [atom]
  def read_from({:meter, declared}), do: Meter.reads(declared)
  def read_from({_from, name}), do: [name]
  def read_from(_mark), do: []

  @doc false
  # What a read loads for `sources/3`: what is computed, and the
  # fields they are computed from that a field policy can hide, so that
  # `data/4` can tell when it does.
  @spec loads(module, sources) :: [atom]
  def loads(resource, sources) do
    for {_of, source} <- sources,
        name <- read_from(source),
        load <- loads_of(resource, name),
        uniq: true,
        do: load
  end

  @doc false
  # The same for one calculation `name`, which `read/2` then reads.
  @spec loads_of(module, atom) :: [atom]
  def loads_of(resource, name), do: [name | hideable(resource, name)]

  # --- the marks of one record --------------------------------------------------------

  @doc """
  What a record carries for `sources/3`: `%{"_mark_<field>" => %{"mark" => mark,
  "label" => words}}`, with the state under `"evidence"`, and in its words,
  where that decided the mark; and `%{"_assurance_<field>" => %{"value" =>
  number, "label" => words}}`, as `"_disagreement_<field>"`; and
  `"_meter_<field>"`, which is `AshA2ui.Meter.wire/4`, and `"_claims_<field>"`,
  which is `AshA2ui.Claims.wire/3` where the mark is `:conflicting`; and
  `"_sign_<field>"`, which is `AshA2ui.Sign.wire/4`. `row` is the record
  as the wire carries it, where a value that the reader may not see is masked
  already. Of a value that nothing read, nothing is known either. `write` is how
  a value goes to the wire.
  """
  @spec data(sources, struct, map, L10n.t(), (atom -> boolean), (term -> term)) ::
          %{String.t() => map}
  def data(sources, record, row, l10n, unread? \\ fn _field -> false end, write \\ & &1) do
    {words, sources} = Map.split_with(sources, fn {{of, _field}, _source} -> of in @words end)
    {claims, sources} = Map.split_with(sources, &match?({{:claims, _field}, _source}, &1))

    beside =
      for {{:mark_words, field}, words} <- words,
          reduce: beside(sources, words, record, row, l10n, unread?) do
        data ->
          said? = said?(sources[{:mark, field}], record)
          answer = data["_sign_#{field}"]["sign"]
          Map.update!(data, "_mark_#{field}", &named(&1, words, said?, answer, l10n))
      end

    Enum.reduce(claims, beside, fn {{:claims, field}, {:calc, name}}, data ->
      claims =
        case {data["_mark_#{field}"], read(record, name)} do
          {%{"mark" => "conflicting"}, {:ok, claims}} -> Claims.wire(claims, write, l10n)
          {%{"mark" => "conflicting"}, :unseen} -> Claims.unknown(l10n)
          _not_in_conflict -> Claims.none()
        end

      Map.put(data, "_claims_#{field}", claims)
    end)
    |> Map.merge(empty_words(words, record, row, unread?))
  end

  # What the record says of a value that it does not have. Of one that nothing read,
  # or that its reader may not see, it says nothing.
  defp empty_words(words, record, row, unread?) do
    for {{:empty_text, field}, {:calc, name}} <- words,
        row[to_string(field)] in [nil, "", []] and not unread?.(field),
        text = reason(record, name),
        into: %{},
        do: {"_empty_#{field}", text}
  end

  # What the record says of what it does not have: `nil` for no words, and for those that
  # its reader may not see.
  defp reason(record, name) do
    with {:ok, text} when is_binary(text) <- read(record, name),
         true <- String.trim(text) != "" do
      text
    else
      _nothing -> nil
    end
  end

  defp beside(sources, words, record, row, l10n, unread?) do
    Map.new(sources, fn {{channel, field}, source} ->
      key = to_string(field)

      unseen? =
        match?(%{"_masked" => %{^key => _reason}}, row) or
          match?(%{^field => %Ash.NotLoaded{}}, record) or unread?.(field)

      value = if channel == :meter, do: Map.get(record, field), else: row[key]

      source =
        if channel in [:assurance, :disagreement],
          do: {source, words[{:assurance_steps, field}] || [], words[empty_text(channel, field)]},
          else: source

      {"_#{channel}_#{field}", of_value(channel, source, record, value, unseen?, l10n)}
    end)
  end

  defp of_value(:mark, _source, _record, _value, true, l10n), do: wire(:unknown, l10n)

  defp of_value(:mark, source, record, value, false, l10n),
    do: source |> of_record(record, value) |> wire(l10n)

  # The number as the record has it, and not as the wire does.
  defp of_value(:meter, {:meter, declared}, record, value, unseen?, l10n) do
    value = if unseen?, do: :unseen, else: {:ok, value}
    Meter.wire(declared, value, &read(record, &1), l10n)
  end

  defp of_value(:sign, :yes_no, _record, value, unseen?, l10n),
    do: Sign.wire(:yes_no, if(unseen?, do: :unseen, else: {:ok, value}), true, l10n)

  defp of_value(:sign, {:calc, name} = declared, record, value, unseen?, l10n) do
    answer = if unseen?, do: :unseen, else: read(record, name)
    Sign.wire(declared, answer, value in [nil, "", []], l10n)
  end

  defp of_value(kind, {{:calc, name}, names, why}, record, _value, unseen?, l10n) do
    case if(unseen?, do: :unseen, else: read(record, name)) do
      {:ok, nil} -> Gauge.wire(kind, nil, l10n, names, why && reason(record, elem(why, 1)))
      {:ok, number} -> Gauge.wire(kind, Gauge.normalize(kind, number), l10n, names)
      :unseen -> Gauge.wire(kind, nil, l10n)
    end
  end

  defp empty_text(:assurance, field), do: {:assurance_empty_text, field}
  defp empty_text(:disagreement, field), do: {:disagreement_empty_text, field}

  @doc false
  # A mark, `{:evidence, state}` or `:none`, as a record carries it.
  @spec wire(mark | :none | {:evidence, Evidence.state()}, L10n.t()) :: %{
          String.t() => String.t()
        }
  def wire({:evidence, state}, l10n) do
    %{
      "mark" => Atom.to_string(Evidence.mark(state)),
      "label" => Evidence.label(state, l10n),
      "evidence" => Atom.to_string(state)
    }
  end

  def wire(:none, _l10n), do: %{"mark" => "none", "label" => ""}
  def wire(mark, l10n), do: %{"mark" => Atom.to_string(mark), "label" => label(mark, l10n)}

  # Whether an unknown mark is what was said, and not what is left where nothing was.
  defp said?({:calc, name}, record), do: read(record, name) in [{:ok, :unknown}, {:ok, "unknown"}]
  defp said?(source, _record), do: source == :unknown

  # `entry` in the host's words. The mark's own stay in front of them, unless
  # there is no stronger mark that they could claim.
  defp named(%{"mark" => "unknown"} = entry, _words, false, _answer, _l10n)
       when not is_map_key(entry, "evidence"),
       do: entry

  defp named(%{"mark" => mark} = entry, words, _said?, answer, l10n) do
    key = entry["evidence"] || mark

    case Enum.find_value(words, fn {name, word} -> Atom.to_string(name) == key && word end) do
      nil -> entry
      word when is_binary(word) -> named(entry, word, l10n)
      [_ | _] = pair when answer == "yes" -> signed(entry, pair[:yes], answer, l10n)
      [_ | _] = pair when answer == "no" -> signed(entry, pair[:no], answer, l10n)
      _no_answer -> entry
    end
  end

  defp signed(entry, word, sign, l10n),
    do: entry |> named(word, l10n) |> Map.put("sign", sign)

  defp named(%{"mark" => mark, "label" => label} = entry, word, l10n) do
    word = Label.translate(l10n, word)

    if normalize(mark) in @settled,
      do: %{entry | "label" => word},
      else: %{entry | "label" => L10n.t(l10n, msg("%{mark}: %{word}"), mark: label, word: word)}
  end

  @doc false
  # The word of another mark, or of a state that decides another one, that `word` is.
  @spec claimed(mark, String.t()) :: String.t() | nil
  def claimed(mark, word) do
    others =
      for(other <- @marks, other != mark, do: label(other)) ++
        for state <- Evidence.states(), Evidence.mark(state) != mark, do: Evidence.label(state)

    said = word |> String.trim() |> String.downcase()
    Enum.find(others, &(String.downcase(&1) == said))
  end

  defp of_record({:evidence, name}, record, _value) do
    said = Map.get(record, name)
    state = if said in @no_mark, do: :none, else: Evidence.normalize(said)

    cond do
      is_nil(state) or from_hidden?(record, name) -> :unknown
      state == :none -> :none
      true -> {:evidence, state}
    end
  end

  defp of_record({:calc, name}, %resource{} = record, _value) do
    said = Map.get(record, name)
    mark = if said in @no_mark, do: :none, else: normalize(said)

    cond do
      from_hidden?(record, name) -> :unknown
      mark == :authorized and not authorizes?(resource) -> :unknown
      true -> mark
    end
  end

  defp of_record(_mark, _record, value) when value in [nil, "", []], do: :unknown
  defp of_record(mark, _record, _value), do: normalize(mark)

  @doc """
  Whether records of `resource` are grants or effects: it has an `effects`
  section with something in it, whichever extension adds that section.
  """
  @spec authorizes?(module) :: boolean
  def authorizes?(resource),
    do: Extension.get_entities(resource, [:effects]) not in [nil, []]

  # --- what a mark is computed from -----------------------------------------------------

  @doc false
  # The value of `name` on a record that was read with `loads_of/2`: `:unseen` when
  # its reader may not see it, or a field of the record that it is computed from.
  @spec read(struct, atom) :: {:ok, term} | :unseen
  def read(record, name) do
    case Map.get(record, name) do
      %struct{} when struct in [Ash.ForbiddenField, Ash.NotLoaded] -> :unseen
      value -> if from_hidden?(record, name), do: :unseen, else: {:ok, value}
    end
  end

  # Whether the field `name` of this record is computed from a field that its
  # reader may not see. `loads/2` has read every such field.
  defp from_hidden?(%resource{} = record, name) do
    case for {field, %Ash.ForbiddenField{}} <- Map.from_struct(record), do: field do
      [] -> false
      hidden -> Enum.any?(reads(resource, name), &match_own?(&1, hidden))
    end
  end

  defp match_own?({:own, _resource, field}, hidden), do: field in hidden
  defp match_own?(_other, _hidden), do: false

  # The fields of the record itself that `name` is computed from and that a
  # field policy can hide.
  defp hideable(resource, name) do
    if PolicyInfo.field_policies(resource) == [] do
      []
    else
      for {:own, ^resource, field} when field != name <- reads(resource, name),
          hideable?(resource, field),
          do: field
    end
  end

  @doc false
  # A field of another record that `name` is computed from and that a field
  # policy can hide, as `{resource, field}`. Nothing read with the record says
  # whether the reader may see it.
  @spec hidden_elsewhere(module, atom) :: {module, atom} | nil
  def hidden_elsewhere(resource, name) do
    Enum.find_value(reads(resource, name), fn
      {:other, read, field} -> hideable?(read, field) && {read, field}
      _own -> nil
    end)
  end

  @doc false
  # Whether a field policy can hide `field`: one that does more than allow.
  # `:any` stands for the fields of a relationship that names none.
  @spec hideable?(module, atom) :: boolean
  def hideable?(resource, :any),
    do: Enum.any?(PolicyInfo.field_policies(resource), &(not open?(&1)))

  def hideable?(resource, field) do
    resource
    |> PolicyInfo.field_policies_for_field(field)
    |> List.wrap()
    |> Enum.any?(&(not open?(&1)))
  end

  defp open?(%{policies: [%{type: :authorize_if, check_module: Static, check_opts: opts} | _]}),
    do: opts[:result] == true

  defp open?(_policy), do: false

  # Everything `name` is computed from, through the calculations and aggregates
  # it names: of the record itself (`:own`) or of one it is related to.
  defp reads(resource, name), do: reads(:own, resource, name, MapSet.new())

  defp reads(scope, resource, name, seen) do
    if MapSet.member?(seen, {scope, resource, name}) do
      seen
    else
      resource
      |> read_by(name)
      |> Enum.reduce(MapSet.put(seen, {scope, resource, name}), fn {path, field}, seen ->
        follow(scope, resource, path, field, seen)
      end)
    end
  end

  defp follow(scope, resource, path, field, seen) do
    scope = if path == [], do: scope, else: :other
    read = if path == [], do: resource, else: ResourceInfo.related(resource, path)

    cond do
      is_nil(read) -> seen
      related = related(read, field) -> MapSet.put(seen, {:other, related, :any})
      true -> reads(scope, read, field, seen)
    end
  end

  defp related(resource, name) do
    relationship = ResourceInfo.relationship(resource, name)
    relationship && relationship.destination
  end

  defp read_by(resource, name) do
    calculation = ResourceInfo.calculation(resource, name)
    aggregate = ResourceInfo.aggregate(resource, name)

    cond do
      calculation -> calculation_reads(resource, calculation)
      aggregate -> aggregate_reads(aggregate)
      true -> []
    end
  end

  defp calculation_reads(_resource, %{calculation: {Expression, opts}}),
    do: references(opts[:expr])

  defp calculation_reads(resource, %{calculation: {module, opts}} = calculation) do
    context = %Context{
      type: calculation.type,
      constraints: calculation.constraints,
      arguments: %{}
    }

    loaded(resource, resource |> Ash.Query.new() |> module.load(opts, context), [])
  end

  defp aggregate_reads(%{relationship_path: path, field: field, filter: filter}) do
    filtered = for {inner, field} <- references(filter), do: {path ++ inner, field}
    [{path, field || :any} | filtered]
  end

  # An aggregate written inside an expression names its relationship and not
  # always its field, so it is a reference to the relationship.
  defp references(expression) do
    for %{relationship_path: path, attribute: attribute} <- Ash.Filter.list_refs(expression),
        do: {path, field_name(attribute)}
  end

  defp field_name(%{name: name}), do: name
  defp field_name(name), do: name

  # A load statement as `{path, field}`.
  defp loaded(resource, statement, path) do
    statement
    |> List.wrap()
    |> Enum.flat_map(fn
      {name, [_ | _] = nested} when is_atom(name) ->
        case related(resource, name) do
          nil -> [{path, name}]
          related -> loaded(related, nested, path ++ [name])
        end

      {name, _arguments} when is_atom(name) ->
        [{path, name}]

      name when is_atom(name) ->
        [{path, name}]

      _other ->
        []
    end)
  end
end
