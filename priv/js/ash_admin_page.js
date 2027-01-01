/**
 * How a page uses its window (3.72, `page_flow`, see "The shape of a page" in `AshA2ui.Layout`).
 *
 *   page   it scrolls, and nothing in it has a scrollbar of its own from top to bottom
 *   fit    it fills its window, and the columns of its splitView scroll
 *   (none) it scrolls, and each component keeps the height that it has of its own
 *
 * The page carries `data-flow`, and `data-fit` while there is room to divide: a window that is too small, or that a
 * browser's zoom makes small, scrolls as a page does. What the columns of a splitView do in a page that fits is set
 * by the `--am-fit-*` properties below, which they inherit, so that the page alone decides and they cannot differ.
 *
 * "Its window" is the box that the page scrolls in: the browser's window, or the nearest element around it that
 * scrolls, where a host has the page in a frame of its own.
 */

const FLOWS = ["page", "fit"];

/** The flow a component asks for, or null for none and for one that this version does not know. */
export const pageFlow = (props) => (FLOWS.includes(props?.flow) ? props.flow : null);

/** The room a page needs to be divided, in rem, unless a theme says otherwise. */
const MIN = {width: 48, height: 24};

export function pageFlowStyles(css) {
  return css`
    /* Nothing in the page scrolls from top to bottom by itself, whatever a theme gives it elsewhere. */
    :host([data-flow]) {
      --ash-admin-grid-max-height: none;
      --ash-admin-matrix-height: none;
      /* The graph's lists and not its drawing, which is nothing that scrolls and is nothing without a height. */
      --ash-admin-graph-scroll-height: none;
      --ash-admin-log-height: none;
    }
    @media not print {
      :host([data-fit]) {
        --am-fit-columns: 1 0 20rem;
        --am-fit-display: flex;
        --am-fit-row: 1 1 0;
        --am-fit-track: minmax(0, 1fr);
        --am-fit-align: stretch;
        --am-fit-scroll: auto;
        --am-fit-room: 3px;
        /* A heading sticks to the top of the column that scrolls, and not under what a host has over the page. */
        --ash-admin-nav-top: 0px;
        display: flex;
        flex-direction: column;
        block-size: var(--am-fit-height);
      }
      :host([data-fit]) > * {
        flex: none;
      }
      /* It scrolls when what is over the columns leaves them no room, and when there are no columns. */
      :host([data-fit]) .page-body {
        position: relative;
        /* The acts pinned to the page (3.73) are under what scrolls here, and not over it. */
        --am-pinned-height: 0px;
        flex: 1 1 0;
        min-block-size: 0;
        overflow-y: auto;
        /* Room for the line round what has the focus, which the edge would cut. */
        margin: calc(-1 * var(--am-fit-room));
        padding: var(--am-fit-room);
      }
    }
  `;
}

/** The element around `element`, out of the shadow tree that it is in. */
const around = (element) => element.assignedSlot ?? element.parentElement ?? element.getRootNode?.()?.host ?? null;

/** The elements around `element`, up to the one that it scrolls in, which is the last. */
export function scrollFrame(element) {
  const found = [];
  for (let each = around(element); each; each = around(each)) {
    found.push(each);
    if (each === document.scrollingElement) break;
    if (each !== document.body && /^(auto|scroll)$/.test(getComputedStyle(each).overflowY)) break;
  }
  return found;
}

const px = (value) => parseFloat(value) || 0;

/**
 * Keeps `host` as high as its window while its flow is `fit` and the window has room: `update(flow)` after each
 * drawing, `stop()` when the host leaves the page.
 */
export function createPageFit(host) {
  let observer = null;

  const least = (name, otherwise) => {
    const set = getComputedStyle(host).getPropertyValue(`--ash-admin-fit-min-${name}`).trim();
    const root = px(getComputedStyle(document.documentElement).fontSize) || 16;
    if (set === "") return otherwise * root;
    return set.endsWith("rem") ? px(set) * root : px(set);
  };

  const measure = () => {
    const elements = scrollFrame(host);
    const scroller = elements.at(-1);
    if (!scroller) return;
    const whole = scroller === document.scrollingElement;
    const top = host.getBoundingClientRect().top - (whole ? 0 : scroller.getBoundingClientRect().top + scroller.clientTop);
    // What the elements around the page keep under it: a page as high as the window would scroll by that much.
    const under = elements.reduce((sum, each) => {
      const style = getComputedStyle(each);
      const outside = each === scroller ? 0 : px(style.marginBottom) + px(style.borderBottomWidth);
      return sum + px(style.paddingBottom) + outside;
    }, 0);
    const height = Math.floor((whole ? window.innerHeight : scroller.clientHeight) - (top + scroller.scrollTop) - under);
    const fits = host.clientWidth >= least("width", MIN.width) && height >= least("height", MIN.height);
    host.style.setProperty("--am-fit-height", `${height}px`);
    host.toggleAttribute("data-fit", fits);
  };

  const stop = () => {
    if (!observer) return;
    observer.disconnect();
    observer = null;
    window.removeEventListener("resize", measure);
    host.removeAttribute("data-fit");
    host.style.removeProperty("--am-fit-height");
  };

  const update = (flow) => {
    if (flow) host.setAttribute("data-flow", flow);
    else host.removeAttribute("data-flow");
    if (flow !== "fit") return stop();
    if (!observer) {
      observer = new ResizeObserver(measure);
      for (const each of [host, ...scrollFrame(host)]) observer.observe(each);
      window.addEventListener("resize", measure);
    }
    measure();
  };

  return {update, stop};
}
