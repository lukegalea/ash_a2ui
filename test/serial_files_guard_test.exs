defmodule AshA2ui.SerialFilesGuardTest do
  @moduledoc """
  Stops new serial tests and node-global writes in async tests. A test file that is not
  `async: true` runs alone. The files serial today are the seed list below; it only shrinks. A new
  serial file must say, in a comment within 4 lines above `async: false`, which global resource
  forces it. The checks are `ScopedEnv.Guard`'s. Plain file reads, no database.
  """

  use ExUnit.Case, async: true

  @this_file "test/serial_files_guard_test.exs"

  # Serial test files today. Make one async, then delete its line.
  @serial_seed ~w(
    test/actor_picker_live_test.exs
    test/actor_test.exs
    test/ash_a2ui/act_generic_action_test.exs
    test/ash_a2ui/board/board_counts_test.exs
    test/ash_a2ui/board/board_sections_test.exs
    test/ash_a2ui/board/board_swimlanes_test.exs
    test/ash_a2ui/bulk/bulk_action_handler_test.exs
    test/ash_a2ui/bulk/bulk_encoder_test.exs
    test/ash_a2ui/bulk/bulk_security_test.exs
    test/ash_a2ui/bulk/grouped_bulk_test.exs
    test/ash_a2ui/canvas/object_resolver_security_test.exs
    test/ash_a2ui/canvas/progressive_disclosure_test.exs
    test/ash_a2ui/claims_test.exs
    test/ash_a2ui/context_form_test.exs
    test/ash_a2ui/diff_test.exs
    test/ash_a2ui/dynamic/host_actions_test.exs
    test/ash_a2ui/dynamic/page_header_test.exs
    test/ash_a2ui/dynamic/recipes_test.exs
    test/ash_a2ui/dynamic/vocabulary_test.exs
    test/ash_a2ui/editable_document/editable_document_test.exs
    test/ash_a2ui/effects_test.exs
    test/ash_a2ui/empty_reason_test.exs
    test/ash_a2ui/evidence_test.exs
    test/ash_a2ui/gauge_test.exs
    test/ash_a2ui/graph_test.exs
    test/ash_a2ui/host_words_test.exs
    test/ash_a2ui/l10n/assembly_test.exs
    test/ash_a2ui/l10n/golden_test.exs
    test/ash_a2ui/mark_test.exs
    test/ash_a2ui/measure_reason_test.exs
    test/ash_a2ui/meter_test.exs
    test/ash_a2ui/read_errors_test.exs
    test/ash_a2ui/recalculate_test.exs
    test/ash_a2ui/receipt_test.exs
    test/ash_a2ui/record_name_test.exs
    test/ash_a2ui/record_page_test.exs
    test/ash_a2ui/refresh_test.exs
    test/ash_a2ui/refusal_test.exs
    test/ash_a2ui/row_opens_test.exs
    test/ash_a2ui/sign_test.exs
    test/ash_a2ui/table_displays/marked_matrix_test.exs
    test/ash_a2ui/table_displays/signed_matrix_test.exs
    test/ash_a2ui/tape_test.exs
    test/ash_a2ui/tree_test.exs
    test/ash_a2ui/upload_test.exs
    test/ash_a2ui/world_links_test.exs
    test/ash_a2ui/world_places_test.exs
    test/ash_a2ui/world_refusals_test.exs
    test/ash_a2ui/world_test.exs
    test/composer_live_test.exs
    test/context_record_test.exs
    test/diff_live_test.exs
    test/dynamic_related_links_test.exs
    test/graph_live_test.exs
    test/links_test.exs
    test/live/refresh_test.exs
    test/live/refusals_and_effects_test.exs
    test/live/responsiveness_test.exs
    test/live/shell_test.exs
    test/live_renderer_report_deep_link_test.exs
    test/live_renderer_test.exs
    test/log_tail_live_test.exs
    test/mix/tasks/ash_a2ui_gettext_test.exs
    test/query_dsl_test.exs
    test/read_errors_live_test.exs
    test/related_tables_test.exs
    test/time_travel_live_test.exs
    test/time_travel_test.exs
    test/tree_live_test.exs
    test/world_live_test.exs
    test/world_plug_test.exs
  )

  defp async?(path), do: path |> File.read!() |> ScopedEnv.Guard.async?()

  defp test_files do
    for path <- Path.wildcard("test/**/*_test.exs"), path != @this_file, do: path
  end

  defp serial_files, do: Enum.reject(test_files(), &async?/1)

  test "a serial test file is on the seed list or names the global resource that forces it" do
    undocumented =
      serial_files()
      |> ScopedEnv.Guard.undocumented_serial()
      |> Enum.map(&(&1 |> String.split(":", parts: 2) |> hd()))

    offences =
      for path <- serial_files(),
          path not in @serial_seed,
          not (File.read!(path) =~ "async: false" and path not in undocumented) do
        "#{path}: not `async: true`. Make it async, or write `async: false` with a comment " <>
          "within 4 lines above it naming the global resource"
      end

    assert offences == []
  end

  test "every serial seed entry is still a serial test file, so the list only shrinks" do
    offences =
      for path <- @serial_seed,
          reason = stale(path),
          do: "#{path}: #{reason}; delete it from the seed list"

    assert offences == []
  end

  test "an async test file writes no node-global state" do
    assert ScopedEnv.Guard.global_writes(test_files()) == []
  end

  defp stale(path) do
    cond do
      not File.exists?(path) -> "gone"
      async?(path) -> "now async"
      true -> nil
    end
  end
end
