import {expect, fireEvent, userEvent, waitFor} from "storybook/test";

import {at, componentMeta, drawn, find, textOf} from "../../support/surface.js";

export default {title: "Catalog/timeScrubber", ...componentMeta("timeScrubber")};

const MARKS = [
  {at: "2026-10-18T04:00:00Z", label: "Release 13", tone: "info", description: ""},
  {at: "2026-10-17T12:30:00.123456Z", label: "Release 12", tone: "info", description: "Rolled out to every region"},
  {at: "2026-10-17T08:00:00Z", label: "Price list changed", tone: "warning", description: ""},
  {at: "2026-10-17T02:15:00Z", label: "Import failed", tone: "danger", description: ""},
];

const tape = (more = {}) => ({
  status: "ok",
  from: "2026-10-17T00:00:00Z",
  to: "2026-10-18T10:00:00Z",
  asOf: "",
  liveEnd: true,
  readout: "Live: now",
  input: "",
  notices: [],
  marks: MARKS,
  ...more,
});

const story = (state, {args = {}, ...parameters} = {}) => ({
  args: {label: "Releases", tape: at("/tape/releases"), moveAction: {name: "tape", context: {component: "releases"}}, ...args},
  parameters: {data: {tape: {releases: state}}, ...parameters},
});

const slider = (canvasElement) => find(canvasElement, "input[type='range']");
const button = async (canvasElement, name) => {
  const surface = await drawn(canvasElement);
  return waitFor(() => {
    const found = [...deepButtons(surface)].find((element) => textOf(element).startsWith(name));
    expect(found, `no button ${name}`).toBeTruthy();
    return found;
  });
};
function* deepButtons(root) {
  for (const element of root.querySelectorAll("*")) {
    if (element.matches("button")) yield element;
    if (element.shadowRoot) yield* deepButtons(element.shadowRoot);
  }
}

/** The page is live: the handle is at the right-hand end, which is now. */
export const Default = {
  ...story(tape()),
  play: async ({canvasElement}) => {
    const input = await slider(canvasElement);
    await expect(input.value).toBe("1000");
    await expect(input).toHaveAttribute("aria-valuetext", "Live: now");
    await expect(textOf(await drawn(canvasElement))).toContain("Release 12");
  },
};

/** The page shows an earlier moment, one that is marked. The way back is beside it. */
export const Pinned = {
  ...story(tape({asOf: "2026-10-17T12:30:00.123456Z"})),
  play: async ({canvasElement, args}) => {
    const input = await slider(canvasElement);
    await expect(input.getAttribute("aria-valuetext")).toMatch(/^As of .*2026.*, Release 12$/);
    await userEvent.click(await button(canvasElement, "Return to now"));
    await expect(args.onAction).toHaveBeenCalledWith({name: "tape", context: {component: "releases", now: true}});
  },
};

/** With the keyboard the handle moves and says the moment. Nothing is sent before Enter or the button. */
export const Choosing = {
  ...story(tape()),
  play: async ({canvasElement, args}) => {
    const input = await slider(canvasElement);
    input.focus();
    fireEvent.keyDown(input, {key: "Home"});
    await waitFor(() => expect(input.getAttribute("aria-valuetext")).toMatch(/2026/));
    fireEvent.input(input, {target: {value: "367"}});
    fireEvent.change(input);
    await waitFor(() => expect(input.getAttribute("aria-valuetext")).toMatch(/, Release 12$/));
    await expect(args.onAction).not.toHaveBeenCalled();
    await expect(textOf(await drawn(canvasElement))).toContain("Not shown yet:");
    fireEvent.keyDown(input, {key: "Enter"});
    // The mark's own instant, to the microsecond.
    await expect(args.onAction).toHaveBeenCalledWith({
      name: "tape",
      context: {component: "releases", at: "2026-10-17T12:30:00.123456Z"},
    });
  },
};

/** The window ended some time ago: its right-hand end is a moment like any other, and the page is live beyond it. */
export const EndedWindow = {
  ...story(
    tape({
      liveEnd: false,
      notices: [],
      marks: [{at: "2026-10-19T09:00:00Z", label: "Release 14", tone: "info", description: ""}, ...MARKS],
    }),
  ),
  play: async ({canvasElement, args}) => {
    const input = await slider(canvasElement);
    await expect(textOf(await drawn(canvasElement))).toContain("after this window");
    input.focus();
    fireEvent.keyDown(input, {key: "End"});
    await waitFor(() => expect(input.getAttribute("aria-valuetext")).toMatch(/2026/));
    fireEvent.keyDown(input, {key: "Enter"});
    await expect(args.onAction).toHaveBeenCalledWith({
      name: "tape",
      context: {component: "releases", at: "2026-10-18T10:00:00Z"},
    });
  },
};

/** A window with no moments in it has a track, and says that nothing is marked. */
export const NoMoments = {
  ...story(tape({marks: [], notices: [{text: "No moments are marked in this window."}]})),
  play: async ({canvasElement}) => {
    await slider(canvasElement);
    await expect(textOf(await drawn(canvasElement))).toContain("No moments are marked");
  },
};

/** A window with no time in it has no track. */
export const EmptyWindow = {
  ...story(
    tape({
      status: "empty",
      to: "2026-10-17T00:00:00Z",
      liveEnd: false,
      notices: [{text: "There is no time between the start and the end of this window."}],
      marks: [],
    }),
  ),
  play: async ({canvasElement}) => {
    const text = textOf(await drawn(canvasElement));
    await expect(text).toContain("There is no time");
    await expect([...deepButtons(canvasElement)]).toHaveLength(0);
  },
};

/** The source could not be read. There is no track, and the page still says what it shows. */
export const Failed = {
  ...story(
    tape({
      status: "failed",
      from: "",
      to: "",
      asOf: "2026-10-17T12:30:00Z",
      liveEnd: false,
      notices: [{text: "The stretch of time this covers could not be read."}, {text: "The moments could not be read."}],
      marks: [],
    }),
  ),
  play: async ({canvasElement}) => {
    await expect(textOf(await drawn(canvasElement))).toContain("could not be read");
    await button(canvasElement, "Return to now");
  },
};

/** No state at all, as before the first answer or with a wrong binding. */
export const Unreadable = {
  ...story(null),
  play: async ({canvasElement}) => {
    await expect(textOf(await drawn(canvasElement))).toContain("This timeline could not be read.");
  },
};

/** A moment whose name the reader may not see is there, and says so. One that could not be read is counted. */
export const Masked = story(
  tape({
    notices: [{text: "2 moments could not be read and are left out."}],
    marks: [MARKS[0], {...MARKS[1], label: "Hidden", description: ""}, MARKS[2]],
  }),
);

const LONG = "Donaudampfschifffahrtsgesellschaftskapitänsmütze was renamed in every contract that had ever mentioned it, at the request of the archive";

export const LongText = story(
  tape({
    asOf: MARKS[1].at,
    marks: [MARKS[0], {...MARKS[1], label: LONG, description: LONG}, MARKS[2]],
  }),
  {args: {label: LONG}},
);

/** The first twelve are listed; the rest on request. */
export const ManyMoments = {
  ...story(
    tape({
      marks: Array.from({length: 40}, (_, index) => ({
        at: new Date(Date.UTC(2026, 9, 18, 9) - index * 47 * 60_000).toISOString(),
        label: `Change ${40 - index}`,
        tone: ["info", "success", "warning", "danger", "neutral"][index % 5],
        description: "",
      })),
    }),
  ),
  play: async ({canvasElement}) => {
    await userEvent.click(await button(canvasElement, "Show all moments (40)"));
    await waitFor(() => expect(textOf(canvasElement)).toMatch(/Change 1 /));
  },
};

export const Narrow = story(tape({asOf: MARKS[2].at}), {width: 360});

export const NarrowChoosing = {
  ...story(tape(), {width: 360}),
  play: async ({canvasElement}) => {
    const input = await slider(canvasElement);
    fireEvent.input(input, {target: {value: "600"}});
    await waitFor(async () => expect(textOf(await drawn(canvasElement))).toContain("Not shown yet:"));
  },
};
