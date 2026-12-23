/**
 * The admin catalog's `chart` element (catalog 3.13): a `:chart`
 * component's title, figure — the plot area — and the captioned, visually hidden
 * data table (one column for x, one per series, for assistive
 * technology). The param TextFields and the Run button are standard
 * catalog components the encoder emits beside it (the report's exact
 * composition); the Run button dispatches the `"chart"` action, and a
 * run's response rewrites `/chart/<name>/points`, which re-renders this
 * figure.
 *
 * The plot area shows the catalog's skeleton while the engine loads, a
 * one-line empty text when there is nothing to draw, and otherwise the node
 * the engine returns (`window.AshA2uiChart.render(spec)` — see
 * `ash_a2ui_chart.js`, the host-owned Observable Plot bundle). Series
 * colours come from the element's tokens in the order primary, success,
 * warning, pending, error, gray, accent (repeating), resolved through
 * shadow-DOM custom properties the way the canvas graph resolves them and
 * re-resolved when `<html>`'s `data-theme` changes.
 *
 * What is contract is `figure[role="img"]` around a drawn plot, the
 * captioned table and the `svg` — no test and no host pins the element's
 * tag name. Everything a reader must not miss is words outside the figure,
 * because `role="img"` hides what is inside it: the title, the "Simulated"
 * and "Synthetic set" labels, the empty text, the events, a calibration's
 * thresholds with their source and age, and which rows are not drawn.
 *
 * `simulated` and `synthetic` (3.51) are drawn whenever they are sent, in
 * every state of the chart. Nothing on the wire takes them away again: an
 * empty word in `strings` falls back to English.
 */

import {buckets, dotsOf, eventsOf, fraction, instant, number, rulesOf, xScale} from "./ash_a2ui_chart_data.js";
import {formatDisplayValue} from "./ash_admin_tokens.js";

const DEFAULT_STRINGS = {
  run: "Run",
  empty: "No data for this range.",
  failed: "The chart could not be drawn.",
  simulated: "Simulated",
  synthetic: "Synthetic set",
  syntheticNote: "These rows were made up. They do not describe real records.",
  events: "Events",
  outside: "not on the chart",
  hidden: "Hidden",
  noData: "No data",
  notRecorded: "not recorded",
  notDrawn: "Left off the chart, because a value is missing, hidden or has no place on it",
  calibrationNote: "On the diagonal, what was observed matches what was predicted. A larger dot has more behind it.",
};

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

  // An event's tone as a colour of the theme. The word beside the line says
  // what it is; the colour only groups.
  const TONES = {
    info: "--am-primary",
    accent: "--am-accent",
    success: "--am-success",
    warning: "--am-warning",
    danger: "--am-error",
    pending: "--am-pending",
    gray: "--am-gray",
  };

  // A declared label is drawn for anything but an explicit no.
  const declared = (value) => value !== undefined && value !== null && value !== false;

  const listOf = (value) => (Array.isArray(value) ? value : []);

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
        styles.content,
        css`
          :host {
            display: block;
            min-width: 0;
          }
          figure {
            margin: 0;
          }
          .heading {
            display: flex;
            flex-wrap: wrap;
            align-items: baseline;
            gap: var(--am-space-2xs) var(--am-space-s);
          }
          .title {
            margin: 0;
            min-width: 0;
            overflow-wrap: anywhere;
          }
          .synthetic {
            margin: var(--am-space-xs) 0;
            padding: var(--am-space-xs) var(--am-space-s);
            border: var(--am-border-width) solid var(--am-warning);
            border-radius: var(--am-radius-s);
            background: var(--am-warning-subtle);
            color: var(--am-text);
            font-size: var(--am-font-size-s);
          }
          .notes {
            color: var(--am-text-muted);
            font-size: var(--am-font-size-s);
            overflow-wrap: anywhere;
          }
          .notes p,
          .notes ul {
            margin: var(--am-space-2xs) 0 0;
            padding: 0;
          }
          .notes .facts {
            display: flex;
            flex-wrap: wrap;
            gap: 0 var(--am-space-m);
            color: var(--am-text);
          }
          .notes li {
            display: grid;
            grid-template-columns: auto minmax(0, 1fr);
            gap: 0 var(--am-space-xs);
          }
          .notes .event-label {
            color: var(--am-text);
          }
          .swatch {
            width: 0.1875rem;
            height: 0.875em;
            margin-top: 0.25em;
            background: var(--am-text-muted);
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
          /* Around the table: a table is as wide as its words, whatever its own width says. */
          .visually-hidden {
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
        // A plot is drawn at the width it has, so its words keep their size in a narrow column.
        if (typeof ResizeObserver === "function") {
          this._resize = new ResizeObserver(() => {
            if (this._svg && this.plotWidth() !== this._width) this.load();
          });
          this._resize.observe(this);
        }
      }

      disconnectedCallback() {
        this._observer?.disconnect();
        this._resize?.disconnect();
        super.disconnectedCallback();
      }

      updated() {
        super.updated();

        if (!this.props || this.drawable() === 0) {
          // Nothing to draw: the empty text, whatever the engine's state. A
          // run that found nothing rewrites points to [] and clears the plot.
          this._shown = undefined;
          if (this._svg || this._engine === "loading") {
            this._svg = null;
            if (this._engine === "loading") this._engine = "ready";
          }
          return;
        }

        // One draw per set of rows: the first, and again when a run's rows
        // or the chart's shape change. A failed load stays failed — no
        // retry loop — until then, or until the theme changes. The data
        // table carries the rows meanwhile.
        const {type, x, series, band, rules, events, count, points} = this.props;
        const shown = JSON.stringify([type, x, series, band, rules, events, count, points]);
        if (shown !== this._shown) {
          this._shown = shown;
          this.load();
        }
      }

      // How many buckets or values the plot would show.
      drawable() {
        return this.props.type === "calibration" ? this.calibration().drawn.length : this.marks().drawn.length;
      }

      calibration() {
        const {x, series, count, points} = this.props;
        return buckets(points, {x: x?.key, y: listOf(series)[0]?.key, count: count?.key});
      }

      // The values with a place on the plot, for every type but a calibration.
      marks() {
        const {type, x, series, points} = this.props;
        return dotsOf(points, x?.key, series, xScale(points, x?.key, {numeric: type === "dots"}));
      }

      words() {
        const sent = this.props?.strings ?? {};
        const said = Object.entries(sent).filter(([, text]) => typeof text === "string" && text.trim() !== "");
        return {...DEFAULT_STRINGS, ...Object.fromEntries(said)};
      }

      load() {
        if (!this.props) return Promise.resolve();

        this._engine = "loading";
        return loadEngine()
          .then((engine) => {
            // Read when the engine is there, not when it was asked for: a
            // run may have changed the rows in between.
            const props = this.props;
            if (!props || this.drawable() === 0) {
              this._svg = null;
              this._engine = "ready";
              return;
            }

            const points = listOf(props.points);
            const series = listOf(props.series);
            this._width = this.plotWidth();
            const spec = {
              width: this._width,
              type: props.type,
              points,
              x: props.x,
              series,
              band: props.band,
              colors: colors(this, series.length),
              muted: getHostProp(this, "--am-text-muted") || "currentColor",
              rules: rulesOf(points, props.rules),
              count: props.count,
              noData: this.words().noData,
              events: this.events().map((event) => ({
                ...event,
                color: TONES[event.tone] && getHostProp(this, TONES[event.tone]),
              })),
            };

            this._svg = engine.render(spec);
            this._engine = "ready";
          })
          .catch(() => {
            this._svg = null;
            this._engine = "failed";
          });
      }

      plotWidth() {
        return Math.min(Math.max(this.clientWidth || 640, 240), 640);
      }

      events() {
        return eventsOf(this.props?.points, this.props?.events?.key);
      }

      render() {
        const props = this.props;
        if (!props) return nothing;
        const points = listOf(props.points);
        const series = listOf(props.series);
        const engine = this._engine;
        const words = this.words();
        const drawable = this.drawable();
        const label = `${props.title ?? ""}: ${props.type === "calibration" ? drawable : points.length} points, ${series.length} series`;
        const status = drawable === 0 ? "empty" : this._svg ? "ready" : String(engine);

        // Nothing to draw (before a run, a run that found nothing, rows
        // with no value that can be drawn) reads as the empty text; the
        // skeleton is only the engine's pending load behind rows that exist.
        const plot =
          status === "empty"
            ? html`<p class="empty">${words.empty}</p>`
            : status === "ready"
              ? html`${this._svg}`
              : status === "failed"
                ? html`<p class="empty">${words.failed}</p>`
                : html`<div class="skeleton" aria-hidden="true"></div>`;
        const area = html`<div class="plot" data-status=${status}>${plot}</div>`;

        // The title, the notes and the table sit OUTSIDE the figure:
        // role="img" makes its descendants presentational, and a figure
        // with a figcaption may not have the role at all.
        return html`<div>
          ${this.renderControls()}
          <div class="heading">
            <p class="title">${props.title}</p>
            ${declared(props.simulated)
              ? html`<span class="am-badge" data-tone="warning" data-role="simulated">${words.simulated}</span>`
              : nothing}
          </div>
          ${declared(props.synthetic)
            ? html`<p class="synthetic" data-role="synthetic"><strong>${words.synthetic}.</strong> ${words.syntheticNote}</p>`
            : nothing}
          ${status === "ready" ? html`<figure role="img" aria-label=${label}>${area}</figure>` : area}
          ${this.renderNotes(words)} ${this.renderTable(props.title, points, series, words)}
        </div>`;
      }

      renderNotes(words) {
        const {type} = this.props;
        const notes = [
          type === "calibration" ? this.renderCalibrationNotes(words) : nothing,
          type === "dots" ? this.renderNotDrawn(this.marks().unreadable, words) : nothing,
          this.renderEvents(words),
        ].filter((note) => note !== nothing);
        return notes.length > 0 ? html`<div class="notes">${notes}</div>` : nothing;
      }

      renderNotDrawn(count, words) {
        if (count === 0) return nothing;
        return html`<p data-role="not-drawn">${words.notDrawn}: ${count}</p>`;
      }

      // A calibration is only as good as the rows behind it, so what is
      // missing is said in words: the buckets with nothing in them, those
      // that could not be read, and the thresholds with where they come
      // from and how old they are.
      renderCalibrationNotes(words) {
        const {points, x, bandSource, bandAge} = this.props;
        const rules = rulesOf(points, this.props.rules);
        const {drawn, noData, unreadable} = this.calibration();
        const missing = (key) => (listOf(points).some((row) => row?._masked?.[key]) ? words.hidden : words.notRecorded);
        const value = ({key}) => {
          const row = listOf(points).find((each) => each && !["", null, undefined].includes(each[key]));
          return row ? String(row[key]) : missing(key);
        };
        const facts =
          rules.length === 0 || listOf(points).length === 0
            ? []
            : [
                ...rules.map(({key, label, values}) => [label, values.length > 0 ? values.join(", ") : missing(key)]),
                ...[bandSource, bandAge].filter(Boolean).map((entry) => [entry.label ?? entry.key, value(entry)]),
              ];

        return html`
          ${facts.length > 0
            ? html`<p class="facts" data-role="thresholds">
                ${facts.map(([label, text]) => html`<span>${label}: <strong>${text}</strong></span>`)}
              </p>`
            : nothing}
          ${drawn.length > 0 ? html`<p>${words.calibrationNote}</p>` : nothing}
          ${noData.length > 0
            ? html`<p data-role="no-data">
                ${words.noData} (${x?.label ?? x?.key}): ${noData.map((at) => at ?? words.notRecorded).join(", ")}
              </p>`
            : nothing}
          ${this.renderNotDrawn(unreadable, words)}
        `;
      }

      renderEvents(words) {
        const {type, x} = this.props;
        const events = this.events();
        if (events.length === 0) {
          // No events is not the same as events the reader may not see.
          const hidden = listOf(this.props.points).some((row) => row?._masked?.[this.props.events?.key]);
          return hidden ? html`<p data-role="events">${words.events}: ${words.hidden}</p>` : nothing;
        }
        const scale = xScale(this.props.points, x?.key, {numeric: type === "dots"});

        return html`<ul aria-label=${words.events} data-role="events">
          ${events.map(
            ({at, label, tone}) => html`<li>
              <span class="swatch" aria-hidden="true" style=${TONES[tone] ? `background: var(${TONES[tone]})` : nothing}></span>
              <span>
                <span class="event-label">${label}</span>
                ${at ? (instant(at) ? formatDisplayValue(at, "datetime") : at) : words.notRecorded}
                ${fraction(scale, at) === null ? html`(${words.outside})` : nothing}
              </span>
            </li>`,
          )}
        </ul>`;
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
              label: this.words().run,
              size: "sm",
              onClick: () => send(this, run),
            })
          : nothing;

        return html`<div class="params">
          ${params.map((param) => {
            const value = model?.get(param.path) ?? "";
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

      renderTable(title, points, series, words) {
        const {type, x, count} = this.props;
        const keys = [...series, ...(type === "calibration" && count ? [count] : [])];
        // A forbidden value is "Hidden", a bucket with nothing in it has no
        // observed value to read out, whatever the row says.
        const cell = (point, key) => {
          if (point?._masked?.[key]) return words.hidden;
          const observed = type === "calibration" && key !== x?.key && key !== count?.key;
          return observed && number(point?.[count?.key]) === 0 ? words.noData : (point?.[key] ?? "");
        };

        return html`<div class="visually-hidden"><table>
          <caption>${title}</caption>
          <thead>
            <tr>
              <th scope="col">${x?.label ?? ""}</th>
              ${keys.map(({key, label}) => html`<th scope="col">${label ?? key}</th>`)}
            </tr>
          </thead>
          <tbody>
            ${points.map(
              (point) => html`<tr>
                <th scope="row">${[null, undefined, ""].includes(cell(point, x?.key)) ? words.notRecorded : cell(point, x?.key)}</th>
                ${keys.map(({key}) => html`<td>${cell(point, key)}</td>`)}
              </tr>`,
            )}
          </tbody>
        </table></div>`;
      }
    }

    customElements.define(tag, AshAdminChart);
  }

  defineChart();
}
