defmodule AshA2ui.Test.ValueReceiptSource do
  @moduledoc false

  # A source whose answer the test chooses, through the actor: a function of
  # the two arguments. Without one, a receipt of two steps.
  @behaviour AshA2ui.Receipt.Source

  @impl true
  def explain(address, opts) do
    case opts[:actor] do
      %{explain: answer} -> answer.(address, opts)
      _no_answer -> {:ok, receipt(address)}
    end
  end

  def receipt(address, more \\ %{}) do
    Map.merge(
      %{
        address: address,
        subject_label: "Score of " <> address,
        cut?: false,
        bounds: %{max_depth: 8, max_steps: 50, depth: 1, step_count: 2},
        steps: [
          %{
            id: "1",
            what: "Score",
            value: {:value, 72},
            mark: :admitted,
            at: ~U[2026-01-02 03:04:05.000006Z],
            by: "Ana"
          },
          %{
            id: "2",
            relation: "Derived from",
            what: "Income",
            value: {:value, "48,000"},
            mark: :proposed
          }
        ]
      },
      more
    )
  end
end

defmodule AshA2ui.Test.ValueReceiptCase do
  @moduledoc false

  use Ash.Resource, domain: AshA2ui.Test.Domain, data_layer: Ash.DataLayer.Ets

  ets do
    private? true
  end

  attributes do
    uuid_primary_key :id
    attribute :name, :string, public?: true
    attribute :score, :integer, public?: true
    attribute :status, :string, public?: true
    attribute :score_receipt, :string, public?: true, constraints: [trim?: false]
  end

  actions do
    defaults [:read, create: :*]
  end

  calculations do
    calculate :case_receipt, :string, expr("case/" <> name), public?: true
  end
end

# A receipt in the layout's column: a field of a card and of a table, and the
# table's rows.
defmodule AshA2ui.Test.ValueReceiptUI do
  @moduledoc false

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.ValueReceiptCase
    surface_id "receipt_cases"

    context :case do
      resource AshA2ui.Test.ValueReceiptCase
      option_label :name
      picker false
    end

    context :receipt do
      resource AshA2ui.Receipt.Address
      picker false
    end

    field :score do
      label "Risk score"
      receipt true
    end

    component :table, :cases do
      fields [:name, :score, :status]
      select_context :case

      row_layout do
        title :name
        badge :status
        meta [:score]
        receipt {:calc, :case_receipt}
      end
    end

    component :detail, :case do
      context :case
      fields [:name, :score]
    end

    component :receipt, :why do
      label "Where this came from"
      context :receipt
      source AshA2ui.Test.ValueReceiptSource
    end

    layout :work do
      column :cases do
        components [:cases, :case]
        expanded true
      end

      column :receipt do
        components [:why]
      end
    end
  end
end

# No layout: the receipt opens over the page. A plain table.
defmodule AshA2ui.Test.ValueReceiptDrawerUI do
  @moduledoc false

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.ValueReceiptCase
    surface_id "receipt_drawer"

    context :receipt do
      resource AshA2ui.Receipt.Address
      picker false
    end

    field :score do
      receipt true
    end

    component :table do
      fields [:name, :score]
    end

    component :receipt do
      context :receipt
      source AshA2ui.Test.ValueReceiptSource
    end
  end
end

if Code.ensure_loaded?(Phoenix.LiveView) do
  defmodule AshA2ui.Test.ValueReceiptLive do
    @moduledoc false
    use AshA2ui.LiveRenderer, ui: AshA2ui.Test.ValueReceiptDrawerUI, deep_link: true
  end
end
