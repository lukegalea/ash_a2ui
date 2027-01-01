defmodule AshA2ui.Receipt do
  @moduledoc """
  The `:receipt` component: where one value came from, step by step, with
  what is not known said at its place (admin catalog 3.53, ADR 0024).

      context :receipt do
        resource AshA2ui.Receipt.Address
        picker false
      end

      component :receipt, :why do
        label "Where this came from"
        context :receipt
        source MyApp.ReceiptSource
      end

      field :score do
        receipt true
      end

  The context's selection is the address of a value, and the `source`
  (`AshA2ui.Receipt.Source`) answers it with a receipt (`t:t/0`), read as the
  surface's actor and tenant. `receipt` on a `field` or a `row_layout` puts a
  button beside the value that selects its address, which it reads from
  another field of the same record: `receipt true` from `<field>_receipt`,
  `receipt {:calc, :name}` from `:name`. A record with no address there has no
  button.

  ## What a receipt never does

  The server decides these, whatever the source says and whatever the surface
  declares:

  * A step with a `gap` is unknown, and says which gap. Its own `mark` is not
    used, and a `{:value, term}` it gives as well is not drawn.
  * A step whose value is `{:claims, [claim]}` (`t:AshA2ui.Claims.claim/0`) is
    `:conflicting`, whatever its `mark` is: each claim is drawn with its source
    and its time, and those that the reader may not read are counted.
  * A value that is `:masked`, a value that is empty and a step that gives no
    value are three different things, each in words.
  * `cut? true` draws a last step that says the receipt stops there, and its
    bounds. A `cut?` that is neither `true` nor `false` is drawn as not known.
  * A source that answers `{:error, receipt}`, raises or answers something
    else, and a step that is not a step, are each drawn as a failure in words.
  * A receipt for another address than the one asked for says so.

  ## The state

  A whole receipt is bound at `/receipt/<name>`:

  * `status`: `"none"` while nothing is selected, `"complete"`,
    `"incomplete"` (a step is unknown or its sources disagree, it was cut, there
    are no steps, or it is for another address) or `"failed"`;
  * `address` and `subject`, what it is a receipt of;
  * `notices`: what there is to say about the receipt as a whole, `[{text}]`;
  * `steps`: `[{title, mark, gap, rows: [{kind, label, text, state, at}]}]`.
    `mark` is `"admitted"`, `"proposed"`, `"unknown"` or `"conflicting"`; `gap` is the kind of
    the gap or `""`. The rows hold the words of everything the step says, its
    mark and gap among them (`kind` is `"relation"`, `"value"`, `"mark"`,
    `"gap"`, `"claim"` or `"fact"`). The `state` of a value is `"value"`, `"empty"`,
    `"none"`, `"masked"` or `"claims"`. After a value in that last state there is a
    row for each claim, with its source as the `label` and with its `value` and
    `when` (3.71), and one without a `value` for each thing there is to say of them
    all. A `fact` row may carry `href`, a page the fact names; the renderer draws
    the fact's words as that link;
  * `cut`: the words of the last step of a receipt that was cut, or `""`.
  """

  import AshA2ui.Gettext, only: [msg: 1, msg_plural: 2]

  alias AshA2ui.{AsOf, Claims, Component, Field, L10n, Masked, Matrix, ResolvedView, Tape, World}

  require Logger

  @gaps [:unreadable, :failed, :erased, :not_recorded, :archived]
  @marks [:admitted, :proposed, :unknown, :conflicting]

  @typedoc "Why a step is not known."
  @type gap :: %{
          kind: :unreadable | :failed | :erased | :not_recorded | :archived,
          detail: String.t() | nil
        }

  @typedoc """
  One step. `what` is required; every other key may be left out or `nil`.
  `value` is `{:value, term}`, `:masked`, or `nil` for a step that gives none, or
  `{:claims, [claim]}` for one that its sources disagree about.

  `hrefs` names, by fact (`:at`, `:by`, `:on_behalf_of`, `:summary`, `:context`,
  `:integrity`, `:activity`, `:correlation_id`), a page the fact opens. Only a
  fact the source links carries one; a `:at` fact is never a link.
  """
  @type step :: %{
          required(:what) => String.t(),
          required(:mark) => :admitted | :proposed | :unknown | :conflicting,
          optional(:id) => String.t(),
          optional(:relation) => String.t() | nil,
          optional(:value) => {:value, term} | {:claims, [Claims.claim()]} | :masked | nil,
          optional(:gap) => gap | nil,
          optional(:at) => DateTime.t() | nil,
          optional(:by) => term,
          optional(:on_behalf_of) => term,
          optional(:summary) => term,
          optional(:context) => term,
          optional(:integrity) => term,
          optional(:activity) => term,
          optional(:correlation_id) => term,
          optional(:hrefs) => %{optional(atom) => String.t() | nil}
        }

  @typedoc "Where a value came from, as a source answers it."
  @type t :: %{
          address: String.t(),
          subject_label: String.t(),
          cut?: boolean,
          bounds: %{
            max_depth: non_neg_integer,
            max_steps: non_neg_integer,
            depth: non_neg_integer,
            step_count: non_neg_integer
          },
          steps: [step]
        }

  @typedoc "A resolved `:receipt` component."
  @type resolved :: %{
          name: atom,
          component: Component.t(),
          source: module,
          context: atom,
          path: String.t()
        }

  # --- the components -------------------------------------------------------------

  @doc "The reserved data-model path of a receipt's state."
  @spec data_path(atom) :: String.t()
  def data_path(name), do: "/receipt/#{name}"

  @doc false
  @spec resolve([Component.t()]) :: [resolved]
  def resolve(components) do
    for %{name: :receipt} = component <- components do
      name = Component.key(component)

      %{
        name: name,
        component: component,
        source: component.source,
        context: component.context,
        path: data_path(name)
      }
    end
  end

  # --- the buttons beside values ------------------------------------------------------

  @doc """
  The fields that have a receipt among `names`, and where each reads its
  address: `%{score: :score_receipt}`. A `row_layout`'s `receipt` is the one
  of the field that is its title, and a matrix's `cell_receipt` the one of its
  `cell_field` (`AshA2ui.Matrix.beside/1`).
  """
  @spec sources(%{atom => Field.t()}, [atom], AshA2ui.RowLayout.t() | Matrix.beside() | nil) ::
          %{atom => atom}
  def sources(fields, names, layout \\ nil) do
    declared =
      for name <- names,
          %{receipt: receipt} when not is_nil(receipt) <- [fields[name]],
          into: %{},
          do: {name, address_field(receipt, name)}

    case layout do
      %{receipt: receipt, title: title} when not is_nil(receipt) ->
        Map.put(declared, title, address_field(receipt, title))

      _no_receipt ->
        declared
    end
  end

  # The compiler checked that the resource has the field, so the atom exists.
  defp address_field({:calc, name}, _field), do: name
  defp address_field(true, field), do: String.to_existing_atom("#{field}_receipt")

  @doc """
  The addresses a record carries for `sources/3`: `_receipt_<field>`, a list
  of one `%{"address" => address}`, or of none when the record has no address
  there, or one its reader may not see.
  """
  @spec row_data(%{atom => atom}, struct) :: %{String.t() => [map]}
  def row_data(sources, record) do
    Map.new(sources, fn {field, source} ->
      {"_receipt_#{field}", address_entry(Map.get(record, source))}
    end)
  end

  defp address_entry(address) when is_binary(address) do
    if String.trim(address) == "", do: [], else: [%{"address" => address}]
  end

  defp address_entry(_no_address), do: []

  # --- reading ------------------------------------------------------------------------

  @doc """
  Reads every receipt of the surface for one render: `%{name => state}`, the
  states as they go to `/receipt/<name>`. `selected` is the surface's context
  selection (`AshA2ui.ContextRunner.selected/2`); `opts` carries `:actor`,
  `:tenant`, `:as_of` and `:locale`.
  """
  @spec load_all(ResolvedView.t(), map, keyword) :: %{atom => map}
  def load_all(%ResolvedView{receipts: receipts} = view, selected, opts) do
    Map.new(receipts, fn receipt ->
      case selected[receipt.context] do
        %{value: address} when is_binary(address) and address != "" ->
          {receipt.name, read_state(receipt, address, opts, view.l10n)}

        _nothing_selected ->
          {receipt.name, none(view.l10n)}
      end
    end)
  end

  @doc false
  # The state while nothing is selected.
  @spec none(L10n.t()) :: map
  def none(l10n) do
    %{
      "status" => "none",
      "address" => "",
      "subject" => "",
      "notices" => [notice(l10n, msg("Choose a value to see where it came from."))],
      "steps" => [],
      "cut" => ""
    }
  end

  @doc false
  # What a receipt says when nothing read it (an encoder called without the
  # values a build loads): that it could not be read, never that it is empty.
  @spec unread(L10n.t()) :: map
  def unread(l10n), do: state(:error, "", l10n)

  # Whatever goes wrong with one receipt, while its source answers or while its
  # answer is read, is a receipt that could not be read, not a page that fails.
  defp read_state(receipt, address, opts, l10n) do
    receipt |> explain(address, opts) |> state(address, l10n)
  catch
    kind, reason ->
      failed(receipt, Exception.format(kind, reason, __STACKTRACE__))
      state(:error, address, l10n)
  end

  defp explain(receipt, address, opts) do
    opts = World.for_component(opts, receipt)

    source_opts = [
      actor: opts[:actor],
      tenant: opts[:tenant],
      as_of: opts[:as_of],
      locale: opts[:locale]
    ]

    case World.source_opt(opts, receipt.source) do
      {:ok, world} -> answer(receipt, address, Keyword.merge(source_opts, world))
      {:error, reason} -> failed(receipt, reason)
    end
  end

  defp answer(receipt, address, source_opts) do
    case receipt.source.explain(address, source_opts) do
      {outcome, %{steps: steps} = answer} when outcome in [:ok, :error] and is_list(steps) ->
        {outcome, answer}

      _no_receipt ->
        failed(receipt, "it returned something else than {:ok, receipt} or {:error, receipt}")
    end
  end

  defp failed(receipt, reason) do
    Logger.error(
      "receipt #{inspect(receipt.name)}: #{inspect(receipt.source)}.explain/2: #{reason}"
    )

    :error
  end

  # --- the state ----------------------------------------------------------------------

  defp state(:error, address, l10n) do
    %{
      none(l10n)
      | "status" => "failed",
        "address" => address,
        "notices" => [notice(l10n, msg("This receipt could not be read."))]
    }
  end

  defp state({outcome, receipt}, address, l10n) do
    read = receipt.steps |> Enum.with_index(1) |> Enum.map(&step(&1, l10n))
    steps = Enum.map(read, &elem(&1, 1))
    given = Map.get(receipt, :address)

    broken? =
      outcome == :error or not is_binary(given) or Enum.any?(read, &(elem(&1, 0) == :malformed))

    cut = cut(receipt, l10n)

    notices =
      if(broken?,
        do: [notice(l10n, msg("This receipt could not be read in full."))],
        else: []
      ) ++ address_notices(given, address, l10n) ++ step_notices(steps, l10n)

    %{
      "status" => status(broken?, notices == [] and cut == ""),
      "address" => address,
      "subject" => words(Map.get(receipt, :subject_label), l10n) || "",
      "notices" => notices,
      "steps" => steps,
      "cut" => cut
    }
  end

  defp status(true, _whole?), do: "failed"
  defp status(false, true), do: "complete"
  defp status(false, false), do: "incomplete"

  defp notice(l10n, message), do: %{"text" => L10n.t(l10n, message)}

  defp address_notices(given, address, l10n) when is_binary(given) and given != address,
    do: [notice(l10n, msg("This is the receipt of another value than the one asked for."))]

  defp address_notices(_given, _address, _l10n), do: []

  defp step_notices([], l10n), do: [notice(l10n, msg("No steps are recorded."))]

  defp step_notices(steps, l10n) do
    unknown =
      msg_plural(
        "%{count} of %{total} steps is unknown.",
        "%{count} of %{total} steps are unknown."
      )

    conflicting =
      msg_plural(
        "The sources of %{count} of %{total} steps disagree.",
        "The sources of %{count} of %{total} steps disagree."
      )

    for {mark, words} <- [{"unknown", unknown}, {"conflicting", conflicting}],
        count = Enum.count(steps, &(&1["mark"] == mark)),
        count > 0,
        do: %{"text" => L10n.tn(l10n, words, count, total: length(steps))}
  end

  # What a receipt that was cut says at its end. One that does not say
  # whether it was cut is not taken for a whole one.
  defp cut(%{cut?: false}, _l10n), do: ""

  defp cut(%{cut?: true} = receipt, l10n) do
    bounds = with bounds when not is_map(bounds) <- Map.get(receipt, :bounds), do: %{}

    [
      L10n.t(l10n, msg("The receipt stops here. There is more that is not shown.")),
      bound(bounds, :step_count, :max_steps, l10n),
      bound(bounds, :depth, :max_depth, l10n)
    ]
    |> Enum.reject(&is_nil/1)
    |> Enum.join(" ")
  end

  defp cut(_does_not_say, l10n),
    do: L10n.t(l10n, msg("It is not known whether there is more than this."))

  defp bound(bounds, at, limit, l10n) do
    message =
      case at do
        :step_count -> msg("Steps: %{count} of at most %{limit}.")
        :depth -> msg("Levels: %{count} of at most %{limit}.")
      end

    L10n.t(l10n, message,
      count: bound_text(Map.get(bounds, at), l10n),
      limit: bound_text(Map.get(bounds, limit), l10n)
    )
  end

  defp bound_text(number, _l10n) when is_integer(number), do: Integer.to_string(number)
  defp bound_text(_missing, l10n), do: L10n.t(l10n, msg("(not given)"))

  # --- a step ---------------------------------------------------------------------------

  defp step({step, number}, l10n) do
    case read(step, l10n) do
      {:ok, title, mark, gap} ->
        {:ok, step_state(title, mark, gap, rows(step, l10n, gap), l10n)}

      {:malformed, title} ->
        title = title || L10n.t(l10n, msg("Step %{number}"), number: number)
        {:malformed, step_state(title, :unknown, %{kind: :failed, detail: nil}, [], l10n)}
    end
  end

  # A step says what it is, how far it is settled or why it is not known, and
  # its value in one of three shapes. Anything else was not read.
  defp read(step, l10n) when is_map(step) do
    title = words(Map.get(step, :what), l10n)
    gap = Map.get(step, :gap)

    if title && value?(Map.get(step, :value)) && gap?(gap) &&
         (gap || Map.get(step, :mark) in @marks),
       do: {:ok, title, mark(step, gap), gap},
       else: {:malformed, title}
  end

  defp read(_not_a_step, _l10n), do: {:malformed, nil}

  defp mark(_step, gap) when not is_nil(gap), do: :unknown
  defp mark(%{value: {:claims, _claims}}, _gap), do: :conflicting
  defp mark(%{mark: mark}, _gap), do: mark

  defp value?({:claims, claims}), do: is_list(claims)
  defp value?(value), do: match?({:value, _term}, value) or value in [nil, :masked]

  defp gap?(nil), do: true
  defp gap?(%{kind: kind}), do: kind in @gaps
  defp gap?(_other), do: false

  defp step_state(title, mark, gap, rows, l10n) do
    {relation, rest} = Enum.split_with(rows, &(&1["kind"] == "relation"))
    {value, facts} = Enum.split_with(rest, &(&1["kind"] in ["value", "claim"]))

    %{
      "title" => title,
      "mark" => to_string(mark),
      "gap" => if(gap, do: to_string(gap.kind), else: ""),
      "rows" => relation ++ value ++ [mark_row(mark, l10n) | gap_rows(gap, l10n)] ++ facts
    }
  end

  defp row(kind, label, text, l10n, more \\ %{}) do
    Map.merge(%{"kind" => kind, "label" => L10n.t(l10n, label), "text" => text}, more)
  end

  defp mark_row(mark, l10n) do
    text =
      case mark do
        :admitted -> msg("Admitted")
        :proposed -> msg("Proposed")
        :unknown -> msg("Unknown")
        :conflicting -> msg("Conflicting")
      end

    row("mark", msg("Status"), L10n.t(l10n, text), l10n)
  end

  defp gap_rows(nil, _l10n), do: []

  defp gap_rows(%{kind: kind} = gap, l10n) do
    reason =
      case kind do
        :unreadable -> msg("This step cannot be read.")
        :failed -> msg("Reading this step failed.")
        :erased -> msg("This step has been erased.")
        :not_recorded -> msg("This step was not recorded.")
        :archived -> msg("This step has been archived.")
      end

    text =
      [L10n.t(l10n, reason), words(Map.get(gap, :detail), l10n)]
      |> Enum.reject(&is_nil/1)
      |> Enum.join(" ")

    [row("gap", msg("Why it is unknown"), text, l10n)]
  end

  defp rows(step, l10n, gap) do
    relation =
      if words = words(Map.get(step, :relation), l10n),
        do: [row("relation", msg("Relation"), words, l10n)],
        else: []

    facts =
      for {key, label} <- [
            at: msg("When"),
            by: msg("By"),
            on_behalf_of: msg("On behalf of"),
            summary: msg("Summary"),
            context: msg("Context"),
            integrity: msg("Integrity"),
            activity: msg("Activity"),
            correlation_id: msg("Correlation")
          ],
          fact = fact(Map.get(step, key), label, l10n, href(step, key)),
          do: fact

    relation ++ value_rows(Map.get(step, :value), gap, l10n) ++ facts
  end

  defp fact(%DateTime{} = at, label, l10n, _href),
    do: row("fact", label, Tape.format(at), l10n, %{"at" => AsOf.to_param(at)})

  defp fact(term, label, l10n, href) do
    if words = words(term, l10n) do
      row("fact", label, words, l10n, if(href, do: %{"href" => href}, else: %{}))
    end
  end

  # A page the source names for a fact: a text that is not blank, else none.
  defp href(_step, :at), do: nil

  defp href(step, key) do
    case step |> Map.get(:hrefs) |> links() |> Map.get(key) do
      href when is_binary(href) -> if String.trim(href) != "", do: href
      _other -> nil
    end
  end

  defp links(hrefs) when is_map(hrefs), do: hrefs
  defp links(_other), do: %{}

  # A gap says why there is no value, so one that is given beside it is not
  # drawn as if it were known. Without a gap the step says that it gives none.
  defp value_rows(value, gap, _l10n) when not is_nil(gap) and value != :masked, do: []

  defp value_rows({:claims, claims}, _gap, l10n) do
    said = Claims.wire(claims, &text(&1, l10n), l10n)

    claims =
      for item <- said["items"] do
        %{
          "kind" => "claim",
          "label" => item["source"],
          "text" => "#{item["text"]} (#{item["when"]})",
          "value" => item["text"],
          "when" => item["when"],
          "at" => item["at"]
        }
      end

    notices =
      for notice <- said["notices"],
          do: %{"kind" => "claim", "label" => said["name"], "text" => notice}

    [row("value", msg("Value"), said["summary"], l10n, %{"state" => "claims"})] ++
      claims ++ notices
  end

  defp value_rows(value, _gap, l10n) do
    {state, text} = value(value, l10n)
    [row("value", msg("Value"), text, l10n, %{"state" => state})]
  end

  defp value(nil, l10n), do: {"none", L10n.t(l10n, msg("This step gives no value."))}
  defp value(:masked, l10n), do: {"masked", masked(l10n)}

  defp value({:value, term}, l10n) do
    cond do
      Masked.masked?(term) -> {"masked", masked(l10n)}
      text = words(term, l10n) -> {"value", text}
      true -> {"empty", L10n.t(l10n, msg("Empty"))}
    end
  end

  defp masked(l10n), do: "#{Masked.text(l10n)}. #{Masked.reason(l10n)}"

  # --- terms as words ---------------------------------------------------------------------

  # A term in words, `nil` when it has none (nothing there, or only space).
  # What its reader may not see says so wherever it is, and a term that cannot
  # be written says that.
  defp words(term, l10n) do
    case String.trim(text(term, l10n)) do
      "" -> nil
      text -> text
    end
  end

  defp text(nil, _l10n), do: ""
  defp text(%Ash.ForbiddenField{}, l10n), do: Masked.text(l10n)
  defp text(%Ash.NotLoaded{}, l10n), do: unwritable(l10n)
  defp text(%DateTime{} = at, _l10n), do: Tape.format(at)

  defp text(term, l10n) when is_binary(term),
    do: if(String.valid?(term), do: term, else: unwritable(l10n))

  defp text([], _l10n), do: ""

  defp text(list, l10n) when is_list(list) do
    if List.improper?(list),
      do: unwritable(l10n),
      else: Enum.map_join(list, ", ", &text(&1, l10n))
  end

  defp text(%_struct{} = struct, l10n) do
    if String.Chars.impl_for(struct), do: to_string(struct), else: unwritable(l10n)
  end

  defp text(map, l10n) when is_map(map) do
    map
    |> Enum.map(fn {key, value} -> "#{text(key, l10n)}: #{text(value, l10n)}" end)
    |> Enum.sort()
    |> Enum.join(", ")
  end

  defp text(term, _l10n) when is_atom(term) or is_number(term), do: to_string(term)
  defp text(_other, l10n), do: unwritable(l10n)

  defp unwritable(l10n), do: L10n.t(l10n, msg("(a value that cannot be shown)"))

  @doc false
  # The words the renderer says itself.
  @spec strings(L10n.t()) :: %{String.t() => String.t()}
  def strings(l10n) do
    %{
      "steps" => L10n.t(l10n, msg("Steps")),
      "unavailable" => L10n.t(l10n, msg("This receipt could not be read.")),
      "unknown" => L10n.t(l10n, msg("Unknown"))
    }
  end
end
