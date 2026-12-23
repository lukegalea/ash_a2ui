defmodule AshA2ui.Dynamic.Bounds do
  @moduledoc false
  # How large a spec may be, and what it may hold, before anything of it is read.

  alias AshA2ui.Dynamic.Error

  @max_depth 12
  @max_values 5_000
  @max_bytes 200_000

  def max_depth, do: @max_depth
  def max_values, do: @max_values
  def max_bytes, do: @max_bytes

  @doc """
  `:ok` for a spec that is JSON-shaped and within the bounds. The walk stops at the first
  value that is over one, so a spec that is far too large costs no more than one that is
  just too large.
  """
  @spec check(term) :: :ok | {:error, [Error.t()]}
  def check(spec) do
    walk(spec, "", 1, {0, 0})
    :ok
  catch
    {:refused, path, message} -> {:error, [Error.new(path, message)]}
  end

  defp walk(_value, path, depth, _size) when depth > @max_depth,
    do: refuse(path, "a spec is at most #{@max_depth} levels deep")

  defp walk(map, path, depth, size) when is_map(map) and not is_struct(map) do
    Enum.reduce(map, size, fn {key, value}, size ->
      unless is_binary(key),
        do: refuse(path, "the keys of a spec are strings, got: #{inspect(key)}")

      size = count(key, path, size)
      walk(value, join(path, key), depth + 1, size)
    end)
  end

  defp walk(list, path, depth, size) when is_list(list) do
    if List.improper?(list), do: refuse(path, "is not a JSON value")

    list
    |> Enum.with_index()
    |> Enum.reduce(size, fn {value, index}, size ->
      walk(value, "#{path}[#{index}]", depth + 1, size)
    end)
  end

  defp walk(value, path, _depth, size) when is_binary(value), do: count(value, path, size)

  defp walk(value, path, _depth, {values, bytes})
       when is_number(value) or is_atom(value) or is_struct(value),
       do: within({values + 1, bytes}, path)

  defp walk(_value, path, _depth, _size), do: refuse(path, "is not a JSON value")

  defp count(text, path, {values, bytes}) do
    size = within({values + 1, bytes + byte_size(text)}, path)
    if String.valid?(text), do: size, else: refuse(path, "is not valid UTF-8 text")
  end

  defp within({values, _bytes}, path) when values > @max_values,
    do: refuse(path, "a spec has at most #{@max_values} values")

  defp within({_values, bytes}, path) when bytes > @max_bytes,
    do: refuse(path, "a spec has at most #{@max_bytes} bytes of text")

  defp within(size, _path), do: size

  # A path is words for a person: a key that is itself an essay is not repeated in it.
  defp join("", key), do: String.slice(key, 0, 64)
  defp join(path, key), do: "#{path}.#{String.slice(key, 0, 64)}"

  defp refuse(path, message), do: throw({:refused, path, message})
end
