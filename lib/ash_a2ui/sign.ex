defmodule AshA2ui.Sign do
  @moduledoc """
  The sign of a value that is a yes or a no, or that tells of one (admin
  catalog 3.76, ADR 0043): a tick or a cross beside it, in tables and on cards.

      field :holds do
        sign :yes_no
      end

      field :decided_by do
        sign {:calc, :confirmed}
        mark {:calc, :decided_by_mark}
      end

  `:yes_no` is for a boolean field, whose value is drawn as the sign and the word
  "Yes" or "No". `{:calc, name}` is for a field that tells of a yes or a no, such
  as who decided and when: `name` is a public boolean of the same record, and the
  sign is drawn before the value. Where the mark of the value has words of its own
  for a yes and a no (`mark_words`, `AshA2ui.Mark`), the sign is beside those.

  As in a matrix (`cell_sign`, ADR 0036) the sign says what the value is, and a
  mark how it is known. A no refuses nothing, and is not red.

  Only `true` and `false` have a sign. A value that tells of a yes or a no which is
  not there, is no boolean, or may not be seen by the reader has a question mark
  and "Not known", and never a cross. Where there is no value there is no sign.

  On the wire a record carries `_sign_<field>`: `%{"sign" => "yes", "label" =>
  "Yes"}`, with `"own" => true` where the value itself is the yes or the no. `"sign"`
  is `"yes"`, `"no"`, `"unknown"` or `"none"`. The basic catalog says the label
  beside the value.
  """

  import AshA2ui.Gettext, only: [msg: 1]

  alias AshA2ui.L10n

  @type declared :: :yes_no | {:calc, atom}

  @doc """
  What a record carries for a value that is `empty?` or not, of which `answer` was
  read: `{:ok, value}`, or `:unseen` where the reader may not see it.
  """
  @spec wire(declared, {:ok, term} | :unseen, boolean, L10n.t()) :: %{String.t() => term}
  def wire(declared, answer, empty?, l10n) do
    sign = sign(declared, answer, empty?)
    entry = %{"sign" => sign, "label" => label(sign, l10n)}
    if declared == :yes_no, do: Map.put(entry, "own", true), else: entry
  end

  defp sign(_declared, {:ok, true}, _empty?), do: "yes"
  defp sign(_declared, {:ok, false}, _empty?), do: "no"
  # What there is to say of the value itself is said in its place.
  defp sign(:yes_no, _answer, _empty?), do: "none"
  defp sign(_calc, {:ok, nil}, true), do: "none"
  defp sign(_calc, _answer, _empty?), do: "unknown"

  defp label("yes", l10n), do: L10n.t(l10n, msg("Yes"))
  defp label("no", l10n), do: L10n.t(l10n, msg("No"))
  defp label("unknown", l10n), do: L10n.t(l10n, msg("Not known"))
  defp label("none", _l10n), do: ""
end
