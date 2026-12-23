# The component is a Phoenix rendering, so these are too.
if Code.ensure_loaded?(Phoenix.LiveView) do
  defmodule AshA2ui.Test.ShellStates do
    @moduledoc """
    The launcher as the component draws it in each state of a lookup, for Storybook:
    `priv/js/probe/record_shell.exs` writes `html/0` to a fixture, and a test says when the
    fixture is old. Synthetic data only.
    """

    alias AshA2ui.Shell
    alias AshA2ui.Shell.{Component, Records}
    alias Phoenix.LiveViewTest

    @surfaces [
      %{
        "id" => "contracts",
        "title" => "Contracts",
        "group" => "Work",
        "description" => "What was agreed"
      },
      %{
        "id" => "tenders",
        "title" => "Tenders",
        "group" => "Work",
        "description" => "What is asked for"
      },
      %{
        "id" => "calendar",
        "title" => "Calendar",
        "group" => "My day",
        "description" => "Your events"
      }
    ]
    @text "T-2031"

    defmodule Host do
      @moduledoc false
      @behaviour AshA2ui.Shell.Host

      @impl true
      def entries(_context), do: %{commands: [], surfaces: []}
      @impl true
      def searchable(_context), do: []
      @impl true
      def search_opts(_context), do: []
      @impl true
      def invoke(_invocation, _context, socket), do: {:ok, socket}
    end

    @spec html() :: %{atom() => String.t()}
    def html do
      tender = hit(:tenders, "Laundry for three sites")

      several = [
        tender,
        hit(:contracts, "Laundry, east wing"),
        hit(
          :contracts,
          "Laundry, west wing and the two guest houses behind it, until the new plant opens"
        ),
        hit(:contracts, nil)
      ]

      %{
        at_rest: launcher("", %{}),
        looking: launcher(@text, Records.waiting(nil)),
        found: launcher(@text, found(several)),
        found_beside_surfaces:
          launcher("contr", found([hit(:tenders, "Contract cleaning")], [], "contr"), 1),
        more_than_listed:
          launcher(@text, found(for(n <- 1..6, do: hit(:contracts, "Laundry, site #{n}")))),
        nothing_found: launcher(@text, found([])),
        not_searched: launcher(@text, found([], [entry(:contracts)])),
        found_and_not_searched: launcher(@text, found([tender], [entry(:contracts)])),
        unavailable: launcher(@text, Records.unavailable(nil))
      }
    end

    defp found(hits, failed \\ [], text \\ @text),
      do: Records.found({%{hits: hits, failed: failed}, 5}, text, @surfaces, nil)

    defp entry(key), do: %{key: key, resource: nil, fields: [:number], path: & &1}

    defp hit(key, label),
      do: %{key: key, id: "1", field: :number, label: label, path: "/", entry: entry(key)}

    defp launcher(query, said, active \\ 0) do
      lookup = Map.merge(%{rows: [], status: "", failed: ""}, said)
      items = Shell.items(:launcher, query, %{commands: [], surfaces: @surfaces}) ++ lookup.rows

      LiveViewTest.rendered_to_string(
        Component.render(%{
          __changed__: nil,
          id: "shell",
          myself: %Phoenix.LiveComponent.CID{cid: 1},
          host: __MODULE__.Host,
          keys: Shell.keys(),
          l10n: nil,
          open?: true,
          mode: :launcher,
          query: query,
          items: items,
          active: active,
          lookup: lookup,
          error: nil
        })
      )
    end
  end
end
