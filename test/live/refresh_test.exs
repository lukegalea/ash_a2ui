# A page that reads itself again while a person is at work on it, as somebody else writes: in a Chromium, over a
# LiveView connection, on records in Postgres. Run by scripts/live-tests.sh.
if System.get_env("ASH_A2UI_LIVE_SOCKET_DIR") do
  Code.require_file("page.exs", __DIR__)

  defmodule AshA2ui.Live.RefreshTest do
    # Not async: each test recreates the tables of the one Postgres database the page reads.
    use ExUnit.Case, async: false

    alias AshA2ui.Test.Live
    alias AshA2ui.Test.Live.{Browser, Order, Repo}

    @moduletag timeout: 120_000

    setup_all do
      %{url: Live.start!() <> "/order-forms"}
    end

    setup %{url: url} do
      Repo.create_tables()

      orders =
        for number <- ["A1", "B2"], into: %{}, do: {number, Ash.create!(Order, %{number: number})}

      Browser.run("""
      await page.goto(#{Jason.encode!(url)});
      await page.locator("[data-phx-main].phx-connected").waitFor();
      await page.locator("tr[data-a2ui-row-id]").first().waitFor();
      """)

      %{orders: orders}
    end

    test "what is typed into a new record stays, and so do the focus and the caret" do
      Browser.run("""
      await page.getByRole("button", {name: /New|Create/}).first().click();
      """)

      type("Number", "C3, the large one")
      caret(3)

      Ash.create!(Order, %{number: "A0"})
      changed()
      Browser.run(~s|await page.locator("tr[data-a2ui-row-id]", {hasText: "A0"}).waitFor();|)

      assert value("Number") == "C3, the large one"
      assert focused() == {"Number", 3}
    end

    test "the record that is open changes underneath", %{orders: orders} do
      edit("A1")
      type("Number", "A1, by sea")

      Ash.update!(orders["A1"], %{paid: false})
      changed()

      # The field that was not touched takes the new value; the one typed in stays.
      Browser.run(
        ~s|await page.getByRole("checkbox", {name: "Paid"}).and(page.locator(":not(:checked)")).waitFor();|
      )

      assert value("Number") == "A1, by sea"
      assert focused() == {"Number", 10}

      Browser.run(~s|await page.getByRole("button", {name: "Save"}).first().click();|)
      settled()
      assert Ash.get!(Order, orders["A1"].id).number == "A1, by sea"
    end

    test "the record that is open goes", %{orders: orders} do
      edit("A1")
      type("Number", "A1, by sea")

      Ash.destroy!(orders["A1"])
      changed()

      Browser.run(~s|await page.getByText("no longer available").waitFor();|)
      assert Browser.run(~s|return page.getByRole("textbox", {name: "Number"}).count();|) == 0
    end

    # --- the page ---------------------------------------------------------------

    defp changed, do: Phoenix.PubSub.broadcast(AshA2ui.Test.PubSub, "orders", :changed)

    defp edit(number) do
      Browser.run("""
      await page.locator("tr[data-a2ui-row-id]", {hasText: #{Jason.encode!(number)}})
        .getByRole("button", {name: "Edit"}).first().click();
      await page.getByRole("textbox", {name: "Number"}).waitFor();
      """)
    end

    defp type(label, text) do
      Browser.run("""
      const field = page.getByRole("textbox", {name: #{Jason.encode!(label)}});
      await field.fill("");
      await field.pressSequentially(#{Jason.encode!(text)});
      """)
    end

    defp caret(at) do
      Browser.run("""
      await page.getByRole("textbox", {name: "Number"}).evaluate((input, at) => input.setSelectionRange(at, at), #{at});
      """)
    end

    defp value(label),
      do:
        Browser.run(
          ~s|return page.getByRole("textbox", {name: #{Jason.encode!(label)}}).inputValue();|
        )

    # The label of the field that has the focus, and where its caret is.
    defp focused do
      Browser.run("""
      return page.evaluate(() => {
        let active = document.activeElement;
        while (active?.shadowRoot?.activeElement) active = active.shadowRoot.activeElement;
        const label = active.labels?.[0]?.textContent?.trim() ?? active.getAttribute("aria-label");
        return [label, active.selectionStart];
      });
      """)
      |> List.to_tuple()
    end

    defp settled do
      Browser.run(
        ~s|await page.locator("[data-phx-main].phx-connected:not(.phx-loading)").waitFor();|
      )

      Browser.run(~s|await page.waitForTimeout(300);|)
    end
  end
end
