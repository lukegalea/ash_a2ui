defmodule AshA2ui.Verifiers.VerifyMarks do
  @moduledoc """
  Verifies at compile time that the `mark` or `evidence` of fields and row
  layouts (see `AshA2ui.Mark`) can be read, and is drawn wherever the value is.
  Evidence decides a mark, so what is said of marks here goes for both, and for
  the `assurance` and the `disagreement` of `AshA2ui.Gauge`, the `meter` of
  `AshA2ui.Meter`, the `claims` of `AshA2ui.Claims` and the `sign` of
  `AshA2ui.Sign`:

    * a value has one of the two,
    * a mark that is read from the record is a public attribute, calculation or
      aggregate of every resource whose records draw the value,
    * it is not computed from a field of another record that a field policy can
      hide, because nothing then says whether this reader may see it. A field
      policy on the mark itself settles that, and the rule does not apply,
    * `mark :authorized` is on a resource that declares `effects`,
    * a field that declares a mark is drawn by a table, a `:detail` card or a
      form, and by none that would draw its value without the mark: a
      `:matrix` table that does not declare the same of its cells, an alert, a
      cell that is edited in its row, a value that a `column` folds into another
      one, and the header of a row layout's group, which is one for records with
      different marks,
    * a row layout does not give its title a second mark,
    * a field with a `meter` holds the number itself: no `source`, `steps` or
      `pairs`,
    * a field with `claims` can be in conflict: it reads its mark or its evidence
      from the record. Its value is plain, so that a claim is drawn as it would
      be, and nothing else draws it: no `steps`, `pairs`, `meter`, badge or link,
      not the title or the badge of a row layout, nor the cell of a matrix,
    * and it is not edited in its place, where there would be no one value to
      begin with,
    * a `sign` is of a boolean, its own or the one that it names, and not of a value
      that is edited in its place, whose answer is the record's until it is saved,
    * `assurance_steps` are the names of the five steps of an `assurance`, and
      `mark_place :beside` is for a title that has a mark,
    * `assurance_empty_text` and `disagreement_empty_text` are for a field that declares
      the number that they speak of.
    * `mark_words` are for marks, or states of evidence, that the field can have, are
      not the word of another mark, and have one for a yes and one for a no only
      where there is a `sign`.

  A resource is not checked when it cannot be loaded yet (cross-module compile
  ordering), as in the other verifiers.
  """

  use Spark.Dsl.Verifier

  alias Ash.Resource.Info, as: ResourceInfo
  alias AshA2ui.{Column, Component, Evidence, Gauge, Mark, Matrix}
  alias AshA2ui.Verifiers.DrawnFields
  alias Spark.Dsl.Verifier
  alias Spark.Error.DslError

  @both "declares `mark` and `evidence`, which decides a mark itself. Declare one of them"
  @both_of_cells String.replace(@both, ["`mark`", "`evidence`"], fn "`" <> name ->
                   "`cell_" <> name
                 end)

  # They are said where there is nothing to have a mark.
  @empty_texts Mark.empty_texts()

  @impl true
  def verify(dsl_state) do
    module = Verifier.get_persisted(dsl_state, :module)
    entities = Verifier.get_entities(dsl_state, [:a2ui])

    contexts =
      for %AshA2ui.Context{} = context <- entities, into: %{}, do: {context.name, context}

    fields = for %AshA2ui.Field{} = field <- entities, into: %{}, do: {field.name, field}

    components =
      for %Component{name: name} = component when name in [:table, :detail, :form] <- entities,
          do: component

    target = DrawnFields.target(dsl_state, module)

    case problem(fields, components, &DrawnFields.resource(&1, target, contexts)) do
      nil ->
        :ok

      {path, message} ->
        {:error, DslError.exception(module: module, path: [:a2ui | path], message: message)}
    end
  end

  defp problem(fields, components, resource_of) do
    Enum.find_value(fields, &(declared_problem(&1) || drawn_problem(&1, components))) ||
      Enum.find_value(components, fn component ->
        layout_problem(component, fields) ||
          unmarked_problem(component, fields) ||
          source_problem(component, fields, resource_of.(component))
      end)
  end

  defp declared_problem({name, declares}) do
    other = declares.meter && Enum.find([:source, :steps, :pairs], &Map.fetch!(declares, &1))

    cond do
      both?(declares) ->
        {[:field, name], @both}

      other ->
        {[:field, name, :meter], "a field with a `meter` holds a number, and no `#{other}`"}

      message = declares.claims && claims_message(declares) ->
        {[:field, name, :claims], message}

      message = sign_message(declares) ->
        {[:field, name, :sign], message}

      problem = words_problem(name, declares) ->
        problem

      true ->
        nil
    end
  end

  # What draws a value in another way than as the plain value that a claim is.
  @not_plain [
    :steps,
    :pairs,
    :meter,
    :link,
    :links,
    :link_url,
    :badge_text,
    :badge_tones,
    :badge_help
  ]

  defp claims_message(declares) do
    other = Enum.find(@not_plain, &(Map.get(declares, &1) not in [nil, false, []]))

    cond do
      not match?(%{mark: {:calc, _}}, declares) and is_nil(declares.evidence) ->
        "`claims` are drawn while the sources of a value are in conflict. Read that from the " <>
          "record: declare `evidence {:calc, :name}` or `mark {:calc, :name}`"

      other ->
        "a field with `claims` holds a plain value, and no `#{other}`"

      declares.edit ->
        "a value that has `claims` is not edited in its place, since there is no one value to " <>
          "begin with while they are in conflict. Settle them with an action"

      true ->
        nil
    end
  end

  defp sign_message(%{sign: nil}), do: nil

  defp sign_message(%{sign: sign} = declares) do
    other =
      sign == :yes_no && Enum.find(@not_plain, &(Map.get(declares, &1) not in [nil, false, []]))

    cond do
      declares.edit ->
        "a value that has a `sign` is not edited in its place: the sign is that of the value " <>
          "that is stored"

      other ->
        "`sign :yes_no` draws the value as a yes or a no, and the field declares `#{other}`"

      true ->
        nil
    end
  end

  defp words_problem(name, declares) do
    Enum.find_value(
      [
        mark_words: &words_message/1,
        assurance_steps: &steps_message/1,
        assurance_empty_text: &reason_message(&1, :assurance, :assurance_empty_text),
        disagreement_empty_text: &reason_message(&1, :disagreement, :disagreement_empty_text)
      ],
      fn {option, message_of} ->
        with message when is_binary(message) <- message_of.(declares),
             do: {[:field, name, option], message}
      end
    )
  end

  defp steps_message(%{assurance_steps: []}), do: nil

  defp steps_message(%{assurance: nil}),
    do:
      "`assurance_steps` are the names of the steps of an `assurance`, which it does not declare"

  defp steps_message(%{assurance_steps: names}), do: Gauge.names_problem(names)

  defp reason_message(declares, gauge, option) do
    if Map.get(declares, option) && is_nil(Map.get(declares, gauge)),
      do:
        "`#{option}` is what a record says where it has no `#{gauge}`, which the field does " <>
          "not declare"
  end

  defp words_message(%{mark_words: []}), do: nil

  defp words_message(%{mark: nil, evidence: nil}),
    do: "`mark_words` are the words of a mark. Declare a `mark` or an `evidence`"

  defp words_message(%{mark_words: words} = declares) do
    allowed =
      case declares do
        %{evidence: {:calc, _name}} -> Evidence.states()
        %{mark: {:calc, _name}} -> Mark.marks()
        %{mark: mark} -> [mark]
      end

    Enum.find_value(words, fn {name, word} ->
      if name in allowed do
        word_message(declares, name, word)
      else
        "`mark_words` has a word for #{inspect(name)}, which this field never says. It can " <>
          "say #{Enum.map_join(allowed, ", ", &inspect/1)}"
      end
    end)
  end

  defp word_message(declares, name, word) do
    cond do
      not word?(word) ->
        "the word for #{inspect(name)} is text, or `[yes: text, no: text]`, got: " <>
          inspect(word)

      is_list(word) and is_nil(declares.sign) ->
        "`mark_words` has a word for a yes and one for a no, and the field has no `sign` " <>
          "that says which it is"

      claimed = claimed(declares, name, word) ->
        "#{inspect(name)} cannot be called #{inspect(claimed)}, which is the word of " <>
          "another mark"

      true ->
        nil
    end
  end

  defp word?(word) when is_binary(word), do: String.trim(word) != ""
  defp word?(yes: yes, no: no), do: word?(yes) and word?(no) and yes != no
  defp word?(no: no, yes: yes), do: word?(yes: yes, no: no)
  defp word?(_word), do: false

  defp claimed(declares, name, word) do
    mark = if declares.evidence, do: Evidence.mark(name), else: name
    words = if is_list(word), do: Keyword.values(word), else: [word]
    Enum.find_value(words, &Mark.claimed(mark, &1))
  end

  defp both?(declares), do: not is_nil(declares.mark) and not is_nil(declares.evidence)

  defp drawn_problem({name, declares}, components) do
    with [option | _] <- options(declares),
         false <- Enum.any?(components, &(name in (&1.fields || []))) do
      {[:field, name, option],
       "no table, :detail or form component of the surface draws this field"}
    else
      _drawn -> nil
    end
  end

  defp layout_problem(%{row_layout: %{title: title} = layout} = component, fields) do
    path = [:component, Component.key(component), :row_layout]

    cond do
      both?(layout) -> {path, @both}
      problem = twice(path, layout, title, fields[title]) -> problem
      problem = layout.gauges == :foot && no_gauge(path, layout, fields[title]) -> problem
      layout.mark_place == :beside -> no_mark(path, layout, fields[title])
      true -> nil
    end
  end

  defp layout_problem(%{display: :matrix} = component, _fields) do
    if component.cell_mark && component.cell_evidence,
      do: {[:component, Component.key(component), :cell_evidence], @both_of_cells}
  end

  defp layout_problem(_component, _fields), do: nil

  defp no_gauge(path, layout, field) do
    declared = options(layout) ++ if(field, do: options(field), else: [])

    if not Enum.any?(declared, &(&1 in [:assurance, :disagreement])) do
      {path ++ [:gauges], "its title has no `assurance` and no `disagreement` to draw there"}
    end
  end

  defp no_mark(path, layout, field) do
    declared = options(layout) ++ if(field, do: options(field), else: [])

    if not Enum.any?(declared, &(&1 in [:mark, :evidence])),
      do: {path ++ [:mark_place], "its title has no `mark` and no `evidence` to draw there"}
  end

  defp twice(_path, _layout, _title, nil), do: nil

  defp twice(path, layout, title, field) do
    Enum.find_value(options(layout), fn option ->
      same = if option in [:mark, :evidence], do: [:mark, :evidence], else: [option]

      if declared = Enum.find(options(field), &(&1 in same)) do
        {path ++ [option],
         "its title #{inspect(title)} declares a `#{declared}` already, declare one of them"}
      end
    end)
  end

  # The options that put something beside a value.
  defp options(declares),
    do:
      Enum.filter(
        [:mark, :evidence, :assurance, :disagreement, :meter, :claims, :sign],
        &Map.get(declares, &1)
      )

  # A value drawn without the mark that its field declares would read as one
  # that needs none.
  defp unmarked_problem(component, fields) do
    marked = marked(component, fields)

    Enum.find_value(without_marks(component), fn {where, names} ->
      with {channel, field} <- drawn_there(marked, names) do
        {[:component, Component.key(component)],
         "#{inspect(field)} declares a `#{channel}`, and #{where} draws its value without one"}
      end
    end)
  end

  # A cell has what its matrix declares, so what a field declares is drawn there
  # when the matrix declares the same.
  defp marked(%{display: :matrix} = component, fields) do
    cells =
      %{}
      |> Mark.sources([], Matrix.beside(component))
      |> Map.put({:sign, component.cell_field}, component.cell_sign)

    for {{channel, _field} = of, source} <- Mark.sources(fields, component.fields || []),
        channel not in @empty_texts and cells[of] != source,
        do: of
  end

  defp marked(component, fields) do
    for {{channel, _field} = of, _source} <- sources(component, fields),
        channel not in @empty_texts,
        do: of
  end

  defp drawn_there(marked, {channel, names}),
    do: Enum.find(marked, fn {kind, name} -> kind == channel and name in names end)

  defp drawn_there(marked, :all), do: List.first(marked)
  defp drawn_there(marked, names), do: Enum.find(marked, fn {_channel, name} -> name in names end)

  defp without_marks(component) do
    layout = component.row_layout

    [
      {"a :matrix table that does not declare the same of its cells (`cell_mark` and the others)",
       if(component.display == :matrix, do: :all, else: [])},
      {"an alert", if(component.alert, do: :all, else: [])},
      {"a `column`", Column.folded_fields(component.columns)},
      {"a cell that is edited in its row", edited(component)},
      {"a title or a badge", {:claims, if(layout, do: [layout.title, layout.badge], else: [])}},
      {"a card that is edited in its place", {:claims, edited_detail(component)}},
      {"a card that is edited in its place", {:sign, edited_detail(component)}},
      {"the header of a group",
       if(layout, do: [layout.group_by, layout.group_subtitle], else: [])}
    ]
  end

  defp edited(%{name: :table, editable: %{fields: fields}}) when is_list(fields), do: fields
  defp edited(_component), do: []

  defp edited_detail(%{name: :detail, editable: %{fields: fields}}) when is_list(fields),
    do: fields

  defp edited_detail(_component), do: []

  defp source_problem(_component, _fields, nil), do: nil

  defp source_problem(component, fields, resource) do
    Enum.find_value(sources(component, fields), fn {{channel, field}, source} ->
      what = "the #{channel} of #{inspect(field)}"

      message =
        case Mark.read_from(source) do
          [] -> source_message(source, what, resource)
          names -> Enum.find_value(names, &source_message({:calc, &1}, what, resource))
        end || (channel == :sign && answer_message(field, source, resource))

      message && {[:component, Component.key(component)], message}
    end)
  end

  # The answer is read as it is, and a text that says "no" is not `false`.
  defp answer_message(field, source, resource) do
    name = if match?({:calc, _name}, source), do: elem(source, 1), else: field

    if not boolean?(resource, name),
      do: "the sign of #{inspect(field)} is that of #{inspect(name)}, which is not a boolean"
  end

  defp boolean?(resource, name) do
    case ResourceInfo.field(resource, name) do
      %Ash.Resource.Aggregate{kind: kind} -> kind == :exists
      %{type: type} -> Ash.Type.get_type(type) == Ash.Type.Boolean
      nil -> false
    end
  end

  defp source_message({:calc, name}, what, resource) do
    cond do
      not DrawnFields.readable?(resource, name) ->
        "#{what} is read from #{inspect(name)}, which is not a public " <>
          "attribute, calculation or aggregate of #{inspect(resource)}"

      Mark.hideable?(resource, name) ->
        nil

      hidden = Mark.hidden_elsewhere(resource, name) ->
        {other, hidden_field} = hidden

        "#{what} is read from #{inspect(name)}, which is computed from " <>
          "#{hidden_name(hidden_field)} of #{inspect(other)}. A field policy can hide that " <>
          "from a reader, and #{inspect(name)} would tell them of it. Put a field policy on " <>
          "#{inspect(name)} that says who may see it"

      true ->
        nil
    end
  end

  defp source_message(:authorized, what, resource) do
    if not Mark.authorizes?(resource) do
      "#{what} is :authorized, which is for a grant or an effect, and " <>
        "#{inspect(resource)} declares no `effects`"
    end
  end

  defp source_message(_mark, _what, _resource), do: nil

  defp hidden_name(:any), do: "a field"
  defp hidden_name(name), do: inspect(name)

  defp sources(component, fields),
    do: Mark.sources(fields, component.fields || [], Matrix.beside(component))
end
