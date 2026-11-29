# Update Sagana: edit & hapus pesanan

1. **Database dulu.** Supabase Dashboard → SQL Editor → New query → tempel isi `migrasi-v4-edit-hapus-pesanan.sql` → Run. (Aman dijalankan berulang.)
2. **Lalu web.** Ganti `index.html` dan `sw.js` di repo dengan yang baru, push ke GitHub (Vercel deploy otomatis).
3. Di HP kasir, buka web sekali dan muat ulang (versi cache naik ke `kasir-v9`, otomatis ter-update).

## Aturan yang berlaku
| Aksi | Kasir | Manager | Owner |
|---|---|---|---|
| Edit pesanan belum dibayar (tambah/kurangi/hapus item, ubah nama & catatan) | ✓ | ✓ | ✓ |
| Hapus pesanan belum dibayar | ✓ | ✓ | ✓ |
| Hapus transaksi sudah dibayar | ✗ | ✗ | ✓ |

- Item yang sudah ada di pesanan **harga tetap**; item baru memakai harga menu hari ini.
- Kalau ada item/jumlah **ditambah**, pesanan otomatis kembali ke "Belum dibuat" supaya barista melihat tambahannya. Kalau hanya dikurangi, status tidak berubah.
- Setiap edit/hapus tercatat di tabel `pesanan_log` (cek di Supabase: `select * from pesanan_log order by at desc;`).
- Ingin kasir **hanya** boleh hapus yang belum dibuat? Buka SQL, di fungsi `hapus_pesanan` hapus tanda `--` pada 3 baris "OPSIONAL", lalu Run lagi.
- Edit/hapus butuh internet (tidak masuk antrean offline).

## Tombol ada di mana
- Tab **Antrian**: tiap kartu pesanan belum bayar punya tombol **Edit pesanan** dan **Hapus**.
- Tab **Riwayat** → ketuk transaksi → **Edit pesanan** / **Hapus pesanan ini**.


# Update Sagana: struk / nota pembeli
Tidak perlu migrasi database. Ganti `index.html` dan `sw.js`, push ke GitHub (cache naik ke `kasir-v10`).

Di layar **Transaksi berhasil** dan di **Riwayat → ketuk transaksi** ada 3 tombol:
- **Cetak struk**: ukuran kertas thermal 58 mm (bisa juga Simpan sebagai PDF dari dialog cetak).
- **Bagikan struk**: teks struk lewat menu bagikan HP (WhatsApp dll). Kalau kolom pembeli berisi nomor WA, tujuan terisi otomatis di PC.
- **Simpan struk sebagai gambar**: PNG, bisa langsung dibagikan ke pembeli.

Isi struk: nama toko, tanggal, no. invoice, pemesan, kasir, item, total, metode, uang diterima/kembalian, status lunas/belum.


# Update Sagana: popup struk
Tidak perlu migrasi database. Ganti `index.html` dan `sw.js`, push ke GitHub (cache naik ke `kasir-v11`).

Di layar **Transaksi berhasil** dan **Riwayat -> ketuk transaksi**, sekarang ada tombol **Lihat struk**. Kalau diklik muncul popup tampilan struk, dan di dalamnya ada tombol **Cetak struk**, **Bagikan struk**, **Simpan struk sebagai gambar**, dan **Tutup**.
