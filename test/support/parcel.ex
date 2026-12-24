defmodule AshA2ui.Test.ReleaseReasons do
  @moduledoc """
  Fixture calculation: what speaks against releasing a parcel. `says` picks what it
  returns, the answers that are not a list of words included.
  """

  use Ash.Resource.Calculation

  @impl true
  def load(_query, _opts, _context), do: [:says]

  # The fee is read as the reader, so that a reason that names it can be withheld.
  @impl true
  def calculate(parcels, _opts, context) do
    for parcel <- parcels, do: parcel |> read_fee(context) |> reasons()
  end

  defp read_fee(%{says: :fee} = parcel, context) do
    Ash.get!(AshA2ui.Test.Parcel, parcel.id, actor: context.actor, authorize?: context.authorize?)
  end

  # What an action knows from its context, as it does of its world.
  defp read_fee(%{says: :depot} = parcel, context) do
    if context.source_context[:depot] == "open", do: %{parcel | says: :clear}, else: parcel
  end

  defp read_fee(parcel, _context), do: parcel

  defp reasons(%{says: :clear}), do: []

  defp reasons(%{says: :blocked}),
    do: ["The fee is not paid.", "The delivery is not confirmed."]

  defp reasons(%{says: :fee, fee: %Ash.ForbiddenField{}}), do: [:withheld]
  defp reasons(%{says: :fee, fee: fee}), do: ["A fee of #{fee} is open."]
  defp reasons(%{says: :depot}), do: ["The depot is closed."]
  defp reasons(%{says: :malformed}), do: ["The fee is not paid.", "  ", 7]
  defp reasons(%{says: :no_list}), do: %{}
  defp reasons(%{says: :fails}), do: raise("the depot does not answer")
  defp reasons(_not_said), do: nil
end

defmodule AshA2ui.Test.ScrapReasons do
  @moduledoc "Fixture calculation: reasons computed from a field that a policy can hide."

  use Ash.Resource.Calculation

  @impl true
  def load(_query, _opts, _context), do: [:fee]

  @impl true
  def calculate(parcels, _opts, _context) do
    for %{fee: fee} <- parcels, do: if(fee, do: ["A fee of #{fee} is open."], else: [])
  end
end

defmodule AshA2ui.Test.Parcel do
  @moduledoc """
  Fixture: a parcel that is released when nothing speaks against it
  (`AshA2ui.Refusal`). Only a manager sees its `fee`, and the reasons of its recall.
  """

  use Ash.Resource,
    domain: AshA2ui.Test.Domain,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer]

  ets do
    private? false
  end

  attributes do
    uuid_primary_key :id
    attribute :name, :string, public?: true
    attribute :says, :atom, public?: true
    attribute :fee, :integer, public?: true
    attribute :released, :boolean, public?: true, default: false
  end

  actions do
    defaults [:read, :destroy, create: :*, update: :*]

    update :release do
      accept []
      validate {AshA2ui.Refusal, reasons: :release_reasons}
      change set_attribute(:released, true)
    end

    update :recall do
      accept []
      validate {AshA2ui.Refusal, reasons: :recall_reasons}
      change set_attribute(:released, false)
    end

    update :rename do
      accept [:name]
    end

    update :seal do
      accept []
      validate {AshA2ui.Refusal, reasons: :seal_reasons}
    end
  end

  calculations do
    # Hidden from a clerk, and not read unless it is asked for, as an attribute is.
    calculate :stamp, :string, expr(name), public?: true

    calculate :seal_reasons,
              {:array, :string},
              expr(if is_nil(stamp), do: ["No stamp."], else: [])

    calculate :release_effects, {:array, :term}, AshA2ui.Test.ReleaseEffects, public?: true

    calculate :recall_effects,
              {:array, :string},
              expr(if is_nil(stamp), do: [], else: ["The stamp is void."])

    calculate :scrap_reasons, {:array, :term}, AshA2ui.Test.ScrapReasons, public?: true
    calculate :release_reasons, {:array, :term}, AshA2ui.Test.ReleaseReasons, public?: true
    calculate :recall_reasons, {:array, :term}, AshA2ui.Test.ReleaseReasons, public?: true
    calculate :held, :boolean, expr(not released), public?: true
  end

  validations do
    validate {AshA2ui.Refusal, reasons: :scrap_reasons}, on: [:destroy]
  end

  policies do
    policy action(:release) do
      forbid_if actor_attribute_equals(:role, :visitor)
      authorize_if always()
    end

    policy always() do
      authorize_if always()
    end
  end

  field_policies do
    field_policy [:fee, :recall_reasons, :stamp] do
      authorize_if actor_attribute_equals(:role, :manager)
    end

    field_policy :* do
      authorize_if always()
    end
  end
end

defmodule AshA2ui.Test.ReleaseEffects do
  @moduledoc "Fixture: what a release does, by the parcel's name."

  use Ash.Resource.Calculation

  @impl true
  def load(_query, _opts, _context), do: [:name]

  @impl true
  def calculate(parcels, _opts, context) do
    case Enum.map(parcels, &effects(&1.name, context)) do
      [:error] -> {:error, "the register cannot be reached"}
      effects -> effects
    end
  end

  defp effects("plain", _context), do: ["The carrier is told by mail.", " It cannot be changed. "]
  defp effects("nothing", _context), do: []
  defp effects("missing", _context), do: nil
  defp effects("raises", _context), do: raise("the register cannot be reached")
  defp effects("fails", _context), do: :error

  defp effects("partly", _context),
    do: ["The carrier is told by mail.", :withheld, :withheld, "", 7]

  defp effects("reader", %{actor: actor}), do: ["#{actor.id} signs it."]
  defp effects(_name, _context), do: ["It leaves the depot."]
end

defmodule AshA2ui.Test.ParcelBox do
  @moduledoc "Fixture: actions with a rule that a surface cannot follow, and one that it can."

  use Ash.Resource, domain: AshA2ui.Test.Domain, data_layer: Ash.DataLayer.Ets

  ets do
    private? true
  end

  attributes do
    uuid_primary_key :id
    attribute :name, :string, public?: true
  end

  relationships do
    belongs_to :parcel, AshA2ui.Test.Parcel, public?: true
  end

  actions do
    defaults [:read, create: :*, update: :*]

    update :fine do
      validate {AshA2ui.Refusal, reasons: :name_reasons}
    end

    update :with_where do
      validate {AshA2ui.Refusal, reasons: :name_reasons} do
        where present(:name)
      end
    end

    update :no_reasons do
      validate {AshA2ui.Refusal, reasons: :nope}
    end

    update :elsewhere do
      validate {AshA2ui.Refusal, reasons: :fee_reasons}
    end
  end

  calculations do
    calculate :name_reasons, {:array, :string}, expr(if is_nil(name), do: ["No name."], else: [])

    calculate :fee_reasons,
              {:array, :string},
              expr(if parcel.fee > 0, do: ["Not paid."], else: [])
  end
end

defmodule AshA2ui.Test.ParcelsUI do
  @moduledoc "Fixture surface: an action that says why it is refused, in a table, a header and a bar."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Parcel
    surface_id "parcels"

    context :parcel do
      resource AshA2ui.Test.Parcel
      option_label :name
      picker false
    end

    page_header do
      context :parcel
      title :name

      header_action :release do
        run :release
        visible :held
        variant :primary
      end

      header_action :touch do
        run :rename
      end
    end

    pinned_acts do
      context :parcel
      label :name

      act :release do
        run :release
      end

      act :recall do
        run :recall
      end
    end

    component :table do
      fields [:name, :released]
      row_actions [:release, :recall, :rename, :seal, :destroy]
    end

    component :detail, :facts do
      context :parcel
      fields [:name]
    end

    action :release do
      visible_when held: true
      effects :release_effects
    end

    action :recall do
      effects :recall_effects
    end

    action :destroy do
      effects :release_effects
    end
  end
end

defmodule AshA2ui.Test.KeyedParcelsUI do
  @moduledoc "Fixture surface: acts that have keys, on the rows and in the bar."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Parcel
    surface_id "keyed_parcels"

    context :parcel do
      resource AshA2ui.Test.Parcel
      option_label :name
      picker false
    end

    pinned_acts do
      context :parcel
      label :name

      act :release do
        run :release
        key "v"
      end

      act :page do
        label "Its page"
        href :name
        key "p"
      end
    end

    component :table do
      fields [:name, :released]
      select_context :parcel
      row_actions [:release, :recall, :rename]
    end

    action :release do
      effects :release_effects
    end

    action :recall do
      key "r"
    end

    action :rename do
      key "n"
    end
  end
end

defmodule AshA2ui.Test.LinkedParcelsUI do
  @moduledoc """
  Fixture surface: links that lead to an action (admin catalog 3.102), in the
  header and the bar, beside a link that leads to none.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Parcel
    surface_id "linked_parcels"

    context :parcel do
      resource AshA2ui.Test.Parcel
      option_label :name
      picker false
    end

    page_header do
      context :parcel
      title :name

      header_action :release_page do
        href :name
        leads_to :release
        variant :primary
      end

      header_action :about do
        label "About"
        href :name
      end
    end

    pinned_acts do
      context :parcel
      label :name

      act :release_page do
        href :name
        leads_to :release
      end
    end

    component :table do
      fields [:name]
      row_actions [:release]
    end

    component :detail, :facts do
      context :parcel
      fields [:name]
    end

    action :release do
      visible_when held: true
    end
  end
end

defmodule AshA2ui.Test.LinkOnlyParcelsUI do
  @moduledoc """
  Fixture surface: an action reached only by a link that leads to it (admin catalog
  3.102), whose `action` entity a spec of the surface cannot carry.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Parcel
    surface_id "link_only_parcels"

    context :parcel do
      resource AshA2ui.Test.Parcel
      option_label :name
      picker false
    end

    page_header do
      context :parcel
      title :name

      header_action :recall_page do
        href :name
        leads_to :recall
      end
    end

    component :detail, :facts do
      context :parcel
      fields [:name]
    end

    action :recall do
      visible_when held: false
    end
  end
end
