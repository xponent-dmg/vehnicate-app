-- Puts back the functions 2_remove_old_bazaar.sql removed, exactly as they
-- were. This also brings back the refund problem it fixed.
begin;
do $$
declare d text;
begin
  for d in select definition from public.removed_functions loop
    execute d;
  end loop;
end $$;
delete from public.removed_functions;
commit;
notify pgrst, 'reload schema';
