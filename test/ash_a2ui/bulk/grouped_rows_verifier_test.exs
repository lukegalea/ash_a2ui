defmodule AshA2ui.Bulk.GroupedRowsVerifierTest do
  @moduledoc """
  Compile-time rules for a list grouped by its own rows (`from_rows? true`):
  no source, no board, nothing that picks from or relabels an enumeration,
  an attribute to group by, no context scope; `select_context` is allowed.
  Uses the `capture_io(:stderr)` + regex pattern of the other verifier
  suites.
  """

  # Not async: capture_io(:stderr) captures a global device.
  use ExUnit.Case

  import ExUnit.CaptureIO

  defp compile_ui(table_body, extra \\ "") do
    name = "AshA2ui.Bulk.GroupedRowsVerifierTest.Ui#{System.unique_integer([:positive])}"

    capture_io(:stderr, fn ->
      Code.compile_string("""
      defmodule #{name} do
        @moduledoc false
        use AshA2ui.Standalone

        a2ui do
          for_resource AshA2ui.Test.BulkTask

          context :task do
            resource AshA2ui.Test.BulkTask
            picker false
          end

          context :project do
            resource AshA2ui.Test.BulkProject
          end

          component :table, :work do
            fields [:title]
      #{table_body}
          end
      #{extra}
        end
      end
      """)
    end)
  end

  defp grouped(sections_extra, table_extra \\ "") do
    compile_ui("""
    #{table_extra}
    sections do
      scope_by :kind
      from_rows? true
    #{sections_extra}
    end
    """)
  end

  test "accepts a grouped list with select_context and bulk actions" do
    assert grouped("", "select_context :task\nbulk_actions [:approve]") == ""
  end

  test "refuses a source" do
    assert grouped("source AshA2ui.Test.BulkProject") =~
             "from_rows? applies only to sections without a source"
  end

  test "refuses a board" do
    assert grouped("", "display :board\nrow_layout do\n title :title\nend") =~
             "from_rows? groups a list"
  end

  test "refuses options that pick from or relabel an enumeration" do
    assert grouped("values [\"a\"]") =~ "sections option values does not apply with from_rows?"
    assert grouped("labels a: \"A\"") =~ "sections option labels does not apply with from_rows?"
  end

  test "refuses a source's options" do
    assert grouped("label :name") =~ "sections option label requires a source"
  end

  test "groups by an attribute, not a calculation" do
    assert compile_ui("""
           sections do
             scope_by :kind_label
             from_rows? true
           end
           """) =~ "from_rows? groups by an attribute: scope_by :kind_label"
  end

  test "refuses a context scope" do
    assert grouped("", "context_filter project_id: :project") =~
             "may not declare context_filter or require_context"
  end
end
