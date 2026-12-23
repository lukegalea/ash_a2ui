# Phoenix-only: under NO_PHOENIX the component and the test endpoint don't
# exist, so nothing here should even compile.
if Code.ensure_loaded?(Phoenix.LiveView) do
  defmodule AshA2ui.ShellComponentTest.Host do
    @behaviour AshA2ui.Shell.Host

    @impl true
    def entries(%{surfaces: surfaces} = context) do
      context
      |> Map.take([:here])
      |> Map.merge(%{
        commands: [
          %{
            "name" => "calendar",
            "description" => "Agenda",
            "input" => %{"hint" => "today | week"}
          },
          %{"name" => "help", "description" => "This list"}
        ],
        surfaces: surfaces
      })
    end

    @impl true
    def invoke({:open_surface, %{"id" => "broken"}, _target}, _context, _socket),
      do: {:error, "That surface is closed."}

    def invoke({:open_surface, %{"id" => id}, target}, _context, socket),
      do: {:ok, Phoenix.LiveView.push_navigate(socket, to: "/opened/#{id}?#{query(target)}")}

    def invoke(invocation, %{test: test}, socket) do
      send(test, {:invoked, invocation})
      {:ok, socket}
    end

    defp query(nil), do: ""
    defp query({:nth, n}), do: "n=#{n}"
    defp query({:record, id}), do: "id=#{id}"
  end

  defmodule AshA2ui.ShellComponentTest.Page do
    use Phoenix.LiveView

    @impl true
    def mount(_params, session, socket) do
      context = %{test: session["test"], surfaces: session["surfaces"]}
      context = if session["here"], do: Map.put(context, :here, session["here"]), else: context
      {:ok, assign(socket, context: context, l10n: session["l10n"] || [])}
    end

    @impl true
    def render(assigns) do
      ~H"""
      <main>
        <button id="open-launcher" phx-click={AshA2ui.Shell.Component.open("launcher")}>
          All apps
        </button>
        <.live_component
          module={AshA2ui.Shell.Component}
          id="shell"
          host={AshA2ui.ShellComponentTest.Host}
          context={@context}
          {@l10n}
        />
      </main>
      """
    end
  end

  defmodule AshA2ui.ShellComponentTest.Marked do
    @moduledoc "A translation that marks each of the library's messages."
    def translate(msgid, bindings, "fr", domain: "ash_a2ui") do
      words =
        Enum.reduce(bindings, msgid, fn {key, value}, text ->
          String.replace(text, "%{#{key}}", to_string(value))
        end)

      "«#{words}»"
    end

    def translate(_msgid, _bindings, _locale, _meta), do: nil
  end

  defmodule AshA2ui.ShellComponentTest do
    use ExUnit.Case, async: true

    import Phoenix.ConnTest
    import Phoenix.LiveViewTest

    @endpoint AshA2ui.Test.Endpoint

    @surfaces [
      %{
        "id" => "calendar",
        "title" => "Calendar",
        "group" => "My day",
        "description" => "Events"
      },
      %{"id" => "people", "title" => "People", "group" => "My day"},
      %{"id" => "broken", "title" => "Broken", "group" => "Other"}
    ]

    defp page(surfaces \\ @surfaces, here \\ nil, l10n \\ []) do
      {:ok, view, _html} =
        live_isolated(build_conn(), AshA2ui.ShellComponentTest.Page,
          session: %{"test" => self(), "surfaces" => surfaces, "here" => here, "l10n" => l10n}
        )

      view
    end

    defp shell(view), do: element(view, "#shell")

    # What a person reads and hears in the open shell, but for the host's own words.
    defp words(view) do
      dialog = view |> element("#shell-dialog") |> render() |> LazyHTML.from_fragment()

      # The dialog itself, and what is in it.
      named = Enum.concat(dialog, LazyHTML.query(dialog, "[aria-label], [placeholder]"))

      heard =
        for node <- named,
            attribute <- ["aria-label", "placeholder"],
            text <- LazyHTML.attribute(node, attribute),
            do: text

      seen =
        dialog
        |> LazyHTML.query("label, li[role=presentation], li span, p, p span")
        |> Enum.map(&(&1 |> LazyHTML.text() |> String.trim()))

      hosts = ["", "My day", "Other", "Calendar", "Events", "People", "Broken", "Agenda"]
      hosts = hosts ++ ["/calendar", "today | week", "/help", "This list", "ctrl+k"]
      Enum.reject(heard ++ seen, &(&1 in hosts))
    end

    test "every word of the shell's own is translated, and none of the host's" do
      l10n = [locale: "fr", gettext_fn: {AshA2ui.ShellComponentTest.Marked, :translate}]
      view = page(@surfaces, nil, l10n)

      for {mode, query, some} <- [
            {"launcher", "", "«Open a surface»"},
            {"launcher", "nowhere", "«No surface matches.»"},
            {"palette", "", "«Every surface you can open»"},
            {"palette", "", "«Commands»"},
            {"palette", "", "«Surfaces»"},
            {"palette", "peo", "«Ask the agent»"},
            {"palette", "/open people 3", "«Open People, row 3»"},
            {"palette", "/people", "«Open People»"},
            {"palette", "/op", "«<surface> [id | n]»"},
            {"palette", "/nothing", "«There is no /nothing command. Press ctrl+p to see them.»"}
          ] do
        render_hook(shell(view), "shell:open", %{"mode" => mode, "query" => query})
        words = words(view)
        assert some in words
        assert Enum.reject(words, &(&1 =~ ~r/^[ ·]*«.*»$/s or &1 in ["/open", query])) == []
      end
    end

    test "closed, it renders the hook and its key table and lists nothing" do
      view = page()
      assert has_element?(view, ~s(#shell[phx-hook="AshA2uiShell"][data-open="false"]))
      assert render(shell(view)) =~ ~s(&quot;ctrl+k&quot;:&quot;launcher&quot;)
      refute has_element?(view, "#shell-dialog")
    end

    test "ctrl+p opens the palette: the launcher row, the commands, the surfaces" do
      view = page()
      render_hook(shell(view), "shell:open", %{"mode" => "palette"})

      assert has_element?(view, ~s(#shell[data-open="true"][data-mode="palette"]))
      assert has_element?(view, "#shell-item-0", "Open a surface…")
      assert has_element?(view, "#shell-item-1", "/calendar")
      assert has_element?(view, "#shell-item-2", "/help")
      assert has_element?(view, "#shell-item-3", "Calendar")
      assert has_element?(view, ~s(#shell-item-0[aria-selected="true"]))
    end

    test "ctrl+k opens the launcher, filters, and enter opens the match" do
      view = page()
      render_hook(shell(view), "shell:open", %{"mode" => "launcher"})
      assert has_element?(view, ~s(#shell[data-mode="launcher"]))
      assert has_element?(view, "#shell-item-1", "People")

      view |> element("#shell-form") |> render_change(%{"query" => "peo"})
      refute has_element?(view, "#shell-item-1")

      assert {:error, {:live_redirect, %{to: "/opened/people?"}}} =
               view |> element("#shell-form") |> render_submit(%{"query" => "peo"})
    end

    test "/open <surface> n navigates with the target" do
      view = page()
      render_hook(shell(view), "shell:open", %{"mode" => "palette"})

      assert {:error, {:live_redirect, %{to: "/opened/calendar?n=2"}}} =
               view |> element("#shell-form") |> render_submit(%{"query" => "/open calendar 2"})
    end

    test "a plain line goes to the host as a prompt, and the shell closes" do
      view = page()
      render_hook(shell(view), "shell:open", %{"mode" => "palette"})
      view |> element("#shell-form") |> render_change(%{"query" => "what is on today"})
      view |> element("#shell-form") |> render_submit(%{"query" => "what is on today"})

      assert_receive {:invoked, {:prompt, "what is on today"}}
      refute has_element?(view, "#shell-dialog")
    end

    test "the arrows move the highlight and a click runs a row" do
      view = page()
      render_hook(shell(view), "shell:open", %{"mode" => "palette"})
      render_hook(shell(view), "shell:move", %{"by" => 1})
      render_hook(shell(view), "shell:move", %{"by" => 1})
      assert has_element?(view, ~s(#shell-item-2[aria-selected="true"]))
      render_hook(shell(view), "shell:move", %{"by" => -1})
      assert has_element?(view, ~s(#shell-item-1[aria-selected="true"]))

      view |> element("#shell-item-2") |> render_click()
      assert_receive {:invoked, {:command, %{"name" => "help"}, []}}
    end

    test "a command with an argument goes in the input to finish" do
      view = page()
      render_hook(shell(view), "shell:open", %{"mode" => "palette"})
      view |> element("#shell-item-1") |> render_click()

      assert has_element?(view, ~s(#shell-input[value="/calendar "]))
      assert_push_event(view, "ash_a2ui:shell:input", %{value: "/calendar "})
      view |> element("#shell-form") |> render_submit(%{"query" => "/calendar week"})
      assert_receive {:invoked, {:command, %{"name" => "calendar"}, ["week"]}}
    end

    test "the launcher row switches mode, and a host error keeps the shell open" do
      view = page()
      render_hook(shell(view), "shell:open", %{"mode" => "palette"})
      view |> element("#shell-item-0") |> render_click()
      assert has_element?(view, ~s(#shell[data-mode="launcher"]))

      view |> element("#shell-form") |> render_submit(%{"query" => "broken"})
      assert has_element?(view, "#shell-error", "That surface is closed.")
    end

    test "escape closes it" do
      view = page()
      render_hook(shell(view), "shell:open", %{"mode" => "launcher"})
      render_hook(shell(view), "shell:close", %{})
      refute has_element?(view, "#shell-dialog")
    end

    test "a surface the host does not list is not offered" do
      view = page([hd(@surfaces)])
      render_hook(shell(view), "shell:open", %{"mode" => "launcher"})
      refute render(shell(view)) =~ "People"

      view |> element("#shell-form") |> render_change(%{"query" => "/open people"})
      assert has_element?(view, "#shell-item-0", "There is no people surface")
    end

    test "the host's here group comes first in the palette, under its heading and id" do
      guide = %{"id" => "guide_plan", "title" => "Planifier une semaine", "group" => "Guides"}
      view = page(@surfaces, %{title: "Comment faire…", surfaces: [guide]})
      render_hook(shell(view), "shell:open", %{"mode" => "palette"})

      assert has_element?(view, "#shell-here", "Comment faire…")
      assert has_element?(view, "#shell-item-1", "Planifier une semaine")
      assert has_element?(view, "#shell-item-2", "/calendar")

      # Filtered with the rest; gone when nothing in it matches.
      view |> element("#shell-form") |> render_change(%{"query" => "people"})
      refute has_element?(view, "#shell-here")

      view |> element("#shell-form") |> render_change(%{"query" => "planifier"})
      assert has_element?(view, "#shell-here")

      assert {:error, {:live_redirect, %{to: "/opened/guide_plan?"}}} =
               view |> element("#shell-item-0") |> render_click()
    end

    test "an entry with an action runs it in the host, and the shell closes" do
      tour = %{
        "id" => "show_planning",
        "title" => "Show me: plan a week",
        "action" => %{"name" => "tour", "params" => %{"guide" => "plan_week"}}
      }

      view = page(@surfaces, %{title: "How do I…", surfaces: [tour]})
      render_hook(shell(view), "shell:open", %{"mode" => "palette"})
      view |> element("#shell-item-1", "Show me: plan a week") |> render_click()

      assert_receive {:invoked, {:action, "tour", %{"guide" => "plan_week"}}}
      refute has_element?(view, "#shell-dialog")
    end

    test "with nothing here, there is no here group, not an empty one" do
      for here <- [nil, %{title: "How do I…", surfaces: []}] do
        view = page(@surfaces, here)
        render_hook(shell(view), "shell:open", %{"mode" => "palette"})
        assert has_element?(view, "#shell-item-1", "/calendar")
        refute has_element?(view, "#shell-here")
        refute render(shell(view)) =~ "How do I"
      end
    end

    test "the open/1 JS command dispatches the window event the hook listens for" do
      view = page()
      assert render(element(view, "#open-launcher")) =~ "ash_a2ui:shell"
      assert render(element(view, "#open-launcher")) =~ "launcher"
    end
  end
end
