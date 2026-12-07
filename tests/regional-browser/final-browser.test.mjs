import assert from 'node:assert/strict';
import { mkdir } from 'node:fs/promises';
import { join } from 'node:path';
import test from 'node:test';
import { setTimeout as pause } from 'node:timers/promises';
import { chromium, request } from 'playwright';

const web = 'http://127.0.0.1:' + Number(process.env.VACUNAPLUS_TEST_WEB_PORT || 41287);
const demo = 'http://127.0.0.1:' + Number(process.env.VACUNAPLUS_TEST_DEMO_PORT || 58482);
const api = 'http://127.0.0.1:' + Number(process.env.VACUNAPLUS_TEST_API_PORT || 54321);
const key = process.env.PUBLISHABLE_KEY || process.env.ANON_KEY;
const output = process.env.VACUNAPLUS_BROWSER_REPORT;
assert.ok(key, 'Usar solo la clave publicable local');
let navigation = 0;

async function signIn(email, password) {
  const client = await request.newContext();
  try {
    const response = await client.post(api + '/auth/v1/token?grant_type=password', {
      headers: { apikey: key }, data: { email, password },
    });
    assert.equal(response.status(), 200);
    return await response.json();
  } finally {
    await client.dispose();
  }
}

async function open(browser, route, width, session, origin = web) {
  const originState = session ? [{
    origin, localStorage: [{ name: 'sb-127-auth-token', value: JSON.stringify(session) }],
  }] : [];
  const context = await browser.newContext({
    viewport: { width, height: width < 500 ? 840 : 1000 },
    reducedMotion: 'reduce',
    storageState: { cookies: [], origins: originState },
  });
  await context.route('**/*', route => {
    const url = new URL(route.request().url());
    return [web, demo, api].includes(url.origin) || ['data:', 'blob:'].includes(url.protocol)
      ? route.continue() : route.abort();
  });
  const page = await context.newPage();
  page.setDefaultTimeout(12000);
  await page.goto(origin + '/?e2e=' + (++navigation) + '#' + route);
  const placeholder = page.locator('flt-semantics-placeholder');
  await placeholder.evaluate(node => node.click());
  return page;
}

async function expected(page, regex) {
  let snapshot;
  for (let i = 0; i < 45; i++) {
    snapshot = await page.locator('body').ariaSnapshot();
    if (regex.test(snapshot)) return snapshot;
    await pause(150);
  }
  assert.match(snapshot, regex);
}

async function screenshot(page, name) {
  assert.equal(await page.evaluate(() => document.documentElement.scrollWidth), page.viewportSize().width);
  if (output) await page.screenshot({ path: join(output, name + '.png') });
}

const button = (page, name) => page.getByRole('button', { name, exact: true });

test('VacunaPlus integrado, Chromium y Supabase local', { timeout: 180000 }, async (t) => {
  if (output) await mkdir(output, { recursive: true });
  const browser = await chromium.launch({ executablePath: process.env.CHROME_EXECUTABLE || undefined });
  t.after(() => browser.close());
  const [citizen, clinic, coordinator, administrator] = await Promise.all([
    signIn('ciudadana.prueba@example.com', 'ciudadano123'),
    signIn('ana.torres@example.com', 'salud123'),
    signIn('test.coordinacion@example.com', 'SoloLocal123!'),
    signIn('carlos.rojas@example.com', 'admin123'),
  ]);

  await t.test('Inicio, exploración y citas con credenciales reales locales', async () => {
    const mobile = await open(browser, '/explorar', 360);
    await expected(mobile, /Encuentra dónde vacunarte/);
    await screenshot(mobile, 'ciudadania-360');
    await button(mobile, 'Activar modo oscuro').click();
    await expected(mobile, /Activar modo claro/);
    await screenshot(mobile, 'ciudadania-360-oscuro');
    await mobile.context().close();

    const bookings = await open(browser, '/mi-turno', 390, citizen);
    await expected(bookings, /Mis citas/);
    await expected(bookings, /Centro Norte|Citas anteriores|Atendida/);
    await screenshot(bookings, 'mis-citas-390');
    await bookings.context().close();

    const publicPage = await open(browser, '/regional', 390);
    await expected(publicPage, /Acceso del personal/);
    await publicPage.context().close();
    const forbidden = await open(browser, '/regional', 390, citizen);
    await expected(forbidden, /cuenta de personal/);
    await forbidden.context().close();
  });

  await t.test('Operación de sede y componentes compartidos', async () => {
    const agenda = await open(browser, '/agenda', 768, clinic);
    await expected(agenda, /Agenda y llegadas/);
    await expected(agenda, /Atendida|Verificar MFA para configurar/);
    await screenshot(agenda, 'agenda-768');
    await agenda.context().close();

    const vaccination = await open(browser, '/vaccination', 390, clinic);
    await expected(vaccination, /Seleccionar campaña/);
    await screenshot(vaccination, 'vacunacion-390');
    await vaccination.context().close();

    const inventory = await open(browser, '/inventory', 1280, clinic);
    await expected(inventory, /Panel de jornada|Actualizar desde servidor|Solicitar reposición/);
    await screenshot(inventory, 'inventario-1280');
    await inventory.context().close();

    const gallery = await open(browser, '/design-system', 768, undefined, demo);
    await expected(gallery, /sistema de diseño|Design System/i);
    await screenshot(gallery, 'design-system-768');
    await gallery.context().close();
  });

  await t.test('Escritorio regional, teclado y publicación predictiva pendiente', async () => {
    const regional = await open(browser, '/regional', 1920, coordinator);
    await expected(regional, /Reposiciones pendientes/);
    await screenshot(regional, 'coordinacion-1920');
    await button(regional, 'Activar modo oscuro').click();
    await expected(regional, /Activar modo claro/);
    await screenshot(regional, 'coordinacion-1920-oscuro');
    await button(regional, 'Establecimientos').focus();
    await regional.keyboard.press('Enter');
    await expected(regional, /PRUEBA Regional EA|TEST PILOTO/);
    await screenshot(regional, 'establecimientos-1920');
    await button(regional, 'Predicción').click();
    await button(regional, 'Abrir motor predictivo').click();
    await expected(regional, /Todavía no hay pronósticos aprobados por sede/);
    await screenshot(regional, 'prediccion-conectada-1920');
    await regional.context().close();

    const identity = await open(browser, '/regional', 1280, administrator);
    await expected(identity, /Administración de identidades/);
    await button(identity, 'Cuentas').click();
    await expected(identity, /Invitar personal/);
    await screenshot(identity, 'identidades-1280');
    await identity.context().close();
  });
});
