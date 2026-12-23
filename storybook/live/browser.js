// A Chromium that a test in another language drives (AshA2ui.Test.Live.Browser). Each line on stdin is a JSON string, the
// body of an async function of `page`. Each line on stdout is what came of it: {"ok": value} or {"error": text}. It ends
// when stdin does.

import {createInterface} from "node:readline";
import {chromium} from "playwright";

const browser = await chromium.launch({executablePath: process.env.STORYBOOK_CHROMIUM || undefined});
const page = await browser.newPage({viewport: {width: 1280, height: 900}});
page.setDefaultTimeout(15_000);
page.on("pageerror", (error) => console.error(`page: ${error}`));
page.on("console", (message) => message.type() === "error" && console.error(`console: ${message.text()}`));

const AsyncFunction = (async () => {}).constructor;

for await (const line of createInterface({input: process.stdin})) {
  let answer;
  try {
    answer = {ok: (await new AsyncFunction("page", JSON.parse(line))(page)) ?? null};
  } catch (error) {
    const shown = await page.locator("body").innerText({timeout: 1_000}).catch(() => "");
    answer = {error: `${error?.message ?? error}\n\nThe page:\n${shown}`};
  }
  process.stdout.write(`${JSON.stringify(answer)}\n`);
}

await browser.close();
