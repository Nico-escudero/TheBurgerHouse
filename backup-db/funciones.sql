-- Funciones del schema public, exportadas de Supabase (proyecto chxewldeqeqjlchumgse) el 2026-11-29.

CREATE OR REPLACE FUNCTION public.es_admin()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select exists (select 1 from public.admins where user_id = (select auth.uid()));
$function$;

CREATE OR REPLACE FUNCTION public.adjuntar_comprobante(p_codigo text, p_ruta text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_codigo text := lower(trim(p_codigo));
begin
  if p_ruta !~ '^[0-9a-f]{8}/[a-z0-9-]{8,64}\.(webp|jpg|png|pdf)$'
     or split_part(p_ruta, '/', 1) <> v_codigo
     or not exists (select 1 from storage.objects o where o.bucket_id = 'comprobantes' and o.name = p_ruta) then
    raise exception 'comprobante invalido';
  end if;
  update public.pedidos
     set comprobante_path = p_ruta, pago_estado = 'enviado'
   where codigo_publico = v_codigo
     and medio_pago = 'transferencia'
     and pago_estado in ('pendiente', 'enviado')
     and estado not in ('entregado', 'cancelado');
  if not found then raise exception 'el pedido no acepta comprobante'; end if;
  return jsonb_build_object('pago_estado', 'enviado');
end $function$;

CREATE OR REPLACE FUNCTION public.pedidos_log()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if tg_op = 'INSERT' or new.estado is distinct from old.estado then
    insert into public.pedido_estados (pedido_id, estado) values (new.id, new.estado);
  end if;
  return new;
end $function$;

CREATE OR REPLACE FUNCTION public.pedidos_touch()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin new.updated_at := now(); return new; end $function$;

CREATE OR REPLACE FUNCTION public.pedidos_validar_pago()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  if new.medio_pago = 'transferencia'
     and new.pago_estado <> 'confirmado'
     and new.estado is distinct from old.estado
     and new.estado not in ('recibido', 'cancelado') then
    raise exception 'pago no confirmado';
  end if;
  return new;
end $function$;

CREATE OR REPLACE FUNCTION public.crear_pedido(p_nombre text, p_telefono text, p_tipo_entrega text, p_direccion text, p_aclaraciones text, p_items jsonb, p_medio_pago text DEFAULT 'efectivo'::text, p_paga_con integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_tel text := regexp_replace(coalesce(p_telefono,''), '\D', '', 'g');
  v_items jsonb := '[]'::jsonb;
  v_total int := 0;
  it jsonb; p record; v_cant int; v_papas boolean; v_precio int; v_row public.pedidos;
begin
  if coalesce((select valor from public.configuracion where clave='recibiendo_pedidos'), 'false') <> 'true' then
    raise exception 'no se reciben pedidos por ahora';
  end if;
  if coalesce(trim(p_nombre),'') = '' or length(v_tel) not between 8 and 15 then
    raise exception 'datos del cliente invalidos';
  end if;
  if (select count(*) from public.pedidos
       where telefono = v_tel and created_at > now() - interval '15 minutes') >= 3 then
    raise exception 'demasiados pedidos seguidos, esperá unos minutos o escribinos por WhatsApp';
  end if;
  if (select count(*) from public.pedidos where created_at > now() - interval '10 minutes') >= 40 then
    raise exception 'estamos con muchos pedidos, probá en unos minutos o escribinos por WhatsApp';
  end if;
  if p_tipo_entrega not in ('retiro','envio') then raise exception 'tipo invalido'; end if;
  if p_tipo_entrega = 'envio' and coalesce(trim(p_direccion),'') = '' then
    raise exception 'falta direccion';
  end if;
  if coalesce(p_medio_pago,'') not in ('efectivo','transferencia') then
    raise exception 'medio de pago invalido';
  end if;
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) not between 1 and 40 then
    raise exception 'items invalidos';
  end if;

  for it in select * from jsonb_array_elements(p_items) loop
    v_cant := (it->>'cantidad')::int;
    if v_cant is null or v_cant not between 1 and 50 then raise exception 'cantidad invalida'; end if;
    v_papas := coalesce((it->>'con_papas')::boolean, false);

    select id, nombre, precio, precio_con_papas into p
    from public.productos
    where id = (it->>'producto_id')::uuid and activo and stock;
    if not found then raise exception 'producto no disponible'; end if;

    v_precio := case when v_papas and p.precio_con_papas is not null
                     then p.precio_con_papas else p.precio end;
    v_items := v_items || jsonb_build_object(
      'producto_id', p.id, 'nombre', p.nombre, 'cantidad', v_cant,
      'con_papas', v_papas, 'precio_unitario', v_precio, 'subtotal', v_precio * v_cant);
    v_total := v_total + v_precio * v_cant;
  end loop;

  insert into public.pedidos (nombre, telefono, tipo_entrega, direccion, aclaraciones, items, total,
                              medio_pago, pago_estado, paga_con)
  values (left(trim(p_nombre),80), v_tel, p_tipo_entrega,
          left(p_direccion,200), left(p_aclaraciones,300), v_items, v_total,
          p_medio_pago,
          case when p_medio_pago = 'transferencia' then 'pendiente' else 'no_aplica' end,
          case when p_medio_pago = 'efectivo' and p_paga_con > 0 then least(p_paga_con, 10000000) end)
  returning * into v_row;

  return jsonb_build_object(
    'numero', v_row.numero,
    'codigo', 'BH-' || lpad(v_row.numero::text, 4, '0'),
    'codigo_publico', v_row.codigo_publico,
    'total', v_row.total,
    'medio_pago', v_row.medio_pago);
end $function$;

CREATE OR REPLACE FUNCTION public.clave_limpieza_valida(p_clave text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(p_clave <> '' and p_clave = (
    select decrypted_secret from vault.decrypted_secrets where name = 'limpieza_secret'), false);
$function$;

CREATE OR REPLACE FUNCTION public.consultar_pedido(p_codigo text DEFAULT NULL::text, p_numero integer DEFAULT NULL::integer, p_tel4 text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_por_codigo boolean := p_codigo is not null;
  v_id uuid;
  v_tel text;
  v_intentos integer;
begin
  if v_por_codigo then
    select id into v_id from public.pedidos where codigo_publico = lower(trim(p_codigo));
  elsif p_numero is not null and p_tel4 ~ '^\d{4}$' then
    select id, telefono into v_id, v_tel from public.pedidos where numero = p_numero;
    if v_id is null then return null; end if;

    select intentos into v_intentos from public.consultas_fallidas
     where numero = p_numero and desde > now() - interval '15 minutes';
    if coalesce(v_intentos, 0) >= 5 then
      raise exception 'demasiados intentos, probá en unos minutos';
    end if;

    if right(v_tel, 4) <> p_tel4 then
      insert into public.consultas_fallidas as f (numero, intentos, desde)
      values (p_numero, 1, now())
      on conflict (numero) do update set
        intentos = case when f.desde > now() - interval '15 minutes' then f.intentos + 1 else 1 end,
        desde    = case when f.desde > now() - interval '15 minutes' then f.desde else now() end;
      return null;
    end if;
  else
    return null;
  end if;

  if v_id is null then return null; end if;

  return (
    select jsonb_build_object(
      'numero', p.numero,
      'codigo', 'BH-' || lpad(p.numero::text, 4, '0'),
      'codigo_publico', case when v_por_codigo then p.codigo_publico end,
      'estado', p.estado,
      'tipo_entrega', p.tipo_entrega,
      'hora_estimada', p.hora_estimada,
      'total', p.total,
      'medio_pago', p.medio_pago,
      'pago_estado', p.pago_estado,
      'created_at', p.created_at,
      'items', coalesce((select jsonb_agg(jsonb_build_object(
          'nombre', i->>'nombre', 'cantidad', (i->>'cantidad')::int,
          'subtotal', (i->>'subtotal')::int))
          from jsonb_array_elements(p.items) i), '[]'::jsonb),
      'historial', coalesce((select jsonb_agg(jsonb_build_object(
          'estado', e.estado, 'at', e.created_at) order by e.created_at)
          from public.pedido_estados e where e.pedido_id = p.id), '[]'::jsonb))
    from public.pedidos p where p.id = v_id);
end $function$;

CREATE OR REPLACE FUNCTION public.limpiar_pedidos()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare n integer;
begin
  update public.pedidos set estado = 'cancelado'
   where estado = 'recibido' and created_at < now() - interval '6 hours';

  with viejos as (
    select * from public.pedidos
    where estado in ('entregado', 'cancelado') and created_at < now() - interval '2 days'
  ), por_dia as (
    select (created_at at time zone 'America/Argentina/Buenos_Aires')::date as fecha,
           count(*) filter (where estado <> 'cancelado') as pedidos,
           count(*) filter (where estado = 'cancelado') as cancelados,
           coalesce(sum(total) filter (where estado <> 'cancelado'), 0) as total,
           coalesce(sum(total) filter (where estado <> 'cancelado' and medio_pago = 'efectivo'), 0) as efectivo,
           coalesce(sum(total) filter (where estado <> 'cancelado' and medio_pago = 'transferencia'), 0) as transferencia
    from viejos group by 1
  ), resumen as (
    insert into public.resumen_diario as r (fecha, pedidos, cancelados, total, efectivo, transferencia)
    select fecha, pedidos, cancelados, total, efectivo, transferencia from por_dia
    on conflict (fecha) do update set
      pedidos = r.pedidos + excluded.pedidos,
      cancelados = r.cancelados + excluded.cancelados,
      total = r.total + excluded.total,
      efectivo = r.efectivo + excluded.efectivo,
      transferencia = r.transferencia + excluded.transferencia,
      actualizado = now()
  )
  delete from public.pedidos p using viejos v where p.id = v.id;
  get diagnostics n = row_count;
  return n;
end $function$;

CREATE OR REPLACE FUNCTION public.puede_subir_comprobante(p_ruta text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select p_ruta ~ '^[0-9a-f]{8}/[a-z0-9-]{8,64}\.(webp|jpg|png|pdf)$'
     and exists (
       select 1 from public.pedidos p
       where p.codigo_publico = split_part(p_ruta, '/', 1)
         and p.medio_pago = 'transferencia'
         and p.pago_estado in ('pendiente', 'enviado')
         and p.estado not in ('entregado', 'cancelado'))
     and (select count(*) from storage.objects o
           where o.bucket_id = 'comprobantes'
             and o.name like split_part(p_ruta, '/', 1) || '/%') < 5;
$function$;
