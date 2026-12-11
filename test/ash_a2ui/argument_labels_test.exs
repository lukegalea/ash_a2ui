defmodule AshA2ui.ArgumentLabelsTest do
  @moduledoc """
  The `argument` entity: an action argument's label, help and placeholder,
  and those of a list-of-maps argument's item keys (`column`), on the
  surfaces that draw arguments as inputs, in the metadata template, and
  the compile-time rules. Verifier cases use the `capture_io(:stderr)` +
  regex pattern of the other verifier suites.
  """

  # Not async: capture_io(:stderr) captures a global device.
  use ExUnit.Case

  import ExUnit.CaptureIO

  alias AshA2ui.Gettext.Metadata
  alias AshA2ui.ResolvedView
  alias AshA2ui.Test.{AgreementDraftUI, AgreementScheduleUI, SchemaHelper}

  defp build(ui, catalog) do
    [%{"createSurface" => surface} = message] =
      AshA2ui.Info.build_surface(ui, catalog: catalog, authorize?: false)

    {message, surface}
  end

  describe "an editable document" do
    test "labels a value and a rows table's columns by their argument, with help and placeholder" do
      {message, surface} = build(AgreementScheduleUI, :admin_v1)
      SchemaHelper.assert_valid_agent_message(message, catalogs: SchemaHelper.admin_catalogs())

      document = surface["dataModel"]["document"]["schedule"]

      assert document["fields"]["effective_on"] == %{
               "label" => "Effective from",
               "help" => "The first day the prices apply.",
               "placeholder" => "Choose a day",
               "kind" => "date",
               "source" => "",
               "options" => []
             }

      assert [item, price] = document["rows"]["items"]["columns"]

      assert item == %{
               "field" => "item_id",
               "label" => "Item",
               "help" => "The item being priced.",
               "kind" => "text"
             }

      assert price == %{
               "field" => "unit_price",
               "label" => "Price each",
               "placeholder" => "0.00",
               "kind" => "number"
             }
    end

    test "sends no help or placeholder where none is declared" do
      {_message, surface} = build(AshA2ui.Test.AgreementDocumentUI, :admin_v1)
      document = surface["dataModel"]["document"]["agreement"]

      for meta <- Map.values(document["fields"]) ++ document["rows"]["lines"]["columns"] do
        refute Map.has_key?(meta, "help")
        refute Map.has_key?(meta, "placeholder")
      end
    end
  end

  describe "a form" do
    for catalog <- [:basic, :admin_v1] do
      test "labels an argument's input and shows its placeholder (#{catalog})" do
        {message, surface} = build(AgreementDraftUI, unquote(catalog))

        opts =
          if unquote(catalog) == :admin_v1,
            do: [catalogs: SchemaHelper.admin_catalogs()],
            else: []

        SchemaHelper.assert_valid_agent_message(message, opts)

        input = Enum.find(surface["components"], &(&1["id"] == "form_input_origin"))
        assert input["component"] == "TextField"
        assert input["label"] == "Their reference"
        assert input["placeholder"] == "As on their order"

        client = Enum.find(surface["components"], &(&1["id"] == "form_input_client"))
        assert client["label"] == "Client"
        refute Map.has_key?(client, "placeholder")
      end
    end
  end

  test "the view carries the arguments, translated" do
    view = ResolvedView.resolve(AgreementScheduleUI, gettext_fn: {__MODULE__, :translate})

    assert %AshA2ui.Argument{label: "<Effective from>", help: "<The first day the prices apply.>"} =
             view.arguments[:effective_on]

    assert %AshA2ui.Argument.Column{label: "<Price each>", placeholder: "<0.00>"} =
             AshA2ui.Argument.column(view.arguments[:items], :unit_price)

    assert ResolvedView.resolve(AgreementDraftUI).fields[:origin].label == "Their reference"
  end

  test "a prompt field takes its argument's label" do
    name = "AshA2ui.ArgumentLabelsTest.PromptUi#{System.unique_integer([:positive])}"

    [{module, _binary}] =
      Code.compile_string("""
      defmodule #{name} do
        @moduledoc false
        use AshA2ui.Standalone

        a2ui do
          for_resource AshA2ui.Test.ManifestTask

          component :table do
            fields [:title]
            row_actions [:annotate]
          end

          action :annotate do
            prompt_fields [:note, :priority]
          end

          argument :priority, label: "How soon"
        end
      end
      """)

    assert [%{name: :note, label: "Note"}, %{name: :priority, label: "How soon"}] =
             ResolvedView.resolve(module).prompts[:annotate]
  end

  @doc false
  def translate(msgid, _bindings, _locale, _meta), do: "<#{msgid}>"

  test "the metadata template holds the declared texts, not the humanized names" do
    keys = AgreementScheduleUI |> Metadata.surface_messages() |> Enum.map(&elem(&1, 1))

    for text <- [
          "Effective from",
          "The first day the prices apply.",
          "Choose a day",
          "Item",
          "The item being priced.",
          "Price each",
          "0.00"
        ],
        do: assert(text in keys, text)

    refute "Effective on" in keys
    refute "Item id" in keys
    refute "Unit price" in keys

    draft = AgreementDraftUI |> Metadata.surface_messages() |> Enum.map(&elem(&1, 1))
    assert "Their reference" in draft
    assert "As on their order" in draft
  end

  describe "the DSL" do
    defp compile_ui(body) do
      name = "AshA2ui.ArgumentLabelsTest.Ui#{System.unique_integer([:positive])}"

      capture_io(:stderr, fn ->
        try do
          Code.compile_string("""
          defmodule #{name} do
            @moduledoc false
            use AshA2ui.Standalone

            a2ui do
              for_resource AshA2ui.Test.Agreement
          #{body}
            end
          end
          """)
        rescue
          error -> IO.puts(:stderr, Exception.message(error))
        end
      end)
    end

    test "accepts an argument and the keys of its items" do
      assert compile_ui("""
             argument :effective_on, label: "From"

             argument :items do
               column :item_id, label: "Item"
             end
             """) == ""
    end

    test "rejects unsound arguments" do
      cases = [
        {~s(argument :nope, label: "No"),
         ~r/argument :nope is no argument of the resource's actions/},
        {~s(argument :origin, label: "A"\nargument :origin, label: "B"),
         ~r/duplicate argument :origin/},
        {"""
         argument :items do
           column :item_id, label: "A"
           column :item_id, label: "B"
         end
         """, ~r/argument :items: duplicate column :item_id/},
        {~s(argument :starts_on, label: "From"\nfield :starts_on, label: "Start"),
         ~r/:starts_on is declared both as a field and as an argument/},
        {"""
         argument :effective_on do
           column :day, label: "Day"
         end
         """, ~r/argument :effective_on declares columns, but it is no list of maps/},
        {"""
         argument :items do
           column :sku, label: "Code"
         end
         """, ~r/argument :items: column :sku is no key of its items/}
      ]

      for {body, expected} <- cases do
        assert compile_ui(body) =~ expected, "expected #{inspect(expected)} for:\n#{body}"
      end
    end

    test "a field override naming an argument points at the argument entity" do
      assert compile_ui(~s(field :effective_on, label: "From")) =~
               ~r/An action argument is named\s+by an `argument` entity/
    end
  end
end
