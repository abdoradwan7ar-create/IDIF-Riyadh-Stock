-- IDIF Riyadh Stock: run this entire script in Supabase SQL Editor.
create extension if not exists pgcrypto;

create table if not exists public.admin_users (
  user_id uuid primary key references auth.users(id) on delete cascade
);
create table if not exists public.stock_items (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  code text unique,
  category text not null check (category in ('doors','accessories','panels','spares','other')),
  quantity numeric(12,2) not null default 0 check (quantity >= 0),
  unit text not null,
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table if not exists public.stock_movements (
  id uuid primary key default gen_random_uuid(),
  item_id uuid references public.stock_items(id) on delete set null,
  movement_type text not null check (movement_type in ('in','out','set','create','delete')),
  quantity numeric(12,2) not null,
  balance_after numeric(12,2),
  note text,
  performed_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);
create index if not exists stock_movements_created_idx on public.stock_movements(created_at desc);

alter table public.admin_users enable row level security;
alter table public.stock_items enable row level security;
alter table public.stock_movements enable row level security;

drop policy if exists "Public can read stock" on public.stock_items;
create policy "Public can read stock" on public.stock_items for select using (true);
drop policy if exists "Admins can read admin list" on public.admin_users;
create policy "Admins can read admin list" on public.admin_users for select to authenticated using (user_id = auth.uid());
drop policy if exists "Public can read movement log" on public.stock_movements;
create policy "Public can read movement log" on public.stock_movements for select using (true);

create or replace function public.is_stock_admin()
returns boolean language sql stable security definer set search_path=public
as $$ select exists(select 1 from public.admin_users where user_id=auth.uid()); $$;

create or replace function public.admin_create_stock_item(
 p_name text,p_code text,p_category text,p_unit text,p_notes text,p_initial_quantity numeric
) returns uuid language plpgsql security definer set search_path=public
as $$
declare new_id uuid;
begin
 if not public.is_stock_admin() then raise exception 'غير مصرح: هذه العملية للمسؤول فقط'; end if;
 if p_initial_quantity < 0 then raise exception 'الكمية لا يمكن أن تكون سالبة'; end if;
 insert into public.stock_items(name,code,category,unit,notes,quantity)
 values(trim(p_name),nullif(trim(p_code),''),p_category,trim(p_unit),p_notes,p_initial_quantity) returning id into new_id;
 if p_initial_quantity > 0 then
  insert into public.stock_movements(item_id,movement_type,quantity,balance_after,note,performed_by)
  values(new_id,'create',p_initial_quantity,p_initial_quantity,'رصيد افتتاحي',auth.uid());
 end if;
 return new_id;
end $$;

create or replace function public.admin_update_stock_item(
 p_id uuid,p_name text,p_code text,p_category text,p_unit text,p_notes text
) returns void language plpgsql security definer set search_path=public
as $$
begin
 if not public.is_stock_admin() then raise exception 'غير مصرح: هذه العملية للمسؤول فقط'; end if;
 update public.stock_items set name=trim(p_name),code=nullif(trim(p_code),''),category=p_category,unit=trim(p_unit),notes=p_notes,updated_at=now() where id=p_id;
 if not found then raise exception 'الصنف غير موجود'; end if;
end $$;

create or replace function public.admin_adjust_stock(
 p_id uuid,p_movement_type text,p_quantity numeric,p_note text
) returns numeric language plpgsql security definer set search_path=public
as $$
declare current_qty numeric; new_qty numeric; delta numeric;
begin
 if not public.is_stock_admin() then raise exception 'غير مصرح: هذه العملية للمسؤول فقط'; end if;
 if p_quantity <= 0 then raise exception 'أدخل كمية أكبر من صفر'; end if;
 select quantity into current_qty from public.stock_items where id=p_id for update;
 if not found then raise exception 'الصنف غير موجود'; end if;
 if p_movement_type='in' then new_qty:=current_qty+p_quantity;
 elsif p_movement_type='out' then new_qty:=current_qty-p_quantity;
 elsif p_movement_type='set' then new_qty:=p_quantity;
 else raise exception 'نوع حركة غير صحيح'; end if;
 if new_qty < 0 then raise exception 'الكمية المطلوبة أكبر من الرصيد المتاح'; end if;
 delta:=new_qty-current_qty;
 update public.stock_items set quantity=new_qty,updated_at=now() where id=p_id;
 insert into public.stock_movements(item_id,movement_type,quantity,balance_after,note,performed_by)
 values(p_id,p_movement_type,abs(delta),new_qty,p_note,auth.uid());
 return new_qty;
end $$;

create or replace function public.admin_delete_stock_item(p_id uuid)
returns void language plpgsql security definer set search_path=public
as $$
declare old_qty numeric;
begin
 if not public.is_stock_admin() then raise exception 'غير مصرح: هذه العملية للمسؤول فقط'; end if;
 select quantity into old_qty from public.stock_items where id=p_id for update;
 if not found then raise exception 'الصنف غير موجود'; end if;
 insert into public.stock_movements(item_id,movement_type,quantity,balance_after,note,performed_by)
 values(p_id,'delete',old_qty,old_qty,'حذف الصنف من قائمة المخزون',auth.uid());
 delete from public.stock_items where id=p_id;
end $$;

revoke all on function public.admin_create_stock_item(text,text,text,text,text,numeric) from public;
revoke all on function public.admin_update_stock_item(uuid,text,text,text,text,text) from public;
revoke all on function public.admin_adjust_stock(uuid,text,numeric,text) from public;
revoke all on function public.admin_delete_stock_item(uuid) from public;
grant execute on function public.admin_create_stock_item(text,text,text,text,text,numeric) to authenticated;
grant execute on function public.admin_update_stock_item(uuid,text,text,text,text,text) to authenticated;
grant execute on function public.admin_adjust_stock(uuid,text,numeric,text) to authenticated;

grant execute on function public.admin_delete_stock_item(uuid) to authenticated;
grant execute on function public.is_stock_admin() to authenticated;

-- After creating your admin user in Supabase Authentication, add their UUID:
-- insert into public.admin_users(user_id) values ('PASTE-ADMIN-USER-UUID-HERE');


-- Structured door details support (also saved separately as migration_doors_mm.sql).
-- IDIF Riyadh Stock: structured door details migration.
-- Run this once in Supabase SQL Editor before using the updated app.

alter table public.stock_items
  add column if not exists door_type text,
  add column if not exists width_mm integer,
  add column if not exists height_mm integer;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'stock_items_door_type_check'
      and conrelid = 'public.stock_items'::regclass
  ) then
    alter table public.stock_items
      add constraint stock_items_door_type_check
      check (door_type is null or door_type in ('hinged','sliding','swing','service'));
  end if;
  if not exists (
    select 1 from pg_constraint
    where conname = 'stock_items_door_dimensions_check'
      and conrelid = 'public.stock_items'::regclass
  ) then
    alter table public.stock_items
      add constraint stock_items_door_dimensions_check
      check (
        (door_type is null and width_mm is null and height_mm is null)
        or
        (door_type is not null and width_mm is not null and height_mm is not null and width_mm > 0 and height_mm > 0)
      );
  end if;
end $$;

create or replace function public.admin_create_stock_item(
 p_name text,p_code text,p_category text,p_unit text,p_notes text,p_initial_quantity numeric,
 p_door_type text,p_width_mm integer,p_height_mm integer
) returns uuid language plpgsql security definer set search_path=public
as $$
declare new_id uuid;
begin
 if not public.is_stock_admin() then raise exception 'غير مصرح: هذه العملية للمسؤول فقط'; end if;
 if p_initial_quantity < 0 then raise exception 'الكمية لا يمكن أن تكون سالبة'; end if;
 if p_category='doors' then
   if p_door_type not in ('hinged','sliding','swing','service') or coalesce(p_width_mm,0)<=0 or coalesce(p_height_mm,0)<=0 then
     raise exception 'نوع الباب والعرض والارتفاع بالمليمتر حقول مطلوبة';
   end if;
 elsif p_door_type is not null or p_width_mm is not null or p_height_mm is not null then
   raise exception 'تفاصيل نوع الباب والمقاس مخصصة لتصنيف الأبواب فقط';
 end if;
 insert into public.stock_items(name,code,category,unit,notes,quantity,door_type,width_mm,height_mm)
 values(trim(p_name),nullif(trim(p_code),''),p_category,trim(p_unit),p_notes,p_initial_quantity,p_door_type,p_width_mm,p_height_mm)
 returning id into new_id;
 if p_initial_quantity > 0 then
  insert into public.stock_movements(item_id,movement_type,quantity,balance_after,note,performed_by)
  values(new_id,'create',p_initial_quantity,p_initial_quantity,'رصيد افتتاحي',auth.uid());
 end if;
 return new_id;
end $$;

create or replace function public.admin_update_stock_item(
 p_id uuid,p_name text,p_code text,p_category text,p_unit text,p_notes text,
 p_door_type text,p_width_mm integer,p_height_mm integer
) returns void language plpgsql security definer set search_path=public
as $$
begin
 if not public.is_stock_admin() then raise exception 'غير مصرح: هذه العملية للمسؤول فقط'; end if;
 if p_category='doors' then
   if p_door_type not in ('hinged','sliding','swing','service') or coalesce(p_width_mm,0)<=0 or coalesce(p_height_mm,0)<=0 then
     raise exception 'نوع الباب والعرض والارتفاع بالمليمتر حقول مطلوبة';
   end if;
 elsif p_door_type is not null or p_width_mm is not null or p_height_mm is not null then
   raise exception 'تفاصيل نوع الباب والمقاس مخصصة لتصنيف الأبواب فقط';
 end if;
 update public.stock_items
 set name=trim(p_name),code=nullif(trim(p_code),''),category=p_category,unit=trim(p_unit),
     notes=p_notes,door_type=p_door_type,width_mm=p_width_mm,height_mm=p_height_mm,updated_at=now()
 where id=p_id;
 if not found then raise exception 'الصنف غير موجود'; end if;
end $$;

revoke all on function public.admin_create_stock_item(text,text,text,text,text,numeric,text,integer,integer) from public;
revoke all on function public.admin_update_stock_item(uuid,text,text,text,text,text,text,integer,integer) from public;
grant execute on function public.admin_create_stock_item(text,text,text,text,text,numeric,text,integer,integer) to authenticated;
grant execute on function public.admin_update_stock_item(uuid,text,text,text,text,text,text,integer,integer) to authenticated;
