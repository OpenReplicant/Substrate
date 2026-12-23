-- Run by scripts/backup.sh --restore after pg_restore. pgGraph records the tables of its index by their numbers (OIDs),
-- which are new in a restored database, so its queries fail (PG000). Its documented recovery, for whatever is registered:
-- clear the registrations and make them again with its own functions. The index itself is built by the server.
do $$
declare t jsonb; e jsonb; x jsonb;
begin
  select coalesce(jsonb_agg(to_jsonb(r)), '[]') into t from graph.registered_tables() r;
  select coalesce(jsonb_agg(to_jsonb(r)), '[]') into e from graph.registered_edges() r;
  if t = '[]' then return; end if;
  perform graph.reset(true);
  for x in select jsonb_array_elements(t) loop
    perform graph.add_table((x->>'table_name')::regclass, array(select jsonb_array_elements_text(x->'id_columns')),
      array(select jsonb_array_elements_text(x->'columns')), x->>'tenant_column');
  end loop;
  for x in select jsonb_array_elements(e) loop
    perform graph.add_edge((x->>'from_table')::regclass, x->>'from_column', (x->>'to_table')::regclass, x->>'to_column',
      x->>'label', (x->>'bidirectional')::boolean, x->>'weight_column', x->>'label_column');
  end loop;
end $$;
