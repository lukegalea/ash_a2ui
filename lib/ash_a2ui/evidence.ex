defmodule AshA2ui.Evidence do
  @moduledoc """
  What the evidence for a value comes to (admin catalog 3.63, ADR 0032), and the
  mark that follows from it.

      field :income do
        evidence {:calc, :income_evidence}
      end

  `income_evidence` is a public attribute, calculation or aggregate of the same
  record that returns one of these, as an atom or as text:

  | State | Says | Mark |
  |---|---|---|
  | `:observed` | A source recorded it. It is not a fact until it is accepted. | `:observed` |
  | `:inferred` | An interpretation, not a direct observation. | `:proposed` |
  | `:submitted` | An item is there, and nobody has reviewed it. | `:proposed` |
  | `:accepted` | A reviewer accepted the item for this claim. | `:admitted` |
  | `:established` | The accepted evidence is enough for the conclusion. | `:admitted` |
  | `:unverified` | The evidence at hand does not establish the claim. | `:unknown` |
  | `:conflicting` | Sources disagree, and nobody has settled it. | `:conflicting` |
  | `:stale` | The record is there, and past its time. | `:stale` |

  The state decides the mark (`AshA2ui.Mark`): the outline is the mark's, the
  sign and the words are the state's. So a surface declares `evidence` or `mark`
  for a value and not both, and no evidence makes a value `:authorized`: that
  is a grant, and not something that was found out.

  `:none` is no state. A record for which the calculation returns it has no mark, as with a
  `mark` (ADR 0048): the rows of a list that rest on nothing that has to be shown. It is not
  for "there is no evidence", which is `nil`, or `:unverified` where somebody looked.

  Everything in `AshA2ui.Mark` about what is never drawn as a fact is true of
  evidence. A state that is `nil`, is not one of these, or that the reader may
  not see is the mark `:unknown`, in that mark's own words.
  """

  import AshA2ui.Gettext, only: [msg: 1]

  alias AshA2ui.{L10n, Mark}

  @marks [
    observed: :observed,
    inferred: :proposed,
    submitted: :proposed,
    accepted: :admitted,
    established: :admitted,
    unverified: :unknown,
    conflicting: :conflicting,
    stale: :stale
  ]
  @states Keyword.keys(@marks)

  @type state ::
          :observed
          | :inferred
          | :submitted
          | :accepted
          | :established
          | :unverified
          | :conflicting
          | :stale

  @doc "The states."
  @spec states() :: [state]
  def states, do: @states

  @doc "The mark that a state decides."
  @spec mark(state) :: Mark.mark()
  def mark(state) when state in @states, do: Keyword.fetch!(@marks, state)

  @doc "The state a record says, as an atom or as text, or `nil` for anything else."
  @spec normalize(term) :: state | nil
  def normalize(value) when value in @states, do: value

  def normalize(value) when is_binary(value),
    do: Enum.find(@states, &(Atom.to_string(&1) == value))

  def normalize(_value), do: nil

  @doc "A state in the reader's words."
  @spec label(state, L10n.t()) :: String.t()
  def label(state, l10n \\ nil)
  def label(:observed, l10n), do: L10n.t(l10n, msg("Observed"))
  def label(:inferred, l10n), do: L10n.t(l10n, msg("Inferred"))
  def label(:submitted, l10n), do: L10n.t(l10n, msg("Submitted"))
  def label(:accepted, l10n), do: L10n.t(l10n, msg("Accepted as evidence"))
  def label(:established, l10n), do: L10n.t(l10n, msg("Established fact"))
  def label(:unverified, l10n), do: L10n.t(l10n, msg("Not verified"))
  def label(:conflicting, l10n), do: L10n.t(l10n, msg("Conflicting"))
  def label(:stale, l10n), do: L10n.t(l10n, msg("Stale"))
end
