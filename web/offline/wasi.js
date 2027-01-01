/* What the program (mkbwasm.wasm) asks of an operating system (WASI), with its files in memory. files: {'/m/...': Uint8Array}.
   Plain old JavaScript: numbers of 64 bits come as two of 32 (see tools/wasm-lower.py), because iOS 12 has no BigInt. */
function MkbWasi(files) {
  var F = {}, dirs = { '/m': 1 }, fds = { 3: { dir: '/m' } }, next = 4, mem = null, log = [];
  function norm(p) { var o = []; p.split('/').forEach(function (x) { if (x === '..') o.pop(); else if (x && x !== '.') o.push(x); }); return '/' + o.join('/'); }
  function mk(p) { while (p.length > 1) { dirs[p] = 1; p = p.replace(/\/[^/]*$/, '') || '/'; } }
  Object.keys(files).forEach(function (p) { F[p] = { d: files[p], n: files[p].length }; mk(p.replace(/\/[^/]*$/, '')); });
  function dv() { return new DataView(mem.buffer); } function u64(p, v) { dv().setUint32(p, v % 4294967296, true); dv().setUint32(p + 4, Math.floor(v / 4294967296), true); }
  function u8(p, n) { return new Uint8Array(mem.buffer, p, n); }
  function str(p, n) { return new TextDecoder().decode(u8(p, n)); }
  function full(fd, p, n) { return norm((fds[fd] && fds[fd].dir || '/m') + '/' + str(p, n)); }
  function stat(path, out) { var d = dv(), f = F[path]; if (!f && !dirs[path]) return 44; u8(out, 64).fill(0); d.setUint8(out + 16, f ? 4 : 3); u64(out + 24, 1); u64(out + 32, f ? f.n : 0); u64(out + 40, 1.7e18); u64(out + 48, 1.7e18); u64(out + 56, 1.7e18); return 0; }
  var I = {
    args_sizes_get: function (a, b) { dv().setUint32(a, 1, true); dv().setUint32(b, 4, true); return 0; },
    args_get: function (a, b) { dv().setUint32(a, b, true); u8(b, 4).set([109, 107, 98, 0]); return 0; },
    environ_sizes_get: function (a, b) { dv().setUint32(a, 0, true); dv().setUint32(b, 0, true); return 0; }, environ_get: function () { return 0; },
    clock_time_get: function (id, prl, prh, out) { u64(out, Math.round(id ? performance.now() * 1e6 : Date.now() * 1e6)); return 0; },
    random_get: function (p, n) { crypto.getRandomValues(u8(p, n)); return 0; },
    fd_prestat_get: function (fd, out) { if (fd !== 3) return 8; dv().setUint32(out, 0, true); dv().setUint32(out + 4, 2, true); return 0; },
    fd_prestat_dir_name: function (fd, p) { u8(p, 2).set([47, 109]); return 0; },
    fd_fdstat_get: function (fd, out) { if (fd > 2 && !fds[fd]) return 8; u8(out, 24).fill(0); dv().setUint8(out, fd < 3 ? 2 : fds[fd].dir ? 3 : 4); u64(out + 8, 0x1fffffff); u64(out + 16, 0x1fffffff); return 0; },
    fd_filestat_get: function (fd, out) { return fds[fd] ? stat(fds[fd].dir || fds[fd].path, out) : 8; },
    path_filestat_get: function (fd, fl, p, n, out) { return stat(full(fd, p, n), out); },
    path_open: function (fd, df, p, n, of, r1, r1h, r2, r2h, ff, out) {
      var path = full(fd, p, n), f = F[path];
      if (dirs[path]) fds[next] = { dir: path };
      else { if (!f) { if (!(of & 1)) return 44; f = F[path] = { d: new Uint8Array(1024), n: 0 }; } else if (of & 8) f.n = 0; fds[next] = { f: f, path: path, pos: 0 }; }
      dv().setUint32(out, next++, true); return 0; },
    fd_close: function (fd) { delete fds[fd]; return 0; },
    fd_read: function (fd, iov, c, out) { var h = fds[fd], t = 0, i, p, n, k; if (!h || !h.f) return 8; for (i = 0; i < c; i++) { p = dv().getUint32(iov + 8 * i, true); n = dv().getUint32(iov + 8 * i + 4, true); k = Math.max(0, Math.min(n, h.f.n - h.pos)); u8(p, k).set(h.f.d.subarray(h.pos, h.pos + k)); h.pos += k; t += k; if (k < n) break; } dv().setUint32(out, t, true); return 0; },
    fd_write: function (fd, iov, c, out) { var h = fds[fd], t = 0, i, p, n, b; for (i = 0; i < c; i++) { p = dv().getUint32(iov + 8 * i, true); n = dv().getUint32(iov + 8 * i + 4, true); if (fd < 3) log.push(str(p, n)); else if (h && h.f) { if (h.pos + n > h.f.d.length) { b = new Uint8Array(Math.max(h.pos + n, h.f.d.length * 2)); b.set(h.f.d); h.f.d = b; } h.f.d.set(u8(p, n), h.pos); h.pos += n; h.f.n = Math.max(h.f.n, h.pos); } else return 8; t += n; } dv().setUint32(out, t, true); return 0; },
    fd_seek: function (fd, lo, hi, wh, out) { var h = fds[fd]; if (!h || !h.f) return fd < 3 ? 70 : 8; h.pos = (lo >>> 0) + hi * 4294967296 + (wh === 1 ? h.pos : wh === 2 ? h.f.n : 0); u64(out, h.pos); return 0; },
    fd_tell: function (fd, out) { if (!fds[fd]) return 8; u64(out, fds[fd].pos); return 0; },
    fd_readdir: function (fd, buf, len, cookie, cookieHi, out) {
      var d = fds[fd].dir + '/', names = Object.keys(F).concat(Object.keys(dirs)).filter(function (x) { return x.indexOf(d) === 0 && x.length > d.length && x.indexOf('/', d.length) < 0; }), used = 0, i, nm, e, v;
      for (i = cookie; i < names.length && used < len; i++) { nm = new TextEncoder().encode(names[i].substring(d.length)); e = new Uint8Array(24 + nm.length); v = new DataView(e.buffer); v.setUint32(0, i + 1, true); v.setUint32(8, 1, true); v.setUint32(16, nm.length, true); v.setUint8(20, F[names[i]] ? 4 : 3); e.set(nm, 24); e = e.subarray(0, Math.min(e.length, len - used)); u8(buf + used, e.length).set(e); used += e.length; }
      dv().setUint32(out, used, true); return 0; },
    path_create_directory: function (fd, p, n) { mk(full(fd, p, n)); return 0; },
    path_unlink_file: function (fd, p, n) { delete F[full(fd, p, n)]; return 0; },
    path_rename: function (fd, p, n, fd2, p2, n2) { var a = full(fd, p, n); if (!F[a]) return 44; F[full(fd2, p2, n2)] = F[a]; delete F[a]; return 0; },
    fd_filestat_set_size: function (fd, n) { fds[fd].f.n = n; return 0; }, fd_filestat_set_times: function () { return 0; }, path_filestat_set_times: function () { return 0; },
    path_readlink: function () { return 28; }, path_remove_directory: function () { return 0; }, poll_oneoff: function () { return 0; },
    proc_exit: function (c) { throw new Error('exit ' + c + ' ' + log.join('')); }
  };
  return { put: function (p, b) { F[p] = { d: b, n: b.length }; mk(p.replace(/\/[^/]*$/, '')); }, drop: function (p) { delete F[p]; }, imports: { wasi_snapshot_preview1: I }, files: F, log: log, start: function (inst) {
    var x = inst.exports; mem = x.memory; x._initialize();
    var rc = x.mk_init(); function ans() { return new TextDecoder().decode(u8(x.mk_ans() >>> 0, x.mk_len())); }
    if (rc) throw new Error(ans());
    return function (q) { var b = new TextEncoder().encode(q), s; u8(x.mk_buf(b.length) >>> 0, b.length).set(b); s = x.mk_req(); return { status: s, text: ans() }; };
  } };
}
if (typeof module !== 'undefined') module.exports = MkbWasi;
