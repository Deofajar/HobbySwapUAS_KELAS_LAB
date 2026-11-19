// npm test: menjalankan mocha terhadap emulator Firestore.
// - Kalau emulator sudah jalan (mis. `firebase emulators:start`), mocha langsung dipakai.
// - Kalau belum, `firebase emulators:exec` menyalakannya sebentar. Di Windows,
//   proses Java emulator kadang tertinggal setelah exec selesai; proses yang
//   masih memegang port itu dihentikan supaya npm test berikutnya tidak gagal.
const net = require('node:net');
const path = require('node:path');
const { spawnSync } = require('node:child_process');

const HOST = '127.0.0.1';
const PORT = 8080;
const BIN = path.join(__dirname, 'node_modules', '.bin');

function portDipakai() {
  return new Promise((resolve) => {
    const s = net.connect(PORT, HOST);
    s.once('connect', () => s.end(() => resolve(true)));
    s.once('error', () => resolve(false));
  });
}

function jalan(perintah, env = process.env) {
  const r = spawnSync(perintah, { stdio: 'inherit', shell: true, env, cwd: __dirname });
  return r.status ?? 1;
}

function hentikanEmulatorTertinggal() {
  if (process.platform !== 'win32') return;
  spawnSync('powershell', [
    '-NoProfile',
    '-Command',
    `Get-NetTCPConnection -LocalPort ${PORT} -State Listen -ErrorAction SilentlyContinue | ` +
      'ForEach-Object { Stop-Process -Id $_.OwningProcess -Force }',
  ]);
}

(async () => {
  const mocha = `"${path.join(BIN, 'mocha')}" --exit`;
  if (await portDipakai()) {
    console.log(`Emulator sudah jalan di ${HOST}:${PORT}, langsung menjalankan tes.`);
    process.exit(jalan(mocha, { ...process.env, FIRESTORE_EMULATOR_HOST: `${HOST}:${PORT}` }));
  }
  const firebase = `"${path.join(BIN, 'firebase')}"`;
  const kode = jalan(
    `${firebase} emulators:exec --only firestore --project demo-hobbyswap ` +
      `--config ../../firebase.json "${mocha.replace(/"/g, '\\"')}"`,
  );
  if (await portDipakai()) hentikanEmulatorTertinggal();
  process.exit(kode);
})();
