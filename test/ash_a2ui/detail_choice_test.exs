defmodule AshA2ui.DetailChoiceTest do
  @moduledoc """
  A choice on a `:detail` card reads as it does in a table: its label, in the
  reader's language, with the stored value at `_values/<field>`. What a
  component reads and does not show keeps its value.
  """

  use ExUnit.Case, async: true

  alias Ash.DataLayer.Ets
  alias AshA2ui.ActionHandler
  alias AshA2ui.Test.{DomainPseudoLocale, Messages, SchemaHelper, Surface}

  defmodule Domain do
    @moduledoc false
    use Ash.Domain, validate_config_inclusion?: false

    resources do
      allow_unregistered? true
    end
  end

  defmodule Task do
    @moduledoc false
    use Ash.Resource, domain: Domain, data_layer: Ash.DataLayer.Ets

    ets do
      private? false
    end

    attributes do
      uuid_primary_key :id
      attribute :name, :string, public?: true
      attribute :stage, AshA2ui.Test.Stage, public?: true
      attribute :severity, AshA2ui.Test.Severity, public?: true
      attribute :kind, :atom, public?: true, constraints: [one_of: [:day_visit, :follow_up]]
      attribute :told, AshA2ui.Test.Stage, public?: true
      attribute :word, :atom, public?: true
      attribute :tone, :atom, public?: true, constraints: [one_of: [:info, :success]]
      attribute :shape, :atom, public?: true, constraints: [one_of: [:user, :clock]]
      attribute :page, :atom, public?: true, constraints: [one_of: [:help_page]]
    end

    actions do
      defaults [:read, create: :*, update: :*]
    end
  end

  defmodule PageUI do
    @moduledoc false
    use AshA2ui.Standalone

    a2ui do
      for_resource Task
      surface_id "task_page"
      title "Task"

      context :task do
        resource Task
        option_label :name
        picker false
      end

      page_header do
        context :task
        title :name

        tag :stage do
          tone :tone
          icon_field :shape
        end
      end

      save_bar do
        context :task
      end

      field :told do
        badge_text todo: "Waits for you"
        badge_tones todo: :warning
      end

      component :table do
        fields [:name, :stage, :severity, :kind]
        select_context :task
      end

      component :detail, :facts do
        context :task
        fields [:name, :stage, :severity, :kind, :told, :word]

        editable do
          fields [:stage]
        end
      end

      component :detail, :hint do
        context :task

        alert do
          message :name
          link_label :kind
          link_href :page
        end
      end
    end
  end

  setup do
    on_exit(fn ->
      Ets.stop(Task)
    end)

    task =
      Ash.create!(
        Task,
        %{
          name: "Call",
          stage: :in_progress,
          severity: :very_high,
          kind: :day_visit,
          told: :todo,
          word: :as_it_is,
          tone: :success,
          shape: :clock,
          page: :help_page
        },
        authorize?: false
      )

    %{task: task}
  end

  defp drawn(task, opts \\ []) do
    catalog = Keyword.get(opts, :catalog, :admin_v1)
    ScopedEnv.Test.put_env(:ash_a2ui, :catalog, catalog)

    messages =
      AshA2ui.Info.build_surface(
        PageUI,
        [authorize?: false, context_state: %{"task" => %{"value" => task.id, "label" => "x"}}] ++
          Keyword.delete(opts, :catalog)
      )

    if catalog == :admin_v1,
      do:
        SchemaHelper.assert_valid_agent_messages(messages,
          catalogs: SchemaHelper.admin_catalogs()
        )

    Surface.data_model(messages)
  end

  defp selected(task) do
    envelope =
      Messages.call("context_select", "task_page", %{"context" => "task", "value" => task.id})

    assert {:ok, messages} = ActionHandler.handle(PageUI, envelope, authorize?: false)

    Enum.find_value(messages, fn
      %{"updateDataModel" => %{"path" => "/detail/task", "value" => value}} -> value
      _other -> nil
    end)
  end

  for catalog <- [:basic, :admin_v1] do
    test "a card has the words of the row beside it, and the values (#{catalog})", %{task: task} do
      data = drawn(task, catalog: unquote(catalog))
      card = data["detail"]["task"]
      [row] = data["records"]

      assert %{"stage" => "In Progress", "severity" => "Very high", "kind" => "Day visit"} = card
      assert Map.take(card, ~w(stage severity kind)) == Map.take(row, ~w(stage severity kind))

      values = %{"stage" => "in_progress", "severity" => "very_high", "kind" => "day_visit"}
      assert row["_values"] == values
      assert Map.take(card["_values"], Map.keys(values)) == values
    end
  end

  test "a selection writes the same card as the first draw", %{task: task} do
    assert selected(task) == drawn(task)["detail"]["task"]
  end

  test "the label is translated and the value is not", %{task: task} do
    card =
      drawn(task, gettext_fn: {DomainPseudoLocale, :translate}, locale: "pseudo")["detail"][
        "task"
      ]

    assert %{"stage" => "⟪In Progress⟫", "kind" => "⟪Day visit⟫"} = card
    assert %{"stage" => "in_progress", "kind" => "day_visit"} = card["_values"]
  end

  test "a field with text of its own keeps it", %{task: task} do
    assert %{"_badge_told" => "Waits for you", "_badge_tone_told" => "warning"} =
             drawn(task)["detail"]["task"]
  end

  test "an atom without declared choices is shown as it is", %{task: task} do
    card = drawn(task)["detail"]["task"]
    assert card["word"] == "as_it_is"
    refute Map.has_key?(card["_values"], "word")
  end

  test "a card without a choice says nothing of values", %{task: task} do
    bare = Ash.create!(Task, %{name: "Bare"}, authorize?: false)
    refute Map.has_key?(drawn(bare)["detail"]["task"], "_values")
    assert Map.has_key?(drawn(task)["detail"]["task"], "_values")
  end

  test "what a component reads and does not show keeps its value", %{task: task} do
    for card <- [drawn(task)["detail"]["task"], selected(task)] do
      # The tone and the icon of the header's tag, and the address of the alert's link.
      assert %{"tone" => "success", "shape" => "clock", "page" => "help_page"} = card
      refute Enum.any?(~w(tone shape page), &Map.has_key?(card["_values"], &1))
    end
  end

  test "an input in the card starts from the value", %{task: task} do
    assert drawn(task)["detail"]["task"]["_edit_stage"] == "in_progress"
  end
end
