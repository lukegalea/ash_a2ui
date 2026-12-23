defmodule AshA2ui.Test.WorkSurfaceUI do
  @moduledoc """
  Fixture surface for the `layout` entity (admin catalog 3.13): a review
  work surface — a queue table, two detail cards (one in a declared
  section) and a report — placed side by side in three columns.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.BucketWord
    surface_id "work_surface"

    context :word_ctx do
      resource AshA2ui.Test.BucketWord
      option_label :word
      option_search [:word]
    end

    query :word_q do
      search_fields [:word]
      sortable [:word]
      default_sort word: :asc
      page_size 5
    end

    component :table do
      fields [:word, :state]
      read_action :read
      select_context :word_ctx
      row_actions [:approve]
    end

    component :detail, :pair do
      context :word_ctx
      fields [:word]
    end

    component :detail, :evidence do
      section "Proof"
      context :word_ctx
      fields [:state]
    end

    component :report, :counts do
      action :count_report
      params [:up_to]
      fields [:word, :length]
    end

    layout :review do
      column :queue, weight: 1, min: 280, components: [:table], contexts: [:word_ctx]
      column :record, weight: 2, expanded: true, components: [:pair]
      column :evidence, weight: 1, min: 280, collapse: true, components: [:evidence, :counts]
    end
  end
end
