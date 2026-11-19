// Helper bersama tes Security Rules. Dipakai semua milestone.
const fs = require('node:fs');
const path = require('node:path');
const {
  initializeTestEnvironment,
  assertSucceeds,
  assertFails,
} = require('@firebase/rules-unit-testing');
const { Timestamp, setLogLevel } = require('firebase/firestore');

// Penolakan yang memang diharapkan tidak perlu dicetak SDK.
setLogLevel('silent');

const PROJECT_ID = 'demo-hobbyswap';
const RULES = fs.readFileSync(path.join(__dirname, '../../../firestore.rules'), 'utf8');

let env;

/** Lingkungan tes; dibuat sekali, dipakai semua file tes. */
async function lingkungan() {
  if (!env) {
    const [host, port] = (process.env.FIRESTORE_EMULATOR_HOST || '127.0.0.1:8080').split(':');
    env = await initializeTestEnvironment({
      projectId: PROJECT_ID,
      firestore: { rules: RULES, host, port: Number(port) },
    });
  }
  return env;
}

/**
 * Firestore sebagai pengguna [uid]. Bawaan: email kampus yang sudah
 * diverifikasi. `{ email: null }` = token tanpa email.
 */
function sebagai(uid, { email = `${uid}@students.usu.ac.id`, verified = true } = {}) {
  const token = {};
  if (email != null) {
    token.email = email;
    token.email_verified = verified;
  }
  return env.authenticatedContext(uid, token).firestore();
}

/** Firestore tanpa login. */
function tamu() {
  return env.unauthenticatedContext().firestore();
}

/** Menulis data awal tanpa rules. [isi] menerima Firestore tanpa rules. */
async function seed(isi) {
  await env.withSecurityRulesDisabled((ctx) => isi(ctx.firestore()));
}

async function kosongkan() {
  await env.clearFirestore();
}

// --- Tanggal WIB (UTC+7), sama dengan lib/core/firebase/tanggal_wib.dart ---
const JAM = 3600 * 1000;
const HARI = 24 * JAM;

/** Tanggal WIB hari ini + [n] hari, sebagai {y, m, d} (m 1–12). */
function hariWib(n = 0) {
  const w = new Date(Date.now() + 7 * JAM + n * HARI);
  return { y: w.getUTCFullYear(), m: w.getUTCMonth() + 1, d: w.getUTCDate() };
}
function tglStr({ y, m, d }) {
  return `${y}-${String(m).padStart(2, '0')}-${String(d).padStart(2, '0')}`;
}
/** Timestamp 00.00 WIB tanggal itu. */
function tengahMalamWib({ y, m, d }) {
  return Timestamp.fromMillis(Date.UTC(y, m - 1, d) - 7 * JAM);
}
/** Tanggal yyyy-MM-dd mulai hari ini + [mulai] selama [lama] hari. */
function daftarHari(mulai, lama) {
  return Array.from({ length: lama }, (_, i) => tglStr(hariWib(mulai + i)));
}

module.exports = {
  PROJECT_ID,
  lingkungan,
  sebagai,
  tamu,
  seed,
  kosongkan,
  assertSucceeds,
  assertFails,
  hariWib,
  tglStr,
  tengahMalamWib,
  daftarHari,
};
