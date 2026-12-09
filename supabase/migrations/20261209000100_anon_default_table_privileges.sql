-- Tables created from now on give anon what production gives it, not ALL.
--
-- A new Supabase project's default privileges grant ALL on new public tables to anon; the
-- baseline's dump only added production's narrower default on top, so on demo and dev the
-- next migration's tables would have been writable by anyone with the publishable key.
-- On production this is a no-op: it already has exactly this default.
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" REVOKE ALL ON TABLES FROM "anon";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLES TO "anon";
