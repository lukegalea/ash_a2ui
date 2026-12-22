defmodule AshA2ui.SerialFilesGuardTest do
  # The checks are ScopedEnv.Guard.Case's (plain file reads, no database). Every list only
  # shrinks: make a file async, or move its write to ScopedEnv.Test, then delete its line.
  use ScopedEnv.Guard.Case,
    # Serial test files when the guard went in.
    serial_seed: ~w(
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
    ),
    # Writing helpers an async file may call, and why that is safe.
    helper_write_allow: %{
      {AshA2ui.Test.SchemaHelper, :assert_valid_agent_message} =>
        "memoises the parsed schema in :persistent_term: the same value for every test",
      {AshA2ui.Test.SchemaHelper, :assert_valid_agent_messages} =>
        "memoises the parsed schema in :persistent_term: the same value for every test",
      {AshA2ui.Test.SchemaHelper, :assert_valid_catalog} =>
        "memoises the parsed schema in :persistent_term: the same value for every test",
      {AshA2ui.Test.SchemaHelper, :assert_valid_renderer_message} =>
        "memoises the parsed schema in :persistent_term: the same value for every test",
      {AshA2ui.Test.SchemaHelper, :spec_schema} =>
        "memoises the parsed schema in :persistent_term: the same value for every test",
      {AshA2ui.Test.SchemaHelper, :validate_agent_message} =>
        "memoises the parsed schema in :persistent_term: the same value for every test",
      {AshA2ui.Test.SchemaHelper, :validate_catalog} =>
        "memoises the parsed schema in :persistent_term: the same value for every test",
      {AshA2ui.Test.SchemaHelper, :validate_renderer_message} =>
        "memoises the parsed schema in :persistent_term: the same value for every test"
    }
end
