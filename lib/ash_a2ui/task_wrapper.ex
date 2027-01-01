# SPDX-FileCopyrightText: 2026 Luke Galea
#
# SPDX-License-Identifier: MIT

defmodule AshA2ui.TaskWrapper do
  @moduledoc false
  # Every task the package starts from a LiveView goes through here, so a host can carry what the
  # process holds into it: `config :ash_a2ui, :task_wrapper, {Module, :function}` (or a 1-arity
  # function) is called with the task's function, in the process that starts the task, and
  # returns the function to run. Without it the task runs as it is — and an OpenTelemetry
  # context, a correlation id or a logger's metadata does not cross into it.

  @spec bind((-> result)) :: (-> result) when result: term()
  def bind(fun) do
    case ScopedEnv.get_env(:ash_a2ui, :task_wrapper) do
      nil -> fun
      {module, function} -> apply(module, function, [fun])
      wrapper when is_function(wrapper, 1) -> wrapper.(fun)
    end
  end
end
