import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import test from 'node:test';
import { setTimeout as sleep } from 'node:timers/promises';
import { chromium, request } from 'playwright';

const web = 'http://127.0.0.1:' + Number(process.env.VACUNAPLUS_TEST_WEB_PORT || 41287);
const api = 'http://127.0.0.1:' + Number(process.env.VACUNAPLUS_TEST_API_PORT || 54321);
const key = process.env.PUBLISHABLE_KEY || process.env.ANON_KEY;
assert.ok(key, 'Usar la clave publicable local');
let navigation = 0;

async function auth(email, password) {
  const client = await request.newContext();
  try {
    const res = await client.post(api + '/auth/v1/token?grant_type=password', {
      headers: { apikey: key }, data: { email, password },
    });
    assert.equal(res.status(), 200, 'Auth local no emitió sesión');
    return await res.json();
  } finally {
    await client.dispose();
  }
}

async function contextFor(browser, width, session) {
  const context = await browser.newContext({
    viewport: { width, height: 900 },
    storageState: session ? {
      cookies: [], origins: [{
        origin: web,
        localStorage: [{ name: 'sb-127-auth-token', value: JSON.stringify(session) }],
      }],
    } : undefined,
  });
  context.setDefaultTimeout(12000);
  await context.route('**/*', route => {
    const url = new URL(route.request().url());
    return [web, api].includes(url.origin) || ['data:', 'blob:'].includes(url.protocol)
      ? route.continue() : route.abort();
  });
  return context;
}

async function open(page, route) {
  await page.goto(web + '/?e2e=' + (++navigation) + '#' + route);
  const semantics = page.locator('flt-semantics-placeholder');
  await semantics.waitFor({ state: 'attached' });
  await semantics.evaluate(node => node.click());
}

async function visible(page, match) {
  let snapshot;
  for (let attempt = 0; attempt < 35; attempt++) {
    snapshot = await page.locator('body').ariaSnapshot();
    if (match.test(snapshot)) return;
    await sleep(150);
  }
  assert.match(snapshot, match);
}

test('Flutter regional conectado en Chromium con Auth local', { timeout: 90000 }, async t => {
  const browser = await chromium.launch({ executablePath: process.env.CHROME_EXECUTABLE || undefined });
  t.after(() => browser.close());
  const coord = await auth('test.coordinacion@example.com', 'SoloLocal123!');
  const personal = await auth('ana.torres@example.com', 'salud123');

  await t.test('una URL administrativa anónima devuelve el formulario tras recarga', async () => {
    const context = await contextFor(browser, 360);
    try {
      const page = await context.newPage();
      await open(page, '/regional');
      await visible(page, /Ingresar/);
      await page.reload();
      await page.locator('flt-semantics-placeholder').evaluate(node => node.click());
      await visible(page, /Ingresar/);
      assert.doesNotMatch(await page.locator('body').ariaSnapshot(), /Operaciones sensibles|Reposiciones pendientes/);
    } finally {
      await context.close();
    }
  });

  await t.test('coordinación consulta su resumen y encuentra el control TOTP en los tres anchos', async () => {
    for (const width of [360, 768, 1280]) {
      const context = await contextFor(browser, width, coord);
      try {
        const page = await context.newPage();
        await open(page, '/');
        await visible(page, /Sesión AAL1: operaciones sensibles bloqueadas/);
        await visible(page, /Verificar autenticador TOTP/);
        await visible(page, /Reposiciones pendientes/);
        await visible(page, /datos sintéticos de prueba/);
        assert.equal(await page.evaluate(() => document.documentElement.scrollWidth), width);
        if (width === 1280 && process.env.VACUNAPLUS_BROWSER_REPORT) {
          await page.screenshot({ path: process.env.VACUNAPLUS_BROWSER_REPORT + '/coordinacion.png' });
        }
      } finally {
        await context.close();
      }
    }
  });

  await t.test('el local sanitario y el estado predictivo conservan sus límites', async () => {
    const clinic = await contextFor(browser, 1280, personal);
    const region = await contextFor(browser, 1280, coord);
    try {
      const clinicPage = await clinic.newPage();
      await open(clinicPage, '/');
      await clinicPage.getByRole('button', { name: 'Registrar vacunación', exact: true }).click();
      await visible(clinicPage, /SOLO PRUEBAS LOCALES CON DATOS SINTÉTICOS/);
      await visible(clinicPage, /Seleccionar campaña/);
      const regionalPage = await region.newPage();
      await open(regionalPage, '/');
      await visible(regionalPage, /Reposiciones pendientes/);
      await regionalPage.getByRole('button', { name: 'Reportes', exact: true }).focus();
      await regionalPage.keyboard.press('Enter');
      const exportButton = regionalPage.getByRole('button', { name: 'Exportar CSV agregado' });
      const csvDownload = regionalPage.waitForEvent('download');
      await exportButton.click();
      const csv = await readFile(await (await csvDownload).path(), 'utf8');
      assert.match(csv, /municipio,dosis_registradas,stock_no_vencido/);
      assert.doesNotMatch(csv, /TEST-PILOTO-001|@example[.]com/);
      await regionalPage.getByRole('button', { name: 'Predicción', exact: true }).click();
      await visible(regionalPage, /Sin pronósticos aprobados disponibles por sede/);
      await regionalPage.getByRole('button', { name: 'Abrir motor predictivo' }).click();
      await visible(regionalPage, /Todavía no hay pronósticos aprobados por sede/);
      await regionalPage.getByRole('button', { name: 'Volver', exact: true }).click();
      await regionalPage.getByRole('button', { name: 'Cerrar sesión', exact: true }).click();
      await visible(regionalPage, /Ingresar/);
      await open(regionalPage, '/regional');
      await visible(regionalPage, /Ingresar/);
    } finally {
      await clinic.close();
      await region.close();
    }
  });
});
