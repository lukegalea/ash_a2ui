defmodule AshA2ui.LayoutTest do
  @moduledoc """
  The `layout` entity's verifier rules: each rule with one failing surface
  (a compile-time error naming the rule) and the passing shape
  (`AshA2ui.Test.WorkSurfaceUI`, covered by the encoder and manifest
  tests).
  """

  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  test "the fixture surface declares a sound three-column layout" do
    layout = AshA2ui.Layout.layout(AshA2ui.Test.WorkSurfaceUI)

    assert %AshA2ui.Layout{} = layout
    assert layout.name == :review
    assert Enum.map(layout.columns, & &1.name) == [:queue, :record, :evidence]
    assert Enum.count(layout.columns, & &1.expanded) == 1
    assert AshA2ui.Layout.expanded_column(layout).name == :record
    assert AshA2ui.Layout.activate_context(layout) == :word_ctx
    assert AshA2ui.Layout.column_id(layout, hd(layout.columns)) == "layout_review_queue"
  end

  test "a static page (no Spark module) has no layout" do
    assert AshA2ui.Layout.layout(String) == nil
  end

  test "two layouts do not compile" do
    result =
      capture_io(:stderr, fn ->
        defmodule LayoutTwoLayouts do
          @moduledoc false
          use AshA2ui.Standalone

          a2ui do
            for_resource AshA2ui.Test.BucketWord

            context :word_ctx do
              resource AshA2ui.Test.BucketWord
              option_label :word
            end

            component :table do
              fields [:word]
            end

            component :detail, :pair do
              context :word_ctx
              fields [:word]
            end

            layout :first do
              column :queue, components: [:table]
              column :record, expanded: true, components: [:pair]
            end

            layout :second do
              column :queue, components: [:table]
              column :record, expanded: true, components: [:pair]
            end
          end
        end
      end)

    assert result =~ "at most one layout"
  end

  test "one column does not compile" do
    result =
      capture_io(:stderr, fn ->
        defmodule LayoutOneColumn do
          @moduledoc false
          use AshA2ui.Standalone

          a2ui do
            for_resource AshA2ui.Test.BucketWord

            context :word_ctx do
              resource AshA2ui.Test.BucketWord
              option_label :word
            end

            component :detail, :pair do
              context :word_ctx
              fields [:word]
            end

            layout :review do
              column :record, weight: 2, expanded: true, components: [:pair]
            end
          end
        end
      end)

    assert result =~ "two or three columns"
  end

  test "no expanded column does not compile" do
    result =
      capture_io(:stderr, fn ->
        defmodule LayoutNoExpanded do
          @moduledoc false
          use AshA2ui.Standalone

          a2ui do
            for_resource AshA2ui.Test.BucketWord

            context :word_ctx do
              resource AshA2ui.Test.BucketWord
              option_label :word
            end

            component :table do
              fields [:word]
            end

            component :detail, :pair do
              context :word_ctx
              fields [:word]
            end

            layout :review do
              column :queue, weight: 1, components: [:table]
              column :record, weight: 2, components: [:pair]
            end
          end
        end
      end)

    assert result =~ "exactly one column must set `expanded: true`"
  end

  test "two expanded columns do not compile" do
    result =
      capture_io(:stderr, fn ->
        defmodule LayoutTwoExpanded do
          @moduledoc false
          use AshA2ui.Standalone

          a2ui do
            for_resource AshA2ui.Test.BucketWord

            context :word_ctx do
              resource AshA2ui.Test.BucketWord
              option_label :word
            end

            component :table do
              fields [:word]
            end

            component :detail, :pair do
              context :word_ctx
              fields [:word]
            end

            component :detail, :evidence do
              context :word_ctx
              fields [:state]
            end

            layout :review do
              column :queue, weight: 1, components: [:table]
              column :record, weight: 2, expanded: true, components: [:pair]
              column :evidence, weight: 1, expanded: true, components: [:evidence]
            end
          end
        end
      end)

    assert result =~ "exactly one column must set `expanded: true`"
  end

  test "duplicate column names do not compile" do
    result =
      capture_io(:stderr, fn ->
        defmodule LayoutDuplicateNames do
          @moduledoc false
          use AshA2ui.Standalone

          a2ui do
            for_resource AshA2ui.Test.BucketWord

            context :word_ctx do
              resource AshA2ui.Test.BucketWord
              option_label :word
            end

            component :table do
              fields [:word]
            end

            component :detail, :pair do
              context :word_ctx
              fields [:word]
            end

            layout :review do
              column :queue, weight: 1, components: [:table]
              column :queue, weight: 2, expanded: true, components: [:pair]
            end
          end
        end
      end)

    assert result =~ "column names must be unique"
  end

  test "an unknown component does not compile" do
    result =
      capture_io(:stderr, fn ->
        defmodule LayoutUnknownComponent do
          @moduledoc false
          use AshA2ui.Standalone

          a2ui do
            for_resource AshA2ui.Test.BucketWord

            context :word_ctx do
              resource AshA2ui.Test.BucketWord
              option_label :word
            end

            component :table do
              fields [:word]
            end

            component :detail, :pair do
              context :word_ctx
              fields [:word]
            end

            layout :review do
              column :queue, weight: 1, components: [:table]
              column :record, weight: 2, expanded: true, components: [:nowhere]
            end
          end
        end
      end)

    assert result =~
             "is not a declared :table, :detail, :report, :chart, :tape, :receipt, :log_tail, :tree, :diff or :graph component"
  end

  test "a component in two columns does not compile" do
    result =
      capture_io(:stderr, fn ->
        defmodule LayoutSharedComponent do
          @moduledoc false
          use AshA2ui.Standalone

          a2ui do
            for_resource AshA2ui.Test.BucketWord

            context :word_ctx do
              resource AshA2ui.Test.BucketWord
              option_label :word
            end

            component :table do
              fields [:word]
            end

            component :detail, :pair do
              context :word_ctx
              fields [:word]
            end

            layout :review do
              column :queue, weight: 1, components: [:table]
              column :record, weight: 2, expanded: true, components: [:table]
            end
          end
        end
      end)

    assert result =~ "already placed in another column"
  end

  test "an undeclared context does not compile" do
    result =
      capture_io(:stderr, fn ->
        defmodule LayoutUnknownContext do
          @moduledoc false
          use AshA2ui.Standalone

          a2ui do
            for_resource AshA2ui.Test.BucketWord

            context :word_ctx do
              resource AshA2ui.Test.BucketWord
              option_label :word
            end

            component :table do
              fields [:word]
            end

            component :detail, :pair do
              context :word_ctx
              fields [:word]
            end

            layout :review do
              column :queue, weight: 1, components: [:table], contexts: [:nowhere]
              column :record, weight: 2, expanded: true, components: [:pair]
            end
          end
        end
      end)

    assert result =~ "is not a declared context"
  end

  test "one context in two columns does not compile" do
    result =
      capture_io(:stderr, fn ->
        defmodule LayoutSharedContext do
          @moduledoc false
          use AshA2ui.Standalone

          a2ui do
            for_resource AshA2ui.Test.BucketWord

            context :word_ctx do
              resource AshA2ui.Test.BucketWord
              option_label :word
            end

            component :table do
              fields [:word]
            end

            component :detail, :pair do
              context :word_ctx
              fields [:word]
            end

            layout :review do
              column :queue, weight: 1, components: [:table], contexts: [:word_ctx]

              column :record,
                weight: 2,
                expanded: true,
                components: [:pair],
                contexts: [:word_ctx]
            end
          end
        end
      end)

    assert result =~ "already placed in another column"
  end

  test "a retained inspector names exactly one context" do
    result =
      capture_io(:stderr, fn ->
        defmodule LayoutInspectorNoContext do
          @moduledoc false
          use AshA2ui.Standalone

          a2ui do
            for_resource AshA2ui.Test.BucketWord

            context :word_ctx do
              resource AshA2ui.Test.BucketWord
              option_label :word
            end

            component :table do
              fields [:word]
            end

            component :detail, :pair do
              context :word_ctx
              fields [:word]
            end

            layout :review do
              column :queue, weight: 1, expanded: true, components: [:table]
              column :record, weight: 2, preset: :retained_inspector, components: [:pair]
            end
          end
        end
      end)

    assert result =~ "a preset :retained_inspector column names exactly one context"
  end

  test "a retained inspector cannot collapse" do
    result =
      capture_io(:stderr, fn ->
        defmodule LayoutInspectorCollapse do
          @moduledoc false
          use AshA2ui.Standalone

          a2ui do
            for_resource AshA2ui.Test.BucketWord

            context :word_ctx do
              resource AshA2ui.Test.BucketWord
              option_label :word
            end

            component :table do
              fields [:word]
            end

            component :detail, :pair do
              context :word_ctx
              fields [:word]
            end

            layout :review do
              column :queue, weight: 1, expanded: true, components: [:table]

              column :record,
                weight: 2,
                collapse: true,
                preset: :retained_inspector,
                components: [:pair],
                contexts: [:word_ctx]
            end
          end
        end
      end)

    assert result =~ "a preset :retained_inspector column cannot collapse"
  end

  test "a layout has one retained inspector at most" do
    result =
      capture_io(:stderr, fn ->
        defmodule LayoutTwoInspectors do
          @moduledoc false
          use AshA2ui.Standalone

          a2ui do
            for_resource AshA2ui.Test.BucketWord

            context :word_ctx do
              resource AshA2ui.Test.BucketWord
              option_label :word
            end

            component :table do
              fields [:word]
            end

            component :detail, :pair do
              context :word_ctx
              fields [:word]
            end

            layout :review do
              column :queue,
                weight: 1,
                expanded: true,
                preset: :retained_inspector,
                components: [:table],
                contexts: [:word_ctx]

              column :record,
                weight: 2,
                preset: :retained_inspector,
                components: [:pair],
                contexts: [:word_ctx]
            end
          end
        end
      end)

    assert result =~ "the layout already has a preset :retained_inspector column"
  end

  test "an expanded collapsing column does not compile" do
    result =
      capture_io(:stderr, fn ->
        defmodule LayoutExpandedCollapse do
          @moduledoc false
          use AshA2ui.Standalone

          a2ui do
            for_resource AshA2ui.Test.BucketWord

            context :word_ctx do
              resource AshA2ui.Test.BucketWord
              option_label :word
            end

            component :table do
              fields [:word]
            end

            component :detail, :pair do
              context :word_ctx
              fields [:word]
            end

            layout :review do
              column :queue, weight: 1, components: [:table]
              column :record, weight: 2, expanded: true, collapse: true, components: [:pair]
            end
          end
        end
      end)

    assert result =~ "the expanded column cannot collapse"
  end

  test "four columns do not compile" do
    result =
      capture_io(:stderr, fn ->
        defmodule LayoutFourColumns do
          @moduledoc false
          use AshA2ui.Standalone

          a2ui do
            for_resource AshA2ui.Test.BucketWord

            context :word_ctx do
              resource AshA2ui.Test.BucketWord
              option_label :word
            end

            component :table do
              fields [:word]
            end

            component :detail, :pair do
              context :word_ctx
              fields [:word]
            end

            component :detail, :evidence do
              context :word_ctx
              fields [:state]
            end

            layout :review do
              column :a, components: [:table]
              column :b, expanded: true, components: [:pair]
              column :c, components: [:evidence]
              column :d, components: [:table]
            end
          end
        end
      end)

    assert result =~ "two or three columns"
  end

  test "a layout beside a document pane does not compile" do
    result =
      capture_io(:stderr, fn ->
        defmodule LayoutPaneAndLayout do
          @moduledoc false
          use AshA2ui.Standalone

          a2ui do
            for_resource AshA2ui.Test.BucketWord

            context :word_ctx do
              resource AshA2ui.Test.BucketWord
              option_label :word
            end

            component :detail, :pair do
              context :word_ctx
              fields [:word]
            end

            document_pane :document do
              context :word_ctx
              source :word
            end

            layout :review do
              column :queue, components: [:pair]
              column :record, expanded: true, components: [:pair]
            end
          end
        end
      end)

    assert result =~ "either a layout or a document_pane"
  end
end
