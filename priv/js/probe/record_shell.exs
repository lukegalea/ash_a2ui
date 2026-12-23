# Records the launcher in each state of a lookup, for Storybook (synthetic data only):
#
#     MIX_ENV=test mix run priv/js/probe/record_shell.exs

Code.require_file("recording.exs", __DIR__)

File.write!(
  Path.join(AshA2ui.Probe.Recording.dir(), "shell.json"),
  AshA2ui.Test.ShellStates.html()
  |> Map.to_list()
  |> Enum.sort()
  |> Jason.OrderedObject.new()
  |> Jason.encode!(pretty: true)
)
