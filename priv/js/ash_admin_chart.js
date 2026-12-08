/**
 * The admin catalog's `chart` element (catalog 3.13): a `:chart`
 * component's figure — the plot area and the captioned, visually hidden
 * data table (one column for x, one per series, for assistive
 * technology). The param TextFields and the Run button are standard
 * catalog components the encoder emits beside it (the report's exact
 * composition); the Run button dispatches the `"chart"` action, and a
 * run's response rewrites `/chart/<name>/points`, which re-renders this
 * figure.
 *
 * The plot area shows the catalog's skeleton while the engine loads, a
 * one-line empty text when there are no points, and otherwise the node
 * the engine returns (`window.AshA2uiChart.render(spec)` — see
 * `ash_a2ui_chart.js`, the host-owned Observable Plot bundle). Series
 * colours come from the element's tokens in the order primary, success,
 * warning, pending, error, gray, accent (repeating), resolved through
 * shadow-DOM custom properties the way the canvas graph resolves them and
 * re-resolved when `<html>`'s `data-theme` changes.
 *
 * What is contract is `figure[role="img"]`, the captioned table and the
 * `svg` — no test and no host pins the element's tag name.
 */

export function defineChartElement({
  A2uiLitElement,
  A2uiController,
  apis,
  lit,
  styles,
  renderActionButton,
  dispatchActionSpec,
  catalogId,
  loadChart,
}) {
  const {html, css, nothing} = lit;

  // Sends the Run button's bare {name, context} event the way the document
  // elements send theirs (dispatchActionSpec wraps the catalog's id).
  const send = (element, event) => {
    if (!event || typeof event.name !== "string" || !element.context?.componentModel) return;
    dispatchActionSpec(element.context, {
      name: event.name,
      context: event.context || {},
      catalogId,
    });
  };

  const dataModel = (element) => element.context?.dataContext?.surface?.dataModel;

  // Series colours: the catalog's tone tokens, in declaration order,
  // repeating past seven.
  const TOKENS = [
    "--am-primary",
    "--am-success",
    "--am-warning",
    "--am-pending",
    "--am-error",
    "--am-gray",
    "--am-accent",
  ];

  const getHostProp = (element, token) => getComputedStyle(element).getPropertyValue(token).trim();

  function colors(element, count) {
    const palette = TOKENS.map((token) => getHostProp(element, token)).filter(Boolean);
    const base = palette.length > 0 ? palette : ["currentColor"];
    return Array.from({length: Math.max(count, 1)}, (_, index) => base[index % base.length]);
  }

  let enginePromise = null;
  const loadEngine = () => {
    if (!enginePromise) {
      enginePromise =
        typeof loadChart === "function"
          ? Promise.resolve()
              .then(() => loadChart())
              .then((engine) => {
                if (!engine || typeof engine.render !== "function") throw new Error("loadChart resolved to no chart engine");
                return engine;
              })
          : Promise.reject(new Error("no loadChart dependency: pass one to createAshAdminCatalog"));
      // A failed load (offline, a deploy in between) is not kept: the next chart tries again.
      enginePromise.catch(() => {
        enginePromise = null;
      });
    }
    return enginePromise;
  };

  function defineChart() {
    const tag = apis.chart?.tagName;
    if (!tag || customElements.get(tag)) return;

    class AshAdminChart extends A2uiLitElement {
      static properties = {
        _engine: {state: true},
        _svg: {state: true},
      };

      static styles = [
        styles.shared,
        css`
          :host {
            display: block;
            min-width: 0;
          }
          figure {
            margin: 0;
          }
          .params {
            display: flex;
            flex-wrap: wrap;
            align-items: end;
            gap: var(--am-space-s);
            margin-bottom: var(--am-space-s);
          }
          .plot {
            min-height: 10rem;
            color: var(--am-text);
          }
          .plot svg {
            max-width: 100%;
            height: auto;
          }
          .plot .empty {
            color: var(--am-text-muted);
            font-size: var(--am-font-size-s);
            padding: var(--am-space-s) 0;
          }
          table.visually-hidden {
            position: absolute;
            width: 1px;
            height: 1px;
            overflow: hidden;
            clip-path: inset(50%);
            white-space: nowrap;
          }
        `,
      ];

      createController() {
        return new A2uiController(this, apis.chart);
      }

      get props() {
        return this.controller?.props;
      }

      connectedCallback() {
        super.connectedCallback();
        // The palette is theme-dependent: re-render when it changes.
        this._observer = new MutationObserver(() => {
          if (this._svg) this.load();
        });
        this._observer.observe(document.documentElement, {attributes: true, attributeFilter: ["data-theme"]});
      }

      disconnectedCallback() {
        this._observer?.disconnect();
        super.disconnectedCallback();
      }

      updated() {
        super.updated();
        const points = Array.isArray(this.props?.points) ? this.props.points : [];

        if (points.length === 0) {
          // No points: the empty text, whatever the engine's state. A run
          // that found nothing rewrites points to [] and clears the plot.
          if (this._svg || this._engine === "loading") {
            this._svg = null;
            if (this._engine === "loading") this._engine = "ready";
          }
          return;
        }

        // The engine loads ONCE: when points exist and it never tried
        // (`undefined`). A failed load stays failed — no retry loop —
        // until a deliberate new trigger (the theme observer, or a run's
        // points arriving after an empty state). The data table carries
        // the rows meanwhile.
        if (!this._svg && this._engine === undefined) this.load();
      }

      load() {
        const props = this.props;
        if (!props) return Promise.resolve();

        this._engine = "loading";
        return loadEngine()
          .then((engine) => {
            const points = Array.isArray(props.points) ? props.points : [];
            if (points.length === 0) {
              this._svg = null;
              this._engine = "ready";
              return;
            }

            const series = Array.isArray(props.series) ? props.series : [];
            const spec = {
              type: props.type,
              points,
              x: props.x,
              series,
              band: props.band,
              colors: colors(this, series.length),
            };

            this._svg = engine.render(spec);
            this._engine = "ready";
          })
          .catch(() => {
            this._svg = null;
            this._engine = "failed";
          });
      }

      render() {
        const props = this.props;
        if (!props) return nothing;
        const points = Array.isArray(props.points) ? props.points : [];
        const series = Array.isArray(props.series) ? props.series : [];
        const engine = this._engine;
        const label = `${props.title ?? ""}: ${points.length} points, ${series.length} series`;

        // Empty points (before a run, or a run that found nothing) read as
        // the empty text; the skeleton is only the engine's pending load
        // behind points that exist.
        const plot =
          points.length === 0
            ? html`<p class="empty">${this.emptyText()}</p>`
            : this._svg
              ? html`${this._svg}`
              : engine === "failed"
                ? html`<p class="empty">${this.emptyText()}</p>`
                : html`<div class="skeleton" aria-hidden="true"></div>`;

        // The table sits OUTSIDE the figure: role="img" makes its
        // descendants presentational, and the data table is what
        // assistive technology reads.
        return html`<div>
          ${this.renderControls()}
          <figure role="img" aria-label=${label}>
            <figcaption>${props.title}</figcaption>
            <div class="plot" data-status=${points.length === 0 ? "empty" : this._svg ? "ready" : String(engine)}>${plot}</div>
          </figure>
          ${this.renderTable(props.title, points, series)}
        </div>`;
      }


      // The declared params as inputs bound to the chart's reserved
      // /chart/<name>/params/<param> paths (the report's TextFields, drawn
      // inside the element), and the Run button through the
      // renderActionButton seam.
      renderControls() {
        const props = this.props;
        const params = Array.isArray(props.params) ? props.params : [];
        const run = props.runAction;
        if (params.length === 0 && !run) return nothing;

        const model = dataModel(this);
        const runButton = run
          ? renderActionButton({
              label: this.runLabel(),
              size: "sm",
              onClick: () => send(this, run),
            })
          : nothing;

        return html`<div class="params">
          ${params.map((param) => {
            const value = model ? str(model.get(param.path)) : "";
            return html`<label class="param">
              <span>${param.label ?? param.key}</span>
              <input
                type="text"
                placeholder=${param.placeholder ?? nothing}
                .value=${value}
                @input=${(event) => model?.set(param.path, event.target.value)}
              />
            </label>`;
          })}
          ${runButton}
        </div>`;
      }

      runLabel() {
        return this.strings?.().run ?? "Run";
      }

      renderTable(title, points, series) {
        const xKey = this.props?.x?.key;

        return html`<table class="visually-hidden">
          <caption>${title}</caption>
          <thead>
            <tr>
              <th scope="col">${this.xLabel()}</th>
              ${series.map((s) => html`<th scope="col">${s.label ?? s.key}</th>`)}
            </tr>
          </thead>
          <tbody>
            ${points.map(
              (point) => html`<tr>
                <th scope="row">${point[xKey] ?? ""}</th>
                ${series.map((s) => html`<td>${point[s.key] ?? ""}</td>`)}
              </tr>`,
            )}
          </tbody>
        </table>`;
      }

      xLabel() {
        return this.props?.x?.label ?? "";
      }

      emptyText() {
        return this.strings?.().empty ?? "No data for this range.";
      }
    }

    customElements.define(tag, AshAdminChart);
  }

  defineChart();
}
