/**
 * Admin catalog 3.41: a form field that takes files (`fileUpload`, see
 * `AshA2ui.Upload`).
 *
 * A drop zone (a button that opens the file picker, and a drop target),
 * then the chosen files, each with its file-type icon, name, type and size,
 * a Preview that opens the file in a drawer, and a Remove that takes it off
 * at once. Each file is checked as it is chosen, on its own: one the field
 * does not take is listed with its own error and left out, and the files
 * already chosen stay.
 *
 * The files live in the upload store (`ash_a2ui_uploads.js`), by surface
 * and field, not in the data model: the element writes their descriptions
 * (`[{id, name, type, size}]`) to its `value` binding (`/form/<field>`)
 * whenever the store changes, and writes them back when something else
 * rewrites that path while files are held (a refresh, the page drawn
 * again after a live navigation). The hook sends the files themselves
 * with the form's submit. Every word is the server's (`texts`), and the
 * field's error (`/errors/<field>`) shows under the zone, as on the other
 * admin inputs.
 *
 * Props: `label`, `value` (binding), `field`, `multiple`, `accept`,
 * `maxFileSize`, `maxFiles`, `hint`, `texts` ({choose, drop, preview,
 * remove, close, noPreview, notAccepted, tooLarge, tooMany, failed}).
 */

import {CELL_ICONS} from "./ash_admin_tokens.js";
import {
  addFiles,
  chosenFiles,
  describe,
  fileIcon,
  kindText,
  removeFile,
  sizeText,
  sortChosen,
  uploadKey,
  watchFiles,
} from "./ash_a2ui_uploads.js";

const UPLOAD_PATH = "M10 13V4 M6.5 7.5 10 4l3.5 3.5 M4 13v2.5a1 1 0 0 0 1 1h10a1 1 0 0 0 1-1V13";
const EYE_PATH =
  "M2 10s3-5.5 8-5.5 8 5.5 8 5.5-3 5.5-8 5.5S2 10 2 10z M10 12.25a2.25 2.25 0 1 0 0-4.5 2.25 2.25 0 0 0 0 4.5z";
const TRASH_PATH = "M4 6h12 M8 6V4.5h4V6 M5.5 6l.75 10h7.5l.75-10 M8.5 9v4.5 M11.5 9v4.5";
const CLOSE_PATH = "M5 5l10 10 M15 5L5 15";

/** Whether the browser can show a file of this type in the drawer. */
export function previewable(file) {
  const type = String(file?.type ?? "");
  return (
    type === "application/pdf" ||
    type.startsWith("image/") ||
    type.startsWith("text/") ||
    type.startsWith("audio/") ||
    type.startsWith("video/")
  );
}

/** Whether two field values describe the same files. */
export function sameFiles(a, b) {
  const left = Array.isArray(a) ? a : [];
  const right = Array.isArray(b) ? b : [];
  return left.length === right.length && left.every((item, index) => item?.id === right[index]?.id);
}

export function defineFileUploadElement({
  A2uiLitElement,
  A2uiController,
  lit,
  api,
  tag,
  styles,
  applyWeight,
  bindingPath,
  syncFieldError,
  teardownFieldError,
  fieldErrors,
}) {
  if (!api || customElements.get(tag)) return;
  const {html, css, nothing} = lit;
  // The <path> sits in the <svg>'s own template, so it is drawn in the SVG namespace.
  const icon = (d) =>
    html`<svg class="icon" viewBox="0 0 20 20" aria-hidden="true" focusable="false"><path d=${d}></path></svg>`;

  class AshAdminFileUpload extends A2uiLitElement {
    static styles = [
      ...styles,
      css`
        :host {
          display: block;
        }
        .icon {
          width: 1.25rem;
          height: 1.25rem;
          fill: none;
          stroke: currentColor;
          stroke-width: 1.5;
          stroke-linecap: round;
          stroke-linejoin: round;
          flex: none;
        }
        .zone {
          display: flex;
          flex-direction: column;
          align-items: center;
          gap: var(--am-space-2xs);
          padding: var(--am-space-l) var(--am-space-m);
          border: 1px dashed var(--am-border-strong);
          border-radius: var(--am-radius-m);
          background: var(--am-surface);
          text-align: center;
          color: var(--am-text);
        }
        .zone[data-dragging] {
          border-color: var(--am-primary);
          background: var(--am-primary-subtle);
        }
        .zone[data-invalid] {
          border-color: var(--am-error);
          background: var(--am-error-subtle);
        }
        .zone .icon {
          color: var(--am-text-muted);
        }
        .choose {
          font: inherit;
          font-weight: var(--am-font-weight-medium);
          color: var(--am-link);
          background: none;
          border: none;
          padding: 0;
          cursor: pointer;
        }
        .choose:hover {
          color: var(--am-link-hover);
          text-decoration: underline;
        }
        .choose:focus-visible,
        .file-action:focus-visible,
        .drawer-close:focus-visible {
          outline: 2px solid var(--am-focus);
          outline-offset: 2px;
        }
        .hint {
          font-size: var(--am-font-size-xs);
          color: var(--am-text-muted);
        }
        .files {
          list-style: none;
          margin: 0;
          padding: var(--am-space-xs) var(--am-space-m);
          border: 1px solid var(--am-border);
          border-top: none;
          border-radius: 0 0 var(--am-radius-m) var(--am-radius-m);
          background: var(--am-surface);
        }
        .file {
          display: flex;
          align-items: center;
          gap: var(--am-space-s);
          padding: var(--am-space-xs) 0;
        }
        .file .icon {
          width: 2rem;
          height: 2rem;
          color: var(--am-text-muted);
        }
        .file[data-refused] .icon {
          color: var(--am-error);
        }
        .file-text {
          display: flex;
          flex-direction: column;
          min-width: 0;
          flex: 1;
        }
        .file-name {
          overflow-wrap: anywhere;
        }
        .file-meta {
          font-size: var(--am-font-size-xs);
          color: var(--am-text-muted);
        }
        .file-error {
          font-size: var(--am-font-size-xs);
          color: var(--am-error);
          font-weight: var(--am-font-weight-medium);
        }
        .file-action {
          display: inline-flex;
          align-items: center;
          gap: var(--am-space-2xs);
          font: inherit;
          color: var(--am-link);
          background: none;
          border: none;
          padding: var(--am-space-2xs);
          cursor: pointer;
          border-radius: var(--am-radius-s);
        }
        .file-action[data-a2ui-upload-remove] {
          color: var(--am-destructive-text);
        }
        .file-action:hover {
          background: var(--am-hover-tint);
        }
        .drawer-backdrop {
          position: fixed;
          inset: 0;
          background: color-mix(in srgb, var(--am-text) 30%, transparent);
          z-index: 1000;
        }
        .drawer {
          position: fixed;
          top: 0;
          right: 0;
          bottom: 0;
          width: min(48rem, 100vw);
          display: flex;
          flex-direction: column;
          background: var(--am-surface);
          box-shadow: var(--am-shadow-3);
          z-index: 1001;
        }
        .drawer-header {
          display: flex;
          align-items: center;
          gap: var(--am-space-s);
          padding: var(--am-space-s) var(--am-space-m);
          border-bottom: 1px solid var(--am-border);
        }
        .drawer-title {
          flex: 1;
          margin: 0;
          font-size: var(--am-font-size-m);
          font-weight: var(--am-font-weight-semibold);
          overflow-wrap: anywhere;
        }
        .drawer-close {
          display: inline-flex;
          background: none;
          border: none;
          padding: var(--am-space-2xs);
          cursor: pointer;
          color: var(--am-text);
          border-radius: var(--am-radius-s);
        }
        .drawer-body {
          flex: 1;
          display: flex;
          min-height: 0;
          background: var(--am-surface-sunken);
        }
        .drawer-body iframe,
        .drawer-body img,
        .drawer-body video {
          flex: 1;
          width: 100%;
          border: none;
          object-fit: contain;
        }
        .drawer-empty {
          margin: auto;
          padding: var(--am-space-l);
          color: var(--am-text-muted);
          text-align: center;
        }
      `,
    ];

    createController() {
      return new A2uiController(this, api);
    }

    get surface() {
      return this.context?.dataContext?.surface;
    }

    /** The upload store key of this field, or null before the surface is known. */
    uploadKey() {
      const surfaceId = this.surface?.id;
      const field = this.controller?.props?.field;
      return surfaceId && field ? uploadKey(surfaceId, field) : null;
    }

    /** The field's chosen files, `[{id, file}]`. */
    files() {
      const key = this.uploadKey();
      return key ? chosenFiles(key) : [];
    }

    /** The files refused at the last choice, `[{file, problem}]`. */
    refused() {
      return this._amRefused || [];
    }

    connectedCallback() {
      super.connectedCallback();
      this._amUnwatch = watchFiles((key) => {
        if (key === this.uploadKey()) this.requestUpdate();
      });
    }

    disconnectedCallback() {
      super.disconnectedCallback?.();
      this._amUnwatch?.();
      this._amUnwatch = null;
      teardownFieldError(this);
      this.closePreview();
    }

    willUpdate(changedProperties) {
      super.willUpdate(changedProperties);
      applyWeight(this, this.controller?.props);
      syncFieldError(this);
      this.syncValue();
    }

    /** Writes the chosen files' descriptions to the value binding when it says otherwise. */
    syncValue() {
      const dataModel = this.surface?.dataModel;
      const path = bindingPath(this.context?.componentModel?.properties?.value);
      if (!dataModel || !path || !this.uploadKey()) return;
      const described = describe(this.files());
      if (!sameFiles(dataModel.get(path), described)) dataModel.set(path, described);
    }

    /** Takes chosen files: those the field takes are kept, each refused one listed with its problem. */
    choose(files) {
      const key = this.uploadKey();
      const props = this.controller?.props;
      if (!key || !props) return;
      const {taken, refused} = sortChosen(props, [...(files || [])], this.files().length);
      this._amRefused = refused;
      if (taken.length > 0) addFiles(key, taken, {replace: !props.multiple});
      this.requestUpdate();
    }

    remove(id) {
      const key = this.uploadKey();
      if (key) removeFile(key, id);
    }

    dismiss(index) {
      this._amRefused = this.refused().filter((_entry, at) => at !== index);
      this.requestUpdate();
    }

    openPicker() {
      this.renderRoot?.querySelector("[data-a2ui-upload-input]")?.click();
    }

    preview(id, opener) {
      const entry = this.files().find((item) => item.id === id);
      if (!entry) return;
      this.closePreview();
      const url = previewable(entry.file) && typeof URL?.createObjectURL === "function"
        ? URL.createObjectURL(entry.file)
        : null;
      this._amPreview = {id, file: entry.file, url, opener};
      this.requestUpdate();
      this.updateComplete.then(() => this.renderRoot?.querySelector(".drawer-close")?.focus());
    }

    closePreview() {
      const preview = this._amPreview;
      if (!preview) return;
      this._amPreview = null;
      if (preview.url && typeof URL?.revokeObjectURL === "function") URL.revokeObjectURL(preview.url);
      this.requestUpdate();
      preview.opener?.focus?.();
    }

    render() {
      const props = this.controller?.props;
      if (!props) return nothing;
      const texts = props.texts || {};
      const id = this.context?.componentModel?.id || "file-upload";
      const errors = fieldErrors(props, this._amErrText);
      const files = this.files();
      const refused = this.refused();
      const invalid = errors.length > 0 || refused.length > 0;
      const accept = Array.isArray(props.accept) && props.accept.length > 0 ? props.accept.join(",") : nothing;

      return html`
        <div class="field">
          ${props.label ? html`<span class="field-label" id=${`${id}-label`}>${props.label}</span>` : nothing}
          <div
            class="zone"
            data-a2ui-upload-zone
            ?data-dragging=${this._amDragging}
            ?data-invalid=${invalid}
            @dragover=${(event) => {
              event.preventDefault();
              if (!this._amDragging) {
                this._amDragging = true;
                this.requestUpdate();
              }
            }}
            @dragleave=${() => {
              this._amDragging = false;
              this.requestUpdate();
            }}
            @drop=${(event) => {
              event.preventDefault();
              this._amDragging = false;
              this.choose(event.dataTransfer?.files);
            }}
          >
            ${icon(UPLOAD_PATH)}
            <button
              type="button"
              class="choose"
              aria-describedby=${errors.length > 0 ? `${id}-error` : nothing}
              @click=${() => this.openPicker()}
            >
              ${texts.choose}
            </button>
            <span>${texts.drop}</span>
            ${props.hint ? html`<span class="hint">${props.hint}</span>` : nothing}
            <input
              type="file"
              hidden
              data-a2ui-upload-input
              aria-labelledby=${props.label ? `${id}-label` : nothing}
              ?multiple=${props.multiple}
              accept=${accept}
              @change=${(event) => {
                this.choose(event.target.files);
                event.target.value = "";
              }}
            />
          </div>
          ${errors.length > 0 ? html`<div class="error" id=${`${id}-error`}>${errors[0]}</div>` : nothing}
          ${files.length > 0 || refused.length > 0
            ? html`<ul class="files" aria-labelledby=${props.label ? `${id}-label` : nothing}>
                ${refused.map(({file, problem}, index) => this.renderRefused(file, texts[problem], texts, id, index))}
                ${files.map(({id: fileId, file}) => this.renderFile(fileId, file, texts, id))}
              </ul>`
            : nothing}
        </div>
        ${this.renderDrawer(texts)}
      `;
    }

    renderFile(fileId, file, texts, id) {
      const nameId = `${id}-${fileId}-name`;
      return html`<li class="file" data-a2ui-upload-file=${fileId}>
        ${icon(CELL_ICONS[fileIcon(file)].join(" "))}
        <span class="file-text">
          <span class="file-name" id=${nameId}>${file.name}</span>
          <span class="file-meta">${kindText(file)} · ${sizeText(file.size)}</span>
        </span>
        <button
          type="button"
          class="file-action"
          data-a2ui-upload-preview
          aria-describedby=${nameId}
          @click=${(event) => this.preview(fileId, event.currentTarget)}
        >
          ${texts.preview} ${icon(EYE_PATH)}
        </button>
        <button
          type="button"
          class="file-action"
          data-a2ui-upload-remove
          aria-label=${texts.remove}
          aria-describedby=${nameId}
          @click=${() => this.remove(fileId)}
        >
          ${icon(TRASH_PATH)}
        </button>
      </li>`;
    }

    renderRefused(file, message, texts, id, index) {
      const nameId = `${id}-refused-${index}-name`;
      return html`<li class="file" data-refused data-a2ui-upload-refused=${index}>
        ${icon(CELL_ICONS[fileIcon(file)].join(" "))}
        <span class="file-text">
          <span class="file-name" id=${nameId}>${file.name}</span>
          <span class="file-error" role="alert">${message}</span>
        </span>
        <button
          type="button"
          class="file-action"
          data-a2ui-upload-remove
          aria-label=${texts.remove}
          aria-describedby=${nameId}
          @click=${() => this.dismiss(index)}
        >
          ${icon(TRASH_PATH)}
        </button>
      </li>`;
    }

    renderDrawer(texts) {
      const preview = this._amPreview;
      if (!preview) return nothing;
      const {file, url} = preview;
      const type = String(file?.type ?? "");
      let body;
      if (!url) body = html`<p class="drawer-empty" data-a2ui-upload-no-preview>${texts.noPreview}</p>`;
      else if (type.startsWith("image/")) body = html`<img src=${url} alt=${file.name} />`;
      else if (type.startsWith("video/") || type.startsWith("audio/"))
        body = html`<video src=${url} controls></video>`;
      else body = html`<iframe src=${url} title=${file.name}></iframe>`;

      return html`
        <div class="drawer-backdrop" @click=${() => this.closePreview()}></div>
        <div
          class="drawer"
          role="dialog"
          aria-modal="true"
          aria-label=${file.name}
          data-a2ui-upload-drawer
          @keydown=${(event) => {
            if (event.key === "Escape") {
              event.stopPropagation();
              this.closePreview();
            }
          }}
        >
          <div class="drawer-header">
            <h2 class="drawer-title">${file.name}</h2>
            <button type="button" class="drawer-close" aria-label=${texts.close} @click=${() => this.closePreview()}>
              ${icon(CLOSE_PATH)}
            </button>
          </div>
          <div class="drawer-body">${body}</div>
        </div>
      `;
    }
  }

  customElements.define(tag, AshAdminFileUpload);
}
