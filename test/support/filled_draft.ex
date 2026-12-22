defmodule AshA2ui.Test.FilledDraft.Domain do
  @moduledoc false

  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource AshA2ui.Test.FilledDraft
  end
end

defmodule AshA2ui.Test.FilledDraft do
  @moduledoc """
  A draft whose document a document pane draws (catalog 3.93): one whose
  values were just filled into its document (`filled`) opens the pane by
  default (`shown_when :filled`), any other keeps it closed.

  A *shared* (public ETS) table: the LiveView and its tasks read it, which a
  `private?: true` table (scoped to the creating process) cannot serve.
  Tests create their own drafts and read them by id.
  """

  use Ash.Resource,
    domain: AshA2ui.Test.FilledDraft.Domain,
    data_layer: Ash.DataLayer.Ets

  ets do
    private? false
  end

  attributes do
    uuid_primary_key :id

    attribute :title, :string, public?: true, allow_nil?: false
    attribute :filled, :boolean, public?: true, allow_nil?: false, default: false
  end

  actions do
    defaults [:read, :destroy, create: :*, update: :*]
  end

  calculations do
    calculate :document,
              :map,
              fn records, _context ->
                Enum.map(records, &%{url: "/drafts/#{&1.id}/file", name: "draft.pdf"})
              end do
      public? true
    end
  end
end
