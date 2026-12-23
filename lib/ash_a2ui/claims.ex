defmodule AshA2ui.Claims do
  @moduledoc """
  What each source says of a value that they disagree about (admin catalog
  3.71, ADR 0038).

      field :rent do
        evidence {:calc, :rent_evidence}
        claims {:calc, :rent_claims}
      end

  While the evidence for a value is `:conflicting` (or its mark is,
  `AshA2ui.Mark`), there is no one value to show. The record of the host may
  hold one, the last that was written or the first that was read, and a page
  that drew it would have picked it. So a field with `claims` draws each of them
  in the place of its value, with who says so and when, and the record's own is
  not sent. In any other state the field is drawn as one without `claims`.

  `rent_claims` is a public attribute or calculation of the same record that
  returns a list, in the order to show them in:

      [
        %{value: 1200, source: "Rent roll", at: ~U[2026-11-03 09:00:00Z]},
        %{value: 1250, source: "Signed lease", at: ~D[2026-01-15]},
        :withheld
      ]

    * `value` is what the source says, written as the field's own value is. `nil`
      is a claim that there is none, and says so;
    * `source` is who says so, in words, and `at` when: a `DateTime`, a `Date` or
      one of them as ISO 8601 text. Without one of them the claim says that it was
      not given;
    * `:withheld` is a claim that this reader may not read.

  Keys may be atoms or text, so a list that is stored as maps is one.

  ## A claim that may not be read

  It is counted, and nothing else is said of it: "1 claim is withheld". A reader
  who sees two claims that agree would take the matter for settled otherwise.

  The library cannot count what a calculation leaves out, since a policy that
  filters a record away leaves nothing behind. A calculation that reads claims
  from a resource reads them as its reader, and compares with how many there
  are:

      def calculate(leases, _opts, context) do
        ids = Enum.map(leases, & &1.id)
        query = Ash.Query.filter(Claim, lease_id in ^ids)
        all = Ash.read!(Ash.Query.select(query, [:id, :lease_id]), authorize?: false)
        readable = Map.new(Ash.read!(query, scope: context), &{&1.id, &1})

        for lease <- leases do
          for %{lease_id: id} = claim <- all, id == lease.id do
            case readable do
              %{^claim.id => read} -> %{value: read.amount, source: read.by, at: read.at}
              _not_readable -> :withheld
            end
          end
        end
      end

  A `value` that a field policy hides (`%Ash.ForbiddenField{}`) is a claim that
  is withheld, with its source and its time. A `source` or an `at` that one hides
  says that it is hidden, beside its value.

  ## What is not known

  Where the list is not one, was not read, or the reader may not see it or a
  field of the record that it is computed from, the field says that what the
  sources say is not known. It does not show the record's value for it. An entry
  that is no claim is counted as one that could not be read.

  ## On the wire

  `_claims_<field>`, beside `_mark_<field>`: `"status"` is `"none"` (the sources
  are not in conflict: draw the value), `"known"` or `"unknown"`; `"items"` has
  `value`, `text`, `source`, `at` and `when` for each claim that is shown;
  `"notices"` what is said under them; `"summary"` is for a place with room for a
  few words ("3 claims, 1 withheld") and `"label"` all of it in one text.
  """

  import AshA2ui.Gettext, only: [msg: 1, msg_plural: 2]

  alias AshA2ui.{AsOf, L10n, Masked, Tape}

  @typedoc "What a source says of a value."
  @type claim ::
          %{
            required(:value) => term,
            optional(:source) => String.t() | nil,
            optional(:at) => DateTime.t() | Date.t() | String.t() | nil
          }
          | :withheld

  @doc """
  What a record carries of `claims`, the term that its field gives, where
  `:unseen` is one that the reader may not know. `write` is how a value goes to
  the wire.
  """
  @spec wire([claim] | term, (term -> term), L10n.t()) :: %{String.t() => term}
  def wire(claims, write, l10n \\ nil)

  def wire(claims, write, l10n) when is_list(claims) do
    if List.improper?(claims), do: unknown(l10n), else: known(claims, write, l10n)
  end

  def wire(_no_claims, _write, l10n), do: unknown(l10n)

  @doc "What a record carries while its sources are not in conflict."
  @spec none() :: %{String.t() => term}
  def none, do: state("none", [], [], "", "", "")

  @doc "What a record carries when what the sources say is not known."
  @spec unknown(L10n.t()) :: %{String.t() => term}
  def unknown(l10n) do
    words = L10n.t(l10n, msg("What the sources say is not known."))
    state("unknown", [], [words], L10n.t(l10n, msg("Claims: not known")), words, name(l10n))
  end

  @doc "Whether the claims of a record stand in the place of its value."
  @spec drawn?(map) :: boolean
  def drawn?(%{"status" => status}), do: status != "none"

  defp known(claims, write, l10n) do
    read = Enum.map(claims, &read(&1, write, l10n))
    items = for {:ok, item} <- read, do: item
    withheld = Enum.count(read, &(&1 == :withheld))
    broken = Enum.count(read, &(&1 == :error))

    notices =
      Enum.reject(
        [
          read == [] && L10n.t(l10n, msg("No claims are recorded.")),
          withheld > 0 && L10n.tn(l10n, withheld_words(), withheld),
          broken > 0 && L10n.tn(l10n, broken_words(), broken)
        ],
        &(&1 == false)
      )

    label = Enum.map_join(items, "; ", &said(&1, l10n))

    state(
      "known",
      items,
      notices,
      summary(length(read), withheld, l10n),
      Enum.join(Enum.reject([label | notices], &(&1 == "")), ". "),
      name(l10n)
    )
  end

  defp state(status, items, notices, summary, label, name) do
    %{
      "status" => status,
      "items" => items,
      "notices" => notices,
      "summary" => summary,
      "label" => label,
      "name" => name
    }
  end

  defp name(l10n), do: L10n.t(l10n, msg("What the sources say"))

  defp withheld_words do
    msg_plural(
      "%{count} claim is withheld. You do not have access to it.",
      "%{count} claims are withheld. You do not have access to them."
    )
  end

  defp broken_words,
    do: msg_plural("%{count} claim could not be read.", "%{count} claims could not be read.")

  defp summary(0, _withheld, l10n), do: L10n.t(l10n, msg("No claims"))

  defp summary(count, withheld, l10n) do
    claims = L10n.tn(l10n, msg_plural("%{count} claim", "%{count} claims"), count)

    if withheld == 0,
      do: claims,
      else: L10n.t(l10n, msg("%{claims}, %{count} withheld"), claims: claims, count: withheld)
  end

  # --- a claim --------------------------------------------------------------------------

  defp read(:withheld, _write, _l10n), do: :withheld

  defp read(%{} = claim, write, l10n) when not is_struct(claim) do
    case fetch(claim, :value) do
      {:ok, %Ash.ForbiddenField{}} -> :withheld
      {:ok, %Ash.NotLoaded{}} -> :error
      {:ok, value} -> item(write.(value), claim, l10n)
      :error -> :error
    end
  end

  defp read(_no_claim, _write, _l10n), do: :error

  defp item(value, claim, l10n) do
    text = if empty?(value), do: L10n.t(l10n, msg("No value")), else: plain(value)

    with {:ok, {at, said}} <- at(get(claim, :at), l10n),
         {:ok, source} <- source(get(claim, :source), l10n) do
      {:ok,
       %{
         "value" => if(empty?(value), do: nil, else: value),
         "text" => text,
         "source" => source,
         "at" => at,
         "when" => said
       }}
    end
  end

  defp source(%Ash.ForbiddenField{}, l10n), do: {:ok, Masked.text(l10n)}

  defp source(source, l10n) do
    cond do
      empty?(source) -> {:ok, L10n.t(l10n, msg("Source not given"))}
      String.Chars.impl_for(source) && not is_list(source) -> {:ok, to_string(source)}
      true -> :error
    end
  end

  # A moment as ISO 8601 text, for a renderer that writes it in the reader's own
  # time, and in words.
  defp at(nil, l10n), do: {:ok, {nil, L10n.t(l10n, msg("Time not given"))}}
  defp at("", l10n), do: at(nil, l10n)
  defp at(%Ash.ForbiddenField{}, l10n), do: {:ok, {nil, Masked.text(l10n)}}
  defp at(%DateTime{} = at, _l10n), do: {:ok, {AsOf.to_param(at), Tape.format(at)}}
  defp at(%Date{} = at, _l10n), do: {:ok, {Date.to_iso8601(at), Date.to_iso8601(at)}}

  defp at(at, l10n) when is_binary(at) do
    with {:error, _no_date} <- Date.from_iso8601(at),
         {:ok, moment, _offset} <- DateTime.from_iso8601(at) do
      at(moment, l10n)
    else
      {:ok, %Date{} = date} -> at(date, l10n)
      _no_moment -> :error
    end
  end

  defp at(_other, _l10n), do: :error

  defp said(item, l10n) do
    L10n.t(l10n, msg("%{value} (%{source}, %{when})"),
      value: item["text"],
      source: item["source"],
      when: item["when"]
    )
  end

  defp get(claim, key) do
    case fetch(claim, key) do
      {:ok, value} -> value
      :error -> nil
    end
  end

  defp fetch(claim, key) do
    with :error <- Map.fetch(claim, key), do: Map.fetch(claim, Atom.to_string(key))
  end

  defp empty?(value) when is_binary(value), do: String.trim(value) == ""
  defp empty?(value), do: value in [nil, []]

  defp plain(values) when is_list(values), do: Enum.map_join(values, ", ", &plain/1)

  defp plain(value) when is_binary(value) or is_number(value) or is_atom(value),
    do: to_string(value)

  defp plain(value), do: Jason.encode!(value)
end
