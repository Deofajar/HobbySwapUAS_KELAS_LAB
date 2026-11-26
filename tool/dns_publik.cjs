// Dipakai lewat NODE_OPTIONS="--require ./tool/dns_publik.cjs" saat deploy/seed
// dari laptop yang DNS-nya tidak bisa me-resolve *.googleapis.com.
// Hanya untuk proses Node ini: alamat *.googleapis.com di-resolve lewat DNS
// publik karena DNS jaringan lokal tidak menjawab firebaserules.googleapis.com.
// Pengaturan DNS Windows tidak diubah.
const dns = require('dns');

const resolver = new dns.Resolver();
resolver.setServers(['1.1.1.1', '8.8.8.8']);
const asli = dns.lookup;

dns.lookup = function (host, opts, cb) {
  if (typeof opts === 'function') {
    cb = opts;
    opts = {};
  }
  if (typeof opts === 'number') opts = { family: opts };
  opts = opts || {};
  if (typeof host !== 'string' || !/googleapis\.com$/.test(host)) {
    return asli.call(dns, host, opts, cb);
  }
  resolver.resolve4(host, (err, alamat) => {
    if (err || !alamat || alamat.length === 0) return asli.call(dns, host, opts, cb);
    if (opts.all) return cb(null, alamat.map((a) => ({ address: a, family: 4 })));
    cb(null, alamat[0], 4);
  });
};
