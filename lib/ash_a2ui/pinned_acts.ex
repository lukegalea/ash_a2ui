defmodule AshA2ui.PinnedActs do
  @moduledoc """
  The acts of a page that stay in view: the `pinned_acts` DSL entity (admin
  catalog 3.73), a bar at the bottom of the page that names the record its
  buttons act on.

      pinned_acts do
        context :invoice
        label :number
        none "No invoice is chosen."

        act :approve do
          run :approve
          variant :primary
        end

        act :send_back do
          run :send_back
        end
      end

  For a page that scrolls while a reader compares one thing with another, and
  then decides. `context` is the record the acts are run on, and `label` the
  field that names it, so that a reader who chose another row a while ago reads
  what they are about to decide on. While nothing is chosen the bar says so, and
  has no buttons. A name that is empty, or that the reader may not see, is said
  not to be known: the bar never leaves out which record it is about.

  An `act` is a `header_action` in another place (`AshA2ui.PageHeader.Action`):
  a link (`href`) or an action of the record (`run`: an update action, or a generic
  action given its id as `record_id`), offered while its
  `visible` field holds, the `visible_when` of its `action` holds on the record and
  `Ash.can?/3` lets the person run it, and checked
  again on the server when it is pressed. A surface may have both, and a page
  that is all about one record names it in its header: give that one
  `pinned_acts` only where the page is long.

  An act whose action declares `prompt_fields` on its `action` entity asks for
  them first (admin catalog 3.91, `AshA2ui.PageHeader.prompt/3`), in the prompt a
  row action opens, filled from the record of its context; Confirm runs the
  action on it with the values.

  ## What the bar does not cover

  It stands after the last row of the page, so that row is above it when the page
  is scrolled to its end. A control that gets the focus under the bar is brought
  out above it, also when the bar grows because another record was chosen. A bar
  that would take more than a third of the window, as a browser's zoom can make
  it, is not pinned: it is at the end of the page only. A `save_bar` or a
  `step_bar` of the page stands above it. In a page that fits its window
  (`page_flow :fit`) it is under the columns.

  On a surface that is pinned to an instant (`:as_of`) the acts that run
  something are left out, as a header's are. The basic catalog draws no bar.
  """

  alias AshA2ui.PageHeader
  alias AshA2ui.PageHeader.Action

  defstruct [:context, :label, :none, actions: [], __spark_metadata__: nil]

  @type t :: %__MODULE__{
          context: atom,
          label: atom,
          none: String.t() | nil,
          actions: [Action.t()]
        }

  @doc "The fields of the record that the bar reads."
  @spec fields(t() | nil) :: [atom]
  def fields(nil), do: []

  def fields(%__MODULE__{} = bar) do
    Enum.uniq([bar.label | Enum.flat_map(bar.actions, &PageHeader.action_fields/1)])
  end

  @doc """
  What the record carries for the bar, merged into `/detail/<context>`:
  `_pinned_act_<name>` for each act that runs an action or leads to one
  (`Action.act/1`), whether it is offered (`AshA2ui.PageHeader.offered?/3`).
  """
  @spec data(t() | nil, struct(), keyword) :: %{String.t() => boolean}
  def data(nil, _record, _opts), do: %{}

  def data(%__MODULE__{actions: actions}, record, opts) do
    for %Action{} = act <- actions, Action.act(act), into: %{} do
      {key(act), PageHeader.offered?(act, record, opts)}
    end
  end

  @doc "The key of the record that says whether `act` is offered."
  @spec key(Action.t()) :: String.t()
  def key(%Action{name: name}), do: "_pinned_act_#{name}"

  @doc """
  The bar of a surface that is read and not acted on: its links that lead to no
  action, or `nil` where it has none.
  """
  @spec view_only(t() | nil) :: t() | nil
  def view_only(nil), do: nil

  def view_only(%__MODULE__{} = bar) do
    case Enum.reject(bar.actions, &Action.act/1) do
      [] -> nil
      links -> %{bar | actions: links}
    end
  end
end
