defmodule AshA2ui.Test.Warnings do
  @moduledoc """
  The warnings and compile errors that compiling a fixture gives, read from this
  process only, so a test that asserts on them can run async.

  `capture_io(:stderr, fun)` reads a node-wide device: under `async: true` it
  also holds what every other test wrote meanwhile, which can fool both
  `assert out =~ ...` and `refute out =~ ...`. `Code.with_diagnostics/1`
  collects the diagnostics of this process's compilation instead, Spark's
  verifier output included (it reaches the compiler as `IO.warn/2`).

  `capture/1` returns them as one string, each message on its own line. A fixture
  that rescues its own compile error can report it with
  `IO.warn(Exception.message(error), [])`, which is a diagnostic too. The
  compiler also echoes what it collects to stderr; that echo is swallowed and
  never read.

  The compiler's "redefining module" warning is left out: it says only that the
  same fixture was compiled before in this VM, which `mix test
  --repeat-until-failure` does on every run after the first.
  """

  import ExUnit.CaptureIO, only: [with_io: 2]

  @spec capture((-> term)) :: String.t()
  def capture(fun) when is_function(fun, 0) do
    {_, diagnostics} = Code.with_diagnostics(fn -> with_io(:stderr, fun) end)

    diagnostics
    |> Enum.reject(&String.starts_with?(&1.message, "redefining module "))
    |> Enum.map_join("\n", & &1.message)
  end
end
