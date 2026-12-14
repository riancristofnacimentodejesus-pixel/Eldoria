import { chromium } from "playwright";

const browser = await chromium.launch({ headless: true });
const page = await browser.newPage({ acceptDownloads: true });
const consoleErrors = [];
page.on("pageerror", error => consoleErrors.push(error.message));
page.on("console", message => {
  if (message.type() === "error") consoleErrors.push(message.text());
});

try {
  await page.goto("https://app.mesh2motion.org/", { waitUntil: "domcontentloaded", timeout: 90000 });
  await page.waitForTimeout(15000);
  const snapshot = await page.evaluate(() => ({
    title: document.title,
    url: location.href,
    bodyText: document.body.innerText.slice(0, 12000),
    inputs: [...document.querySelectorAll("input")].map(el => ({
      type: el.type, accept: el.accept, multiple: el.multiple,
      aria: el.getAttribute("aria-label"), id: el.id, name: el.name,
      visible: !!(el.offsetWidth || el.offsetHeight || el.getClientRects().length)
    })),
    buttons: [...document.querySelectorAll("button")].map(el => ({
      text: (el.innerText || "").trim(), aria: el.getAttribute("aria-label"),
      title: el.title, disabled: el.disabled
    })).slice(0, 100),
    selects: [...document.querySelectorAll("select")].map(el => ({
      value: el.value, options: [...el.options].map(o => o.text).slice(0, 30)
    }))
  }));
  console.log("MESH2MOTION_PROBE=" + JSON.stringify(snapshot));
  console.log("BROWSER_ERRORS=" + JSON.stringify(consoleErrors));
} finally {
  await browser.close();
}
