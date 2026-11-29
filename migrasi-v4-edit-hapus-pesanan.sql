-- =====================================================================
-- MIGRASI V4 - EDIT & HAPUS PESANAN (bisa dipakai kasir)
-- Jalankan SETELAH semua migrasi sebelumnya. Aman dijalankan berulang.
-- Supabase Dashboard -> SQL Editor -> New query -> tempel -> Run.
--
-- Aturan:
--   * Edit pesanan  : semua staf (kasir/manager/owner), HANYA pesanan yang
--                     BELUM DIBAYAR (status "belum dibuat" maupun "sudah dibuat").
--   * Hapus pesanan : kasir/manager/owner boleh menghapus pesanan BELUM DIBAYAR.
--                     Pesanan yang SUDAH DIBAYAR hanya boleh dihapus owner.
--   * Setiap edit/hapus dicatat di tabel pesanan_log (bisa dilihat owner/manager).
--
-- Mau kasir hanya boleh hapus yang "belum dibuat"? Lihat komentar
-- "OPSIONAL" di fungsi hapus_pesanan di bawah.
-- =====================================================================

-- ---------- 1. LOG PERUBAHAN ----------
create table if not exists pesanan_log (
  id         bigint generated always as identity primary key,
  at         timestamptz not null default now(),
  actor      uuid default auth.uid(),
  action     text not null,          -- 'hapus' | 'edit'
  trx_id     bigint,
  invoice_no text,
  detail     jsonb
);
alter table pesanan_log enable row level security;
drop policy if exists "baca_staff" on pesanan_log;
create policy "baca_staff" on pesanan_log for select to authenticated using (is_staff());

-- ---------- 2. HAPUS PESANAN ----------
create or replace function hapus_pesanan(p_id bigint) returns jsonb
language plpgsql security definer set search_path = public as $fn$
declare v_trx transactions; v_items jsonb;
begin
  if not coalesce(is_cashier(), false) then
    raise exception 'Tidak diizinkan' using errcode = '42501';
  end if;

  select * into v_trx from transactions where id = p_id for update;
  if not found then raise exception 'Pesanan tidak ditemukan (mungkin sudah dihapus)'; end if;

  if v_trx.is_paid and not coalesce(is_admin(), false) then
    raise exception 'Pesanan yang sudah dibayar hanya bisa dihapus oleh owner';
  end if;

  -- OPSIONAL: aktifkan baris di bawah (hapus tanda --) jika kasir hanya boleh
  -- menghapus pesanan yang BELUM DIBUAT (owner tetap bebas).
  -- if v_trx.is_made and not coalesce(is_admin(), false) then
  --   raise exception 'Pesanan yang sudah dibuat hanya bisa dihapus oleh owner';
  -- end if;

  select jsonb_agg(jsonb_build_object('name', name, 'price', price, 'qty', qty)) into v_items
    from transaction_items where transaction_id = p_id;

  -- kembalikan poin member bila pesanan sudah pernah memberi poin
  if v_trx.points_earned > 0 and v_trx.customer_id is not null then
    update customers
       set points = greatest(0, points - v_trx.points_earned),
           lifetime_points = greatest(0, lifetime_points - v_trx.points_earned)
     where id = v_trx.customer_id;
    insert into loyalty_log (customer_id, transaction_id, delta, reason)
      values (v_trx.customer_id, null, -v_trx.points_earned, 'Pesanan dihapus ' || v_trx.invoice_no);
  end if;

  insert into pesanan_log (action, trx_id, invoice_no, detail)
    values ('hapus', v_trx.id, v_trx.invoice_no,
            jsonb_build_object('total', v_trx.total, 'is_paid', v_trx.is_paid, 'is_made', v_trx.is_made,
                               'customer', v_trx.customer_name, 'cashier', v_trx.cashier_name,
                               'items', coalesce(v_items, '[]'::jsonb)));

  delete from transaction_items where transaction_id = p_id;
  delete from transactions where id = p_id;

  return jsonb_build_object('id', p_id, 'invoice_no', v_trx.invoice_no);
end $fn$;
revoke all on function hapus_pesanan(bigint) from public;
revoke execute on function hapus_pesanan(bigint) from anon;
grant execute on function hapus_pesanan(bigint) to authenticated;

-- ---------- 3. EDIT PESANAN (tambah / kurangi / hapus item, ubah catatan & nama) ----------
-- p_items : [{"id": <menu_item_id>, "qty": n}, ...]  -> daftar item LENGKAP setelah diedit
-- Harga item yang sudah ada di pesanan TETAP (harga saat dipesan);
-- item baru memakai harga menu saat ini.
create or replace function ubah_pesanan(
  p_id bigint, p_items jsonb, p_note text default null, p_customer text default null
) returns jsonb
language plpgsql security definer set search_path = public as $fn$
declare
  v_trx transactions; v_old jsonb; v_items jsonb; v_total numeric := 0;
  e jsonb; q int; mid bigint; old_row transaction_items%rowtype; m menu_items%rowtype;
  v_new jsonb := '[]'::jsonb; seen bigint[] := '{}'; v_added boolean := false;
  v_note text := nullif(left(trim(coalesce(p_note,'')), 200), '');
  v_cust text := nullif(trim(coalesce(p_customer,'')), '');
begin
  if not coalesce(is_cashier(), false) then
    raise exception 'Tidak diizinkan' using errcode = '42501';
  end if;

  select * into v_trx from transactions where id = p_id for update;
  if not found then raise exception 'Pesanan tidak ditemukan'; end if;
  if v_trx.is_paid then raise exception 'Pesanan sudah dibayar, tidak bisa diedit'; end if;
  if v_cust is null then v_cust := v_trx.customer_name; end if;
  if v_cust is null then raise exception 'Nama pemesan wajib untuk pesanan yang belum dibayar'; end if;

  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then
    raise exception 'Pesanan kosong. Kalau ingin membatalkan pesanan, gunakan tombol Hapus.';
  end if;

  select jsonb_agg(jsonb_build_object('name', name, 'price', price, 'qty', qty)) into v_old
    from transaction_items where transaction_id = p_id;

  for e in select * from jsonb_array_elements(p_items) loop
    mid := (e->>'id')::bigint;
    q   := (e->>'qty')::int;
    if mid is null or q is null or q <= 0 then raise exception 'Item pesanan tidak valid'; end if;
    if mid = any(seen) then raise exception 'Item ganda dalam pesanan'; end if;
    seen := seen || mid;

    select * into old_row from transaction_items where transaction_id = p_id and menu_item_id = mid limit 1;
    if found then
      if q > old_row.qty then v_added := true; end if;
      v_new := v_new || jsonb_build_object('mid', mid, 'name', old_row.name, 'price', old_row.price, 'qty', q);
      v_total := v_total + old_row.price * q;
    else
      select * into m from menu_items where id = mid and is_active;
      if not found then raise exception 'Menu tidak tersedia'; end if;
      v_added := true;
      v_new := v_new || jsonb_build_object('mid', mid, 'name', m.name, 'price', m.price, 'qty', q);
      v_total := v_total + m.price * q;
    end if;
  end loop;

  delete from transaction_items where transaction_id = p_id;
  insert into transaction_items (transaction_id, menu_item_id, name, price, qty)
    select p_id, (x->>'mid')::bigint, x->>'name', (x->>'price')::numeric, (x->>'qty')::int
      from jsonb_array_elements(v_new) x;

  -- bila ada item/jumlah yang ditambah, pesanan kembali ke antrian "belum dibuat"
  -- supaya barista melihat tambahannya. Kalau hanya dikurangi, status dibuat tidak berubah.
  update transactions
     set total = v_total, customer_name = v_cust, note = v_note,
         is_made = case when v_added then false else is_made end
   where id = p_id
  returning * into v_trx;

  insert into pesanan_log (action, trx_id, invoice_no, detail)
    values ('edit', v_trx.id, v_trx.invoice_no,
            jsonb_build_object('sebelum', coalesce(v_old, '[]'::jsonb), 'sesudah', v_new, 'total', v_total));

  select jsonb_agg(jsonb_build_object('name', name, 'price', price, 'qty', qty)) into v_items
    from transaction_items where transaction_id = p_id;
  return to_jsonb(v_trx) || jsonb_build_object('transaction_items', coalesce(v_items, '[]'::jsonb), 'member_info', null);
end $fn$;
revoke all on function ubah_pesanan(bigint, jsonb, text, text) from public;
revoke execute on function ubah_pesanan(bigint, jsonb, text, text) from anon;
grant execute on function ubah_pesanan(bigint, jsonb, text, text) to authenticated;

-- SELESAI.
-- Cek log:  select at, action, invoice_no, detail from pesanan_log order by at desc limit 20;
