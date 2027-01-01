# Phoenix-only, as shell_component_test.exs.
if Code.ensure_loaded?(Phoenix.LiveView) do
  defmodule AshA2ui.ShellRecordsTest.Host do
    @moduledoc false
    @behaviour AshA2ui.Shell.Host

    alias AshA2ui.Test.Search.{Contract, Outage}

    @impl true
    def entries(_context) do
      %{
        commands: [],
        surfaces: [
          %{"id" => "contracts", "title" => "Contracts", "group" => "Work"},
          %{"id" => "calendar", "title" => "Calendar", "group" => "My day"}
        ]
      }
    end

    @impl true
    def searchable(context) do
      for key <- context.searches do
        {resource, label} = if key == :contracts, do: {Contract, :title}, else: {Outage, nil}

        %{
          key: key,
          resource: resource,
          fields: [if(resource == Outage, do: :number, else: :tender)],
          label: label,
          path: &"/#{key}/#{&1}"
        }
      end
    end

    @impl true
    def search_opts(%{actor: nil}), do: nil

    def search_opts(%{actor: actor} = context),
      do: [actor: actor, tenant: actor.organization] ++ (context[:opts] || [])

    @impl true
    def invoke(invocation, %{test: test}, socket) do
      send(test, {:invoked, invocation})
      {:ok, socket}
    end
  end

  defmodule AshA2ui.ShellRecordsTest.Page do
    @moduledoc false
    use Phoenix.LiveView

    @impl true
    def mount(_params, session, socket),
      do: {:ok, assign(socket, context: session["context"], l10n: session["l10n"] || [])}

    @impl true
    def handle_info({:context, context}, socket), do: {:noreply, assign(socket, context: context)}

    @impl true
    def render(assigns) do
      ~H"""
      <.live_component
        module={AshA2ui.Shell.Component}
        id="shell"
        host={AshA2ui.ShellRecordsTest.Host}
        context={@context}
        {@l10n}
      />
      """
    end
  end

  defmodule AshA2ui.ShellRecordsTest.French do
    @moduledoc false
    def translate("Records", _bindings, "fr", domain: "ash_a2ui"), do: "Enregistrements"

    def translate("matched on %{field}", bindings, "fr", domain: "ash_a2ui"),
      do: "correspondance sur #{bindings[:field]}"

    def translate("Tender", _bindings, "fr", domain: "a2ui_metadata"), do: "Appel d'offres"
    def translate(_msgid, _bindings, _locale, _meta), do: nil
  end

  defmodule AshA2ui.ShellRecordsTest do
    use ExUnit.Case, async: true

    import Phoenix.ConnTest
    import Phoenix.LiveViewTest

    alias AshA2ui.Test.Search.Contract
    alias AshA2ui.Test.ShellStates

    @endpoint AshA2ui.Test.Endpoint

    setup do
      organization = "org-#{System.unique_integer([:positive])}"
      %{actor: %{organization: organization, admin?: false}}
    end

    defp contract!(actor, title, tender \\ "T-2031") do
      Ash.create!(Contract, %{organization: actor.organization, tender: tender, title: title},
        tenant: actor.organization,
        authorize?: false
      )
    end

    defp launcher(actor, context \\ %{}, l10n \\ []) do
      context = Map.merge(%{test: self(), actor: actor, searches: [:contracts]}, context)

      {:ok, view, _html} =
        live_isolated(build_conn(), AshA2ui.ShellRecordsTest.Page,
          session: %{"context" => context, "l10n" => l10n}
        )

      render_hook(element(view, "#shell"), "shell:open", %{"mode" => context[:mode] || "launcher"})

      view
    end

    defp type(view, text),
      do: view |> element("#shell-form") |> render_change(%{"query" => text})

    defp enter(view, text),
      do: view |> element("#shell-form") |> render_submit(%{"query" => text})

    # The pause and the read are two tasks, one after the other.
    defp answered(view) do
      render_async(view, 2_000)
      render_async(view, 2_000)
      view
    end

    defp find(view, text) do
      type(view, text)
      answered(view)
    end

    test "two records with one reference are told apart by their labels, and open", %{
      actor: actor
    } do
      first = contract!(actor, "Laundry, east wing")
      second = contract!(actor, "Laundry, west wing")
      view = actor |> launcher() |> find("T-2031")

      assert has_element?(view, "#shell-records", "Records")
      assert has_element?(view, "#shell-item-0", "Contracts · matched on Tender")
      assert has_element?(view, "#shell-status[role=status]", "2 records found.")
      refute has_element?(view, "#shell-failed")

      for {record, index} <- Enum.with_index([first, second]) do
        item =
          if has_element?(view, "#shell-item-#{index}", record.title), do: index, else: 1 - index

        assert has_element?(view, "#shell-item-#{item}", record.title)
      end

      render_hook(element(view, "#shell"), "shell:move", %{"by" => 1})
      assert has_element?(view, ~s(#shell-input[aria-activedescendant="shell-item-1"]))
      enter(view, "T-2031")

      assert_receive {:invoked, {:open_surface, %{"title" => "Contracts"}, {:record, id}}}
      assert id in [first.id, second.id]
      refute has_element?(view, "#shell-dialog")
    end

    # #406: the record lookup reads in a task of its own, which has to carry what the page holds.
    test "a task_wrapper wraps the record lookup", %{actor: actor} do
      test_pid = self()

      ScopedEnv.Test.put_env(:ash_a2ui, :task_wrapper, fn fun ->
        starter = self()

        fn ->
          send(test_pid, {:wrapped_task, starter})
          fun.()
        end
      end)

      contract!(actor, "Laundry")
      view = actor |> launcher() |> find("T-2031")

      assert has_element?(view, "#shell-item-0", "Laundry")
      assert_received {:wrapped_task, starter}
      assert starter == view.pid
    end

    test "a record without a label is listed by what was typed", %{actor: actor} do
      contract!(actor, nil)
      view = actor |> launcher() |> find(" T-2031 ")
      assert has_element?(view, "#shell-item-0 span", "T-2031")
    end

    test "surfaces narrow at once and keep their places when records come", %{actor: actor} do
      contract!(actor, "By that name", "cal")
      view = launcher(actor)

      assert type(view, "cal") =~ "Calendar"
      assert has_element?(view, "#shell-status", "Looking for records…")
      refute has_element?(view, "#shell-records")

      answered(view)
      assert has_element?(view, "#shell-item-0", "Calendar")
      assert has_element?(view, "#shell-item-1", "By that name")
    end

    test "nothing found is said, and is not a failure", %{actor: actor} do
      view = actor |> launcher() |> find("T-9999")
      assert has_element?(view, "#shell-empty", "No surface matches.")
      assert has_element?(view, "#shell-status", "No record found.")
      refute has_element?(view, "#shell-failed")
    end

    test "a record of somebody else is as absent as one that is not there", %{actor: actor} do
      contract!(actor, "Laundry")
      other = %{actor | organization: "another"}
      view = other |> launcher() |> find("T-2031")
      assert has_element?(view, "#shell-status", "No record found.")
      refute render(view) =~ "Laundry"
    end

    test "what could not be searched is named, and never read as nothing found", %{actor: actor} do
      view = actor |> launcher(%{searches: [:contracts, :price_lists]}) |> find("T-2031")
      assert has_element?(view, "#shell-failed[role=alert]", "Could not search Price lists.")
      refute render(view) =~ "No record found"

      # What was found elsewhere is listed beside it, and looking again finds it anew.
      contract!(actor, "Laundry")
      view |> element("#shell-look-again") |> render_click()
      refute has_element?(view, "#shell-failed")
      answered(view)
      assert has_element?(view, "#shell-item-0", "Laundry")
      assert has_element?(view, "#shell-status", "1 record found.")
      assert has_element?(view, "#shell-failed", "Could not search Price lists.")
    end

    test "many surfaces that failed are counted", %{actor: actor} do
      view = actor |> launcher(%{searches: ~w(a b c d e)a}) |> find("T-2031")
      assert has_element?(view, "#shell-failed", "5 surfaces could not be searched.")
    end

    @tag :capture_log
    test "a lookup that ends without an answer is a failure too", %{actor: actor} do
      view = actor |> launcher(%{opts: [limit: :none]}) |> find("T-2031")
      assert has_element?(view, "#shell-failed", "Records could not be searched.")
      refute render(view) =~ "No record found"
    end

    test "the list is bounded, and says that there are more", %{actor: actor} do
      for n <- 1..6, do: contract!(actor, "Laundry #{n}")
      view = actor |> launcher() |> find("T-2031")
      assert has_element?(view, "#shell-item-4")
      refute has_element?(view, "#shell-item-5")

      assert has_element?(
               view,
               "#shell-status",
               "There are more records. The first 5 are listed."
             )

      view = actor |> launcher(%{opts: [limit: 2]}) |> find("T-2031")
      refute has_element?(view, "#shell-item-2")
      assert has_element?(view, "#shell-status", "The first 2 are listed.")
    end

    test "Enter before the answer opens the one record", %{actor: actor} do
      record = contract!(actor, "Laundry")
      view = launcher(actor)
      type(view, "T-2031")
      enter(view, "T-2031")
      refute_received {:invoked, _invocation}

      answered(view)
      assert_receive {:invoked, {:open_surface, _entry, {:record, id}}}
      assert id == record.id
    end

    test "Enter before the answer opens nothing when there are two, or a part failed", ctx do
      contract!(ctx.actor, "Laundry")
      view = launcher(ctx.actor, %{searches: [:contracts, :price_lists]})
      enter(view, "T-2031")
      answered(view)
      assert has_element?(view, "#shell-item-0", "Laundry")

      contract!(ctx.actor, "Catering")
      view = launcher(ctx.actor)
      enter(view, "T-2031")
      answered(view)
      assert has_element?(view, "#shell-item-1")
      refute_received {:invoked, _invocation}
    end

    test "records go with the text that named them", %{actor: actor} do
      contract!(actor, "Laundry")
      view = actor |> launcher() |> find("T-2031")
      type(view, "T-2031 ")
      assert has_element?(view, "#shell-records")
      type(view, "T-20317")
      refute has_element?(view, "#shell-records")
      refute view |> answered() |> has_element?("#shell-records")
    end

    test "an answer that comes after the shell closed is not used", %{actor: actor} do
      contract!(actor, "Laundry")
      view = launcher(actor)
      type(view, "T-2031")
      render_hook(element(view, "#shell"), "shell:close", %{})
      answered(view)
      render_hook(element(view, "#shell"), "shell:open", %{"mode" => "launcher"})
      refute has_element?(view, "#shell-records")
    end

    test "another person's records are not left on the page", %{actor: actor} do
      contract!(actor, "Laundry")
      view = actor |> launcher() |> find("T-2031")
      other = %{actor | organization: "another"}
      send(view.pid, {:context, %{test: self(), actor: other, searches: [:contracts]}})
      refute render(view) =~ "Laundry"
      refute view |> answered() |> render() =~ "Laundry"
      assert has_element?(view, "#shell-status", "No record found.")
    end

    test "short text, a slash line and the palette look nothing up", %{actor: actor} do
      contract!(actor, "Laundry", "T-")
      view = launcher(actor)

      for text <- ["T-", "/open contracts"] do
        type(view, text)
        refute has_element?(view, "#shell-status", ~r/./)
      end

      view = launcher(actor, %{mode: "palette"})
      type(view, "T-2031")
      refute has_element?(view, "#shell-status")
    end

    test "with no search_opts for a person, or nothing to look in, nothing is said", %{
      actor: actor
    } do
      for view <- [launcher(nil), launcher(actor, %{searches: []})] do
        find(view, "T-2031")
        refute has_element?(view, "#shell-status", ~r/./)
        refute has_element?(view, "#shell-failed")
      end
    end

    test "the launchers of the stories are what the component draws" do
      recorded = "priv/js/probe/fixtures/shell.json" |> File.read!() |> Jason.decode!()
      drawn = Map.new(ShellStates.html(), fn {state, html} -> {"#{state}", html} end)
      assert recorded == drawn, "run MIX_ENV=test mix run priv/js/probe/record_shell.exs"
    end

    test "reads in the reader's language", %{actor: actor} do
      contract!(actor, "Laundry")
      l10n = [locale: "fr", gettext_fn: {AshA2ui.ShellRecordsTest.French, :translate}]
      view = actor |> launcher(%{}, l10n) |> find("T-2031")
      assert has_element?(view, "#shell-records", "Enregistrements")
      assert has_element?(view, "#shell-item-0", "correspondance sur Appel d'offres")
    end
  end
end
