defmodule AshA2ui.FlowProgress do
  @moduledoc """
  A surface's place in a flow of several pages (`flow_progress`, admin
  catalog 3.23).

  Each page of the flow is its own surface. Each one declares the same
  ordered steps and names the step it is (`current`). A step can be skipped
  for this visit: `skip_when_page` names a host page value (`/page/<key>`,
  the `:page` build option or `page_fn` on `AshA2ui.LiveRenderer`), and the
  step is skipped while that value is set.

  This is not `AshA2ui.Wizard`. A wizard splits one `:form`'s fields over
  one action on one surface. A flow's steps are whole pages, each with its
  own tables, documents and actions, and the surface only shows where it
  sits among them.

  ## Data model

      "flow" => %{
        "steps" => [
          %{"name" => "template", "label" => "Choose a template",
            "state" => "done", "stateLabel" => "Done", "number" => 1},
          %{"name" => "quote_request", "label" => "Choose a quote request",
            "state" => "skipped", "stateLabel" => "Skipped"},
          %{"name" => "details", "label" => "Check details",
            "state" => "current", "stateLabel" => "Current step", "number" => 2}
        ]
      }

  `"state"` is `"done"` (before the current step), `"current"`, `"todo"`
  (after it) or `"skipped"`, the words `AshA2ui.Wizard` uses for its own
  steps. `"number"` counts the steps that are not skipped, from 1; a
  skipped step has none. The current step is never skipped (the verifier
  refuses `skip_when_page` on it).

  With `step_eyebrow true` (3.27), `/flow` also holds `"eyebrow"`, "Step 2
  of 3" in the reader's words: the current step's number over the number
  of steps not skipped.

  ## Component

  One `flowProgress` component, `flow_progress`, the first child of the
  admin `entityPage`. Its `steps` bind `/flow/steps`, so a host catalog
  that redraws `flowProgress` (an ADR 0001 swap) receives the array
  resolved.

  ## Top bar and eyebrow (3.27)

  With `placement :top_bar` the component is not among the entityPage's
  children: the entityPage carries it in `topBar` instead, with the
  `back_link` when one is declared (`top_bar/2`):

      "topBar" => %{
        "progress" => "flow_progress",
        "back" => %{"label" => "Back to records", "href" => "/records",
                    "pagePath" => "/page/back", "live" => "navigate"}
      }

  `back` has the shape of a page header's breadcrumb step. With
  `step_eyebrow true` the entityPage's `eyebrow` binds `/flow/eyebrow`.
  """

  import AshA2ui.Gettext, only: [msg: 1]

  alias AshA2ui.L10n
  alias AshA2ui.Label

  defstruct [
    :current,
    :back_link,
    label: "Progress",
    placement: :body,
    step_eyebrow: false,
    steps: [],
    __spark_metadata__: nil
  ]

  @type t :: %__MODULE__{
          current: atom,
          label: String.t(),
          placement: :body | :top_bar,
          step_eyebrow: boolean,
          back_link: AshA2ui.FlowProgress.BackLink.t() | nil,
          steps: [AshA2ui.FlowProgress.Step.t()]
        }

  @component_id "flow_progress"
  @steps_path "/flow/steps"
  @eyebrow_path "/flow/eyebrow"

  @doc "The id of the `flowProgress` component."
  @spec component_id() :: String.t()
  def component_id, do: @component_id

  @doc """
  The `flowProgress` component of `flow`, its accessible name translated
  with `l10n`.
  """
  @spec component(t(), L10n.t()) :: map
  def component(%__MODULE__{} = flow, l10n) do
    %{
      "id" => @component_id,
      "component" => "flowProgress",
      "label" => Label.translate(l10n, flow.label),
      "steps" => %{"@path" => @steps_path}
    }
  end

  @doc """
  Whether the flow progress is drawn in the page's top bar
  (`placement :top_bar`) rather than first in the body.
  """
  @spec top_bar?(t() | nil) :: boolean
  def top_bar?(%__MODULE__{placement: :top_bar}), do: true
  def top_bar?(_flow), do: false

  @doc """
  The entityPage's `topBar` for `flow`: the `flowProgress` component's id
  and the `back_link`, its words translated with `l10n`. `nil` unless the
  flow sits in the top bar.
  """
  @spec top_bar(t() | nil, L10n.t()) :: map | nil
  def top_bar(%__MODULE__{placement: :top_bar} = flow, l10n) do
    case flow.back_link do
      nil -> %{"progress" => @component_id}
      link -> %{"progress" => @component_id, "back" => back(link, l10n)}
    end
  end

  def top_bar(_flow, _l10n), do: nil

  defp back(link, l10n) do
    [
      {"label", Label.translate(l10n, link.label)},
      {"href", link.href},
      {"pagePath", link.page && "/page/#{link.page}"},
      {"live", link.live && Atom.to_string(link.live)}
    ]
    |> Enum.reject(fn {_key, value} -> is_nil(value) end)
    |> Map.new()
  end

  @doc """
  The entityPage's `eyebrow` for `flow`: a binding to `/flow/eyebrow`, or
  `nil` without `step_eyebrow`.
  """
  @spec eyebrow(t() | nil) :: map | nil
  def eyebrow(%__MODULE__{step_eyebrow: true}), do: %{"@path" => @eyebrow_path}
  def eyebrow(_flow), do: nil

  @doc """
  The value at `/flow`: the steps in order, each with its words, its state
  and its number. `page` is the host page's values as the wire carries them
  (`AshA2ui.Encoder.page_values/1`).
  """
  @spec value(t(), map | nil, L10n.t()) :: map
  def value(%__MODULE__{} = flow, page, l10n) do
    page = page || %{}
    current = Enum.find_index(flow.steps, &(&1.name == flow.current))

    {steps, _number} =
      flow.steps
      |> Enum.with_index()
      |> Enum.map_reduce(0, fn {step, index}, number ->
        state = state(step, index, current, page)
        entry = %{"name" => Atom.to_string(step.name), "label" => label(step, l10n)}

        if state == "skipped" do
          {Map.merge(entry, %{"state" => state, "stateLabel" => state_label(state, l10n)}),
           number}
        else
          {Map.merge(entry, %{
             "state" => state,
             "stateLabel" => state_label(state, l10n),
             "number" => number + 1
           }), number + 1}
        end
      end)

    put_eyebrow(%{"steps" => steps}, flow, l10n)
  end

  # "Step N of M": the current step's number over the steps not skipped.
  defp put_eyebrow(value, %__MODULE__{step_eyebrow: true}, l10n) do
    shown = Enum.filter(value["steps"], &Map.has_key?(&1, "number"))
    current = Enum.find(shown, &(&1["state"] == "current"))

    eyebrow =
      L10n.t(l10n, msg("Step %{number} of %{count}"),
        number: current["number"],
        count: length(shown)
      )

    Map.put(value, "eyebrow", eyebrow)
  end

  defp put_eyebrow(value, _flow, _l10n), do: value

  defp state(_step, index, index, _page), do: "current"

  defp state(step, index, current, page) do
    cond do
      skipped?(step, page) -> "skipped"
      index < current -> "done"
      true -> "todo"
    end
  end

  @doc """
  Whether `step` is skipped for the host page's values `page`: its
  `skip_when_page` value is set (present, and neither empty nor `"false"`).
  """
  @spec skipped?(AshA2ui.FlowProgress.Step.t(), map) :: boolean
  def skipped?(%{skip_when_page: nil}, _page), do: false

  def skipped?(%{skip_when_page: key}, page) do
    case Map.get(page, Atom.to_string(key)) do
      nil -> false
      "" -> false
      "false" -> false
      _set -> true
    end
  end

  defp label(%{label: label}, l10n) when is_binary(label) and label != "",
    do: Label.translate(l10n, label)

  defp label(%{name: name}, l10n), do: Label.translate(l10n, Label.humanize(name))

  # The state in words, for a reader who cannot see how the step is drawn.
  defp state_label("done", l10n), do: L10n.t(l10n, msg("Done"))
  defp state_label("current", l10n), do: L10n.t(l10n, msg("Current step"))
  defp state_label("todo", l10n), do: L10n.t(l10n, msg("Not started"))
  defp state_label("skipped", l10n), do: L10n.t(l10n, msg("Skipped"))
end
