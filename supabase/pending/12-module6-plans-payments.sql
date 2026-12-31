-- DV Nation Community · Module 6
-- Plans, Credits and Razorpay structure (Run once)
-- Project: DV NATION COMMUNITY (mwhkizwooqhrnrnqtjfn). New project not.
--
-- Existing tables REUSE are happening:
-- subscription_plans (plans + prices, admin-editable),
-- credit_ledger (Module 3 one ledger, expires_at from before is),
-- business_profiles.plan (member of current plan),
-- user_subscriptions / payment_events / refunds / audit_log
-- (on activation defensive insert, on column mismatch skip).
-- Missing the, only this bante are:
-- billing_config (GST rate, pack prices, mode, seller details),
-- billing_orders (checkout orders, amount always server-side),
-- billing_invoices (GST invoices).
--
-- Firm rule which database yourself enforce does is:
-- * Prices + GST. on Checkout 18% GST (rate from billing_config,
-- admin badal can is). Amount client ever not sends --
-- create_billing_order from database price padhkar total makes is.
-- * Monthly credits every month reset, carry-forward NOT.
-- Monthly grant months of aakhir (IST) on expire happens is and
-- balance nikalte time expiry in entry ledger pad goes is.
-- * Kharide happened pack credits 90 day valid. Spends before most
-- before expire hone ones from credits charged-te are (FIFO).
-- * Activation only webhook signature verification after:
-- activate_billing_order only service_role ran can is
-- (Edge Function webhook). Browser of success message plan
-- ever activate not does.
-- * Live payment owner approval without NOT: in billing_config
-- live_enabled=false is; live payment came then activation
-- reject will be done until owner yourself true not kare.
-- * Card details kahin store not happen -- payment Razorpay of
-- on secure checkout happens is, we only payment id rakhte are.
-- * Placeholder prices: Pro 499/month 4999/year,
-- Business 1999/month 19999/year, Enterprise custom.
-- Pack prices also placeholder are -- Admin from then change.

-- 1) billing_config: GST, packs, mode, seller (admin-editable)
create table if not exists public.billing_config (
 key text primary key,
 value jsonb not null,
 updated_at timestamptz not null default now()
);
alter table public.billing_config enable row level security;
revoke all on public.billing_config from anon, authenticated;
grant all on public.billing_config to service_role;

insert into public.billing_config (key, value) values
 ('gst_rate', '18'::jsonb),
 ('payment_mode', '"test"'::jsonb),
 ('live_enabled', 'false'::jsonb),
 ('razorpay_key_id', '""'::jsonb),
 ('checkout_endpoint', '""'::jsonb),
 ('seller_name', '"DV Nation"'::jsonb),
 ('seller_gstin', '""'::jsonb),
 ('sac_code', '""'::jsonb),
 ('invoice_prefix', '"DVN"'::jsonb),
 ('credit_packs', '[{"credits":10,"price_inr":249},
 {"credits":25,"price_inr":549},
 {"credits":50,"price_inr":999}]'::jsonb)
on conflict (key) do nothing;

create or replace function public.dvn_billing_cfg(p_key text)
returns jsonb language sql stable security definer
set search_path = public as $$
 select value from public.billing_config where key = p_key;
$$;

-- 2) subscription_plans: Module 6 columns (additive) + placeholder seed
alter table public.subscription_plans
 add column if not exists price_monthly_inr numeric,
 add column if not exists price_yearly_inr numeric,
 add column if not exists monthly_credits int,
 add column if not exists features jsonb not null default '[]'::jsonb,
 add column if not exists is_placeholder boolean not null default true;

insert into public.subscription_plans
 (code, name, description, price_inr, billing_interval, trial_days,
 is_active, sort_order, price_monthly_inr, price_yearly_inr,
 monthly_credits, features, is_placeholder)
select v.code, v.name, v.description, v.price_monthly_inr, 'month', 0,
 true, v.sort_order, v.price_monthly_inr, v.price_yearly_inr,
 v.monthly_credits, v.features, true
from (values
 ('free', 'Free', 'Community start to do for — profile, directory and every month 3 lead credits.',
 0::numeric, 0::numeric, 3, 1,
 '["Every month 3 lead credits","Business profile + directory listing","Post a requirement","Enquiry and chat, consent with"]'::jsonb),
 ('pro', 'Pro', 'Regular work for — every month 15 lead credits and complete matching.',
 499::numeric, 4999::numeric, 15, 2,
 '["Every month 15 lead credits","Business profile + directory listing","Opportunities matching and quotes","Enquiry and chat, consent with"]'::jsonb),
 ('business', 'Business', 'Sharp growth for — 50 lead credits and 2 hours priority window.',
 1999::numeric, 19999::numeric, 50, 3,
 '["Every month 50 lead credits","on New requirement 2 hours priority","Pro of all benefits","Featured label with visibility"]'::jsonb),
 ('enterprise', 'Enterprise', 'Big team for custom plan — credits and terms work according to.',
 null::numeric, null::numeric, 200, 4,
 '["Custom lead credits","2 hours priority window","Custom terms","Dedicated support"]'::jsonb)
) as v(code, name, description, price_monthly_inr, price_yearly_inr,
 monthly_credits, sort_order, features)
where not exists (
 select 1 from public.subscription_plans sp where sp.code = v.code);

-- 3) credit_ledger: source_ref (idempotency) + monthly expiry backfill
alter table public.credit_ledger
 add column if not exists source_ref text;
create unique index if not exists credit_ledger_source_uidx
 on public.credit_ledger(member_id, reason, source_ref)
 where source_ref is not null;

-- Old monthly grants (Module 3) to also months on of aakhir
-- expire -- carry-forward closed.
update public.credit_ledger
set expires_at = ((period || '-01')::date + interval '1 month')::timestamp
 at time zone 'Asia/Kolkata'
where reason = 'monthly_grant' and expires_at is null
 and period ~ '^[0-9]{4}-[0-9]{2}$';

-- 4) billing_orders + billing_invoices (missing the, this bante are)
create table if not exists public.billing_orders (
 id uuid primary key default gen_random_uuid(),
 member_id uuid not null,
 kind text not null check (kind in ('plan','pack')),
 plan_code text,
 pack_credits int,
 billing_interval text check (billing_interval in ('month','year')),
 base_money bigint not null,
 gst_rate numeric not null,
 gst_money bigint not null,
 total_money bigint not null,
 currency text not null default 'INR',
 status text not null default 'created'
 check (status in ('created','paid','failed',
 'refund_requested','refunded','cancelled')),
 razorpay_order_id text,
 razorpay_payment_id text,
 buyer_name text,
 buyer_email text,
 buyer_gstin text,
 idempotency_key text unique,
 is_test boolean not null default true,
 period_start timestamptz,
 period_end timestamptz,
 activated_at timestamptz,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create index if not exists billing_orders_member_idx
 on public.billing_orders(member_id, created_at desc);
create unique index if not exists billing_orders_rzp_uidx
 on public.billing_orders(razorpay_order_id)
 where razorpay_order_id is not null;

create sequence if not exists public.billing_invoice_seq;
create table if not exists public.billing_invoices (
 id uuid primary key default gen_random_uuid(),
 member_id uuid not null,
 order_id uuid not null references public.billing_orders(id),
 invoice_number text not null unique,
 invoice_date date not null default (now() at time zone 'Asia/Kolkata')::date,
 seller_name text,
 seller_gstin text,
 buyer_name text,
 buyer_gstin text,
 description text,
 sac_code text,
 base_money bigint not null,
 gst_rate numeric not null,
 gst_money bigint not null,
 total_money bigint not null,
 status text not null default 'issued'
 check (status in ('issued','credit_note')),
 created_at timestamptz not null default now()
);
create index if not exists billing_invoices_member_idx
 on public.billing_invoices(member_id, created_at desc);

alter table public.billing_orders enable row level security;
alter table public.billing_invoices enable row level security;
revoke all on public.billing_orders, public.billing_invoices
 from anon, authenticated;
grant select on public.billing_orders, public.billing_invoices
 to authenticated;
grant all on public.billing_orders, public.billing_invoices
 to service_role;
drop policy if exists "own billing orders read" on public.billing_orders;
create policy "own billing orders read" on public.billing_orders
 for select to authenticated using (member_id = auth.uid());
drop policy if exists "own billing invoices read" on public.billing_invoices;
create policy "own billing invoices read" on public.billing_invoices
 for select to authenticated using (member_id = auth.uid());

-- 5) Credits: plan credits from database, monthly reset, FIFO expiry
create or replace function public.dvn_monthly_credits(p_plan text)
returns int language sql stable security definer
set search_path = public as $$
 select coalesce(
 (select monthly_credits from public.subscription_plans
 where code = lower(coalesce(p_plan,'free'))
 and is_active and monthly_credits is not null limit 1),
 case lower(coalesce(p_plan,'free'))
 when 'pro' then 15
 when 'business' then 50
 when 'enterprise' then 200
 else 3 end);
$$;

-- Every credit lot of saved happened part: spends before most before
-- expire hone ones from lot charged-te are (monthly before, in pack after).
create or replace function public.dvn_credit_lots(p_uid uuid)
returns jsonb language sql stable security definer
set search_path = public as $$
 with lots as (
 select id, amount, reason, period, expires_at, created_at,
 sum(amount) over (order by expires_at asc nulls last,
 created_at, id) as cum
 from public.credit_ledger
 where member_id = p_uid and amount > 0
),
 spends as (
 select coalesce(-sum(amount), 0)::bigint as total
 from public.credit_ledger
 where member_id = p_uid and amount < 0 and reason <> 'expiry'
),
 calc as (
 select l.*,
 greatest(0, least(l.amount,
 (select total from spends) - (l.cum - l.amount))) as allocated,
 coalesce((select sum(e.amount) from public.credit_ledger e
 where e.member_id = p_uid and e.reason = 'expiry'
 and e.source_ref = l.id::text), 0) as expiry_adj
 from lots l
)
 select coalesce(jsonb_agg(jsonb_build_object(
 'id', id, 'reason', reason, 'period', period,
 'amount', amount,
 'remaining', greatest(0, amount - allocated + expiry_adj),
 'expires_at', expires_at, 'created_at', created_at)
 order by expires_at asc nulls last, created_at), '[]'::jsonb)
 from calc;
$$;

create or replace function public.dvn_credit_balance(p_uid uuid)
returns int language plpgsql security definer
set search_path = public as $$
declare
 v_plan text:= public.dvn_plan_of(p_uid);
 v_period text:= to_char(now() at time zone 'Asia/Kolkata', 'YYYY-MM');
 v_expiry timestamptz:=
 ((v_period || '-01')::date + interval '1 month')::timestamp
 at time zone 'Asia/Kolkata';
begin
 -- Is months of grant (one only baar, unique index guard does is)
 insert into public.credit_ledger
 (member_id, amount, reason, period, expires_at)
 values (p_uid, public.dvn_monthly_credits(v_plan),
 'monthly_grant', v_period, v_expiry)
 on conflict (member_id, period, reason)
 where reason = 'monthly_grant' do nothing;
 update public.credit_ledger set expires_at = v_expiry
 where member_id = p_uid and reason = 'monthly_grant'
 and period = v_period and expires_at is null;

 -- Expire are already lots of saved part from ledger hatao
 -- (monthly carry-forward not, pack 90 day after end).
 insert into public.credit_ledger
 (member_id, amount, reason, source_ref)
 select p_uid, -(lot->>'remaining')::int, 'expiry', lot->>'id'
 from jsonb_array_elements(public.dvn_credit_lots(p_uid)) lot
 where (lot->>'remaining')::int > 0
 and lot->>'expires_at' is not null
 and (lot->>'expires_at')::timestamptz <= now()
 on conflict (member_id, reason, source_ref)
 where source_ref is not null do nothing;

 return coalesce((select sum(amount)::int from public.credit_ledger
 where member_id = p_uid), 0);
end $$;

create or replace function public.get_my_credit_balance()
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_uid uuid:= auth.uid(); v_plan text; v_balance int;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 v_plan:= public.dvn_plan_of(v_uid);
 v_balance:= public.dvn_credit_balance(v_uid);
 return jsonb_build_object(
 'balance', v_balance,
 'plan', v_plan,
 'monthly_credits', public.dvn_monthly_credits(v_plan),
 'lots', public.dvn_credit_lots(v_uid));
end $$;

-- 6) Public catalog: plans + packs + GST + mode (prices from here)
create or replace function public.get_billing_catalog()
returns jsonb language sql stable security definer
set search_path = public as $$
 select jsonb_build_object(
 'gst_rate', coalesce((public.dvn_billing_cfg('gst_rate'))::text::numeric, 18),
 'payment_mode', coalesce(public.dvn_billing_cfg('payment_mode') #>> '{}', 'test'),
 'live_enabled', coalesce((public.dvn_billing_cfg('live_enabled'))::text::boolean, false),
 'razorpay_key_id', coalesce(public.dvn_billing_cfg('razorpay_key_id') #>> '{}', ''),
 'checkout_endpoint', coalesce(public.dvn_billing_cfg('checkout_endpoint') #>> '{}', ''),
 'credit_packs', coalesce(public.dvn_billing_cfg('credit_packs'), '[]'::jsonb),
 'plans', coalesce((
 select jsonb_agg(jsonb_build_object(
 'code', code, 'name', name, 'description', description,
 'price_monthly_inr', price_monthly_inr,
 'price_yearly_inr', price_yearly_inr,
 'monthly_credits', monthly_credits,
 'features', features, 'is_placeholder', is_placeholder)
 order by sort_order, code)
 from public.subscription_plans where is_active), '[]'::jsonb));
$$;
grant execute on function public.get_billing_catalog()
 to anon, authenticated;

-- 7) Create Order: amount always from database, from client ever not
create or replace function public.create_billing_order(
 p_kind text, p_plan_code text, p_interval text,
 p_pack_credits int, p_buyer_name text, p_buyer_gstin text,
 p_idempotency_key text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 v_uid uuid:= auth.uid();
 v_price numeric; v_rate numeric;
 v_base bigint; v_gst bigint; v_order public.billing_orders;
 v_email text;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 if p_idempotency_key is not null then
 select * into v_order from public.billing_orders
 where idempotency_key = p_idempotency_key and member_id = v_uid;
 if found then
 return jsonb_build_object('order_id', v_order.id,
 'amount_money', v_order.total_money, 'currency', v_order.currency,
 'status', v_order.status, 'is_test', v_order.is_test,
 'receipt', v_order.id::text);
 end if;
 end if;

 if p_kind = 'plan' then
 if lower(coalesce(p_plan_code,'')) = 'enterprise' then
 raise exception 'ENTERPRISE_CUSTOM';
 end if;
 if lower(coalesce(p_plan_code,'')) = 'free' then
 raise exception 'FREE_PLAN';
 end if;
 select case when p_interval = 'year'
 then price_yearly_inr else price_monthly_inr end
 into v_price
 from public.subscription_plans
 where code = lower(p_plan_code) and is_active;
 if v_price is null or v_price <= 0 then
 raise exception 'PLAN_NOT_AVAILABLE';
 end if;
 elsif p_kind = 'pack' then
 select (pack->>'price_inr')::numeric into v_price
 from jsonb_array_elements(
 coalesce(public.dvn_billing_cfg('credit_packs'), '[]'::jsonb)) pack
 where (pack->>'credits')::int = p_pack_credits limit 1;
 if v_price is null or v_price <= 0 then
 raise exception 'PACK_NOT_AVAILABLE';
 end if;
 else
 raise exception 'BAD_KIND';
 end if;

 v_rate:= coalesce((public.dvn_billing_cfg('gst_rate'))::text::numeric, 18);
 v_base:= round(v_price * 100)::bigint;
 v_gst:= round(v_base * v_rate / 100)::bigint;
 select email into v_email from auth.users where id = v_uid;

 insert into public.billing_orders
 (member_id, kind, plan_code, pack_credits, billing_interval,
 base_money, gst_rate, gst_money, total_money,
 buyer_name, buyer_email, buyer_gstin, idempotency_key, is_test)
 values
 (v_uid, p_kind,
 case when p_kind = 'plan' then lower(p_plan_code) end,
 case when p_kind = 'pack' then p_pack_credits end,
 case when p_kind = 'plan'
 then coalesce(p_interval, 'month') end,
 v_base, v_rate, v_gst, v_base + v_gst,
 nullif(trim(coalesce(p_buyer_name,'')), ''),
 v_email,
 nullif(upper(trim(coalesce(p_buyer_gstin,''))), ''),
 p_idempotency_key,
 not coalesce((public.dvn_billing_cfg('live_enabled'))::text::boolean, false))
 returning * into v_order;

 return jsonb_build_object('order_id', v_order.id,
 'amount_money', v_order.total_money, 'currency', v_order.currency,
 'base_money', v_order.base_money, 'gst_money', v_order.gst_money,
 'gst_rate', v_order.gst_rate, 'status', v_order.status,
 'is_test', v_order.is_test, 'receipt', v_order.id::text);
end $$;
grant execute on function public.create_billing_order(
 text, text, text, int, text, text, text) to authenticated;

-- 8) Activation: ONLY webhook (service_role) ran can is.
-- Razorpay signature verification in Edge Function happens is;
-- verify happened without this function call only not will be.
create or replace function public.activate_billing_order(
 p_order_id uuid, p_razorpay_order_id text,
 p_razorpay_payment_id text, p_is_test boolean)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 v_order public.billing_orders;
 v_old_plan text; v_topup int; v_invoice_no text; v_fy text;
 v_period text:= to_char(now() at time zone 'Asia/Kolkata', 'YYYY-MM');
begin
 select * into v_order from public.billing_orders
 where id = p_order_id for update;
 if not found then raise exception 'ORDER_NOT_FOUND'; end if;
 if v_order.status = 'paid' then
 return jsonb_build_object('ok', true, 'already_active', true);
 end if;
 if v_order.status not in ('created','failed') then
 raise exception 'ORDER_NOT_ACTIVATABLE';
 end if;
 -- Live payment owner approval without ever activate not will be
 if not coalesce(p_is_test, true)
 and not coalesce((public.dvn_billing_cfg('live_enabled'))::text::boolean, false) then
 raise exception 'LIVE_NOT_APPROVED';
 end if;

 update public.billing_orders set
 status = 'paid',
 razorpay_order_id = coalesce(p_razorpay_order_id, razorpay_order_id),
 razorpay_payment_id = p_razorpay_payment_id,
 is_test = coalesce(p_is_test, is_test),
 period_start = case when kind = 'plan' then now() end,
 period_end = case when kind = 'plan' then
 now() + case when billing_interval = 'year'
 then interval '1 year' else interval '1 month' end
 end,
 activated_at = now(), updated_at = now()
 where id = p_order_id
 returning * into v_order;

 if v_order.kind = 'plan' then
 v_old_plan:= public.dvn_plan_of(v_order.member_id);
 update public.business_profiles
 set plan = v_order.plan_code
 where coalesce(owner_id::text, user_id::text) = v_order.member_id::text;
 -- is on Upgrade months of extra credits immediately (months of
 -- on aakhir expire, monthly rule according to)
 v_topup:= public.dvn_monthly_credits(v_order.plan_code)
 - public.dvn_monthly_credits(v_old_plan);
 if v_topup > 0 then
 insert into public.credit_ledger
 (member_id, amount, reason, period, expires_at, source_ref)
 values (v_order.member_id, v_topup, 'plan_topup', v_period,
 ((v_period || '-01')::date + interval '1 month')::timestamp
 at time zone 'Asia/Kolkata',
 v_order.id::text)
 on conflict (member_id, reason, source_ref)
 where source_ref is not null do nothing;
 end if;
 begin
 insert into public.user_subscriptions
 (user_id, plan_code, status, current_period_end)
 values (v_order.member_id, v_order.plan_code, 'active',
 v_order.period_end);
 exception when others then null;
 end;
 else
 -- Pack credits: 90 day valid
 insert into public.credit_ledger
 (member_id, amount, reason, expires_at, source_ref)
 values (v_order.member_id, v_order.pack_credits, 'pack_purchase',
 now() + interval '90 days', v_order.id::text)
 on conflict (member_id, reason, source_ref)
 where source_ref is not null do nothing;
 end if;

 -- GST invoice (financial year according to number)
 v_fy:= case when extract(month from now() at time zone 'Asia/Kolkata') >= 4
 then to_char(now() at time zone 'Asia/Kolkata', 'YY') || '-'
 || to_char((now() at time zone 'Asia/Kolkata')
 + interval '1 year', 'YY')
 else to_char((now() at time zone 'Asia/Kolkata')
 - interval '1 year', 'YY') || '-'
 || to_char(now() at time zone 'Asia/Kolkata', 'YY') end;
 v_invoice_no:= coalesce(public.dvn_billing_cfg('invoice_prefix') #>> '{}', 'DVN')
 || '/' || v_fy || '/'
 || lpad(nextval('public.billing_invoice_seq')::text, 5, '0');
 insert into public.billing_invoices
 (member_id, order_id, invoice_number, seller_name, seller_gstin,
 buyer_name, buyer_gstin, description, sac_code,
 base_money, gst_rate, gst_money, total_money)
 values (v_order.member_id, v_order.id, v_invoice_no,
 public.dvn_billing_cfg('seller_name') #>> '{}',
 nullif(public.dvn_billing_cfg('seller_gstin') #>> '{}', ''),
 v_order.buyer_name, v_order.buyer_gstin,
 case when v_order.kind = 'plan'
 then 'DV Nation ' || initcap(v_order.plan_code) || ' plan ('
 || v_order.billing_interval || ')'
 else 'DV Nation lead credit pack (' || v_order.pack_credits
 || ' credits)' end,
 nullif(public.dvn_billing_cfg('sac_code') #>> '{}', ''),
 v_order.base_money, v_order.gst_rate,
 v_order.gst_money, v_order.total_money);

 begin
 insert into public.payment_events (event_type, payload)
 values ('billing_order_paid', jsonb_build_object(
 'order_id', v_order.id, 'payment_id', p_razorpay_payment_id,
 'amount_money', v_order.total_money, 'is_test', v_order.is_test));
 exception when others then null;
 end;
 perform public.dvn_notify(v_order.member_id,
 'Payment received — plan/credits are active',
 'GST invoice ' || v_invoice_no || ' your is on Billing page.');

 return jsonb_build_object('ok', true, 'invoice_number', v_invoice_no,
 'kind', v_order.kind, 'plan_code', v_order.plan_code,
 'pack_credits', v_order.pack_credits);
end $$;
revoke execute on function public.activate_billing_order(
 uuid, text, text, boolean) from public, anon, authenticated;
grant execute on function public.activate_billing_order(
 uuid, text, text, boolean) to service_role;

create or replace function public.mark_billing_order_failed(
 p_order_id uuid, p_razorpay_order_id text)
returns jsonb language plpgsql security definer
set search_path = public as $$
begin
 update public.billing_orders
 set status = 'failed', updated_at = now(),
 razorpay_order_id = coalesce(p_razorpay_order_id, razorpay_order_id)
 where id = p_order_id and status = 'created';
 return jsonb_build_object('ok', true);
end $$;
revoke execute on function public.mark_billing_order_failed(uuid, text)
 from public, anon, authenticated;
grant execute on function public.mark_billing_order_failed(uuid, text)
 to service_role;

-- 9) Refund: member request, admin decision, money from Razorpay back
create or replace function public.request_billing_refund(
 p_order_id uuid, p_reason text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_uid uuid:= auth.uid(); v_order public.billing_orders;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 select * into v_order from public.billing_orders
 where id = p_order_id and member_id = v_uid for update;
 if not found then raise exception 'ORDER_NOT_FOUND'; end if;
 if v_order.status <> 'paid' then raise exception 'NOT_PAID'; end if;
 update public.billing_orders
 set status = 'refund_requested', updated_at = now()
 where id = p_order_id;
 begin
 insert into public.refunds (order_id, amount, reason, status)
 values (p_order_id, v_order.total_money, p_reason, 'requested');
 exception when others then null;
 end;
 return jsonb_build_object('ok', true, 'status', 'refund_requested');
end $$;
grant execute on function public.request_billing_refund(uuid, text)
 to authenticated;

create or replace function public.admin_resolve_billing_refund(
 p_order_id uuid, p_approve boolean)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_order public.billing_orders;
begin
 if not public.dvn_is_admin() then raise exception 'ADMIN_ONLY'; end if;
 select * into v_order from public.billing_orders
 where id = p_order_id for update;
 if not found then raise exception 'ORDER_NOT_FOUND'; end if;
 if not p_approve then
 update public.billing_orders set status = 'paid', updated_at = now()
 where id = p_order_id and status = 'refund_requested';
 return jsonb_build_object('ok', true, 'status', 'paid');
 end if;
 update public.billing_orders set status = 'refunded', updated_at = now()
 where id = p_order_id;
 update public.billing_invoices set status = 'credit_note'
 where order_id = p_order_id;
 if v_order.kind = 'plan' then
 update public.business_profiles set plan = 'free'
 where coalesce(owner_id::text, user_id::text) = v_order.member_id::text
 and lower(coalesce(plan,'free')) = v_order.plan_code;
 else
 insert into public.credit_ledger
 (member_id, amount, reason, source_ref)
 values (v_order.member_id, -v_order.pack_credits,
 'refund_reversal', v_order.id::text)
 on conflict (member_id, reason, source_ref)
 where source_ref is not null do nothing;
 end if;
 perform public.dvn_notify(v_order.member_id,
 'Refund approve is done',
 'Money original on payment method from Razorpay back will go.');
 return jsonb_build_object('ok', true, 'status', 'refunded',
 'note', 'Real money Razorpay from dashboard/API refund');
end $$;
grant execute on function public.admin_resolve_billing_refund(uuid, boolean)
 to authenticated;

-- 10) Member of Billing page data
create or replace function public.get_my_billing()
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_uid uuid:= auth.uid(); v_plan text; v_balance int;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 v_plan:= public.dvn_plan_of(v_uid);
 v_balance:= public.dvn_credit_balance(v_uid);
 return jsonb_build_object(
 'plan', v_plan,
 'monthly_credits', public.dvn_monthly_credits(v_plan),
 'balance', v_balance,
 'lots', public.dvn_credit_lots(v_uid),
 'subscription', (
 select jsonb_build_object('plan_code', plan_code,
 'billing_interval', billing_interval,
 'period_end', period_end, 'is_test', is_test)
 from public.billing_orders
 where member_id = v_uid and kind = 'plan' and status = 'paid'
 order by activated_at desc limit 1),
 'ledger', coalesce((
 select jsonb_agg(jsonb_build_object(
 'amount', amount, 'reason', reason, 'period', period,
 'expires_at', expires_at, 'created_at', created_at)
 order by created_at desc)
 from (select * from public.credit_ledger
 where member_id = v_uid
 order by created_at desc limit 50) l), '[]'::jsonb),
 'orders', coalesce((
 select jsonb_agg(jsonb_build_object(
 'id', id, 'kind', kind, 'plan_code', plan_code,
 'pack_credits', pack_credits,
 'billing_interval', billing_interval,
 'base_money', base_money, 'gst_money', gst_money,
 'gst_rate', gst_rate, 'total_money', total_money,
 'status', status, 'is_test', is_test,
 'razorpay_payment_id', razorpay_payment_id,
 'created_at', created_at)
 order by created_at desc)
 from (select * from public.billing_orders
 where member_id = v_uid
 order by created_at desc limit 20) o), '[]'::jsonb),
 'invoices', coalesce((
 select jsonb_agg(jsonb_build_object(
 'id', id, 'order_id', order_id,
 'invoice_number', invoice_number,
 'invoice_date', invoice_date,
 'seller_name', seller_name, 'seller_gstin', seller_gstin,
 'buyer_name', buyer_name, 'buyer_gstin', buyer_gstin,
 'description', description, 'sac_code', sac_code,
 'base_money', base_money, 'gst_rate', gst_rate,
 'gst_money', gst_money, 'total_money', total_money,
 'status', status)
 order by created_at desc)
 from (select * from public.billing_invoices
 where member_id = v_uid
 order by created_at desc limit 20) i), '[]'::jsonb));
end $$;
grant execute on function public.get_my_billing() to authenticated;

-- 11) Admin: status, plan editor, config, monitor
create or replace function public.billing_module6_status()
returns jsonb language plpgsql security definer
set search_path = public as $$
begin
 if not public.dvn_is_admin() then raise exception 'ADMIN_ONLY'; end if;
 return jsonb_build_object(
 'ready', true,
 'payment_mode', coalesce(public.dvn_billing_cfg('payment_mode') #>> '{}', 'test'),
 'live_enabled', coalesce((public.dvn_billing_cfg('live_enabled'))::text::boolean, false),
 'gst_rate', coalesce((public.dvn_billing_cfg('gst_rate'))::text::numeric, 18),
 'orders_total', (select count(*) from public.billing_orders),
 'orders_paid', (select count(*) from public.billing_orders where status = 'paid'),
 'refund_requests', (select count(*) from public.billing_orders where status = 'refund_requested'),
 'invoices_total', (select count(*) from public.billing_invoices),
 'paid_members', (select count(*) from public.business_profiles
 where lower(coalesce(plan,'free')) <> 'free'));
end $$;
grant execute on function public.billing_module6_status() to authenticated;

create or replace function public.admin_upsert_plan(
 p_code text, p_name text, p_price_monthly numeric,
 p_price_yearly numeric, p_monthly_credits int,
 p_features jsonb, p_is_active boolean)
returns jsonb language plpgsql security definer
set search_path = public as $$
begin
 if not public.dvn_is_admin() then raise exception 'ADMIN_ONLY'; end if;
 update public.subscription_plans set
 name = coalesce(nullif(trim(p_name),''), name),
 price_monthly_inr = p_price_monthly,
 price_yearly_inr = p_price_yearly,
 price_inr = coalesce(p_price_monthly, price_inr),
 monthly_credits = coalesce(p_monthly_credits, monthly_credits),
 features = coalesce(p_features, features),
 is_active = coalesce(p_is_active, is_active),
 is_placeholder = false
 where code = lower(p_code);
 if not found then
 insert into public.subscription_plans
 (code, name, price_inr, billing_interval, is_active, sort_order,
 price_monthly_inr, price_yearly_inr, monthly_credits,
 features, is_placeholder)
 values (lower(p_code), p_name, p_price_monthly, 'month',
 coalesce(p_is_active, true), 99,
 p_price_monthly, p_price_yearly, p_monthly_credits,
 coalesce(p_features, '[]'::jsonb), false);
 end if;
 return jsonb_build_object('ok', true, 'code', lower(p_code));
end $$;
grant execute on function public.admin_upsert_plan(
 text, text, numeric, numeric, int, jsonb, boolean) to authenticated;

create or replace function public.admin_set_billing_config(
 p_key text, p_value jsonb)
returns jsonb language plpgsql security definer
set search_path = public as $$
begin
 if not public.dvn_is_admin() then raise exception 'ADMIN_ONLY'; end if;
 if p_key not in ('gst_rate','payment_mode','live_enabled',
 'razorpay_key_id','checkout_endpoint','seller_name',
 'seller_gstin','sac_code','invoice_prefix',
 'credit_packs') then
 raise exception 'BAD_KEY';
 end if;
 -- Live started to do owner of decision is: key id without live not
 if p_key = 'live_enabled' and p_value = 'true'::jsonb
 and coalesce(public.dvn_billing_cfg('razorpay_key_id') #>> '{}', '') = '' then
 raise exception 'LIVE_KEY_MISSING';
 end if;
 insert into public.billing_config (key, value, updated_at)
 values (p_key, p_value, now())
 on conflict (key) do update
 set value = excluded.value, updated_at = now();
 return jsonb_build_object('ok', true, 'key', p_key);
end $$;
grant execute on function public.admin_set_billing_config(text, jsonb)
 to authenticated;

create or replace function public.admin_list_billing()
returns jsonb language plpgsql security definer
set search_path = public as $$
begin
 if not public.dvn_is_admin() then raise exception 'ADMIN_ONLY'; end if;
 return jsonb_build_object(
 'orders', coalesce((
 select jsonb_agg(jsonb_build_object(
 'id', id, 'member_id', member_id, 'kind', kind,
 'plan_code', plan_code, 'pack_credits', pack_credits,
 'total_money', total_money, 'status', status,
 'is_test', is_test, 'buyer_email', buyer_email,
 'razorpay_payment_id', razorpay_payment_id,
 'created_at', created_at)
 order by created_at desc)
 from (select * from public.billing_orders
 order by created_at desc limit 50) o), '[]'::jsonb),
 'invoices', coalesce((
 select jsonb_agg(jsonb_build_object(
 'invoice_number', invoice_number, 'total_money', total_money,
 'status', status, 'buyer_name', buyer_name,
 'invoice_date', invoice_date)
 order by created_at desc)
 from (select * from public.billing_invoices
 order by created_at desc limit 50) i), '[]'::jsonb));
end $$;
grant execute on function public.admin_list_billing() to authenticated;

-- Internal functions public for closed: only security-definer
-- RPCs from inside running are, from outside any others member of
-- credit accounts not padh can.
revoke execute on function public.dvn_credit_lots(uuid)
 from public, anon, authenticated;
revoke execute on function public.dvn_billing_cfg(text)
 from public, anon, authenticated;
revoke execute on function public.dvn_credit_balance(uuid)
 from public, anon, authenticated;

select 'Module 6 ready -- plans, credits, GST, Razorpay test structure'
 as result;
