defmodule AshA2ui.TaskWrapperProbe do
  @moduledoc """
  A `config :ash_a2ui, :task_wrapper` given as `{module, function}`: tells the test it ran.
  """

  def wrap(fun) do
    send(Application.fetch_env!(:ash_a2ui, :probe_pid), {:wrapped, :mfa})
    fn -> fun.() end
  end
end
