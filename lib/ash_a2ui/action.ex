defmodule AshA2ui.Action do
  @moduledoc """
  Target struct for the `action` DSL entity: per-action metadata.

  * `label` is the text of the action's buttons (row, bulk, prompt — both
    compositions); `nil` (the default) uses the humanized action name.
  * `refreshes` names the table components (by component key — the unnamed
    table is `:table`) whose records are refreshed after the named Ash action
    succeeds. `nil` (the default) refreshes every table; `[]` refreshes none.
  * `prompt_fields` declares action arguments/accepts collected from the user
    in a per-row prompt (Modal) before the action is invoked.
  * `visible_when` is a keyword list of per-record equality conditions
    (`nil` means `is_nil`, a list means membership) that gate whether the row
    action is offered — and, mandatorily, whether the handler accepts it.
  * `prompt_options` holds the per-row option scopes of relationship
    prompt fields (`AshA2ui.PromptOptions`): such a field offers only the
    options a destination read action returns for the row the prompt is
    opened on.
  * `icon` names an icon a renderer may draw the action's button as, the
    label becoming its accessible name and tooltip. Field actions (a
    field's `field_action`) carry it; other buttons draw the label.
  * `tone` is `:danger` when the action's buttons are drawn as ones that
    refuse, remove or stop; `nil` (the default) draws them as any other. It
    paints and asks for nothing.
  * `confirm` is `:destructive` when the admin grid asks for confirmation
    through its ConfirmDialog before invoking the row action, as it does for
    every destroy; `nil` (the default) leaves that to the action's type.
  * `effects` names the calculation that says what the action will do, shown
    before it is confirmed (`AshA2ui.Effects`); `nil` (the default) asks for
    nothing.
  * `key` is the letter that presses the action's button on the row that has the
    focus (`AshA2ui.Keys`); `nil` (the default) gives it none.
  * `confirmation` is the question the row action, or the field action's
    button, asks before it runs, in the host's words, which may name the
    record's fields (`AshA2ui.ActionConfirmation`); `nil` (the default)
    asks for nothing beyond `confirm` and `effects`.
  * `style` is `:link` when the action's row or field-action button is drawn
    as a text link; `nil` or `:button` draws a button.
  * `success_message` is what the surface says once the action has run on
    one record, which may name its fields; `nil` (the default) says
    "<label>: done.".
  * `via` delegates a row action to a host-provided function instead of
    running the mapped Ash action directly: the row button still emits the
    ordinary `invoke` event, but the handler calls
    `apply(module, function, [context | extra_args])` and renders whatever
    the function returns through the standard success/error channels (see
    the `via` option docs on `AshA2ui` for the exact contract). `nil` (the
    default) dispatches to the Ash action named by the row action, as before.
  """

  defstruct [
    :name,
    :label,
    :icon,
    :refreshes,
    :prompt_title,
    :via,
    :confirm,
    :tone,
    :effects,
    :key,
    :optimistic,
    :on_failure,
    :confirmation,
    :style,
    :success_message,
    prompt_fields: [],
    prompt_options: [],
    visible_when: [],
    __spark_metadata__: nil
  ]

  @type t :: %__MODULE__{
          name: atom,
          label: String.t() | nil,
          icon: String.t() | nil,
          refreshes: [atom | {atom, [atom | String.t()]}] | nil,
          prompt_fields: [atom],
          prompt_options: [AshA2ui.PromptOptions.t()],
          prompt_title: String.t() | nil,
          visible_when: [{atom, term}],
          via: {module, atom, [term]} | nil,
          confirm: :destructive | nil,
          tone: :danger | nil,
          effects: atom | nil,
          key: String.t() | nil,
          optimistic: :remove | {:set, atom, [{:from, atom}]} | nil,
          on_failure: :restore | nil,
          confirmation: AshA2ui.FormSubmit.Confirm.t() | nil,
          style: :button | :link | nil,
          success_message: String.t() | nil
        }

  # The Spark type cast for `optimistic`: `:remove`, or `{:set, field,
  # from: prompt_field}` — the field is an atom, the prompt field an atom.
  def cast_optimistic(:remove), do: {:ok, :remove}

  def cast_optimistic({:set, field, from: prompt_field})
      when is_atom(field) and is_atom(prompt_field),
      do: {:ok, {:set, field, from: prompt_field}}

  def cast_optimistic(other),
    do:
      {:error,
       "expected :remove or {:set, <field>, from: <prompt_field>}, got: #{inspect(other)}"}
end
