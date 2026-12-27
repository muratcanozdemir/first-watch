// Clicks every demo of the built book in a real browser.
// Usage: python3 -I -m http.server -d book, then
//   PLAYWRIGHT=/path/to/node_modules/playwright-core node tools/demo_test.mjs http://localhost:8000
import { createRequire } from "node:module";
import { readdirSync, readFileSync } from "node:fs";

const { chromium } = createRequire(import.meta.url)(process.env.PLAYWRIGHT || "playwright-core");
const base = process.argv[2] || "http://localhost:8000";
const pages = readdirSync("doc").filter((f) => f.endsWith(".md") && readFileSync(`doc/${f}`, "utf8").includes("```python,demo"));

const browser = await chromium.launch({ channel: "chrome" });
let failures = 0;
const check = (ok, what) => { console.log(ok ? "ok  " : "FAIL", what); failures += !ok; };

for (const file of pages) {
  const page = await browser.newPage();
  const errors = [];
  page.on("pageerror", (e) => errors.push(e.message));
  await page.goto(`${base}/${file.replace(".md", ".html")}`);
  const box = page.locator(".demo-box");
  await box.getByRole("button", { name: "Run" }).click();
  await box.locator(".demo-bar button:first-child:enabled").waitFor({ timeout: 60000 });
  const out = await box.locator(".demo-output").textContent();
  check(!/Error|Traceback|no output|Could not/.test(out) && !errors.length, `${file}: ${out.trim().split("\n").at(-1)} ${errors}`);

  // A slider rewrites the code and runs it again.
  const before = await box.locator("textarea").inputValue();
  const slider = box.getByRole("slider").first();
  if (await box.getByRole("slider").count()) {
    await slider.fill(await slider.getAttribute("max"));
    await slider.dispatchEvent("change");
    await box.locator(".demo-bar button:first-child:enabled").waitFor({ timeout: 60000 });
    check((await box.locator("textarea").inputValue()) !== before, `${file}: a slider rewrites the code`);
    check((await box.locator(".demo-output").textContent()) !== out, `${file}: and the output follows`);
  }
  const url = page.url();
  await box.locator("textarea").press("ArrowRight");
  await page.waitForTimeout(500);
  check(page.url() === url, `${file}: arrow keys in the editor do not turn the page`);
  await page.close();
}
check(pages.length === 5, `${pages.length} pages with demos`);
await browser.close();
process.exit(failures ? 1 : 0);
