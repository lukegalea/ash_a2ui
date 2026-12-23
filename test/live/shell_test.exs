# The shell's launcher finding a record by its reference, as a person types: in a Chromium, over a LiveView
# connection, on records in Postgres. Run by scripts/live-tests.sh.
if System.get_env("ASH_A2UI_LIVE_SOCKET_DIR") do
  Code.require_file("page.exs", __DIR__)

  defmodule AshA2ui.Live.ShellTest do
    # Not async: each test recreates the tables of the one Postgres database the page reads.
    use ExUnit.Case, async: false

    alias AshA2ui.Test.Live
    alias AshA2ui.Test.Live.{Browser, Hold, Order, Repo}

    @moduletag timeout: 120_000

    setup_all do
      %{url: Live.start!() <> "/shell"}
    end

    setup %{url: url} do
      Repo.create_tables()
      orders = for number <- ["A-1001", "B-2002"], do: Ash.create!(Order, %{number: number})
      for order <- orders, do: Ash.create!(Hold, %{why: "damp", order_id: order.id})

      Browser.run("""
      await page.goto(#{Jason.encode!(url)});
      await page.locator("[data-phx-main].phx-connected").waitFor();
      await page.locator("#all").focus();
      await page.keyboard.press("Control+k");
      await page.locator("#shell-input").waitFor();
      """)

      %{orders: orders}
    end

    test "arrows and Enter open a record, and the keyboard is never lost", %{orders: orders} do
      type("damp")
      waits_for("2 records found.")

      assert [{"Order A-1001", "true"}, {"Order B-2002", "false"}] = options()
      assert active() == "shell-item-0"
      press("ArrowDown")
      assert [{"Order A-1001", "false"}, {"Order B-2002", "true"}] = options()
      assert active() == "shell-item-1"
      assert focused() == "shell-input"

      press("Enter")
      Browser.run(~s|await page.locator("#shell-dialog").waitFor({state: "detached"})|)
      assert [%{"surface" => "holds", "record" => record}] = opened()
      assert Ash.get!(Hold, record).order_id == List.last(orders).id
      assert focused() == "all"
    end

    test "Enter pressed before the answer opens the one record", %{orders: [order | _]} do
      type("A-1001")
      press("Enter")
      Browser.run(~s|await page.locator("#shell-dialog").waitFor({state: "detached"})|)
      assert opened() == [%{"surface" => "orders", "record" => order.id}]
    end

    test "typing goes on while a lookup is slow, and the last text is the one answered" do
      test = self()

      holder =
        spawn_link(fn ->
          Repo.transaction(fn ->
            Repo.query!("LOCK TABLE orders IN ACCESS EXCLUSIVE MODE")
            send(test, :locked)
            receive do: (:release -> :ok)
          end)
        end)

      assert_receive :locked, 5_000
      type("A-1001")
      # The read is waiting for the table by now.
      Browser.run("await page.waitForTimeout(400)")
      assert status() == "Looking for records…"

      Browser.run(~s|await page.locator("#shell-input").fill("rep")|)
      Browser.run(~s|await page.locator("#shell-item-0", {hasText: "Reports"}).waitFor()|)
      Browser.run(~s|await page.locator("#shell-input").fill("B-2002")|)
      send(holder, :release)
      waits_for("1 record found.")
      assert [{"B-2002", "true"}] = options()
    end

    test "nothing found, and could not be searched", _context do
      type("Z-9")
      waits_for("No record found.")
      assert options() == []

      Repo.query!("ALTER TABLE holds RENAME TO gone")
      Browser.run(~s|await page.locator("#shell-input").fill("Z-99")|)
      Browser.run(~s|await page.locator("#shell-failed").waitFor()|)
      assert failed() =~ "Could not search Holds."
      assert status() == ""

      # The button keeps the focus while the page answers, and then the input has it again.
      Repo.query!("ALTER TABLE gone RENAME TO holds")
      press("Tab")
      assert focused() == "shell-look-again"
      press("Enter")
      waits_for("No record found.")
      assert Browser.run(~s|return page.locator("#shell-failed").count()|) == 0
      assert focused() == "shell-input"
    end

    # --- the page ---------------------------------------------------------------

    defp type(text), do: Browser.run("await page.keyboard.type(#{Jason.encode!(text)})")

    # A key is answered before the next one is looked at.
    defp press(key) do
      Browser.run("""
      await page.keyboard.press(#{Jason.encode!(key)});
      await page.waitForTimeout(150);
      """)
    end

    defp waits_for(status),
      do: Browser.run(~s|await page.locator("#shell-status", {hasText: "#{status}"}).waitFor()|)

    defp options do
      """
      return page.locator("#shell-list [role=option]").evaluateAll((all) =>
        all.map((each) => [each.firstElementChild.textContent.trim(), each.getAttribute("aria-selected")]));
      """
      |> Browser.run()
      |> Enum.map(&List.to_tuple/1)
    end

    defp status,
      do: Browser.run(~s|return (await page.locator("#shell-status").innerText()).trim()|)

    defp failed, do: Browser.run(~s|return page.locator("#shell-failed").innerText()|)
    defp focused, do: Browser.run("return page.evaluate(() => document.activeElement.id)")
    defp opened, do: Browser.run("return page.evaluate(() => window.opened)")

    defp active,
      do:
        Browser.run(~s|return page.locator("#shell-input").getAttribute("aria-activedescendant")|)
  end
end
