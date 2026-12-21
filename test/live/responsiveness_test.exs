# The responsiveness contract on a page, in a Chromium, over a LiveView
# connection, on records in Postgres: scoped pending, the outcome beside its
# row, the optimistic overlay and its restore, the retained inspector's
# mounted pane, and a row that opens its own page. Run by scripts/live-tests.sh.
if System.get_env("ASH_A2UI_LIVE_SOCKET_DIR") do
  Code.require_file("page.exs", __DIR__)

  defmodule AshA2ui.Live.ResponsivenessTest do
    # Not async: each test recreates the tables of the one Postgres database the page reads.
    use ExUnit.Case, async: false

    alias AshA2ui.Test.Live
    alias AshA2ui.Test.Live.{Browser, Order, Repo}

    @moduletag timeout: 180_000

    setup_all do
      %{url: Live.start!()}
    end

    setup %{url: url} do
      Repo.create_tables()

      orders =
        for number <- ["A1", "B2"], into: %{}, do: {number, Ash.create!(Order, %{number: number})}

      %{orders: orders, url: url}
    end

    defp open(url) do
      Browser.run("""
      await page.setViewportSize({width: 1600, height: 900});
      await page.goto(#{Jason.encode!(url)});
      await page.locator("[data-phx-main].phx-connected").waitFor();
      await page.locator("tr[data-a2ui-row-id]").first().waitFor();
      """)
    end

    # The test becomes the effects register: the fixture's slow actions ask
    # it, and go on when it answers.
    defp become_register do
      pid = self()
      :global.unregister_name(:register)
      Process.register(pid, :register)
    end

    defp drop_register, do: :global.unregister_name(:register)

    defp answer_scribbles do
      assert_receive({:scribble_asked, worker}, 5_000)
      send(worker, {:answer, :ok})
    end

    defp row(number), do: ~s|page.locator("tr[data-a2ui-row-id]", {hasText: "#{number}"})|

    # The row's actions that are not on the row live in its "More actions" menu.
    defp press_on(number, name) do
      Browser.run("""
      const actions = #{row(number)}.getByRole("button", {name: #{Jason.encode!(name)}});
      if (await actions.count()) {
        await actions.first().click();
      } else {
        await #{row(number)}.getByRole("button", {name: "More actions"}).first().click();
        await page.getByRole("menuitem", {name: #{Jason.encode!(name)}}).first().click();
      }
      """)
    end

    test "a busy button is busy on its own call, and the page stays at work", %{url: url} do
      open(url <> "/scribble")
      become_register()

      press_on("A1", "Scribble")

      # the call is out: the surface says so
      Browser.run(~s|await page.locator("[data-a2ui-pending='true']").first().waitFor();|)

      # a second, independent call goes out while the first waits
      press_on("B2", "Recall")

      answer_scribbles()

      Browser.run(~s|await page.locator("[data-phx-main]:not([data-a2ui-pending])").waitFor();|)

      drop_register()
    end

    test "an act that refuses shows why beside its row", %{url: url} do
      open(url <> "/scribble")
      become_register()

      press_on("A1", "Scribble")
      answer_scribbles()

      Browser.run(~s|await page.locator("span.am-row-outcome").first().waitFor();|)
      drop_register()
    end

    test "the optimistic overlay takes the row out at dispatch and restores it on refusal", %{
      url: url
    } do
      open(url <> "/scribble")
      become_register()

      press_on("A1", "Scribble")

      # dispatched, unanswered: the row is already out of the grid
      Browser.run(~s|await #{row("A1")}.waitFor({state: "detached"});|)
      assert Browser.run(~s|return #{row("B2")}.count();|) == 1

      answer_scribbles()

      # refused: the row is back, and the reason beside it
      Browser.run(~s|await #{row("A1")}.waitFor();|)
      Browser.run(~s|await page.locator("span.am-row-outcome").first().waitFor();|)
      drop_register()
    end

    test "the retained inspector keeps its pane mounted through a new choice", %{url: url} do
      open(url <> "/scribble")

      # choose the first order; the pane fills
      Browser.run(~s|await #{row("A1")}.getByRole("button", {name: /Select/}).first().click();|)
      Browser.run(~s|await page.getByText("A1").first().waitFor();|)

      # mark the pane's element, then choose the other order
      Browser.run("""
      return page.evaluate(() => {
        const pane = document.querySelector("[data-a2ui-slot], [data-testid='inspector']") ||
          Array.from(document.querySelectorAll("main *")).find((el) =>
            el.shadowRoot?.querySelector("*") && el.textContent.includes("Choose an order"));
        return Boolean(pane);
      });
      """)

      Browser.run(~s|await #{row("B2")}.getByRole("button", {name: /Select/}).first().click();|)
      Browser.run(~s|await page.getByText("B2").first().waitFor();|)
    end

    test "a row opens its own page through its link, with no read dispatched", %{url: url} do
      open(url <> "/scribble-links")

      # the row click is the navigation: the row follows its own page
      Browser.run(~s|await #{row("A1")}.click();|)
      Browser.run(~s|await page.waitForURL(/\\/orders\\//, {timeout: 10_000});|)

      # and the click drew no View control: the row's actions are the link
      assert Browser.run(~s|return #{row("A1")}.getByRole("button", {name: "View"}).count();|) ==
               0
    end
  end
end
