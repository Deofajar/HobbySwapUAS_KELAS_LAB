// Mengisi data contoh HobbySwap ke Firestore + Firebase Auth.
//
//   node seed.mjs                 → emulator (127.0.0.1, proyek demo-hobbyswap)
//   node seed.mjs --reset         → emulator, kosongkan dulu
//   node seed.mjs --project <id>  → proyek sungguhan; wajib GOOGLE_APPLICATION_CREDENTIALS
//                                   (file service account di LUAR folder repo)
//   node seed.mjs --project <id> --reset --yakin
//                                 → proyek sungguhan, hapus data contoh lama dulu
//
// Data diambil dari lib/data/fake/sample_data.dart lewat ekspor_sample.dart,
// lalu dipetakan ke model di docs/firebase/model-firestore.md.
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import path from 'node:path';
import { initializeApp, applicationDefault } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore, Timestamp } from 'firebase-admin/firestore';

const AKAR = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const DEMO = 'demo-hobbyswap';
const HOST_EMULATOR = process.env.EMULATOR_HOST || '127.0.0.1';

// ---------- Argumen ----------
const argv = process.argv.slice(2);
const opsi = (n) => argv.includes(n);
const nilai = (n) => {
  const i = argv.indexOf(n);
  return i >= 0 ? argv[i + 1] : undefined;
};
const projectId = nilai('--project') || DEMO;
const keEmulator = projectId.startsWith('demo-');

if (keEmulator) {
  process.env.FIRESTORE_EMULATOR_HOST ??= `${HOST_EMULATOR}:8080`;
  process.env.FIREBASE_AUTH_EMULATOR_HOST ??= `${HOST_EMULATOR}:9099`;
  initializeApp({ projectId });
} else {
  if (!process.env.GOOGLE_APPLICATION_CREDENTIALS) {
    console.error('Proyek sungguhan butuh GOOGLE_APPLICATION_CREDENTIALS (file service account di luar repo).');
    process.exit(1);
  }
  if (opsi('--reset') && !opsi('--yakin')) {
    console.error(`--reset di proyek sungguhan (${projectId}) menghapus data. Tambahkan --yakin bila memang itu maksudnya.`);
    process.exit(1);
  }
  initializeApp({ credential: applicationDefault(), projectId });
}
const db = getFirestore();
const auth = getAuth();

// ---------- Tanggal WIB ----------
const JAM = 3600 * 1000;
const HARI = 24 * JAM;

/** Hari ini menurut WIB, yyyy-MM-dd. */
function hariIniWib() {
  const w = new Date(Date.now() + 7 * JAM);
  return w.toISOString().slice(0, 10);
}
/** "2026-11-24T09:30:00.000" (jam dinding WIB dari Dart) → Timestamp. */
function waktuWib(s) {
  const [tgl, jam = '00:00:00'] = s.split('T');
  const [y, m, d] = tgl.split('-').map(Number);
  const [hh, mm, ss] = jam.split(':').map(parseFloat);
  return Timestamp.fromMillis(Date.UTC(y, m - 1, d, hh, mm, Math.floor(ss)) - 7 * JAM);
}
const tglStr = (s) => s.slice(0, 10);
/** Semua tanggal dari mulai sampai kembali (inklusif), yyyy-MM-dd. */
function daftarHari(mulai, kembali) {
  const hasil = [];
  for (let t = Date.parse(`${mulai}T00:00:00Z`); t <= Date.parse(`${kembali}T00:00:00Z`); t += HARI) {
    hasil.push(new Date(t).toISOString().slice(0, 10));
  }
  return hasil;
}
/** Waktu kejadian contoh tidak boleh di masa depan. */
const palingLambatSekarang = (ts) => (ts.toMillis() > Date.now() ? Timestamp.fromMillis(Date.now() - JAM) : ts);

// ---------- Pencarian: sama dengan helper kataKunci di Dart (B2) ----------
/** Kata huruf kecil dari judul + awalan 2–10 huruf tiap kata, maks. 60. */
function kataKunci(judul) {
  const hasil = new Set();
  for (const kata of judul.toLowerCase().split(/[^\p{L}\p{N}]+/u).filter(Boolean)) {
    hasil.add(kata);
    for (let n = 2; n <= Math.min(10, kata.length); n++) hasil.add(kata.slice(0, n));
  }
  return [...hasil].slice(0, 60);
}

// ---------- Data contoh dari Dart ----------
function eksporSample(hariIni) {
  const r = spawnSync(`dart run tool/seed/ekspor_sample.dart ${hariIni}`, {
    cwd: AKAR,
    encoding: 'utf8',
    shell: true,
    maxBuffer: 32 * 1024 * 1024,
  });
  if (r.status !== 0) {
    console.error(r.stderr || r.error);
    throw new Error('Gagal mengekspor sample_data.dart (jalankan `flutter pub get` dulu).');
  }
  return JSON.parse(r.stdout.slice(r.stdout.indexOf('{')));
}

// ---------- Pemetaan ke model Firestore ----------
function petakan(data) {
  const dok = new Map(); // path → data
  const tulis = (p, d) => dok.set(p, d);
  const barangById = new Map(data.barang.map((b) => [b.id, b]));
  const sekarang = Timestamp.now();

  // Barang & jadwal
  const jadwal = new Map();
  data.barang.forEach((b, i) => {
    const blokir = {};
    for (const r of b.rentangTidakTersedia) {
      for (const h of daftarHari(tglStr(r.mulai), tglStr(r.selesai))) blokir[h] = true;
    }
    jadwal.set(b.id, { ownerId: b.ownerId, hari: {}, blokir, oleh: null, diperbarui: sekarang });
    tulis(`items/${b.id}`, {
      ownerId: b.ownerId,
      judul: b.judul,
      deskripsi: b.deskripsi,
      kategori: b.kategori,
      hargaPerHari: b.hargaPerHari,
      dendaPerHari: b.dendaPerHari,
      lokasiKampus: b.lokasiKampus,
      daftarFoto: b.daftarFoto,
      aktif: b.aktif,
      bisaBarter: b.bisaBarter,
      minatBarter: b.minatBarter,
      kataKunci: kataKunci(b.judul),
      jumlahDisewa: b.jumlahDisewa,
      sedangDipinjam: null,
      dipinjamSampai: null,
      dipinjamJenis: null,
      transaksiTerakhir: null,
      // Urutan ditambahkan: barang terakhir = paling baru.
      dibuatPada: Timestamp.fromMillis(Date.now() - (data.barang.length - i) * HARI),
      dihapusPada: null,
    });
  });

  // B2a: barang yang sudah dihapus lunak milik Gregorian. Tidak boleh muncul
  // di Beranda, pencarian, maupun Barang Saya.
  tulis('items/itm-dihapus', {
    ...dok.get(`items/${data.barang[0].id}`),
    ownerId: 'usr-001',
    judul: 'Sony A6400 lama (sudah dihapus)',
    kataKunci: kataKunci('Sony A6400 lama (sudah dihapus)'),
    aktif: false,
    jumlahDisewa: 0,
    dibuatPada: Timestamp.fromMillis(Date.now() - 200 * HARI),
    dihapusPada: Timestamp.fromMillis(Date.now() - 100 * HARI),
  });
  jadwal.set('itm-dihapus', { ownerId: 'usr-001', hari: {}, blokir: {}, oleh: null, diperbarui: sekarang });

  // B2b: favorit Gregorian (terbaru dulu: itm-004, itm-001). Barang yang sudah
  // dihapus tetap ada di favorit, tapi tidak tampil di Favoritku.
  [['itm-dihapus', 3], ['itm-001', 2], ['itm-004', 1]].forEach(([id, jamLalu]) =>
    tulis(`users/usr-001/favorit/${id}`, { ditandaiPada: Timestamp.fromMillis(Date.now() - jamLalu * JAM) }));

  // Sewa
  const sewaById = new Map();
  for (const s of data.sewa) {
    const item = barangById.get(s.itemId);
    const tawaran = s.itemTawaranId ? barangById.get(s.itemTawaranId) : null;
    const mulai = tglStr(s.tanggalMulai);
    const kembali = tglStr(s.tanggalKembali);
    const hari = daftarHari(mulai, kembali);
    const disetujui = ['disetujui', 'berlangsung', 'selesai'].includes(s.status);
    const mulaiTs = waktuWib(`${mulai}T00:00:00`);
    const dibuat = palingLambatSekarang(waktuWib(s.dibuatPada));
    const jejak = (jamSetelahMulai) => palingLambatSekarang(Timestamp.fromMillis(mulaiTs.toMillis() + jamSetelahMulai * JAM));
    const barter = s.jenis === 'barter';
    const d = {
      itemId: s.itemId,
      penyewaId: s.penyewaId,
      pemilikId: item.ownerId,
      pihak: [s.penyewaId, item.ownerId],
      jenis: s.jenis,
      mulai,
      kembali,
      mulaiTs,
      kembaliTs: waktuWib(`${kembali}T00:00:00`),
      lama: hari.length,
      hari,
      hargaPerHariSnapshot: barter ? 0 : item.hargaPerHari,
      totalHarga: barter ? 0 : item.hargaPerHari * hari.length,
      status: s.status,
      pesan: s.pesan,
      dibuatPada: dibuat,
      alasanTolak: s.alasanTolak,
      statusBayar: s.statusBayar,
      metodeBayar: s.metodeBayar,
      dibayarPada: s.dibayarPada ? palingLambatSekarang(waktuWib(s.dibayarPada)) : null,
      dendaPerHariSnapshot: disetujui ? item.dendaPerHari : 0,
      dendaTerlambat: s.dendaTerlambat,
      dibatalkanOleh: s.dibatalkanOleh,
      alasanBatal: s.alasanBatal,
      itemTawaranId: s.itemTawaranId,
      perluTanggapanPengaju: s.perluTanggapanPengaju,
      dendaTawaranPerHariSnapshot: disetujui && tawaran ? tawaran.dendaPerHari : 0,
      dendaTawaran: s.dendaTawaran,
      disetujuiPada: disetujui ? jejak(-48) : null,
      ditolakPada: s.status === 'ditolak' ? jejak(-48) : null,
      dibatalkanPada: s.status === 'dibatalkan' ? jejak(-48) : null,
      berlangsungPada: ['berlangsung', 'selesai'].includes(s.status) ? jejak(9.5) : null,
      selesaiPada: s.status === 'selesai'
        ? palingLambatSekarang(
          Timestamp.fromMillis(waktuWib(`${kembali}T00:00:00`).toMillis() + 16.5 * JAM),
        )
        : null,
    };
    sewaById.set(s.id, d);
    tulis(`bookings/${s.id}`, d);

    // Kunci tanggal + status barang
    const barangTerlibat = [s.itemId, s.itemTawaranId].filter(Boolean);
    if (['disetujui', 'berlangsung'].includes(s.status)) {
      for (const id of barangTerlibat) {
        const j = jadwal.get(id);
        for (const h of hari) j.hari[h] = s.id;
        j.oleh = s.id;
      }
    }
    if (s.status === 'berlangsung') {
      for (const id of barangTerlibat) {
        Object.assign(dok.get(`items/${id}`), {
          sedangDipinjam: s.id,
          dipinjamSampai: kembali,
          dipinjamJenis: s.jenis,
          transaksiTerakhir: s.id,
        });
      }
    }
  }

  // Pengajuan contoh untuk sesi backend, relatif terhadap hari ini (WIB).
  const tglWib = (n) => new Date(Date.now() + 7 * JAM + n * HARI).toISOString().slice(0, 10);
  function pengajuan(id, { itemId, penyewaId, mulai, lama, status = 'menunggu', pesan = null, dibuatJamLalu = 72 }) {
    const item = barangById.get(itemId);
    const hari = daftarHari(tglWib(mulai), tglWib(mulai + lama - 1));
    const disetujui = ['disetujui', 'berlangsung'].includes(status);
    tulis(`bookings/${id}`, {
      itemId,
      penyewaId,
      pemilikId: item.ownerId,
      pihak: [penyewaId, item.ownerId],
      jenis: 'sewa',
      mulai: hari[0],
      kembali: hari[hari.length - 1],
      mulaiTs: waktuWib(`${hari[0]}T00:00:00`),
      kembaliTs: waktuWib(`${hari[hari.length - 1]}T00:00:00`),
      lama: hari.length,
      hari,
      hargaPerHariSnapshot: item.hargaPerHari,
      totalHarga: item.hargaPerHari * hari.length,
      status,
      pesan,
      dibuatPada: Timestamp.fromMillis(Date.now() - dibuatJamLalu * JAM),
      alasanTolak: null,
      statusBayar: 'belum',
      metodeBayar: null,
      dibayarPada: null,
      dendaPerHariSnapshot: disetujui ? item.dendaPerHari : 0,
      dendaTerlambat: 0,
      dibatalkanOleh: null,
      alasanBatal: null,
      itemTawaranId: null,
      perluTanggapanPengaju: false,
      dendaTawaranPerHariSnapshot: 0,
      dendaTawaran: 0,
      disetujuiPada: disetujui ? Timestamp.fromMillis(Date.now() - JAM) : null,
      ditolakPada: null,
      dibatalkanPada: null,
      berlangsungPada: null,
      selesaiPada: null,
    });
    if (disetujui) {
      const j = jadwal.get(itemId);
      for (const h of hari) {
        if (j.hari[h] && j.hari[h] !== id) throw new Error(`${id}: ${itemId} ${h} sudah dikunci ${j.hari[h]}`);
        j.hari[h] = id;
      }
      j.oleh = id;
    }
    if (status === 'selesai') {
      Object.assign(dok.get(`bookings/${id}`), {
        dendaPerHariSnapshot: item.dendaPerHari,
        disetujuiPada: Timestamp.fromMillis(Date.now() - (2 - mulai) * HARI),
        berlangsungPada: waktuWib(`${hari[0]}T09:30:00`),
        selesaiPada: waktuWib(`${hari[hari.length - 1]}T16:30:00`),
        statusBayar: 'lunas',
        metodeBayar: 'tunai',
        dibayarPada: waktuWib(`${hari[0]}T09:30:00`),
      });
    }
    if (status === 'berlangsung') {
      Object.assign(dok.get(`items/${itemId}`), {
        sedangDipinjam: id,
        dipinjamSampai: hari[hari.length - 1],
        dipinjamJenis: 'sewa',
        transaksiTerakhir: id,
      });
      dok.get(`bookings/${id}`).berlangsungPada = Timestamp.fromMillis(Date.now() - 2 * HARI);
    }
  }

  // B3a: pengajuan Gregorian yang tidak dijawab sampai tanggal mulainya lewat.
  // Saat Sewaan Saya / Pengajuan Masuk dibuka, aplikasi menutupnya sebagai
  // "Kedaluwarsa".
  pengajuan('bkg-kedaluwarsa', {
    itemId: 'itm-002', penyewaId: 'usr-001', mulai: -1, lama: 1, pesan: 'Masih bisa disewa untuk kemarin?',
  });
  // B3b: dua pengajuan bertumpuk untuk barang Gregorian (itm-014). Menyetujui
  // salah satunya menolak yang lain secara otomatis.
  pengajuan('bkg-tumpuk-1', {
    itemId: 'itm-014', penyewaId: 'usr-003', mulai: 20, lama: 2, pesan: 'Buat naik gunung akhir bulan.', dibuatJamLalu: 5,
  });
  pengajuan('bkg-tumpuk-2', {
    itemId: 'itm-014', penyewaId: 'usr-005', mulai: 21, lama: 2, dibuatJamLalu: 4,
  });
  // B3b: auto-tolak susulan. Tanggalnya sudah terkunci sewa lain yang
  // disetujui, jadi ditolak otomatis saat Gregorian membuka Pengajuan Masuk.
  pengajuan('bkg-terkunci', { itemId: 'itm-014', penyewaId: 'usr-004', mulai: 30, lama: 2, status: 'disetujui', dibuatJamLalu: 10 });
  pengajuan('bkg-susulan', { itemId: 'itm-014', penyewaId: 'usr-003', mulai: 31, lama: 1, dibuatJamLalu: 3 });
  // B3c: batal mendadak (hari H) dan bebas (lusa) untuk Gregorian sebagai
  // penyewa; catat pembayaran dan denda untuk Gregorian sebagai pemilik.
  pengajuan('bkg-hari-h', { itemId: 'itm-005', penyewaId: 'usr-001', mulai: 0, lama: 2, status: 'disetujui', dibuatJamLalu: 50 });
  pengajuan('bkg-lusa', { itemId: 'itm-002', penyewaId: 'usr-001', mulai: 3, lama: 1, status: 'disetujui', dibuatJamLalu: 49 });
  pengajuan('bkg-bayar', { itemId: 'itm-015', penyewaId: 'usr-003', mulai: 5, lama: 2, status: 'disetujui', dibuatJamLalu: 48 });
  pengajuan('bkg-telat', { itemId: 'itm-013', penyewaId: 'usr-005', mulai: -4, lama: 3, status: 'berlangsung', dibuatJamLalu: 140 });
  // B4b: sewa selesai yang belum diulas kedua pihak (Gregorian menyewa
  // itm-004 milik Sarah).
  pengajuan('bkg-belum-diulas', { itemId: 'itm-004', penyewaId: 'usr-001', mulai: -8, lama: 2, status: 'selesai', dibuatJamLalu: 260 });
  for (const [id, j] of jadwal) tulis(`jadwal/${id}`, j);

  // Checklist: itemId selalu terisi; peran per barang.
  for (const c of data.checklist) {
    const s = sewaById.get(c.bookingId);
    const itemId = c.itemId ?? s.itemId;
    const tawaran = itemId !== s.itemId;
    tulis(`bookings/${c.bookingId}/checklists/${c.tahap}_${itemId}`, {
      tahap: c.tahap,
      itemId,
      pemilikBarangId: tawaran ? s.penyewaId : s.pemilikId,
      peminjamId: tawaran ? s.pemilikId : s.penyewaId,
      daftarKondisi: c.daftarKondisi.map((k) => ({ label: k.label, dicek: k.dicek, foto: k.foto ?? null })),
      catatan: c.catatan,
      disetujuiPemilik: c.disetujuiPemilik,
      disetujuiPenyewa: c.disetujuiPenyewa,
      disetujuiPemilikPada: c.disetujuiPemilikPada ? palingLambatSekarang(waktuWib(c.disetujuiPemilikPada)) : null,
      disetujuiPenyewaPada: c.disetujuiPenyewaPada ? palingLambatSekarang(waktuWib(c.disetujuiPenyewaPada)) : null,
    });
  }

  // Ulasan + rating penerima yang konsisten
  const rating = new Map(); // uid → {total, jumlah, terakhir, waktu}
  for (const r of data.ulasan) {
    const rid = `${r.bookingId}_${r.dariUserId}`;
    const tanggal = palingLambatSekarang(waktuWib(r.tanggal));
    tulis(`reviews/${rid}`, {
      bookingId: r.bookingId,
      dariUserId: r.dariUserId,
      keUserId: r.keUserId,
      itemId: r.itemId,
      peran: r.peran,
      bintang: r.bintang,
      teks: r.teks,
      tag: r.tag,
      tanggal,
    });
    const x = rating.get(r.keUserId) ?? { total: 0, jumlah: 0, terakhir: null, waktu: 0 };
    x.total += r.bintang;
    x.jumlah += 1;
    if (tanggal.toMillis() >= x.waktu) Object.assign(x, { terakhir: rid, waktu: tanggal.toMillis() });
    rating.set(r.keUserId, x);
  }

  // Akun
  const akun = data.akun.map(({ user: u, password }) => {
    const r = rating.get(u.id) ?? { total: 0, jumlah: 0, terakhir: null };
    tulis(`users/${u.id}`, {
      nama: u.nama,
      prodi: u.prodi,
      fakultas: u.fakultas,
      bio: u.bio,
      warnaAvatar: u.warnaAvatar,
      fotoProfil: u.fotoProfil,
      statusVerifikasi: u.statusVerifikasi,
      alasanTolakKtm: null,
      totalBintang: r.total,
      jumlahUlasan: r.jumlah,
      ulasanTerakhir: r.terakhir,
      jumlahBatalMendadak: u.jumlahBatalMendadak,
      dibuatPada: Timestamp.fromMillis(Date.now() - 120 * HARI),
      dihapusPada: null,
    });
    tulis(`users/${u.id}/privat/akun`, { nim: u.nim, email: u.email.toLowerCase() });
    tulis(`nim/${u.nim}`, { uid: u.id });
    return { uid: u.id, email: u.email.toLowerCase(), password, displayName: u.nama };
  });

  // B6b: laporan contoh dari lib/data/fake/fake_laporan_store.dart. Sarah
  // melaporkan kerusakan tenda (bkg-024, Gregorian penyewa); menunggu
  // tanggapan Gregorian.
  const lprDibuat = Timestamp.fromMillis(Date.now() - 7 * HARI);
  if (!sewaById.has('bkg-024')) throw new Error('Seed laporan butuh bkg-024');
  tulis('laporan/lpr-001', {
    bookingId: 'bkg-024',
    pelaporId: 'usr-004',
    terlaporId: 'usr-001',
    jenis: 'kerusakan',
    itemChecklistBermasalah: ['Frame, pasak, atau tali lengkap'],
    deskripsi: 'Dua pasak tenda tidak ikut dikembalikan dan satu tali penahan putus. Pasak & tali pengganti sekitar Rp20.000.',
    fotoBukti: ['simulasi://laporan/lpr-001/0'],
    usulan: 'gantiRugi',
    nominal: 20000,
    status: 'menungguTanggapan',
    riwayat: [{ waktu: lprDibuat, judul: 'Laporan dikirim', isi: null, olehUserId: 'usr-004' }],
    terlihatOleh: ['usr-004', 'usr-001'],
    dibuatPada: lprDibuat,
  });

  // B7a: Gregorian admin di emulator (menu Tinjau KTM). Di proyek sungguhan
  // admin dibuat sendiri lewat Console: admins/{uid} (docs/firebase/admin.md).
  if (keEmulator) tulis('admins/usr-001', { dibuatPada: Timestamp.now() });

  // Notifikasi (semua milik Gregorian di data contoh)
  for (const n of data.notifikasi) {
    tulis(`users/${n.userId}/notifikasi/${n.id}`, {
      tipe: n.tipe,
      judul: n.judul,
      isi: n.isi,
      tanggal: palingLambatSekarang(waktuWib(n.tanggal)),
      sudahDibaca: n.sudahDibaca,
      tautan: n.tautan,
      bookingId: null,
      laporanId: null,
      dihapusPada: null,
    });
  }

  // Thread: id {itemId}_{uidKecil}_{uidBesar}
  const idBaru = new Map();
  for (const t of data.thread) {
    const p = [...t.participantIds].sort();
    const id = `${t.itemId}_${p[0]}_${p[1]}`;
    idBaru.set(t.id, id);
    const pesan = data.pesan.filter((m) => m.threadId === t.id).sort((a, b) => a.sentAt.localeCompare(b.sentAt));
    const akhir = pesan[pesan.length - 1];
    const dibacaSampai = {};
    for (const uid of p) {
      const dibaca = pesan.filter((m) => m.senderId && m.senderId !== uid && m.readAt);
      if (dibaca.length) dibacaSampai[uid] = palingLambatSekarang(waktuWib(dibaca[dibaca.length - 1].sentAt));
    }
    tulis(`threads/${id}`, {
      participantIds: p,
      itemId: t.itemId,
      bookingId: t.bookingId,
      lastMessageAt: palingLambatSekarang(waktuWib(t.lastMessageAt)),
      terakhir: akhir ? { isi: akhir.isi, tipe: akhir.tipe, senderId: akhir.senderId } : null,
      unread: Object.fromEntries(p.map((u) => [u, t.unreadCount[u] ?? 0])),
      muted: Object.fromEntries(p.map((u) => [u, t.muted?.[u] ?? false])),
      dibacaSampai,
      mengetik: {},
    });
  }
  for (const m of data.pesan) {
    const id = idBaru.get(m.threadId);
    const pemilikBarang = barangById.get(id.split('_')[0]).ownerId;
    tulis(`threads/${id}/messages/${m.id}`, {
      senderId: m.senderId,
      pemicuId: m.senderId ?? pemilikBarang,
      tipe: m.tipe,
      isi: m.isi,
      payload: m.payload,
      sentAt: palingLambatSekarang(waktuWib(m.sentAt)),
    });
  }

  return { dok, akun };
}

// ---------- Menulis ----------
async function kosongkan(akun) {
  if (keEmulator) {
    const [fsHost, authHost] = [process.env.FIRESTORE_EMULATOR_HOST, process.env.FIREBASE_AUTH_EMULATOR_HOST];
    await fetch(`http://${fsHost}/emulator/v1/projects/${projectId}/databases/(default)/documents`, { method: 'DELETE' });
    await fetch(`http://${authHost}/emulator/v1/projects/${projectId}/accounts`, { method: 'DELETE' });
    return;
  }
  for (const nama of ['users', 'nim', 'verifikasi', 'items', 'jadwal', 'bookings', 'reviews', 'threads', 'laporan', 'supportTickets', 'fotos', 'fotoPrivat']) {
    await db.recursiveDelete(db.collection(nama));
  }
  await auth.deleteUsers(akun.map((a) => a.uid));
}

async function tulisSemua(dok) {
  const entri = [...dok];
  for (let i = 0; i < entri.length; i += 400) {
    const batch = db.batch();
    for (const [p, d] of entri.slice(i, i + 400)) batch.set(db.doc(p), d);
    await batch.commit();
  }
}

async function tulisAkun(akun) {
  for (const a of akun) {
    const data = { email: a.email, password: a.password, emailVerified: true, displayName: a.displayName };
    try {
      await auth.createUser({ uid: a.uid, ...data });
    } catch (e) {
      if (e.code !== 'auth/uid-already-exists' && e.code !== 'auth/email-already-exists') throw e;
      await auth.updateUser(a.uid, data);
    }
  }
}

async function main() {
  const hariIni = hariIniWib();
  const tujuan = keEmulator ? `emulator ${HOST_EMULATOR} (proyek ${projectId})` : `proyek SUNGGUHAN ${projectId}`;
  console.log(`Seed ke ${tujuan}, hari ini ${hariIni} WIB.`);
  const { dok, akun } = petakan(eksporSample(hariIni));
  if (opsi('--reset')) {
    console.log('Mengosongkan data lama...');
    await kosongkan(akun);
  }
  await tulisAkun(akun);
  await tulisSemua(dok);
  console.log(`Selesai: ${akun.length} akun, ${dok.size} dokumen.`);
}

main().then(
  () => process.exit(0),
  (e) => {
    console.error(e);
    process.exit(1);
  },
);
