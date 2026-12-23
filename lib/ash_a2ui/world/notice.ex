defmodule AshA2ui.World.Notice do
  @moduledoc false
  # What a surface says about its world (see `AshA2ui.World`), and the state at
  # `/world` that says it. The encoder draws it, and a refresh writes it again,
  # so a world that can no longer be read says so on the page it is on.

  import AshA2ui.Gettext, only: [msg: 1]

  alias AshA2ui.{L10n, ResolvedView, World, Written}

  @doc "Whether the surface says which world it shows: in another one, and where one can be forked."
  @spec shown?(ResolvedView.t()) :: boolean
  def shown?(view), do: view.world != nil or World.Fork.offered?(view)

  @doc """
  The state at `/world`: the `ref` and `label` of the world (empty for the live
  one), `live`, `refused`, and the `text` the line at the top shows.
  """
  @spec state(ResolvedView.t()) :: map
  def state(%{world: nil, l10n: l10n}) do
    %{
      "ref" => "",
      "label" => "",
      "live" => true,
      "refused" => false,
      "text" => L10n.t(l10n, msg("You are looking at the live records."))
    }
  end

  def state(%{world: world} = view) do
    %{
      "ref" => ref(world),
      "label" => world.label || "",
      "live" => false,
      "refused" => World.refused?(world),
      "text" => text(world, view.l10n, written(view))
    }
  end

  # A reference that is no text has nothing to be opened again by.
  defp ref(%{ref: ref}) when is_binary(ref), do: if(String.valid?(ref), do: ref, else: "")
  defp ref(_world), do: ""

  defp text(%{refused: nil} = world, l10n, written) do
    L10n.t(l10n, msg("You are looking at %{world}, not at the live records."),
      world: written.(world.label)
    )
  end

  defp text(%{refused: refused} = world, l10n, written) do
    [refusal(world, l10n), L10n.t(l10n, msg("No records are shown.")) | reason(refused, written)]
    |> Enum.join(" ")
  end

  defp reason({:reason, reason}, written), do: [written.(reason)]
  defp reason(_not_the_providers, _written), do: []

  @doc "The sentence a refused read or action answers with."
  @spec refusal(World.t(), L10n.t()) :: String.t()
  def refusal(%{refused: :unreadable}, l10n),
    do: L10n.t(l10n, msg("This world could not be read."))

  def refusal(%{refused: :unrunnable}, l10n),
    do: L10n.t(l10n, msg("This action cannot run in this world. It was not run."))

  def refusal(%{refused: :unsupported}, l10n),
    do: L10n.t(l10n, msg("This page only shows the live records, not those of another world."))

  def refusal(_world, l10n), do: L10n.t(l10n, msg("This world could not be opened."))

  @doc "What stands over a component that declares `world :live`, in another world."
  @spec baseline(L10n.t()) :: String.t()
  def baseline(l10n), do: L10n.t(l10n, msg("These are the live records."))

  @doc "The words the worldPicker writes itself, translated."
  @spec strings(L10n.t()) :: map
  def strings(l10n) do
    %{
      "showLive" => L10n.t(l10n, msg("Show the live records")),
      "unavailable" => L10n.t(l10n, msg("It is not known which records this page shows."))
    }
  end

  # The provider's words as they are written.
  defp written(view) do
    written = Written.new(view)
    &Written.write(written, one_line(&1))
  end

  defp one_line(text), do: text |> String.split() |> Enum.join(" ")
end
