defmodule AshA2ui.Tree.Source do
  @moduledoc """
  The host side of a `:tree` component: the entries at the top, and what is
  below one of them.

      defmodule MyApp.PartsTree do
        @behaviour AshA2ui.Tree.Source

        @impl true
        def roots(opts) do
          [parent_id: nil] |> MyApp.Parts.list_parts!(scope(opts)) |> Enum.map(&entry/1)
        end

        @impl true
        def children(%{id: id}, opts) do
          [parent_id: id] |> MyApp.Parts.list_parts!(scope(opts)) |> Enum.map(&entry/1)
        end

        defp scope(opts), do: Keyword.take(opts, [:actor, :tenant])

        defp entry(part),
          do: %{id: part.id, label: part.name, selectable: true}
      end

  **Read as `opts[:actor]` and `opts[:tenant]`.** `children/2` is given a node
  that this module answered with a moment before: the browser says which entry
  is opened by the ids on the way to it, and each is looked up again from the
  top. So what a reader may not see in `roots/1` cannot be opened.

  **A failure is said, and is never a leaf.** An `{:error, reason}`, a raise, or
  anything that is not a list is drawn on the entry that was opened as one that
  could not be read. An empty list is the answer "there is nothing below". The
  reason goes to the server's log, and nothing of it to the reader.

  The tree asks for what is below an entry when it is opened, and again
  for every entry that is open when another is opened or the page is refreshed:
  what it draws is of one moment. Answer from a query, not from a computation that
  takes long.
  """

  @typedoc """
  One entry.

    * `id`: what the context is set to when the entry is chosen, and what the
      entry is found by. It is used once among the entries below one parent, and
      may be used again elsewhere in the tree.
    * `label`: its name.
    * `assurance`: how far it is assured, 0 to 5, `nil` when that is not a
      question here.
    * `badge`: a short word beside the label. `tone` is one of
      `AshA2ui.RowLayout.tones/0`.
    * `meta`: facts drawn under the label, as label and text.
    * `selectable`: whether choosing it sets the context.
    * `stale?`: whether what is known of it is out of date.
    * `href`: a page about it.
  """
  @type tree_node :: %{
          required(:id) => String.t(),
          required(:label) => String.t(),
          optional(:assurance) => 0..5 | nil,
          optional(:badge) => %{required(:text) => String.t(), optional(:tone) => atom} | nil,
          optional(:meta) => %{String.t() => String.t()},
          optional(:selectable) => boolean,
          optional(:stale?) => boolean,
          optional(:href) => String.t() | nil
        }

  @typedoc """
  `[actor:, tenant:, as_of:, locale:]`, and `:world` in a world that is not live.
  """
  @type opts :: keyword

  @doc """
  The entries at the top, in the order they are drawn.

  `opts[:as_of]` is the moment the surface shows, `nil` for now. In a world that
  is not the live one `opts[:world]` is that world, and a source is only asked when
  it is an `AshA2ui.World.Source`.
  """
  @callback roots(opts) :: [tree_node] | {:error, term}

  @doc "The entries below `node`, `[]` for none."
  @callback children(node :: tree_node, opts) :: [tree_node] | {:error, term}
end
