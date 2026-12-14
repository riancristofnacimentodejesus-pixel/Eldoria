import { chromium } from "playwright";

const browser = await chromium.launch({ headless: true });
const page = await browser.newPage({ acceptDownloads: true, viewport: { width: 640, height: 480 }, deviceScaleFactor: 1 });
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
      await page.waitForTimeout(8000);
      await inspect("AFTER_MALE_UPLOAD");
      const modelPreview = await page.screenshot({ type: "jpeg", quality: 22 });
      console.log("MODEL_PREVIEW_JPEG_BASE64=" + modelPreview.toString("base64"));
      const analyzeButton = page.getByRole("button", { name: "Analyze Import", exact: true });
      if (await analyzeButton.count() && await analyzeButton.isEnabled()) {
        await analyzeButton.click();
        await page.waitForTimeout(4000);
        await inspect("AFTER_ANALYZE_IMPORT");
        const closeAnalysis = page.getByText("Close", { exact: true }).last();
        if (await closeAnalysis.count()) await closeAnalysis.click();
      }
      const skeletonSelect = page.locator("#skeleton-selection");
      if (await skeletonSelect.count()) {
        await skeletonSelect.selectOption("human");
        await page.waitForTimeout(2000);
        await inspect("HUMAN_SKELETON_SELECTED");
      }
      const editButton = page.locator("#load-skeleton-button");
      if (await editButton.count() && await editButton.isEnabled()) {
        await editButton.click();
        await page.waitForTimeout(9000);
        await inspect("EDIT_SKELETON_SCREEN");
      } else {
        console.log("EDIT_SKELETON_BUTTON_DISABLED");
      }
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