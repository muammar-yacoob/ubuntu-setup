#!/usr/bin/env node
// Reusable marketing-screenshot capturer.
// Recipe matches the SparkGames Market-session pipeline:
//   1280x800 viewport, deviceScaleFactor 2, real production URL, let animations settle.
//
// Usage:
//   screenshot <url> <output.png> [--full] [--selector "css"] [--wait ms]
//
// Examples:
//   screenshot https://sellular.online ~/Pictures/Screenshots/sellular-hero.png
//   screenshot https://viral-cat.com/dashboard dash.png --full
//   screenshot https://bottled.email pricing.png --selector "#pricing" --wait 1500

const { chromium } = require('playwright');
const path = require('path');

function parseArgs(argv) {
  const [url, out, ...rest] = argv;
  if (!url || !out) {
    console.error('Usage: screenshot <url> <output.png> [--full] [--selector "css"] [--wait ms]');
    process.exit(1);
  }
  const opts = { url, out: path.resolve(out), full: false, selector: null, wait: 800 };
  for (let i = 0; i < rest.length; i++) {
    if (rest[i] === '--full') opts.full = true;
    else if (rest[i] === '--selector') opts.selector = rest[++i];
    else if (rest[i] === '--wait') opts.wait = parseInt(rest[++i], 10);
  }
  return opts;
}

(async () => {
  const opts = parseArgs(process.argv.slice(2));

  const browser = await chromium.launch();
  const context = await browser.newContext({
    viewport: { width: 1280, height: 800 },
    deviceScaleFactor: 2,
  });
  const page = await context.newPage();

  await page.goto(opts.url, { waitUntil: 'networkidle' });
  // Let animations/lazy content settle rather than freezing mid-transition
  // (this exact trap parked a mascot on top of a CTA in the SparkAI capture).
  await page.waitForTimeout(opts.wait);

  if (opts.selector) {
    const el = await page.$(opts.selector);
    if (!el) {
      console.error(`Selector not found: ${opts.selector}`);
      process.exit(1);
    }
    await el.screenshot({ path: opts.out });
  } else {
    await page.screenshot({ path: opts.out, fullPage: opts.full });
  }

  await browser.close();
  console.log(`Saved: ${opts.out}`);
})();
