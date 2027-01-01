defmodule AshA2ui.Graph.Source do
  @moduledoc """
  The host side of a `:graph` component: what there is, and what is connected to
  what.

      defmodule MyApp.JobGraph do
        @behaviour AshA2ui.Graph.Source

        @impl true
        def graph(_context, opts) do
          jobs = MyApp.Jobs.list_jobs!(scope(opts))
          runs = MyApp.Jobs.list_feeds!(scope(opts))

          {:ok,
           %{
             nodes: Enum.map(jobs, &%{id: &1.id, label: &1.name, kind: :job}),
             edges:
               Enum.map(runs, &%{from: &1.from_id, to: &1.to_id, kind: :feeds, observed: &1.seen?})
           }}
        end

        defp scope(opts), do: Keyword.take(opts, [:actor, :tenant])
      end

  **Read as `opts[:actor]` and `opts[:tenant]`.**

  **A label names a thing and carries no data value.** A drawing is looked at from
  afar, copied and shown to others. What a record holds belongs on its page, behind
  `href` or in the details of the context that a node selects.

  **Answer with what could not be found out, too.** A node that is only a name in some
  other system is `unresolved: true`. An edge may name an id that no node has: it is
  drawn, to an unresolved node of that id.
  """

  @typedoc """
  The render the callback answers: the graph's name, the surface id, and the surface's
  selected contexts (`%{name => value}`, `nil` when unselected). The graph's own
  `context` is among them: choosing a node asks again, and an answer that is the same
  leaves the drawing where it is.
  """
  @type context :: %{
          name: atom,
          surface_id: String.t(),
          contexts: %{atom => String.t() | nil}
        }

  @typedoc """
  One thing.

    * `id`: what it is found by, and what the context is set to when it is chosen. One
      node has it.
    * `label`: its name.
    * `kind`: what sort of thing it is, drawn in words.
    * `tone`: one of `AshA2ui.RowLayout.tones/0`, drawn as a colour and in words.
    * `assurance`: how far it is assured, 0 to 5, `nil` when that is not a question
      here.
    * `href`: a page about it.
    * `mark`: how far it is settled, drawn with the mark's outline and said in words. A
      node that could not be resolved is `unknown`, whatever it says.
    * `unresolved`: whether it could not be found out what this is. Such a node is drawn
      in a group of its own, and cannot be chosen.
  """
  @type graph_node :: %{
          required(:id) => String.t(),
          required(:label) => String.t(),
          optional(:kind) => atom | String.t() | nil,
          optional(:tone) => atom,
          optional(:assurance) => 0..5 | nil,
          optional(:href) => String.t() | nil,
          optional(:mark) => AshA2ui.Mark.mark() | nil,
          optional(:unresolved) => boolean
        }

  @typedoc """
  One connection, from a node to a node, by their ids.

    * `kind`: what sort of connection it is. `:contains` is containment: the nodes are
      placed by it.
    * `observed`: whether it was seen to happen (`true`) or is only declared somewhere
      (`false`). The two are drawn apart, and said in words.
    * `label`: its words, the `kind` by default.
  """
  @type edge :: %{
          required(:from) => String.t(),
          required(:to) => String.t(),
          required(:observed) => boolean,
          optional(:kind) => atom | String.t() | nil,
          optional(:label) => String.t() | nil
        }

  @doc """
  The whole graph, in the order the nodes are listed.

  `opts` is `[actor:, tenant:, as_of:, locale:]`. `opts[:as_of]` is the moment the surface
  shows, `nil` for now. In a world that is not the live one `opts[:world]` is that
  world, and a source is only asked when it is an `AshA2ui.World.Source`.

  An `{:error, reason}`, a raise, or any other answer is drawn as a graph that could not
  be read. The reason goes to the server's log, and nothing of it to the reader.
  """
  @callback graph(context, opts :: keyword) ::
              {:ok, %{nodes: [graph_node], edges: [edge]}} | {:error, term}
end
