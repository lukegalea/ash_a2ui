defmodule AshA2ui.World.Baseline do
  @moduledoc false
  # The records of `component :detail` with `world :live` (see `AshA2ui.World`):
  # each selected context's live record, at `/detail_live/<context>` beside the
  # one of the world at `/detail/<context>`. It is read once more for them, as
  # the actor, with no world; a record that is only in the world has no live
  # one, and its values are empty.

  alias AshA2ui.{ContextRunner, ResolvedView}

  @doc "The path of a context's live record."
  @spec path(atom) :: String.t()
  def path(context), do: "/detail_live/#{context}"

  @doc "The `/detail_live` state of `contexts` (`:all` of those that have one)."
  @spec load(ResolvedView.t(), ContextRunner.selected(), keyword, :all | [atom]) ::
          {:ok, %{atom => map}} | {:error, term}
  def load(view, selected, read_opts, contexts \\ :all) do
    read_opts = Keyword.delete(read_opts, :world)

    view
    |> ResolvedView.live_detail_sources()
    |> Enum.group_by(& &1.context)
    |> Enum.filter(fn {context, _details} -> contexts == :all or context in contexts end)
    |> Enum.reduce_while({:ok, %{}}, fn {context, details}, {:ok, values} ->
      case value(view, context, details, selected, read_opts) do
        {:ok, value} -> {:cont, {:ok, Map.put(values, context, value)}}
        {:error, error} -> {:halt, {:error, error}}
      end
    end)
  end

  defp value(view, context, details, selected, read_opts) do
    loads = details |> Enum.flat_map(& &1.loads) |> Enum.uniq()

    with %{value: value} <- Map.get(selected, context),
         {:ok, record} <-
           ContextRunner.fetch_selected(
             view,
             view.contexts[context],
             value,
             selected,
             read_opts,
             loads
           ) do
      fields = details |> Enum.flat_map(& &1.fields) |> Enum.uniq()

      {:ok,
       view
       |> ResolvedView.record_values(
         record,
         fields,
         [stored: ResolvedView.stored_fields(details)] ++ read_opts
       )
       |> Map.merge(ResolvedView.detail_badge_data(view, record, fields))
       |> Map.merge(ResolvedView.detail_record_data(view, record, fields, context))
       |> Map.merge(ResolvedView.detail_steps_data(view, record, fields))
       |> Map.merge(ResolvedView.detail_review_data(view, record, fields, context))
       |> Map.merge(ResolvedView.receipt_data(view, record, fields))
       |> ResolvedView.put_marks(view, record, fields)
       |> Map.merge(ResolvedView.record_name_data(view, context, record))}
    else
      {:error, error} -> {:error, error}
      _not_selected_or_not_found -> {:ok, %{}}
    end
  end
end
