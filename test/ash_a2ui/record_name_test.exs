defmodule AshA2ui.RecordNameTest.Domain do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource AshA2ui.RecordNameTest.Permit
  end
end

defmodule AshA2ui.RecordNameTest.Line do
  @moduledoc "What a permit is called. It tells the test that it was worked out, and as whom."
  use Ash.Resource.Calculation

  @impl true
  def load(_query, _opts, _context), do: [:code, :holder]

  @impl true
  def calculate(permits, _opts, context) do
    send(AshA2ui.RecordNameTest, {:named, length(permits), context.actor, context.tenant})
    Enum.map(permits, &(&1.holder && "#{&1.holder}, #{&1.code}"))
  end
end

defmodule AshA2ui.RecordNameTest.Permit do
  @moduledoc false
  use Ash.Resource,
    domain: AshA2ui.RecordNameTest.Domain,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer]

  ets do
    private? true
  end

  attributes do
    uuid_primary_key :id
    attribute :code, :string, public?: true
    attribute :holder, :string, public?: true
    attribute :hidden, :string
  end

  calculations do
    calculate :line, :string, AshA2ui.RecordNameTest.Line, public?: true

    # A name that a resource makes of the id where it has no better one.
    calculate :code_or_id, :string, expr(code || type(id, :string)), public?: true
  end

  actions do
    defaults [:read, create: :*, update: :*]
  end

  policies do
    policy always() do
      authorize_if always()
    end
  end

  field_policies do
    field_policy [:line, :code, :code_or_id] do
      authorize_if actor_attribute_equals(:role, :clerk)
    end

    field_policy :* do
      authorize_if always()
    end
  end
end

defmodule AshA2ui.RecordNameTest.PageUI do
  @moduledoc "One chosen permit for each way of naming it."
  use AshA2ui.Standalone

  alias AshA2ui.RecordNameTest.Permit

  a2ui do
    for_resource Permit
    surface_id "permits"

    context :by_line do
      resource Permit
      record_name :line
    end

    context :by_code do
      resource Permit
      option_label :code
      picker false
    end

    context :by_code_or_id do
      resource Permit
      record_name :code_or_id
      picker false
    end

    context :by_nothing do
      resource Permit
      picker false
    end

    component :detail, :line do
      context :by_line
      fields [:holder]
      no_record_text :default
    end

    component :detail, :code do
      context :by_code
      fields [:holder]
      no_record_text :default
    end

    component :detail, :code_or_id do
      context :by_code_or_id
      fields [:holder]
      no_record_text :default
    end

    component :detail, :nothing do
      context :by_nothing
      fields [:holder]
      no_record_text :default
    end
  end
end

defmodule AshA2ui.RecordNameTest do
  @moduledoc "What a card with `no_record_text` calls the record that is chosen: a name, and never an id."

  # Not async: the test process registers a name.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Ash.DataLayer.Ets
  alias AshA2ui.{ActionHandler, Info}
  alias AshA2ui.RecordNameTest.{PageUI, Permit}
  alias AshA2ui.Test.{Messages, Surface}

  @clerk %{role: :clerk}
  @guest %{role: :guest}

  setup do
    Process.register(self(), __MODULE__)
    on_exit(fn -> Ets.stop(Permit) end)
    :ok
  end

  defp permit(values), do: Ash.create!(Permit, values, authorize?: false)

  defp page(permit, actor) do
    names = ~w(by_line by_code by_code_or_id by_nothing)
    opts = [actor: actor, catalog: :admin_v1]
    state = Info.context_state_for(PageUI, Map.new(names, &{&1, permit.id}), opts)
    flush()
    surface = Info.build_surface(PageUI, opts ++ [context_state: state])
    {Surface.components_by_id(surface), Surface.data_model(surface)}
  end

  defp names(permit, actor) do
    {_components, %{"detail" => detail}} = page(permit, actor)
    Map.new(detail, fn {context, record} -> {context, record["_record_name"]} end)
  end

  defp flush do
    receive do
      {:named, _count, _actor, _tenant} = named -> [named | flush()]
    after
      0 -> []
    end
  end

  test "a calculation, or the option label, names the record" do
    permit = permit(%{code: "P-7", holder: "Ada"})

    assert names(permit, @clerk) == %{
             "by_line" => "Ada, P-7",
             "by_code" => "P-7",
             "by_code_or_id" => "P-7",
             "by_nothing" => ""
           }

    {components, _data} = page(permit, @clerk)

    assert components["detail_line_record"]["name"] == %{
             "@path" => "/detail/by_line/_record_name"
           }
  end

  test "an id is not a name, and neither is nothing" do
    assert names(permit(%{code: nil, holder: nil}), @clerk) |> Map.values() |> Enum.uniq() == [""]
    assert names(permit(%{code: " ", holder: nil}), @clerk)["by_code"] == ""
  end

  test "a name that the viewer may not see is not said, nor the word that hides it" do
    {_components, data} = page(permit(%{code: "P-7", holder: "Ada"}), @guest)
    assert data["detail"]["by_line"]["_record_name"] == ""
    assert data["detail"]["by_code"]["_record_name"] == ""
    refute Jason.encode!(data["detail"]) =~ "P-7"
  end

  test "it is worked out as the viewer, of the chosen record and of no option" do
    permit = permit(%{code: "P-7", holder: "Ada"})
    for n <- 1..5, do: permit(%{code: "P-1#{n}", holder: "Eva"})

    {_components, data} = page(permit, @clerk)
    assert length(data["options"]["by_line"]) == 6
    assert [{:named, 1, @clerk, nil}] = flush()
  end

  test "choosing another says its name, and clearing it none" do
    one = permit(%{code: "P-7", holder: "Ada"})
    other = permit(%{code: "P-8", holder: "Eva"})
    {_components, data} = page(one, @clerk)

    act = fn name, context, state ->
      {:ok, messages} =
        ActionHandler.handle(
          PageUI,
          Messages.call(name, "permits", Map.put(context, "contexts", state), id: "call-1"),
          actor: @clerk,
          catalog: :admin_v1
        )

      for %{"updateDataModel" => %{"path" => path, "value" => value}} <- messages,
          into: %{},
          do: {path, value}
    end

    chosen =
      act.("context_select", %{"context" => "by_line", "value" => other.id}, data["context"])

    assert chosen["/detail/by_line"]["_record_name"] == "Eva, P-8"

    cleared = act.("context_clear", %{"context" => "by_line"}, chosen["/context"])
    assert cleared["/detail/by_line"] == %{}
  end

  test "a name that is not one, or that nothing says, is refused" do
    for {name, text, message} <- [
          {":hidden", "no_record_text :default", "is not a public attribute, calculation"},
          {":nobody", "no_record_text :default", "is not a public attribute, calculation"},
          {":id", "no_record_text :default", "is an id, which says nothing to a person"},
          {":line", "", "is never said"}
        ] do
      code = """
      defmodule AshA2ui.RecordNameTest.Refused#{System.unique_integer([:positive])} do
        use AshA2ui.Standalone

        a2ui do
          for_resource AshA2ui.RecordNameTest.Permit

          context :permit do
            resource AshA2ui.RecordNameTest.Permit
            record_name #{name}
          end

          component :detail, :permit do
            context :permit
            fields [:holder]
            #{text}
          end
        end
      end
      """

      assert capture_io(:stderr, fn -> Code.eval_string(code) end) =~ message
    end
  end
end
