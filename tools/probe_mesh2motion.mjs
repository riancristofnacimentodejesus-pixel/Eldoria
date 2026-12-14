import { chromium } from "playwright";

const browser = await chromium.launch({ headless: true });
const page = await browser.newPage({ acceptDownloads: true });
const consoleErrors = [];
page.on("pageerror", error => consoleErrors.push(error.message));
page.on("console", message => {
  if (message.type() === "error") consoleErrors.push(message.text());
});

const inspect = async (label) => {
  const snapshot = await page.evaluate(() => ({
    title: document.title,
    url: location.href,
    bodyText: document.body.innerText.slice(0, 9000),
    inputs: [...document.querySelectorAll("input")].map(el => ({
      type: el.type, accept: el.accept, multiple: el.multiple,
      aria: el.getAttribute("aria-label"), id: el.id, name: el.name,
      visible: !!(el.offsetWidth || el.offsetHeight || el.getClientRects().length)
    })),
    buttons: [...document.querySelectorAll("button")].map(el => ({
      text: (el.innerText || "").trim(), aria: el.getAttribute("aria-label"),
      title: el.title, disabled: el.disabled
    })).slice(0, 80),
    selects: [...document.querySelectorAll("select")].map(el => ({
      id: el.id, value: el.value, options: [...el.options].map(o => ({text:o.text,value:o.value}))
    }))
  }));
  console.log(label + "=" + JSON.stringify(snapshot));
};

try {
  await page.goto("https://app.mesh2motion.org/", { waitUntil: "domcontentloaded", timeout: 90000 });
  await page.waitForTimeout(12000);
  await inspect("EXPLORE");
  const useModel = page.getByText("Use Your Model", { exact: true }).first();
  if (await useModel.count()) {
    await useModel.click();
    await page.waitForTimeout(5000);
    await inspect("USE_MODEL_SCREEN");
    const modelInput = page.locator('input[type="file"][accept*=".glb"]').first();
    if (await modelInput.count()) {
      await modelInput.setInputFiles("/tmp/eldoria-models/male.glb");
      await page.waitForTimeout(12000);
      await inspect("AFTER_MALE_UPLOAD");
    } else {
      console.log("UPLOAD_INPUT_NOT_FOUND");
    }
  } else {
    console.log("USE_MODEL_TAB_NOT_FOUND");
  }
  await page.screenshot({ path: "/tmp/mesh2motion-upload-probe.png", fullPage: false });
  console.log("BROWSER_ERRORS=" + JSON.stringify(consoleErrors));
} finally {
  await browser.close();
}
