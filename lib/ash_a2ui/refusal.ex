defmodule AshA2ui.Refusal do
  @moduledoc """
  Why an act cannot be done now (admin catalog 3.74, ADR 0041): one rule on the
  resource that refuses it on the server, and that a surface reads for its
  words.

      update :approve do
        validate {AshA2ui.Refusal, reasons: :approval_reasons}
      end

      calculations do
        calculate :approval_reasons, {:array, :string}, MyApp.ApprovalReasons do
          public? true
        end
      end

  `approval_reasons` returns what speaks against the act, each in the reader's
  words and complete as a sentence: `["The delivery is not confirmed."]`. An
  empty list says that nothing does.

  ## What it does

    * **The action refuses** while there is a reason, whoever calls it: a
      surface, an API or other code. The error has the reasons.
    * **A surface that offers the action explains it.** A table's row action, a
      `header_action` and an `act` of `pinned_acts` stay in their place, drawn
      as not available, with the reasons. There is nothing to declare on the
      surface, and so nothing that can say something else than the rule.

  The button is still reached with the keyboard, where a screen reader reads its
  reasons, and pressing it only shows them. An act that is none of the reader's
  business is not explained but left out: that is `visible_when` on an `action`
  and `visible` on a header's, which keep their meaning. What can change is
  checked again when the act is pressed, by the action itself.

  ## What is not a yes

  Only an empty list is. Everything else refuses, on the server and on the
  screen:

  | The calculation returns | The reader reads |
  |---|---|
  | reasons | the reasons |
  | `:withheld` among them | that a reason is withheld, and not what it is |
  | `nil`, or anything that is no list | that it is not known whether it can be done now |
  | an entry that is no text, or is blank | that there is a reason that could not be read |
  | anything, where a field policy hides it, or a field of the record that it is computed from | that it depends on something they may not see |

  A calculation that fails refuses the action too. On a page it fails the read
  that it is loaded with, as any calculation does, so return `nil` for what you
  could not find out.

  ## What the reader may not see

  A calculation gets the fields in its `load` as they are, those that a field
  policy hides from the reader included. Nothing that it returned is then said to
  them, and the act is refused, since even "nothing speaks against it" can tell what
  the field holds. To offer the act to such a reader, let the calculation read the
  field itself, with `context.actor`, and return `:withheld` in the place of a reason
  that names it. What it reads in that way is for the calculation to keep.

  ## Limits

  The rule is for update and destroy actions, since it reads a record. It takes no
  `where`, which a surface could not follow: a condition belongs in the
  calculation. It is checked before the record is written and does not lock it. A
  bulk update of a query needs the strategy `:stream`.
  Buttons that run the action in another way (a bulk action, a field's, a form's
  submit, `then_action` of a save bar, and every button of the basic catalog) are
  drawn as before, and the action refuses with its reasons when they are pressed.
  """

  use Ash.Resource.Validation

  import AshA2ui.Gettext, only: [msg: 1]

  alias Ash.Resource.Info, as: ResourceInfo
  alias AshA2ui.{L10n, Mark}
  alias AshA2ui.Refusal.Refused

  # What Ash and the data layer keep in a changeset for themselves.
  @own_context [:private, :data_layer, :changed?, :accessing_from]

  @typedoc "A calculation that says what speaks against an act."
  @type rule :: atom

  @typedoc "What speaks against an act: an empty list is nothing."
  @type reasons :: [String.t() | :withheld | :unreadable | :hidden | :unknown]

  # --- the rule of an action ---------------------------------------------------

  @impl true
  def init(opts) do
    case opts do
      [reasons: name] when is_atom(name) and not is_nil(name) -> {:ok, opts}
      _other -> {:error, "expected `reasons: :name`, a calculation of the resource"}
    end
  end

  @impl true
  def supports(_opts), do: [Ash.Changeset]

  @impl true
  def temporal_safe?(_opts), do: true

  @impl true
  def describe(opts),
    do: [message: "nothing in %{reasons} speaks against it", vars: [reasons: opts[:reasons]]]

  @impl true
  def validate(changeset, opts, context) do
    case against(changeset, opts[:reasons], context) do
      [] -> :ok
      reasons -> {:error, Refused.exception(reasons: reasons)}
    end
  end

  @impl true
  def atomic(%{data: %resource{}} = changeset, opts, context) do
    if resource == changeset.resource,
      do: validate(changeset, opts, context),
      else: {:not_atomic, "AshA2ui.Refusal reads the record"}
  end

  def atomic(_changeset, _opts, _context),
    do: {:not_atomic, "AshA2ui.Refusal reads the record"}

  # Read again, with what it depends on: the record in hand may be an old one. It is
  # read with the context of the action, which is where an action is told of its world.
  defp against(%{data: record} = changeset, name, context) do
    opts = [
      actor: context.actor,
      tenant: context.tenant,
      authorize?: context.authorize? != false,
      context: Map.drop(changeset.context, @own_context)
    ]

    as_of = if changeset.as_of, do: [as_of: changeset.as_of], else: []

    loads = Mark.loads_of(changeset.resource, name)

    case Ash.load(record, loads, [reuse_values?: false] ++ as_of ++ opts) do
      {:ok, loaded} -> reasons(loaded, [name])
      {:error, _error} -> [:unknown]
    end
  rescue
    _error -> [:unknown]
  end

  # --- what a surface reads ----------------------------------------------------

  @doc """
  The rules of the action `name` of `resource`: the calculations that its
  `AshA2ui.Refusal` validations read, those of the resource's `validations`
  included.
  """
  @spec rules(module, atom | nil) :: [rule]
  def rules(_resource, nil), do: []

  def rules(resource, name) do
    for {_where, opts} <- validations(resource, name), uniq: true, do: opts[:reasons]
  end

  @doc false
  # {where, opts} of each, for the verifier. A rule may come wrapped in a change that runs
  # it, as an extension that wraps every validation of an action does (AshEvents'
  # replay wrapper): a change whose options carry the validation as `validation:`. Its
  # `where` is then the change's and the validation's together: either gates the run.
  @spec validations(module | Spark.Dsl.t(), atom) :: [{[term], keyword}]
  def validations(resource, name) do
    case ResourceInfo.action(resource, name) do
      %{type: type, changes: changes} when type in [:update, :destroy] ->
        for declared <- changes ++ ResourceInfo.validations(resource, type),
            %Ash.Resource.Validation{validation: {__MODULE__, opts}} = validation <- [
              unwrap(declared)
            ],
            do: {validation.where || [], opts}

      _no_record ->
        []
    end
  end

  defp unwrap(%Ash.Resource.Change{change: {_wrapper, opts}} = change) when is_list(opts) do
    case Keyword.get(opts, :validation) do
      %Ash.Resource.Validation{} = validation ->
        %{validation | where: Enum.uniq((change.where || []) ++ (validation.where || []))}

      _not_a_validation ->
        change
    end
  end

  defp unwrap(rule), do: rule

  @doc "What a read loads for `rules`: `reasons/2` then tells what its reader may not see."
  @spec loads(module, [rule]) :: [atom]
  def loads(resource, rules),
    do: rules |> Enum.flat_map(&Mark.loads_of(resource, &1)) |> Enum.uniq()

  @doc "What the loaded `rules` say against an act on `record`, in order."
  @spec reasons(struct, [rule]) :: reasons
  def reasons(record, rules), do: rules |> Enum.flat_map(&entries(record, &1)) |> Enum.uniq()

  @doc false
  # The list of words that the loaded calculation `name` has, as it is.
  @spec entries(struct, atom) :: reasons
  def entries(record, name) do
    case {Map.get(record, name), Mark.read(record, name)} do
      {%Ash.NotLoaded{}, _unseen} -> [:unknown]
      {_hidden, :unseen} -> [:hidden]
      {_value, {:ok, reasons}} when is_list(reasons) -> listed(reasons)
      _unknown -> [:unknown]
    end
  end

  defp listed(reasons),
    do: if(List.improper?(reasons), do: [:unknown], else: Enum.map(reasons, &entry/1))

  defp entry(:withheld), do: :withheld
  defp entry(%Ash.ForbiddenField{}), do: :withheld

  defp entry(text) when is_binary(text) do
    if String.valid?(text) and String.trim(text) != "", do: String.trim(text), else: :unreadable
  end

  defp entry(_other), do: :unreadable

  @doc """
  The key of a record that says what speaks against running `action` on it: a
  list of words, empty when nothing does. A page takes anything else, a key that is
  not there included, as not known.
  """
  @spec key(atom) :: String.t()
  def key(action), do: "_refused_#{action}"

  @doc "The words for `reasons`, in the reader's language. None are lost in it."
  @spec words(reasons, L10n.t()) :: [String.t()]
  def words(reasons, l10n), do: Enum.map(reasons, &word(&1, l10n))

  defp word(text, _l10n) when is_binary(text), do: text

  defp word(:withheld, l10n),
    do: L10n.t(l10n, msg("A reason is withheld. You do not have access to it."))

  defp word(:unreadable, l10n), do: L10n.t(l10n, msg("There is a reason that could not be read."))

  defp word(:hidden, l10n),
    do: L10n.t(l10n, msg("It depends on something that you do not have access to."))

  defp word(:unknown, l10n), do: unknown(l10n)

  defp unknown(l10n), do: L10n.t(l10n, msg("Whether this can be done now is not known."))

  @doc """
  What the buttons of `runs` (`{action, rules}`) need on the record: `key/1` of each
  action that has a rule.
  """
  @spec data([{atom, [rule]}], struct, L10n.t()) :: %{String.t() => [String.t()]}
  def data(runs, record, l10n) do
    for {action, [_ | _] = rules} <- runs, into: %{} do
      {key(action), record |> reasons(rules) |> words(l10n)}
    end
  end

  @doc false
  # The same for a row of `table`, which has the rules of its row actions.
  @spec row_data(map | nil, struct, L10n.t()) :: %{String.t() => [String.t()]}
  def row_data(%{refusals: runs}, record, l10n), do: data(runs, record, l10n)
  def row_data(_no_table, _record, _l10n), do: %{}

  @doc """
  What a button that runs `action` says of it on the wire, or `nil` for an action
  without a rule: the key on the record, and the words for a page that finds
  nothing it can read there.
  """
  @spec wire(atom, [rule], L10n.t()) :: %{String.t() => String.t()} | nil
  def wire(_action, [], _l10n), do: nil

  def wire(action, _rules, l10n) do
    %{
      "path" => key(action),
      "label" => L10n.t(l10n, msg("Not available now:")),
      "unknown" => unknown(l10n)
    }
  end
end
