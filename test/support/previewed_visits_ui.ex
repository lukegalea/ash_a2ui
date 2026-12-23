defmodule AshA2ui.Test.PreviewedVisitsUI do
  @moduledoc """
  Standalone UI fixture for `row_link`: a list of visits whose rows each
  carry a "Preview" link, with an eye icon, to the visit's own page (the
  `page_url` calculation, none once the visit is completed), opened in a
  new tab.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Appointment
    surface_id "previewed_visits"

    component :table do
      fields [:title, :status]

      row_link do
        label "Preview"
        icon :eye
        href :page_url
        new_tab true
      end
    end
  end
end
