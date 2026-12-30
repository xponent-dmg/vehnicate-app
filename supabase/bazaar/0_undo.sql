-- Removes what 0_protect_ellars.sql added. People could edit their own Ellars again.
begin;
drop trigger if exists aa_protect_ellars on public.user_details;
drop function if exists public.protect_ellars();
commit;
