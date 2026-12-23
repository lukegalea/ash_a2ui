defmodule AshA2ui.Diff.Source do
  @moduledoc """
  The host side of a `:diff` component: what differs between the two sides of what
  is selected.

      defmodule MyApp.ChangeDiff do
        @behaviour AshA2ui.Diff.Source

        @impl true
        def load(id, opts) do
          with {:ok, change} <- MyApp.Changes.get_change(id, scope(opts)) do
            {:ok,
             %{
               title: change.title,
               left: %{label: "Before", href: nil},
               right: %{label: "After", href: nil},
               hunks: MyApp.Changes.hunks(change),
               fingerprint: change.content_hash
             }}
          end
        end

        defp scope(opts), do: Keyword.take(opts, [:actor, :tenant])
      end

  **Read as `opts[:actor]` and `opts[:tenant]`.** The id came from a browser: it says
  what is asked for and gives no right to read it.
  """

  @typedoc """
  One side of the comparison, with a page about it, if there is one.
  """
  @type side :: %{required(:label) => String.t(), optional(:href) => String.t() | nil}

  @typedoc """
  One line. `kind` says which sides have it:

    * `:context`: both, and it is the same;
    * `:added`: the `right` one only;
    * `:removed`: the `left` one only;
    * `:unknown`: it could not be compared. What is known of either side is drawn as
      it is, and the line says that it is not known whether it differs.

  A line whose `kind` is not true of its sides is drawn as `:unknown`, and so is one
  without a `kind`.

  `receipt` is the address that the surface's `:receipt` component answers for this
  line (see `AshA2ui.Receipt`). On a surface without one there is no button.
  """
  @type line :: %{
          required(:kind) => :context | :added | :removed | :unknown,
          optional(:left) => String.t() | nil,
          optional(:right) => String.t() | nil,
          optional(:receipt) => String.t() | nil
        }

  @typedoc """
  What `load/2` answers. `hunks` is `[]` when nothing differs. `fingerprint` is of
  what is compared: it changes when a side does, and the reader is told so when that
  happens while the comparison is open.
  """
  @type t :: %{
          required(:title) => String.t(),
          required(:left) => side,
          required(:right) => side,
          required(:hunks) => [%{required(:header) => String.t(), required(:lines) => [line]}],
          required(:fingerprint) => String.t()
        }

  @doc """
  Compares the two sides of `id`, the selection of the component's context.

  `opts` is `[actor:, tenant:, as_of:, locale:]`. `opts[:as_of]` is the moment the surface
  shows, `nil` for now. In a world that is not the live one `opts[:world]` is that
  world, and a source is only asked when it is an `AshA2ui.World.Source`.

  `{:error, reason}` is a comparison that could not be made. **`reason` is drawn as it
  is written**: say what the reader may know, and translate it to `opts[:locale]`. A
  raise, or any other answer, says only that nothing could be compared, and
  goes to the server's log.

  What could not be read in part is not left out: give it as an `:unknown` line. A
  comparison with fewer lines says that there are fewer differences.
  """
  @callback load(id :: String.t(), opts :: keyword) :: {:ok, t} | {:error, reason :: String.t()}
end
