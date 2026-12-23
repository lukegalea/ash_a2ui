defmodule AshA2ui.Test.ComposedColumnsUI do
  @moduledoc false
  # A layout, which the composer's form has no rows for.
  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Minimal
    surface_id "composed_columns"

    context :chosen do
      resource AshA2ui.Test.Minimal
    end

    component :table do
      fields [:name]
      select_context :chosen
    end

    component :detail, :record do
      context :chosen
      fields [:name]
    end

    layout :work do
      column :list, components: [:table]
      column :record, components: [:record], expanded: true
    end
  end
end
