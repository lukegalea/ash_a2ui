defmodule AshA2ui.Test.ManifestNote do
  @moduledoc """
  Fixture for `AshA2ui.Manifest`'s forms, search and primary action: a
  create and an edit form over every input widget (a text field, a choice
  picker, a check box and a date input), a table searched by title, and a
  primary action whose label follows the note's stage.
  """

  use Ash.Resource,
    domain: AshA2ui.Test.ManifestDomain,
    data_layer: Ash.DataLayer.Ets,
    extensions: [AshA2ui]

  ets do
    private? true
  end

  attributes do
    uuid_primary_key :id

    attribute :title, :string, public?: true, allow_nil?: false

    attribute :kind, :atom,
      public?: true,
      constraints: [one_of: [:idea, :task]],
      default: :idea

    attribute :pinned, :boolean, public?: true, default: false
    attribute :due_on, :date, public?: true

    attribute :stage, :atom,
      public?: true,
      constraints: [one_of: [:draft, :done]],
      default: :draft
  end

  actions do
    defaults [:read, :destroy]

    create :create do
      primary? true
      accept [:title, :kind, :pinned, :due_on]
    end

    update :update do
      primary? true
      accept [:title, :kind, :pinned, :due_on]
    end
  end

  a2ui do
    surface_id "manifest_notes"

    query :notes_query do
      search_fields [:title]
    end

    component :table do
      fields [:title, :kind, :stage]
      query :notes_query

      primary_action do
        label_from :stage
        labels draft: "Finish"
      end
    end

    component :form do
      fields [:title, :kind, :pinned, :due_on]
    end

    field :title do
      label "Note"
    end
  end
end
