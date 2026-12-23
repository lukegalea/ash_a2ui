defmodule AshA2ui.Dynamic.HostCall do
  @moduledoc false
  # A call of a host's function on what a model wrote, which that function may trip over. The
  # log says where it went wrong and not on what: an error's message and a call's arguments may
  # hold the request of a person.

  require Logger

  @spec run(String.t(), (-> result)) :: {:ok, result} | :failed when result: term
  def run(what, fun) do
    {:ok, fun.()}
  rescue
    error -> failed(what, "raised #{inspect(error.__struct__)}", __STACKTRACE__)
  catch
    kind, _reason -> failed(what, "stopped (#{kind})", __STACKTRACE__)
  end

  defp failed(what, how, stacktrace) do
    calls =
      Enum.map(stacktrace, fn
        {module, function, arguments, location} when is_list(arguments) ->
          {module, function, length(arguments), location}

        call ->
          call
      end)

    Logger.error("#{what} #{how}\n" <> Exception.format_stacktrace(calls))
    :failed
  end
end
