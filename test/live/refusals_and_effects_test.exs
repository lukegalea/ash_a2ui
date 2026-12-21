# Refusals (AshA2ui.Refusal), previews (AshA2ui.Effects) and keys (AshA2ui.Keys) as a person meets them: in a Chromium,
# over a LiveView connection, on records in Postgres that change behind the page. Run by scripts/live-tests.sh.
if System.get_env("ASH_A2UI_LIVE_SOCKET_DIR") do
  Code.require_file("page.exs", __DIR__)

  defmodule AshA2ui.Live.RefusalsAndEffectsTest do
    # Not async: each test recreates the tables of the one Postgres database the page reads.
    use ExUnit.Case, async: false

    alias AshA2ui.Test.Live
    alias AshA2ui.Test.Live.{Browser, Hold, Order, Repo}

    @moduletag timeout: 120_000

    setup_all do
      %{url: Live.start!() <> "/orders"}
    end

    setup %{url: url} do
      Repo.create_tables()
      orders = for number <- ["A1", "B2"], into: %{}, do: {number, order(number)}

      open = fn ->
        Browser.run("""
        await page.goto(#{Jason.encode!(url)});
        await page.locator("tr[data-a2ui-row-id]").first().waitFor();
        """)
      end

      %{orders: orders, open: open}
    end

    test "the reasons of another table are on the row, and the act is not sent", %{
      orders: orders,
      open: open
    } do
      hold(orders["A1"], "the address is incomplete")
      open.()

      assert "Held: the address is incomplete." = pressed("A1", "Release")
      assert dialog() == nil
      refute released?(orders["A1"])
    end

    test "a reason that is computed in the database", %{open: open} do
      order("C3", %{paid: false, released: true})
      open.()

      assert "It is not paid." = pressed("C3", "Recall")
    end

    test "nothing speaks against it: the preview, and then the act", %{orders: orders, open: open} do
      open.()
      press("A1", "Release")

      assert dialog() =~ "The carrier of A1 is told by mail."
      refute released?(orders["A1"])

      confirm()
      settled()
      assert released?(orders["A1"])
      refute released?(orders["B2"])
    end

    test "a reason that becomes true between reading and pressing", %{orders: orders, open: open} do
      order("C3", %{released: true})
      open.()
      Repo.query!("UPDATE orders SET paid = false")
      press("C3", "Recall")
      settled()

      assert notice() =~ "It is not paid."
      assert released?(orders["A1"]) == false
      assert Repo.query!("SELECT released FROM orders WHERE number = 'C3'").rows == [[true]]
      assert "It is not paid." = pressed("C3", "Recall")
    end

    test "a reason that becomes true while the dialog is open", %{orders: orders, open: open} do
      open.()
      press("A1", "Release")
      assert dialog() =~ "told by mail"

      hold(orders["A1"], "the address is incomplete")
      confirm()
      settled()

      assert notice() =~ "Held: the address is incomplete."
      refute released?(orders["A1"])
      assert "Held: the address is incomplete." = pressed("A1", "Release")
    end

    test "a reason that is gone since the page was read", %{orders: orders, open: open} do
      hold = hold(orders["A1"], "the address is incomplete")
      open.()
      Ash.destroy!(hold)

      # The page still says what it read. Any answer about the table reads it again.
      assert "Held: the address is incomplete." = pressed("A1", "Release")
    end

    test "a record that is gone", %{orders: orders, open: open} do
      open.()
      Ash.destroy!(orders["A1"])
      press("A1", "Release")

      assert dialog() =~ "not known"
      confirm()
      settled()

      assert notice() =~ "not found"
      assert rows() == ["B2"]
      refute released?(orders["B2"])
    end

    test "a record that somebody else released", %{orders: orders, open: open} do
      open.()
      Ash.update!(orders["A1"], %{}, action: :release)
      press("A1", "Release")

      assert dialog() =~ "not known"
      confirm()
      settled()

      assert notice() =~ "not available for this record"
      assert row("A1") =~ "Yes\tYes"
      refute row("A1") =~ "Release\n"
    end

    test "a pinned act, by its key, on a record that was held meanwhile", %{
      orders: orders,
      open: open
    } do
      open.()
      press("A1", "Select order")
      Browser.run(~s|await page.locator("[data-a2ui-pinned-acts]").getByText("A1").waitFor()|)
      hold(orders["A1"], "the address is incomplete")
      Browser.run(~s|await page.keyboard.press("v")|)
      assert dialog() =~ "The carrier of A1 is told by mail."

      # A key that is pressed again while the dialog is open does nothing.
      Browser.run(~s|await page.keyboard.press("v")|)
      confirm()
      settled()

      assert notice() =~ "Held: the address is incomplete."
      refute released?(orders["A1"])
      assert bar() == "Held: the address is incomplete."
      assert "Held: the address is incomplete." = pressed("A1", "Release")
    end

    test "a preview that does not come in time", %{orders: orders, open: open} do
      Process.register(self(), :register)
      open.()
      press("A1", "Release")
      assert_receive {:asked, reader, "A1"}, 5_000

      assert dialog() =~ "Reading what this does"
      assert confirmable() == false

      Browser.run(
        ~s|await page.getByText("What this does is not known").waitFor({timeout: 12_000})|
      )

      assert confirmable()

      # The page is not held up by what is still being read.
      press_cancel()
      press("B2", "Release")
      assert_receive {:asked, other, "B2"}, 5_000
      send(other, {:answer, ["The carrier of B2 is told."]})
      Browser.run(~s|await page.getByText("The carrier of B2 is told.").waitFor()|)

      # What comes of the first one now is not the answer to the second.
      send(reader, {:answer, ["The carrier of A1 is told."]})
      confirm()
      settled()
      assert released?(orders["B2"])
      refute released?(orders["A1"])
    end

    test "an act is confirmed though its preview did not come", %{orders: orders, open: open} do
      Process.register(self(), :register)
      open.()
      press("A1", "Release")
      assert_receive {:asked, _reader, "A1"}, 5_000

      Browser.run(
        ~s|await page.getByText("What this does is not known").waitFor({timeout: 12_000})|
      )

      confirm()
      settled()
      assert released?(orders["A1"])
    end

    test "a connection that is lost while the preview is read", %{orders: orders, open: open} do
      Process.register(self(), :register)
      open.()
      press("A1", "Release")
      assert_receive {:asked, _reader, "A1"}, 5_000
      Browser.run("window.liveSocket.disconnect()" |> in_page())

      Browser.run(
        ~s|await page.getByText("What this does is not known").waitFor({timeout: 12_000})|
      )

      refute released?(orders["A1"])
    end

    test "keys", %{orders: orders, open: open} do
      order("C3", %{released: true})
      open.()

      Browser.run("""
      await page.keyboard.press("v");
      await page.locator("tr[data-a2ui-row-id]").nth(2).locator("button").first().focus();
      await page.keyboard.press("r");
      """)

      settled()
      assert Repo.query!("SELECT released FROM orders WHERE number = 'C3'").rows == [[false]]
      refute released?(orders["A1"])

      Browser.run(
        ~s|await page.keyboard.press("?"); await page.getByText("Use single keys").waitFor()|
      )

      Browser.run(~s|await page.keyboard.press("Escape")|)
      assert dialog() == nil
    end

    test "a card without a record says so, and opens on the one that is chosen", %{open: open} do
      open.()
      assert chosen() == ["none", "Choose an order to see it here.", 0]

      Browser.run("""
      const button = page.locator("tr[data-a2ui-row-id]", {hasText: "B2"}).getByRole("button", {name: "Select order"});
      await button.focus();
      await page.keyboard.press("Enter");
      await page.locator("[data-a2ui-chosen-record=shown]").waitFor();
      """)

      assert chosen() == ["shown", "B2 is shown.", 3]

      # The person goes on from the row that they chose.
      assert "Select order" <> _rest =
               Browser.run(
                 "return page.evaluate(() => document.activeElement.textContent.trim())"
               )
    end

    # What the card says of its record, and how many fields it has.
    defp chosen do
      Browser.run("""
      const said = page.locator("[data-a2ui-chosen-record][role=status]");
      const fields = await page.locator("ash-admin-chosen-record ash-admin-field-display").count();
      return [await said.getAttribute("data-a2ui-chosen-record"), (await said.textContent()).trim(), fields];
      """)
    end

    # --- the page ---------------------------------------------------------------

    defp in_page(javascript), do: "await page.evaluate(() => { #{javascript} })"

    defp press(number, label) do
      Browser.run("""
      await page.locator("tr[data-a2ui-row-id]", {hasText: #{Jason.encode!(number)}})
        .getByRole("button", {name: #{Jason.encode!(label)}}).first().click({force: true});
      """)
    end

    defp rows do
      Browser.run("""
      return (await page.locator("tr[data-a2ui-row-id] > :first-child").allInnerTexts()).map((each) => each.trim());
      """)
    end

    defp row(number) do
      Browser.run("""
      return page.locator("tr[data-a2ui-row-id]", {hasText: #{Jason.encode!(number)}}).innerText();
      """)
    end

    # Presses an act that is refused, and reads what its button says of it.
    defp pressed(number, label) do
      press(number, label)

      refusal(~s|page.locator("tr[data-a2ui-row-id]", {hasText: "#{number}"})|, label)
    end

    defp bar, do: refusal(~s|page.locator("[data-a2ui-pinned-acts]")|, "Release")

    defp refusal(place, label) do
      Browser.run("""
      const button = #{place}.getByRole("button", {name: #{Jason.encode!(label)}}).first();
      if (await button.getAttribute("aria-disabled") !== "true") return "it can be pressed";
      return button.evaluate((each) =>
        each.getAttribute("aria-describedby").split(" ").map((id) => document.getElementById(id).textContent).join(" ")
          .replace("Not available now:", "").trim());
      """)
    end

    defp dialog do
      Browser.run("""
      await page.waitForTimeout(150);
      const open = page.locator("dialog[open], .overlay [role=dialog]");
      if (await open.count() === 0) return null;
      await page.waitForFunction(() => !document.querySelector("[data-a2ui-pending]"), null, {timeout: 2_000})
        .catch(() => {});
      return open.innerText();
      """)
    end

    defp confirmable,
      do: Browser.run(~s|return page.locator(".overlay [role=dialog] button").last().isEnabled()|)

    defp confirm,
      do: Browser.run(~s|await page.locator(".overlay [role=dialog] button").last().click()|)

    defp press_cancel,
      do:
        Browser.run(
          ~s|await page.locator(".overlay [role=dialog]").getByRole("button", {name: "Cancel"}).click()|
        )

    defp settled do
      Browser.run("""
      await page.waitForTimeout(50);
      await page.locator("[data-a2ui-pending]").waitFor({state: "detached"});
      """)
    end

    defp notice do
      Browser.run("""
      const said = await page.locator("[role=alert], [role=status]").allInnerTexts();
      return said.join("\\n").trim();
      """)
    end

    # --- the records ------------------------------------------------------------

    defp order(number, values \\ %{}),
      do: Ash.create!(Order, Map.merge(%{number: number}, values))

    defp hold(order, why), do: Ash.create!(Hold, %{why: why, order_id: order.id})

    defp released?(order), do: Ash.get!(Order, order.id).released
  end
end
