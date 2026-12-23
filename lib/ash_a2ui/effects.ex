defmodule AshA2ui.Effects do
  @moduledoc """
  What an act will do, shown before it is confirmed (admin catalog 3.75, ADR 0042):

      action :release do
        effects :release_effects
      end

  and on the resource

      calculate :release_effects, {:array, :string}, MyApp.ReleaseEffects do
        public? true
      end

  `release_effects` returns what running the action on the record does besides what its
  name says, each in the reader's words and complete as a sentence:
  `["The carrier is told by mail.", "The parcel cannot be changed any more."]`. An empty
  list says that there is nothing more to say.

  Each row action, `header_action` and `act` of `pinned_acts` that runs the action
  then asks before it does, in the admin catalog's dialog. The preview is read when the
  dialog opens, for the one record and as the reader, and not with the rows of a table.

  ## What is not "nothing"

  Only an empty list says that there is nothing more. Everything else says so in the
  dialog, where the act can still be confirmed:

  | The calculation returns | The reader reads |
  |---|---|
  | effects | the effects |
  | `:withheld` among them | how many are withheld, and not what they are |
  | an entry that is no text, or is blank | how many could not be read |
  | `nil`, anything that is no list, a failure, or no answer in time | that it is not known what the act does, and that it can have effects that are not shown |
  | anything, where a field policy hides it, or a field of the record that it is computed from | the same, because it depends on something they may not see |

  While it is read the dialog says so, and cannot be confirmed yet.

  ## Limits

  It is a preview, and not what the action is held to: nothing compares it with what the
  action did. Compute both from the same function where you can.

  Not with `prompt_fields`, whose prompt is the confirmation. Buttons that run the action
  in another way (a bulk action, a field's, a form's submit, `then_action` of a save
  bar, and every button of the basic catalog) do not ask, as they do not for
  `confirm :destructive`.
  """

  import AshA2ui.Gettext, only: [msg: 1, msg_plural: 2]

  alias AshA2ui.{L10n, Refusal}

  @doc "What a read loads for the preview `name`, with what tells whether its reader may see it."
  @spec loads(module, atom) :: [atom]
  def loads(resource, name), do: Refusal.loads(resource, [name])

  @doc """
  What the dialog is told of the preview `name` after a read of the record: `"known"` with the
  `"effects"` (an empty list is none), or `"why"` it is not.
  """
  @spec answer({:ok, struct} | {:error, term}, atom, L10n.t()) :: %{String.t() => term}
  def answer({:ok, record}, name, l10n) do
    case Refusal.entries(record, name) do
      [:unknown] -> not_known(unknown(l10n))
      [:hidden] -> not_known(hidden(l10n))
      entries -> %{"known" => true, "effects" => words(entries, l10n)}
    end
  end

  def answer({:error, _error}, _name, l10n), do: not_known(unknown(l10n))

  defp not_known(why), do: %{"known" => false, "why" => why}

  # The ones that cannot be told are counted: how many there are is part of what is done.
  defp words(entries, l10n) do
    count = &Enum.count(entries, fn entry -> entry == &1 end)

    Enum.filter(entries, &is_binary/1) ++
      counted(
        count.(:withheld),
        msg_plural(
          "%{count} effect is withheld. You do not have access to it.",
          "%{count} effects are withheld. You do not have access to them."
        ),
        l10n
      ) ++
      counted(
        count.(:unreadable),
        msg_plural(
          "%{count} effect could not be read.",
          "%{count} effects could not be read."
        ),
        l10n
      )
  end

  defp counted(0, _message, _l10n), do: []
  defp counted(count, message, l10n), do: [L10n.tn(l10n, message, count)]

  defp unknown(l10n) do
    L10n.t(
      l10n,
      msg("What this does is not known. It can have effects that are not shown here.")
    )
  end

  defp hidden(l10n) do
    L10n.t(
      l10n,
      msg(
        "What this does depends on something that you do not have access to. It can have effects that are not shown here."
      )
    )
  end

  @doc "What a button whose act has a preview says of it on the wire: every word of the dialog but its answer's."
  @spec wire(String.t(), L10n.t()) :: %{String.t() => String.t()}
  def wire(label, l10n) do
    %{
      "title" => L10n.t(l10n, msg("%{action} this record?"), action: label),
      "cancelLabel" => L10n.t(l10n, msg("Cancel")),
      "label" => L10n.t(l10n, msg("What this does:")),
      "reading" => L10n.t(l10n, msg("Reading what this does…")),
      "none" => L10n.t(l10n, msg("Nothing besides the act itself.")),
      "unknown" => unknown(l10n)
    }
  end
end
