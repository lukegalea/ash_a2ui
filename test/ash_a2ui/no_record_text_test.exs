defmodule AshA2ui.NoRecordTextTest do
  @moduledoc "A detail card that says in one line that its context has no record (`no_record_text`)."

  use ExUnit.Case, async: true

  alias AshA2ui.Test.Warnings

  alias Ash.DataLayer.Ets
  alias AshA2ui.Gettext.Metadata
  alias AshA2ui.Info
  alias AshA2ui.Test.{LeaveRequest, LeaveRequestPageUI, SchemaHelper, Surface}

  setup do
    request =
      Ash.create!(LeaveRequest, %{title: "Moving house", days: 1}, authorize?: false)

    on_exit(fn -> Ets.stop(LeaveRequest) end)
    %{request: request}
  end

  defp surface(catalog, chosen) do
    opts = [authorize?: false, catalog: catalog]
    state = Info.context_state_for(LeaveRequestPageUI, chosen, opts)
    surface = Info.build_surface(LeaveRequestPageUI, opts ++ [context_state: state])
    schemas = if catalog == :admin_v1, do: [catalogs: SchemaHelper.admin_catalogs()], else: []
    SchemaHelper.assert_valid_agent_messages(surface, schemas)
    {Surface.components_by_id(surface), Surface.data_model(surface)}
  end

  test "the fields of the card are one child, beside the words for no record" do
    {components, data} = surface(:admin_v1, %{})

    assert components["detail_request_body"]["children"] ==
             ~w(detail_request_heading detail_request_record)

    assert %{
             "component" => "chosenRecord",
             "record" => %{"@path" => "/detail/request"},
             "chosen" => %{"@path" => "/context/request/value"},
             "name" => %{"@path" => "/detail/request/_record_name"},
             "child" => "detail_request_fields",
             "strings" => %{
               "none" => "Choose a request to see it here.",
               "unread" => "What is chosen could not be read.",
               "shown" => "%{record} is shown.",
               "unnamed" => "What is chosen is shown."
             }
           } = components["detail_request_record"]

    assert components["detail_request_fields"]["children"] ==
             Enum.map(
               ~w(title filed_at starts_on days state reason),
               &"detail_request_field_#{&1}"
             )

    assert components["detail_dates_record"]["strings"]["none"] == "Nothing is chosen."
    assert data["detail"]["request"] == %{}
    assert data["context"]["request"]["value"] == ""
  end

  test "what the card reads is there with a record", %{request: request} do
    {_components, data} = surface(:admin_v1, %{"request" => request.id})

    assert %{"id" => id, "title" => "Moving house", "_record_name" => "Moving house"} =
             data["detail"]["request"]

    assert %{"value" => ^id, "label" => "Moving house"} = data["context"]["request"]
  end

  test "a card without the option, and the basic catalog, are as they were" do
    {components, _data} = surface(:admin_v1, %{})

    assert components["detail_plain_body"]["children"] ==
             ~w(detail_plain_heading detail_plain_field_state)

    {components, _data} = surface(:basic, %{})

    assert components["detail_dates_body"]["children"] ==
             ~w(detail_dates_heading detail_dates_field_filed_at detail_dates_field_starts_on)
  end

  test "the host's words are metadata to translate" do
    texts = LeaveRequestPageUI |> Metadata.surface_messages() |> Enum.map(&elem(&1, 1))
    assert "Choose a request to see it here." in texts
  end

  test "it is refused where there are no fields to leave out" do
    for {component, options, message} <- [
          {":table", "fields [:title]", "only valid on :detail components"},
          {":detail, :facts",
           "context :request\nfields [:title]\nlead true\nvisible :urgent\nsection \"Facts\"",
           "not with visible"}
        ] do
      code = """
      defmodule AshA2ui.NoRecordTextTest.Refused#{System.unique_integer([:positive])} do
        use AshA2ui.Standalone

        a2ui do
          for_resource AshA2ui.Test.LeaveRequest

          context :request do
            resource AshA2ui.Test.LeaveRequest
            picker false
          end

          component #{component} do
            #{options}
            no_record_text :default
          end
        end
      end
      """

      assert Warnings.capture(fn -> Code.eval_string(code) end) =~ message
    end
  end
end
