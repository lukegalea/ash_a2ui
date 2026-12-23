defmodule AshA2ui.Diff do
  @moduledoc """
  The `:diff` component: two sides of what is selected, line by line (admin catalog
  3.57).

      context :change do
        resource MyApp.Changes.Change
        picker false
      end

      component :diff, :comparison do
        label "What changes"
        source MyApp.ChangeDiff
        context :change
      end

  The `source` (`AshA2ui.Diff.Source`) answers for the `context`'s selection, as the
  surface's actor and tenant.

  ## What a comparison never does

  The server decides these, whatever the source says:

    * What could not be compared is never drawn as the same. A line of which it is not
      known whether it differs says so in words, and so does one whose `kind` is not
      true of its sides. "There are no differences." is said only when every line was
      compared.
    * At most 2000 lines are drawn, and 2000 characters of a line. What is left
      out is said, and how many lines were added, removed and not known is counted over
      all of them.
    * When the `fingerprint` is another than when the reader opened the comparison, it
      says that it changed. It goes on saying so until something is selected again.
    * A line is text. Nothing in it is read as HTML or Markdown.

  ## The state

  A comparison is bound whole at `/diff/<name>`:

    * `status`: `"none"` (nothing is selected), `"ok"`, `"same"` or `"failed"`;
    * `notices`: `[%{"text" => words}]`, what there is to say of it as a whole;
    * `title`, and `left` and `right`, each a `label` and a `link` (`[%{"href",
      "text"}]`, a list of one or none);
    * `counts`: how many lines were added, removed and not known, in words;
    * `id` and `fingerprint`: what is drawn, and `opened`: the fingerprint it had when
      the reader opened it;
    * `hunks`: `[%{"key", "header", "notes", "lines"}]`. A line has

      * `kind`: `"context"`, `"added"`, `"removed"` or `"unknown"`, and `said`, the same
        in words;
      * `left` and `right`: its text on that side, `null` where it has none;
      * `notes`: `[%{"text"}]`;
      * `receipt`: `[%{"address"}]`, a list of one or none.

  On the basic catalog a hunk has `left` and `right` instead of `lines`: the lines of
  each side as `[%{"text", "receipt"}]`, with their kind in words before them.

  `AshA2ui.LiveRenderer` keeps `opened` when it refreshes the page; elsewhere pass
  `diff_state: %{"<name>" => %{"id" => id, "opened" => fingerprint}}`, or the last state
  itself, to `AshA2ui.Info.build_data_model/2`.
  """

  import AshA2ui.Gettext, only: [msg: 1]

  alias AshA2ui.{Component, L10n, Masked, ResolvedView, World, Written}

  require Logger

  @max_lines 2000
  @max_length 2000

  @typedoc "A resolved `:diff` component."
  @type resolved :: %{
          name: atom,
          component: Component.t(),
          source: module,
          context: atom,
          path: String.t()
        }

  @doc "The reserved data-model path of a comparison's state."
  @spec data_path(atom) :: String.t()
  def data_path(name), do: "/diff/#{name}"

  @doc false
  @spec resolve([Component.t()]) :: [resolved]
  def resolve(components) do
    for %{name: :diff} = component <- components do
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

  # --- reading ------------------------------------------------------------------

  @doc """
  Reads every comparison of the surface for one render: `%{name => state}`, the states
  as they go to `/diff/<name>`. `selected` is the surface's context selection
  (`AshA2ui.ContextRunner.selected/2`); `opts` carries `:actor`, `:tenant`, `:as_of`,
  `:locale` and `:diff_state`, the states the reader has.
  """
  @spec load_all(ResolvedView.t(), map, keyword) :: %{atom => map}
  def load_all(%ResolvedView{diffs: diffs} = view, selected, opts) do
    known = with known when not is_map(known) <- opts[:diff_state], do: %{}

    Map.new(diffs, fn diff ->
      case selected[diff.context] do
        %{value: id} when is_binary(id) and id != "" ->
          {diff.name, load(view, diff, id, opened(known[to_string(diff.name)], id), opts)}

        _nothing_selected ->
          {diff.name, none(view.l10n)}
      end
    end)
  end

  defp opened(%{"id" => id, "opened" => opened}, id) when is_binary(opened), do: opened
  defp opened(_another, _id), do: ""

  @doc false
  # The state while nothing is selected.
  @spec none(L10n.t()) :: map
  def none(l10n), do: blank("none", [L10n.t(l10n, msg("Choose something to compare."))])

  @doc false
  # What a comparison says when nothing read it (an encoder called without the values a
  # build loads): that it could not be made, never that nothing differs.
  @spec unread(L10n.t()) :: map
  def unread(l10n), do: failed([], l10n)

  defp failed(more, l10n),
    do: blank("failed", [L10n.t(l10n, msg("This could not be compared.")) | more])

  defp blank(status, words) do
    side = %{"label" => "", "link" => []}

    %{
      "status" => status,
      "notices" => Enum.map(words, &%{"text" => &1}),
      "title" => "",
      "left" => side,
      "right" => side,
      "counts" => "",
      "id" => "",
      "fingerprint" => "",
      "opened" => "",
      "hunks" => []
    }
  end

  # Whatever goes wrong with one comparison, while its source answers or while its
  # answer is read, is one that could not be made, not a page that fails.
  defp load(view, diff, id, opened, opts) do
    case answer(diff, id, opts) do
      {:ok, %{hunks: hunks, fingerprint: fingerprint} = answer}
      when is_list(hunks) and is_binary(fingerprint) and fingerprint != "" ->
        state(answer, id, opened, Written.new(view))

      {:error, reason} when is_binary(reason) ->
        words = view |> Written.new() |> Written.words(reason) |> List.wrap()
        %{failed(words, view.l10n) | "id" => id, "opened" => opened}

      {:refused, reason} ->
        unmade(view, diff, reason, id, opened)

      _no_diff ->
        reason = "it returned something else than {:ok, diff} or {:error, words}"
        unmade(view, diff, reason, id, opened)
    end
  catch
    kind, reason ->
      unmade(view, diff, Exception.format(kind, reason, __STACKTRACE__), id, opened)
  end

  defp unmade(view, diff, reason, id, opened) do
    Logger.error("diff #{inspect(diff.name)}: #{inspect(diff.source)}.load/2: #{reason}")
    %{unread(view.l10n) | "id" => id, "opened" => opened}
  end

  defp answer(diff, id, opts) do
    opts = World.for_component(opts, diff)

    source_opts = [
      actor: opts[:actor],
      tenant: opts[:tenant],
      as_of: opts[:as_of],
      locale: opts[:locale]
    ]

    case World.source_opt(opts, diff.source) do
      {:ok, world} -> diff.source.load(id, Keyword.merge(source_opts, world))
      {:error, reason} -> {:refused, reason}
    end
  end

  # --- the state ------------------------------------------------------------------

  defp state(diff, id, opened, written) do
    none = %{added: 0, removed: 0, unknown: 0, context: 0}

    {hunks, {room, counts}} =
      diff.hunks
      |> Enum.with_index()
      |> Enum.map_reduce({@max_lines, none}, &hunk(&1, &2, written))

    fingerprint = Base.encode64(diff.fingerprint)
    opened = if opened == "", do: fingerprint, else: opened
    same? = counts.added + counts.removed + counts.unknown == 0

    %{
      "status" => if(same?, do: "same", else: "ok"),
      "notices" =>
        Enum.reject(
          [
            opened != fingerprint &&
              Written.notice(
                written,
                msg("This changed since you opened it. What you see is how it is now.")
              ),
            same? && Written.notice(written, msg("There are no differences.")),
            room < 0 && bounded(written, room)
          ],
          &(&1 == false)
        ),
      "title" => Written.words(written, Map.get(diff, :title)) || "",
      "left" => side(written, Map.get(diff, :left), msg("Left side")),
      "right" => side(written, Map.get(diff, :right), msg("Right side")),
      "counts" =>
        L10n.t(
          written.l10n,
          msg("Lines added: %{added}, removed: %{removed}, not known: %{unknown}"),
          added: counts.added,
          removed: counts.removed,
          unknown: counts.unknown
        ),
      "id" => id,
      "fingerprint" => fingerprint,
      "opened" => opened,
      "hunks" => Enum.reject(hunks, &is_nil/1)
    }
  end

  defp bounded(written, room) do
    words = msg("Only the first %{shown} of %{count} lines are shown.")
    Written.notice(written, words, shown: @max_lines, count: @max_lines - room)
  end

  # Without a name of its own a side still says which it is.
  defp side(written, side, unnamed) do
    side = if is_map(side), do: side, else: %{}

    %{
      "label" => Written.words(written, Map.get(side, :label)) || L10n.t(written.l10n, unnamed),
      "link" => Written.link(written, Map.get(side, :href))
    }
  end

  # One part of the comparison. `room` is how many lines can still be drawn: below
  # zero, how many were not.
  defp hunk({hunk, index}, {room, counts}, written) do
    {lines, notes} = lines(hunk, written)
    lines = Enum.map(lines, &sound/1)

    counts =
      Enum.reduce(lines, counts, fn line, counts -> Map.update!(counts, line.kind, &(&1 + 1)) end)

    shown = Enum.take(lines, max(room, 0))
    room = room - length(lines)

    state =
      if shown != [] or (lines == [] and room >= 0) do
        %{
          "key" => to_string(index),
          "header" => Written.words(written, is_map(hunk) && Map.get(hunk, :header)) || "",
          "notes" => notes
        }
        |> Map.merge(drawn(shown, written))
      end

    {state, {room, counts}}
  end

  defp lines(%{lines: lines}, written) when is_list(lines) do
    if List.improper?(lines), do: lines(nil, written), else: {lines, []}
  end

  # A part that cannot be read is one line that could not be compared.
  defp lines(_no_lines, written),
    do: {[nil], [Written.notice(written, msg("This part could not be read."))]}

  # A line says of its sides what its kind says, or it is not known what it says.
  defp sound(line) do
    line = if is_map(line), do: line, else: %{}
    left = text(Map.get(line, :left))
    right = text(Map.get(line, :right))
    kind = kind(Map.get(line, :kind), left, right)
    {left, right} = if kind == :context, do: {left || right, right || left}, else: {left, right}

    %{
      kind: kind,
      left: if(left != :unreadable, do: left),
      right: if(right != :unreadable, do: right),
      receipt: Map.get(line, :receipt)
    }
  end

  defp kind(_kind, left, right) when left == :unreadable or right == :unreadable, do: :unknown
  defp kind(:context, nil, nil), do: :unknown

  defp kind(:context, left, right) when is_nil(left) or is_nil(right) or left == right,
    do: :context

  defp kind(:added, nil, right) when not is_nil(right), do: :added
  defp kind(:removed, left, nil) when not is_nil(left), do: :removed
  defp kind(_other, _left, _right), do: :unknown

  defp text(nil), do: nil
  defp text(text) when is_binary(text), do: text
  defp text(%Ash.ForbiddenField{} = hidden), do: hidden
  defp text(_other), do: :unreadable

  # --- drawing --------------------------------------------------------------------

  defp drawn(lines, %{basic?: false} = written),
    do: %{"lines" => Enum.map(lines, &line(&1, written))}

  defp drawn(lines, written) do
    %{
      "left" => for(line <- lines, line.kind != :added, do: basic_line(line, :left, written)),
      "right" => for(line <- lines, line.kind != :removed, do: basic_line(line, :right, written))
    }
  end

  defp line(line, written) do
    {left, left_cut?} = cut(line.left, written)
    {right, right_cut?} = cut(line.right, written)

    %{
      "kind" => to_string(line.kind),
      "said" => said(line.kind, written),
      "left" => left,
      "right" => right,
      "notes" => if(left_cut? or right_cut?, do: [cut_notice(written)], else: []),
      "receipt" => receipt(line.receipt)
    }
  end

  # Its Text takes out the spaces a line starts with, so they are ones that stay.
  defp basic_line(line, side, written) do
    {text, cut?} = cut(Map.fetch!(line, side), written)

    words =
      case text do
        nil -> ""
        text -> ": " <> Written.write(written, String.replace(text, [" ", "\t"], "\u00A0"))
      end

    cut = if cut?, do: " (#{cut_notice(written)["text"]})", else: ""

    %{
      "text" => "#{said(line.kind, written)}#{words}#{cut}",
      "receipt" => receipt(line.receipt)
    }
  end

  defp said(:added, written), do: L10n.t(written.l10n, msg("Added"))
  defp said(:removed, written), do: L10n.t(written.l10n, msg("Removed"))
  defp said(:context, written), do: L10n.t(written.l10n, msg("The same"))
  defp said(:unknown, written), do: L10n.t(written.l10n, msg("Not known whether it differs"))

  defp cut(nil, _written), do: {nil, false}
  defp cut(%Ash.ForbiddenField{}, written), do: {Masked.text(written.l10n), false}

  defp cut(text, _written) do
    text = String.replace_invalid(text)

    case String.split_at(text, @max_length) do
      {text, ""} -> {text, false}
      {text, _more} -> {text, true}
    end
  end

  defp cut_notice(written) do
    words = msg("Only the first %{count} characters of this line are shown.")
    Written.notice(written, words, count: @max_length)
  end

  defp receipt(address) when is_binary(address) do
    if String.valid?(address) and String.trim(address) != "",
      do: [%{"address" => address}],
      else: []
  end

  defp receipt(_none), do: []

  @doc false
  # The words the renderer says itself.
  @spec strings(L10n.t()) :: %{String.t() => String.t()}
  def strings(l10n) do
    %{
      "unavailable" => L10n.t(l10n, msg("This could not be compared.")),
      "sideBySide" => L10n.t(l10n, msg("Side by side")),
      "unified" => L10n.t(l10n, msg("One below the other")),
      "layout" => L10n.t(l10n, msg("How it is drawn"))
    }
  end
end
