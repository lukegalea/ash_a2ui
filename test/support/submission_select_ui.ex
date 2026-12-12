defmodule AshA2ui.Test.SubmissionSelectUI do
  @moduledoc """
  Standalone UI fixture for a primary action with an icon (admin catalog
  3.35): each submission's "Select" button with a trailing chevron.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Submission
    surface_id "submission_select"

    component :table do
      fields [:title, :state]
      read_action :read

      primary_action do
        label "Select"
        icon :chevron_right
        icon_position :trailing
      end
    end

    component :form do
      fields [:title, :state]
      create_action :create
      update_action :update
    end
  end
end

defmodule AshA2ui.Test.SubmissionLeadingIconUI do
  @moduledoc """
  Standalone UI fixture for a primary action with an icon and no declared
  position (admin catalog 3.35): the icon leads.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Submission
    surface_id "submission_leading_icon"

    component :table do
      fields [:title, :state]
      read_action :read

      primary_action do
        icon :check
      end
    end

    component :form do
      fields [:title, :state]
      create_action :create
      update_action :update
    end
  end
end

defmodule AshA2ui.Test.SubmissionRowIconUI do
  @moduledoc """
  Standalone UI fixture for a primary action icon per row (admin catalog
  3.46): a trailing chevron by default, a check on submitted rows and no
  icon on approved ones.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Submission
    surface_id "submission_row_icon"

    component :table do
      fields [:title, :state]
      read_action :read

      primary_action do
        label_from :state
        labels submitted: "Selected"
        icon :chevron_right
        icons submitted: :check, approved: nil
        icon_position :trailing
      end
    end

    component :form do
      fields [:title, :state]
      create_action :create
      update_action :update
    end
  end
end
