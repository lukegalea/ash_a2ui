defmodule AshA2ui.SaveBar do
  @moduledoc """
  Target struct for the `save_bar` DSL entity (admin catalog 3.11): the bar
  pinned to the bottom of a page while a person has unsaved changes to the
  surface's editable `:detail` cards. It saves them all at once through the
  `"save_changes"` client action, or discards them.

  `context` names the record the bar reads: the fields under review it
  counts and its `confirm` (`AshA2ui.SaveBar.Confirm`). With
  `show_while_waiting` (admin catalog 3.14) the bar also shows while those
  fields wait, before anything changed. The rows of the context's tables
  count too (admin catalog 3.16): the ones a `review_summary` would count,
  carried on the record at `rows_key/0`. With `status_reviewed` (3.17) it
  also counts the fields and rows reviewed so far, beside the ones still
  waiting. With `show_always` (3.93) it stays on the record, reading
  `message_saved` with Save disabled while nothing changed, and with a
  `leave_guard` (3.93, `AshA2ui.EditableDocument.LeaveGuard`) it asks
  before the person leaves the page with changes it holds. With
  `saved_message_when` (3.98) the message after a save is chosen by the
  bar's record as saved: the first `field: "message"` pair whose field is
  `true` on it, else `saved_message`. See the editing-a-record-in-place
  section of the contexts-and-details topic.
  """

  defstruct [
    :context,
    :id,
    :message,
    :message_waiting,
    :status,
    :status_one,
    :status_reviewed,
    :status_reviewed_one,
    :confirm,
    :save_label,
    :discard_label,
    :saved_message,
    :message_saved,
    :leave_guard,
    saved_message_when: [],
    edit_reviews: false,
    show_while_waiting: false,
    show_always: false,
    __spark_metadata__: nil
  ]

  @type t :: %__MODULE__{
          context: atom,
          id: String.t() | nil,
          message: String.t() | nil,
          message_waiting: String.t() | nil,
          status: String.t() | nil,
          status_one: String.t() | nil,
          status_reviewed: String.t() | nil,
          status_reviewed_one: String.t() | nil,
          confirm: AshA2ui.SaveBar.Confirm.t() | nil,
          save_label: String.t() | nil,
          discard_label: String.t() | nil,
          saved_message: String.t() | nil,
          message_saved: String.t() | nil,
          leave_guard: AshA2ui.EditableDocument.LeaveGuard.t() | nil,
          saved_message_when: [{atom, String.t()}],
          edit_reviews: boolean,
          show_while_waiting: boolean | atom,
          show_always: boolean | atom
        }

  @doc """
  The review states that count as waiting: a value nobody has reviewed yet
  (`pending`) and a value the source did not hold (`missing`), as
  `AshA2ui.Review` normalizes them. A `placed` value (admin catalog 3.95,
  written into the document by the application) neither waits nor counts
  as reviewed.
  """
  @spec waiting_states() :: [String.t()]
  def waiting_states, do: ["pending", "missing"]

  @doc """
  The key of the bar's record holding its table rows' count (admin catalog
  3.16): `%{"waiting" => n}`, the rows (and `pairs` items) of the
  context's tables still waiting, as `AshA2ui.ReviewSummary` counts them.
  A table row is not edited through the bar, so the server counts them.
  """
  @spec rows_key() :: String.t()
  def rows_key, do: "_review_rows"

  @doc """
  The field of the bar's record gating `show_while_waiting`, or `nil` when
  the option is off or `true` (no field to read).
  """
  @spec show_field(t()) :: atom | nil
  def show_field(%__MODULE__{show_while_waiting: field})
      when is_atom(field) and field not in [nil, true, false],
      do: field

  def show_field(_bar), do: nil

  @doc """
  The field of the bar's record gating `show_always` (admin catalog 3.93),
  or `nil` when the option is off or `true` (no field to read).
  """
  @spec always_field(t()) :: atom | nil
  def always_field(%__MODULE__{show_always: field})
      when is_atom(field) and field not in [nil, true, false],
      do: field

  def always_field(_bar), do: nil

  @doc """
  The fields of the bar's record its `saved_message_when` pairs read
  (admin catalog 3.98), in the order declared.
  """
  @spec saved_fields(t()) :: [atom]
  def saved_fields(%__MODULE__{saved_message_when: pairs}) when is_list(pairs),
    do: pairs |> Keyword.keys() |> Enum.uniq()

  def saved_fields(_bar), do: []

  @doc """
  The fields of the bar's record its confirm's `then_action_when` pairs
  read (admin catalog 3.105), in the order declared.
  """
  @spec then_fields(t() | nil) :: [atom]
  def then_fields(%__MODULE__{confirm: %{then_action_when: [_ | _] = pairs}}),
    do: pairs |> Keyword.keys() |> Enum.uniq()

  def then_fields(_bar), do: []

  @doc """
  The key of the bar's record saying whether its confirm's `then` choice is
  offered there, written only when the confirm chooses its action per
  record (`then_action_when`, admin catalog 3.105). The encoder names it as
  the confirm's `thenVisible`, so a renderer reads it as it reads a
  declared `then_visible`.
  """
  @spec then_offered_key() :: String.t()
  def then_offered_key, do: "_then_offered"

  @doc """
  The data the bar's record carries for its confirm (3.105):
  `%{"_then_offered" => boolean}` when the bar reads `context` and its
  confirm declares `then_action_when`, else `%{}`.
  """
  @spec then_data(t() | nil, atom, struct() | map) :: %{String.t() => boolean}
  def then_data(
        %__MODULE__{context: context, confirm: %{then_action_when: [_ | _]} = confirm},
        context,
        record
      ),
      do: %{then_offered_key() => AshA2ui.ResolvedView.then_action_for(confirm, record) != nil}

  def then_data(_bar, _context, _record), do: %{}

  @doc """
  The message after a save chosen by the bar's record as saved (admin
  catalog 3.98): the first `saved_message_when` pair whose field is `true`
  in `value`, the record's values as written to `/detail/<context>`, or
  `nil` when none holds.
  """
  @spec chosen_message(t(), map) :: String.t() | nil
  def chosen_message(%__MODULE__{saved_message_when: pairs}, value) when is_map(value) do
    Enum.find_value(pairs, fn {field, message} ->
      if Map.get(value, to_string(field)) == true, do: message
    end)
  end

  def chosen_message(_bar, _value), do: nil
end
