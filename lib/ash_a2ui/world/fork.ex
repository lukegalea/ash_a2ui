defmodule AshA2ui.World.Fork do
  @moduledoc false
  # Making a new world from the one a surface shows (see `AshA2ui.World`): a
  # surface that declares `action :fork_world` offers its resource's generic
  # action of that name. It is given the reference of the world shown, which the
  # server holds and the client does not name, and answers with the reference
  # of the new one.

  alias Ash.Resource.Info, as: ResourceInfo
  alias AshA2ui.{ResolvedView, World}

  @action :fork_world

  @doc "The name of the action."
  @spec action() :: atom
  def action, do: @action

  @doc """
  Whether the surface offers it: it declares it, there are worlds, and there is
  something to start from. Not in a world that was refused or on a surface of an
  earlier moment, which have no actions; nor on the live one when the action must
  be given a world.
  """
  @spec offered?(ResolvedView.t()) :: boolean
  def offered?(%ResolvedView{actions: actions} = view) do
    is_map_key(actions, @action) and World.provider() != nil and not World.refused?(view.world) and
      not listed?(view) and startable?(view)
  end

  defp startable?(view) do
    case problem(ResourceInfo.action(view.resource, @action)) do
      nil -> view.world != nil or from(view.resource).allow_nil?
      _problem -> false
    end
  end

  # As a row or bulk action it is that, as before there were worlds.
  defp listed?(view) do
    Enum.any?([view | view.tables], &(@action in &1.row_actions or @action in &1.bulk_actions))
  end

  defp from(resource), do: resource |> ResourceInfo.action(@action) |> argument()
  defp argument(action), do: Enum.find(action.arguments, &(&1.name == :from))

  @doc "What is wrong with the resource's action, in words, or `nil`."
  @spec problem(struct | nil) :: String.t() | nil
  def problem(nil), do: "the resource has no action of that name"

  def problem(%{type: :action} = action) do
    others = Enum.reject(action.arguments, &(&1.name == :from))

    cond do
      not match?(%{public?: true, type: Ash.Type.String}, argument(action)) ->
        "it takes a public `argument :from, :string`, the world to start from"

      action.returns != Ash.Type.String ->
        "it returns a `:string`, the reference of the new world"

      Enum.any?(others, &(not &1.allow_nil? and is_nil(&1.default))) ->
        "only `:from` is given to it, so no other argument can be required"

      true ->
        nil
    end
  end

  def problem(_action), do: "it is a generic action"

  @doc "Runs it: the reference of the new world, which can be opened."
  @spec run(ResolvedView.t(), keyword) :: {:ok, String.t()} | {:error, term}
  def run(view, ash_opts) do
    from = view.world && view.world.ref

    view.resource
    |> Ash.ActionInput.for_action(
      @action,
      %{from: from},
      World.action_opts(ash_opts, view.resource, @action)
    )
    |> Ash.run_action()
    |> case do
      {:ok, ref} -> if opens?(ref), do: {:ok, ref}, else: {:error, :not_opened}
      {:error, error} -> {:error, error}
    end
  end

  defp opens?(ref) when is_binary(ref), do: match?(%World{refused: nil}, World.open(ref))
  defp opens?(_ref), do: false
end
