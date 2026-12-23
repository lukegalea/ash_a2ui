defmodule AshA2ui.WireValueTest.Amount do
  @moduledoc false
  defstruct [:currency, :amount]

  defimpl String.Chars do
    def to_string(value), do: "$#{value.amount}"
  end

  defimpl Jason.Encoder do
    def encode(value, opts),
      do: Jason.Encode.map(%{currency: value.currency, amount: value.amount}, opts)
  end
end

defmodule AshA2ui.WireValueTest.Opaque do
  @moduledoc false
  defstruct [:payload]
end

defmodule AshA2ui.WireValueTest do
  @moduledoc """
  A value reads the same whichever way its record came to the page, and no page
  ever has an inspected term on it.
  """
  use ExUnit.Case, async: true

  alias AshA2ui.{ActionHandler, Encoder, ResolvedView, WireValue}
  alias AshA2ui.Test.{KitchenSink, Referral}
  alias AshA2ui.WireValueTest.{Amount, Opaque}

  @amount %Amount{currency: "CAD", amount: "10.00"}
  @no_text %Opaque{payload: "secret"}

  @values [
    {nil, nil},
    {true, true},
    {3, 3},
    {:open, "open"},
    {"text", "text"},
    {Ash.CiString.new("Rosa@Example.com"), "Rosa@Example.com"},
    {Decimal.new("9.90"), "9.90"},
    {~D[2026-01-02], "2026-01-02"},
    {~T[03:04:05], "03:04:05"},
    {~U[2026-01-02 03:04:05Z], "2026-01-02T03:04:05Z"},
    {~N[2026-01-02 03:04:05], "2026-01-02T03:04:05"},
    {Duration.new!(hour: 2), "PT2H"},
    {%Ash.Union{type: :mail, value: Ash.CiString.new("Rosa@Example.com")}, "Rosa@Example.com"},
    {%Ash.Union{type: :other, value: @no_text}, "Not shown"},
    {URI.parse("https://example.com/a"), "https://example.com/a"},
    {@amount, "$10.00"},
    {@no_text, "Not shown"},
    {{:from, :to}, "Not shown"},
    {%Ash.NotLoaded{}, nil},
    {%Ash.ForbiddenField{field: :name, type: :attribute, original_value: "secret"}, nil},
    {[Ash.CiString.new("a"), @no_text], ["a", "Not shown"]},
    {%{mail: Ash.CiString.new("a"), in: [~D[2026-01-02]]},
     %{"mail" => "a", "in" => ["2026-01-02"]}}
  ]

  test "what is sent for each kind of value" do
    for {value, sent} <- @values, do: assert(WireValue.value(value, nil) == sent)
  end

  test "a row, a record opened by its address and a form have the same text" do
    view = ResolvedView.resolve(KitchenSink)

    for {value, sent} <- @values,
        not is_struct(value, Ash.ForbiddenField),
        value not in [@amount] and not is_struct(value, URI) do
      record = %KitchenSink{id: "x", name: value}
      [row] = Encoder.encode_data_model(view, [record], [])["updateDataModel"]["value"]["records"]

      assert row["name"] == sent
      assert ResolvedView.record_values(view, record, [:name])["name"] == sent
      {form, _select} = ActionHandler.form_values(view, record)
      assert form["name"] == sent
    end
  end

  test "a case-insensitive string of a record opened by its address is its text" do
    view = ResolvedView.resolve(Referral)
    record = %Referral{id: "x", contact_email: Ash.CiString.new("Rosa@Example.com")}

    assert %{"contact_email" => "Rosa@Example.com"} =
             ResolvedView.record_values(view, record, [:contact_email])
  end

  test "an input does not start from a text that may read back as another value" do
    # "$10.00" is not yet Canadian: the two parts are, or else words that its type refuses.
    assert WireValue.input(@amount, nil) == @amount
    assert Jason.encode!(WireValue.input(@amount, nil)) =~ ~s("currency":"CAD")
    assert WireValue.input(URI.parse("https://example.com/a"), nil) == "Not shown"
    assert WireValue.input(@no_text, nil) == "Not shown"
    assert WireValue.input(Ash.CiString.new("a"), nil) == "a"

    {form, _select} =
      KitchenSink
      |> ResolvedView.resolve()
      |> ActionHandler.form_values(%KitchenSink{id: "x", name: @amount})

    assert form["name"] == @amount
  end

  test "a link whose label has no text reads as one without" do
    assert WireValue.label(Ash.CiString.new("Rosa")) == "Rosa"
    assert WireValue.label(~D[2026-01-02]) == "2026-01-02"
    assert WireValue.label(3) == "3"

    for value <- [nil, @no_text, {:a, :b}, ["a"], %{a: 1}],
        do: assert(WireValue.label(value) == "")

    assert WireValue.label(%Ash.ForbiddenField{field: :name, type: :attribute}) == ""
  end

  test "the words are translated" do
    l10n = AshA2ui.L10n.new(gettext_fn: {__MODULE__, :french}, locale: "fr")
    assert WireValue.value(@no_text, l10n) == "Non affiché"
  end

  def french("Not shown", _bindings, "fr"), do: "Non affiché"
end
