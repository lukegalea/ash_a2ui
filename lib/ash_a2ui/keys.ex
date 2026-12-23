defmodule AshA2ui.Keys do
  @moduledoc """
  The keys of acts: `key` on an `action` that a table offers on its rows, and on
  an `act` of `pinned_acts` (admin catalog 3.78).

      action :approve do
        key "v"
      end

      pinned_acts do
        context :invoice
        label :number

        act :send_back do
          run :send_back
          key "b"
        end
      end

  For a person who decides on one record after another and has their hands on the
  keyboard. A key presses the button of its act, so it does what the button does:
  it asks where that asks, shows the preview where that shows one, and where the
  act is refused it gives the reasons.

  It works only where that button is shown and can be pressed. The key of a pinned
  act works on the whole page, while a record is chosen. The key of a row's act
  works while the focus is in that row, so that it is never run on a row that the
  person is not on. No key does anything while the person types or while a dialog
  is open.

  ## Which keys

  One letter, `"a"` to `"z"`, without a modifier, and not one that the library uses
  itself (`reserved/0`). Two acts of a surface cannot have the same key. Anything
  else belongs to the browser, to the shell around the page or to assistive
  technology, and does not compile.

  ## The sheet, and turning the keys off

  A page with keys has a button, "Keyboard shortcuts", after its last row. It opens
  the list of them, and so does `?`. The list is made from the acts that the page
  was sent with, so it cannot name one that is not there. In the same place a
  person turns the keys off, which their browser keeps: someone who speaks to their
  computer, or whose hands press a key they did not mean, is otherwise at the mercy
  of them (WCAG 2.1.4).

  The basic catalog has no keys, and a composed surface cannot declare one.
  """

  import AshA2ui.Gettext, only: [msg: 1]

  alias AshA2ui.L10n

  @reserved %{"a" => "opens the menu of a row's other actions"}

  @doc "The letters that cannot be a key, and what the library does with each."
  @spec reserved() :: %{String.t() => String.t()}
  def reserved, do: @reserved

  @doc "Why `key` cannot be the key of an act, or `nil` where it can."
  @spec problem(term) :: String.t() | nil
  def problem(key) when is_binary(key) do
    named = key |> String.downcase() |> String.trim()

    cond do
      is_map_key(@reserved, key) ->
        "is the library's: it " <> @reserved[key]

      key =~ ~r/\A[a-z]\z/ ->
        nil

      key =~ ~r/\A[A-Z]\z/ ->
        "needs Shift: a key is pressed alone. Say #{inspect(named)}"

      named =~ ~r/[+-]./ or named in ~w(ctrl control alt meta cmd command shift option super) ->
        "has a modifier. Those belong to the browser, to the shell around the page " <>
          "(ctrl+k, ctrl+p) and to assistive technology"

      named in ["", "enter", "return", "space", "spacebar", "tab", "escape", "esc"] ->
        "is what presses a button, moves the focus or closes a dialog"

      named =~ ~r/\A(arrow|up|down|left|right|home|end|page|backspace|delete|insert|f\d)/ ->
        "is the browser's, or moves between rows and cells"

      true ->
        "is no letter from a to z. Digits and signs are in other places on other keyboards, " <>
          "and the browser and the list of keys use some of them"
    end
  end

  @doc false
  # The sheet of the acts that were sent, as {the id of the sheet, its component}, or nil where none has a key.
  def sheet(components, l10n) do
    rows =
      for %{"component" => "dataGrid", "rowActions" => entries} <- components,
          each <- entries,
          do: each

    pinned =
      for %{"component" => "pinnedActs", "actions" => acts} <- components, each <- acts, do: each

    groups =
      for {label, entries} <- [
            {msg("On the row that has the focus"), rows},
            {msg("On the chosen record"), pinned}
          ],
          keys = entries |> Enum.filter(& &1["key"]) |> Enum.map(&Map.take(&1, ["key", "label"])),
          keys != [],
          do: %{"label" => L10n.t(l10n, label), "keys" => Enum.uniq(keys)}

    if groups != [] do
      {"shortcuts",
       %{
         "id" => "shortcuts",
         "component" => "shortcutSheet",
         "groups" => groups,
         "strings" => %{
           "open" => L10n.t(l10n, msg("Keyboard shortcuts")),
           "title" => L10n.t(l10n, msg("Keyboard shortcuts")),
           "where" =>
             L10n.t(
               l10n,
               msg(
                 "A key works while its button is shown and can be pressed, and not while you type."
               )
             ),
           "use" => L10n.t(l10n, msg("Use single keys")),
           "off" => L10n.t(l10n, msg("They are off. The buttons still work.")),
           "close" => L10n.t(l10n, msg("Close"))
         }
       }}
    end
  end
end
