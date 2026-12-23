defmodule AshA2ui.ReadErrors do
  @moduledoc """
  What a surface does when the read of one of its tables fails.

  `read_errors: :raise`, the default, fails the whole: `AshA2ui.Info.build_surface/2` and
  `build_data_model/2` raise, and `AshA2ui.ActionHandler.handle/3` answers with the error. A host that counts
  on that (one that leaves a surface out which it cannot build, say) has nothing to change.

  `read_errors: :show` makes it a state of that table. The table says that it could not be read and the other
  parts of the page stay:

      use AshA2ui.LiveRenderer, ui: MyApp.OrdersUI, read_errors: :show

      AshA2ui.Info.build_surface(MyApp.OrdersUI, actor: actor, read_errors: :show)

  A host with a transport of its own passes the same to every one of `AshA2ui.Info.build_surface/2`,
  `AshA2ui.Info.build_data_model/2` and `AshA2ui.ActionHandler.handle/3` (and to those of `AshA2ui.Dynamic`).
  It is about tables: a context, a report or the options of a field that cannot be read fails as before.

  ## A table that could not be read is not an empty one

    * It has no records, also when it had some before: the old ones would look current.
    * Where the words for no records would be, it says that it could not be read (`_empty_message`, and
      `_read_failed`, `true`, beside it). A `hide_when_empty` table stays on the page to say so.
    * Nothing is counted: a query's `totalCount` is `nil`, and the total of a board's lane, of its stage and of its
      swimlane is "Not known".
    * An export and a bulk action read the records themselves, as ever, and fail as the table did.

  The page, the search and the filters it was asked for are kept, so the next read that succeeds has them, and
  takes all of the above back.

  ## What still fails whole

  An error that says something about the reader or the request, and not about the read: one that is, or that
  contains, `Ash.Error.Forbidden`, and an `Ash.Error.Invalid` other than a timeout. Both fail exactly as with
  `:raise`. What the table says names no reason, and the error is only in the log.
  """

  import AshA2ui.Gettext, only: [msg: 1]

  alias AshA2ui.{L10n, World}

  require Logger

  @typedoc "What to do with a table whose read failed."
  @type t :: :raise | :show

  @doc false
  @spec of(keyword) :: t
  def of(opts) do
    case Keyword.get(opts, :read_errors, :raise) do
      mode when mode in [:raise, :show] ->
        mode

      other ->
        raise ArgumentError, ":read_errors must be :raise or :show, got: #{inspect(other)}"
    end
  end

  @doc false
  @spec shown?(map) :: boolean
  def shown?(view), do: view.read_errors == :show

  @doc false
  # What the table says in place of its records.
  @spec text(L10n.t()) :: String.t()
  def text(l10n),
    do: L10n.t(l10n, msg("This table could not be read, so none of its records are shown."))

  @doc false
  # `read` (`(-> {:ok, _} | {:error, error})`) of `table`, or `:unread` when it failed and the table can say so.
  # Any other failure is as it was: the error returned, or what was raised raised again.
  @spec read(map, map, (-> result)) :: result | :unread when result: var
  def read(%{read_errors: :raise}, _table, read), do: read.()

  def read(_view, table, read) do
    case read.() do
      {:error, error} -> if said?(error), do: unread(table, error), else: {:error, error}
      result -> result
    end
  rescue
    # The whole surface says that its world cannot be read.
    refused in World.Refused ->
      reraise refused, __STACKTRACE__

    error ->
      if said?(error), do: unread(table, error), else: reraise(error, __STACKTRACE__)
  catch
    :exit, reason -> unread(table, Exception.format_exit(reason))
  end

  defp unread(table, error) do
    Logger.error("table #{inspect(table.name)} could not be read: #{logged(error)}")
    :unread
  end

  defp logged(error) when is_exception(error), do: Exception.message(error)
  defp logged(error) when is_binary(error), do: error
  defp logged(error), do: inspect(error)

  # Ash gives a mixed error the gravest of its classes, so one that contains a refusal is one.
  defp said?(error) do
    case Ash.Error.to_error_class(error) do
      %Ash.Error.Forbidden{} -> false
      %Ash.Error.Invalid{errors: [_ | _] = errors} -> Enum.all?(errors, &timeout?/1)
      %Ash.Error.Invalid{} -> false
      _failed -> true
    end
  end

  defp timeout?(%Ash.Error.Invalid.Timeout{}), do: true
  defp timeout?(_error), do: false
end
