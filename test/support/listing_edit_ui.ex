defmodule AshA2ui.Test.ListingEditUI do
  @moduledoc """
  Standalone UI fixture for a detail card whose records save through
  different update actions (`update_action_when`): a listing written here
  saves through `:correct` while it is correctable, an imported one through
  `:edit`, which leaves its summary read-only.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Listing
    surface_id "listing_edit"

    context :listing do
      resource AshA2ui.Test.Listing
      option_label :title
      picker false
    end

    component :detail, :facts do
      context :listing
      fields [:title, :price, :summary]

      editable do
        fields [:title, :price, :summary]
        update_action :correct
        visible :correctable
        update_action_when(import_editable: :edit)
      end
    end

    save_bar do
      context :listing
    end
  end
end
