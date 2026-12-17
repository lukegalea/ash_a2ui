defmodule AshA2ui.Test.InspectSurfaceUI do
  @moduledoc """
  Fixture surface for a `retained_inspector` column (admin catalog 3.86):
  a queue table beside a detail whose column keeps its children mounted
  while the record it will show is read.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.BucketWord
    surface_id "inspect_surface"

    context :word_ctx do
      resource AshA2ui.Test.BucketWord
      option_label :word
      option_search [:word]
    end

    component :table do
      fields [:word, :state]
      read_action :read
      select_context :word_ctx
    end

    component :detail, :pair do
      context :word_ctx
      fields [:word]
    end

    layout :inspect do
      column :queue, weight: 1, expanded: true, components: [:table], contexts: [:word_ctx]

      column :record,
        weight: 2,
        preset: :retained_inspector,
        components: [:pair],
        contexts: [:word_ctx]
    end
  end
end
